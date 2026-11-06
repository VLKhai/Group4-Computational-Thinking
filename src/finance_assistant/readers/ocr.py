"""Extract basic expense details from a receipt image using Tesseract OCR.

The selected engine and language configuration follow ADR 0002: Tesseract with
Vietnamese and English language data (``vie+eng``).
"""

from __future__ import annotations

import re
from datetime import date
from pathlib import Path

import pytesseract
from PIL import Image, ImageOps, UnidentifiedImageError
from unidecode import unidecode

from finance_assistant.models import Draft, Source

_DATE_RE = re.compile(r"(?<!\d)(\d{1,2})[/-](\d{1,2})[/-](\d{4})(?!\d)")
# Vietnamese receipts commonly use dots or commas as thousands separators.
_MONEY_RE = re.compile(r"(?<!\d)(\d{1,3}(?:[.,]\d{3})+|\d{4,})(?!\d)")
_TOTAL_LABEL_RE = re.compile(
    r"\b(?:total(?:\s+amount)?|tong\s+cong|tong\s+tien\s+thanh\s+toan)\b"
)


def _normalise(text: str) -> str:
    return " ".join(unidecode(text).lower().split())


def _extract_date(text: str) -> date | None:
    """Read the first valid Vietnamese-style day/month/year date in OCR text."""
    for match in _DATE_RE.finditer(text):
        day, month, year = (int(part) for part in match.groups())
        try:
            return date(year, month, day)
        except ValueError:
            continue
    return None


def _extract_amount(text: str) -> int | None:
    """Extract the amount next to a total label, not subtotal or discount."""
    lines = text.splitlines()
    for index, line in enumerate(lines):
        normalized = _normalise(line)
        label = _TOTAL_LABEL_RE.search(normalized)
        if not label:
            continue

        # A total may appear on the label line ("TOTAL: 65.000 VND") or on
        # the following line (as in the sample receipts used for ADR 0002).
        candidates = _MONEY_RE.findall(line)
        if candidates:
            return int(candidates[-1].replace(".", "").replace(",", ""))

        for following in lines[index + 1 : index + 3]:
            candidates = _MONEY_RE.findall(following)
            if candidates:
                return int(candidates[-1].replace(".", "").replace(",", ""))
            if following.strip():
                # Stop at the next meaningful line rather than accidentally
                # taking a phone number or another unrelated amount.
                break
    return None


def _extract_merchant(text: str) -> str:
    """Use the first non-empty, non-boilerplate line as the merchant name."""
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


def parse_receipt_text(text: str, source: Source = Source.RECEIPT) -> Draft:
    """Convert OCR text into a receipt Draft; missing fields remain for review."""
    amount = _extract_amount(text)
    return Draft(
        source=source,
        raw=text,
        amount=-amount if amount is not None else None,
        date=_extract_date(text),
        description=_extract_merchant(text),
    )


def read_image(image_path: str, source: Source = Source.RECEIPT) -> Draft:
    """Run Tesseract on a receipt image and return an editable expense draft."""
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
    except UnidentifiedImageError as exc:
        raise ValueError("The uploaded file is not a valid image.") from exc

    return parse_receipt_text(text, source)
