"""R5 routing: choose a reader by channel or by the text's shape, with a fallback.

Rules only, so a route can be explained and tested. See specs/001-input-router/spec.md.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from datetime import date

from finance_assistant.models import Draft, Source
from finance_assistant.readers.bank_message import parse_bank_message
from finance_assistant.readers.manual_entry import parse_manual_entry, split_manual
from finance_assistant.readers.platform_text import detect_platform, parse_platform_text
from finance_assistant.readers.screenshot import parse_screenshot_text
from finance_assistant.readers.voice import _AMOUNT_IN_SPEECH, parse_transcript
from finance_assistant.text_utils import normalize_text

_BANK_SHAPE = re.compile(
    r"[+-][\d,.]+\s*VND|\b(?:TK|Account)\b.*VND"
    r"|^\s*[^\W\d_][\w ]{0,30}:\s*(?:STK|TK|Account|Tai khoan)\s*[\w*.]+\s+[+-]\s*\d",
    re.IGNORECASE,
)
_DATE_SHAPE = re.compile(r"\b\d{1,2}/\d{1,2}\b")

CHANNEL_LABELS = {
    "bank": "a bank message",
    "manual": "a manual entry",
    "voice": "a voice note",
    "screenshot": "a GrabFood, MoMo, Shopee or CGV screenshot",
    "platform_text": "GrabFood, MoMo, Shopee or CGV text",
}


@dataclass
class Route:
    requested: str
    used: str | None  # None: no reader could use the item
    fallback: bool = False


@dataclass
class Routed:
    draft: Draft
    route: Route


def _read(channel: str, content: str, today: date) -> Draft:
    if channel == "bank":
        return parse_bank_message(content, today)
    if channel == "manual":
        return parse_manual_entry(content, today)
    if channel == "voice":
        return parse_transcript(content, today)
    if channel == "receipt":  # a receipt the user confirmed, in manual-entry format
        return parse_manual_entry(content, today, source=Source.RECEIPT)
    if channel == "platform_text":
        return parse_platform_text(content)
    if channel == "screenshot":
        return parse_screenshot_text(content)
    raise AssertionError(channel)


def _try_read(channel: str, content: str, today: date) -> Draft | None:
    try:
        draft = _read(channel, content, today)
    except ValueError:  # e.g. an impossible date in a bank message
        return None
    return draft if draft.amount is not None else None


def detect_channel(text: str) -> str | None:
    """Reader for this text's shape, or None if a reader could only guess."""
    if _BANK_SHAPE.search(text):
        return "bank"  # even when broken: other readers could pick up a wrong number from it
    if split_manual(text) is not None:  # 'date, amount, note' (or the older '|' form)
        return "manual"
    normalized = normalize_text(text)
    if detect_platform(text):
        return "platform_text"
    if _DATE_SHAPE.search(normalized):
        return None  # the voice reader would lose this date
    return "voice" if len(_AMOUNT_IN_SPEECH.findall(normalized)) == 1 else None


def route_item(channel: str, content: str, today: date) -> Routed:
    if channel not in {*CHANNEL_LABELS, "auto", "receipt"}:
        raise ValueError(f"Unknown channel: {channel}")

    if channel == "receipt":
        draft = _try_read(channel, content, today)
        used = channel if draft else None
        return Routed(draft or Draft(Source.RECEIPT, content), Route(channel, used))

    if channel != "auto":
        draft = _try_read(channel, content, today)
        if draft:
            return Routed(draft, Route(channel, channel))

    detected = detect_channel(content)
    if detected and detected != channel:
        draft = _try_read(detected, content, today)
        if draft:
            return Routed(draft, Route(channel, detected, fallback=channel != "auto"))
    return Routed(Draft(Source.MANUAL, content), Route(channel, None))
