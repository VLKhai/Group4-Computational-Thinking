"""Parse OCR text from common payment screenshots into expense drafts."""

from __future__ import annotations

import re
from datetime import date

from finance_assistant.models import Draft, Source
from finance_assistant.text_utils import normalize_text

_DATE_RE = re.compile(
    r"(?<!\d)(?:(\d{1,2})[/-](\d{1,2})[/-](\d{4})|(\d{4})[/-](\d{1,2})[/-](\d{1,2}))(?!\d)"
)
_MONEY = r"(?:\d{1,3}(?:[.,]\d{3})+|\d{4,})"
_AMOUNT_RE = re.compile(
    rf"(?:total(?:\s+(?:amount|payment))?|amount\s+paid|paid|received|"
    rf"received\s+from|tong\s+cong|tong\s+tien|thanh\s+toan|top[-\s]*up|nap\s+tien)"
    rf"[^\d]{{0,20}}(?P<amount>{_MONEY})",
    re.IGNORECASE,
)


def _extract_date(text: str) -> date | None:
    for match in _DATE_RE.finditer(text):
        if match[1]:
            day, month, year = (int(match[index]) for index in (1, 2, 3))
        else:
            year, month, day = (int(match[index]) for index in (4, 5, 6))
        try:
            return date(year, month, day)
        except ValueError:
            continue
    return None


def _extract_amount(text: str) -> int | None:
    match = _AMOUNT_RE.search(text)
    if not match:
        return None
    return int(match["amount"].replace(".", "").replace(",", ""))


def _provider(text: str) -> str | None:
    normalized = normalize_text(text)
    if re.search(r"\bgrab\s*food\b", normalized):
        return "GrabFood"
    if re.search(r"\bmomo\b", normalized):
        return "MoMo"
    if re.search(r"\bshopee\b", normalized):
        return "Shopee"
    if re.search(r"\bcgv\b", normalized):
        return "CGV"
    return None


def parse_screenshot_text(text: str) -> Draft:
    """Parse a supported screenshot OCR result; leave uncertain amounts unreadable."""
    provider = _provider(text)
    normalized = normalize_text(text)
    amount = _extract_amount(text)
    if provider is None or amount is None:
        return Draft(source=Source.SCREENSHOT, raw=text, date=_extract_date(text))

    if provider in {"GrabFood", "Shopee", "CGV"}:
        signed_amount = -amount
        description = provider
        account = None
    elif re.search(r"\b(?:received|nhan|top[-\s]*up|nap\s+tien)\b", normalized):
        signed_amount = amount
        if re.search(r"\b(?:tra\s+tien|tra\s+no)\b", normalized):
            description = "MoMo received tra tien"
        elif re.search(r"\b(?:top[-\s]*up|nap\s+tien)\b", normalized):
            description = "MoMo top-up"
        else:
            description = "MoMo received"
        account = "MoMo"
    elif re.search(r"\b(?:sent|paid|gui|thanh\s+toan)\b", normalized):
        signed_amount = -amount
        description = "MoMo payment"
        account = "MoMo"
    else:
        return Draft(
            source=Source.SCREENSHOT,
            raw=text,
            date=_extract_date(text),
            description=provider,
            account="MoMo",
        )

    return Draft(
        source=Source.SCREENSHOT,
        raw=text,
        amount=signed_amount,
        date=_extract_date(text),
        description=description,
        account=account,
    )
