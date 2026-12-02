
"""Extract receipt details using Tesseract with a Groq vision fallback."""

from __future__ import annotations

import base64
import io
import json
import logging
import os
import re
from datetime import date
from pathlib import Path

import pytesseract
from PIL import Image, ImageOps, UnidentifiedImageError
from unidecode import unidecode

from finance_assistant.models import Draft, Source

logger = logging.getLogger(__name__)

GROQ_MODEL = "qwen/qwen3.8-27b"

_DATE_RE = re.compile(
    r"(?<!\d)(\d{1,2})[/-](\d{1,2})[/-](\d{4})(?!\d)"
)

_MONEY_RE = re.compile(
    r"(?<!\d)(\d{1,3}(?:[.,]\d{3})+|\d{4,})(?!\d)"
)

_TOTAL_LABEL_RE = re.compile(
    r"\b(?:total(?:\s+amount)?|tong\s+cong|tong\s+tien\s+thanh\s+toan)\b"
)


def _normalise(text: str) -> str:
    return " ".join(unidecode(text).lower().split())


def _extract_date(text: str) -> date | None:
    """Read the first valid Vietnamese-style day/month/year date."""
    for match in _DATE_RE.finditer(text):
        day, month, year = (int(part) for part in match.groups())
        try:
            return date(year, month, day)
        except ValueError:
            continue
    return None


def _extract_amount(text: str) -> int | None:
    """Extract the amount next to a total label."""
    lines = text.splitlines()

    for index, line in enumerate(lines):
        if not _TOTAL_LABEL_RE.search(_normalise(line)):
            continue

        candidates = _MONEY_RE.findall(line)
        if candidates:
            return int(candidates[-1].replace(".", "").replace(",", ""))

        for following in lines[index + 1:index + 3]:
            candidates = _MONEY_RE.findall(following)
            if candidates:
                return int(candidates[-1].replace(".", "").replace(",", ""))
            if following.strip():
                break

    return None


def _extract_merchant(text: str) -> str:
    """Use the first meaningful line as the merchant name."""
    ignored_prefixes = (
        "hoa don",
        "sales receipt",
        "receipt",
        "invoice",
        "ngay",
        "date",
        "ma don",
        "so hoa don",
        "tax code",
        "mst",
    )

    for line in text.splitlines():
        merchant = " ".join(line.strip().split())
        normalized = _normalise(merchant)

        if not normalized or normalized.startswith(ignored_prefixes):
            continue

        if "thank you" in normalized or "cam on quy khach" in normalized:
            continue

        if not any(character.isalpha() for character in merchant):
            continue

        return merchant[:120]

    return ""


def parse_receipt_text(
    text: str,
    source: Source = Source.RECEIPT,
) -> Draft:
    """Convert OCR text into an editable expense draft."""
    amount = _extract_amount(text)

    return Draft(
        source=source,
        raw=text,
        amount=-amount if amount is not None else None,
        date=_extract_date(text),
        description=_extract_merchant(text),
    )


def _get_ocr_threshold() -> float:
    """Read OCR confidence threshold from the environment."""
    try:
        threshold = float(os.getenv("OCR_CONFIDENCE_THRESHOLD", "0.6"))
    except ValueError:
        threshold = 0.6

    return min(1.0, max(0.0, threshold))


def _calculate_confidence(data: dict) -> float:
    """Return average recognized-word confidence in the range 0–1."""
    scores = []

    for word, raw_score in zip(data.get("text", []), data.get("conf", [])):
        if not str(word).strip():
            continue

        try:
            score = float(raw_score)
        except (TypeError, ValueError):
            continue

        if score >= 0:
            scores.append(score)

    if not scores:
        return 0.0

    return sum(scores) / len(scores) / 100.0


def _parse_model_amount(value: object) -> int | None:
    """Validate a model-provided positive VND amount."""
    if isinstance(value, bool) or value is None:
        return None

    if isinstance(value, int):
        amount = value
    elif isinstance(value, float):
        if not value.is_integer():
            return None
        amount = int(value)
    elif isinstance(value, str):
        digits = re.sub(r"\D", "", value)
        if not digits:
            return None
        amount = int(digits)
    else:
        return None

    return abs(amount) if amount != 0 else None


def _parse_model_date(value: object) -> date | None:
    """Accept ISO dates or Vietnamese day/month/year dates."""
    if not isinstance(value, str) or not value.strip():
        return None

    value = value.strip()

    try:
        return date.fromisoformat(value[:10])
    except ValueError:
        return _extract_date(value)


def _groq_keys() -> list[str]:
    """GROQ_API_KEY first, then any backups GROQ_API_KEY_2, GROQ_API_KEY_3, ... in order."""
    backups = sorted(
        (name for name in os.environ if re.fullmatch(r"GROQ_API_KEY_\d+", name)),
        key=lambda name: int(name.rsplit("_", 1)[1]),
    )
    keys = [os.getenv("GROQ_API_KEY", ""), *(os.environ[name] for name in backups)]
    return list(dict.fromkeys(k.strip() for k in keys if k and k.strip()))


def _read_with_groq(
    image_path: Path,
    source: Source,
) -> Draft | None:
    """Use Qwen vision to extract fields from a difficult receipt image.

    This cloud fallback is disabled unless GROQ_RECEIPT_FALLBACK is explicitly enabled.
    When a key is rate-limited or rejected, the next backup key is tried, so a busy free
    tier does not stop receipt reading.
    """
    enabled = os.getenv("GROQ_RECEIPT_FALLBACK", "").strip().lower()
    if enabled not in {"1", "true", "yes"}:
        return None

    keys = _groq_keys()
    if not keys:
        return None

    try:
        from groq import AuthenticationError, Groq, RateLimitError

        # Correct orientation and encode the image for Groq's vision API.
        with Image.open(image_path) as opened:
            image = ImageOps.exif_transpose(opened).convert("RGB")
            buffer = io.BytesIO()
            image.save(buffer, format="JPEG", quality=92, optimize=True)

        encoded = base64.b64encode(buffer.getvalue()).decode("utf-8")

        prompt = """
        Read this Vietnamese receipt, ticket, or payment document.

        Extract exactly these fields:
        - merchant: merchant or business name
        - date_text: the transaction/document date copied exactly as printed,
          e.g. "02/11/2026" or "04-11-2026"
        - date: the same date in YYYY-MM-DD format
        - total_amount: final amount paid as a positive integer in VND

        Rules:
        - Return JSON with exactly those four keys.
        - Use null when a field cannot be read confidently.
        - Do not invent or guess missing information.
        - Prefer the final total over subtotal, individual item prices,
          discounts, or service charges.
        - Do not mistake phone numbers, ticket numbers, or dates for amounts.
        - For dates, interpret Vietnamese dates as day/month/year.
        - Do not calculate a total from individual items.
        """

        completion = None
        for number, api_key in enumerate(keys, start=1):
            client = Groq(api_key=api_key, timeout=30.0, max_retries=1)
            try:
                completion = client.chat.completions.create(
                    model=GROQ_MODEL,
                    messages=[
                        {
                            "role": "user",
                            "content": [
                                {"type": "text", "text": prompt},
                                {
                                    "type": "image_url",
                                    "image_url": {
                                        "url": f"data:image/jpeg;base64,{encoded}"
                                    },
                                },
                            ],
                        }
                    ],
                    response_format={"type": "json_object"},
                    max_completion_tokens=512,
                    reasoning_effort="none",
                )
                break
            except (RateLimitError, AuthenticationError) as exc:
                logger.warning("Groq key %d unavailable (%s); trying the next one.",
                               number, type(exc).__name__)
        if completion is None:
            return None

        content = completion.choices[0].message.content
        if not content:
            return None

        result = json.loads(content)

        merchant = result.get("merchant")
        if not isinstance(merchant, str):
            merchant = ""

        merchant = " ".join(merchant.strip().split())[:120]

        amount = _parse_model_amount(result.get("total_amount"))
        # The model sometimes swaps day and month when converting '02/11' to ISO, so the
        # printed text is parsed here, day first as Vietnamese receipts write it (P3).
        printed = result.get("date_text")
        transaction_date = (
            _extract_date(printed) if isinstance(printed, str) else None
        ) or _parse_model_date(result.get("date"))

        return Draft(
            source=source,
            raw=content,
            amount=-amount if amount is not None else None,
            date=transaction_date,
            description=merchant,
        )

    except Exception as exc:
        # Groq is optional: an API error must not break Tesseract.
        logger.warning(
            "Groq receipt fallback failed (%s).",
            type(exc).__name__,
        )
        return None


def _merge_drafts(
    tesseract: Draft,
    vision: Draft,
    prefer_vision: bool,
) -> Draft:
    """Combine results without discarding valid extracted information."""
    return Draft(
        source=tesseract.source,
        raw=tesseract.raw or vision.raw,
        amount=(
            vision.amount
            if vision.amount is not None
            and (prefer_vision or tesseract.amount is None)
            else tesseract.amount
        ),
        date=(
            vision.date
            if vision.date is not None
            and (prefer_vision or tesseract.date is None)
            else tesseract.date
        ),
        description=(
            vision.description
            if vision.description
            and (prefer_vision or not tesseract.description)
            else tesseract.description
        ),
    )


def read_image(
    image_path: str,
    source: Source = Source.RECEIPT,
) -> Draft:
    """
    Run Tesseract first and use Groq when confidence is low
    or important receipt fields are missing.
    """
    path = Path(image_path)

    if not path.is_file():
        raise ValueError("The uploaded image could not be found.")

    try:
        with Image.open(path) as opened:
            image = ImageOps.exif_transpose(opened).convert("RGB")

            text = pytesseract.image_to_string(
                image,
                lang="vie+eng",
                config="--psm 6",
            )

            data = pytesseract.image_to_data(
                image,
                lang="vie+eng",
                config="--psm 6",
                output_type=pytesseract.Output.DICT,
            )

    except UnidentifiedImageError as exc:
        raise ValueError("The uploaded file is not a valid image.") from exc

    except (
        pytesseract.TesseractNotFoundError,
        pytesseract.TesseractError,
    ):
        # If Tesseract is unavailable, attempt vision as the only reader.
        vision = _read_with_groq(path, source)

        if vision is not None:
            return vision

        raise

    tesseract_draft = parse_receipt_text(text, source)
    confidence = _calculate_confidence(data)

    threshold = _get_ocr_threshold()

    missing_fields = (
        tesseract_draft.amount is None
        or tesseract_draft.date is None
        or not tesseract_draft.description
    )

    should_use_groq = confidence < threshold or missing_fields

    if not should_use_groq:
        return tesseract_draft

    vision_draft = _read_with_groq(path, source)

    if vision_draft is None:
        return tesseract_draft

    return _merge_drafts(
        tesseract=tesseract_draft,
        vision=vision_draft,
        prefer_vision=confidence < threshold,
    )
