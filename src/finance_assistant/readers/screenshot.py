"""Backward-compatible screenshot adapter for the platform text parser."""

from finance_assistant.models import Draft, Source
from finance_assistant.readers.platform_text import parse_platform_text


def parse_screenshot_text(text: str) -> Draft:
    """Backward-compatible alias for OCR text from payment screenshots."""
    draft = parse_platform_text(text)
    draft.source = Source.SCREENSHOT
    return draft
