"""Manual entry parser: `date, amount, note`.

Fields are separated by commas (`12/10, 35k, an trua`); `;` and the older `|` also work. The
date is `dd/mm[/yyyy]` and may be left out (`35k, an trua`): an undated entry is asked about.
"""

from __future__ import annotations

import re
from datetime import date

from finance_assistant.models import Draft, Source
from finance_assistant.text_utils import parse_amount

_DATE_FIELD = re.compile(r"\d{1,2}/\d{1,2}(?:/\d{2,4})?")


def _signed_amount(text: str) -> tuple[int, int] | None:
    """'35k' -> (0, 35000), '+500k' -> (1, 500000). The sign is 0 when not written."""
    text = text.strip()
    sign = 0
    if text[:1] in ("+", "-"):
        sign, text = (1 if text[0] == "+" else -1), text[1:]
    value = parse_amount(text) if text else None
    return None if value is None else (sign, value)


def split_manual(line: str) -> tuple[str, str, str] | None:
    """Split a typed entry into (date, amount, note), or None if it does not have that shape.

    Amounts can contain commas themselves ('3,000,000', '1,5tr'), so with commas the amount
    is the longest run of fields after the date that still reads as one amount.
    """
    if "|" in line or ";" in line:
        parts = [p.strip() for p in re.split(r"[|;]", line)]
        if len(parts) == 3:
            return parts[0], parts[1], parts[2]
        if len(parts) == 2 and _signed_amount(parts[0]):
            return "", parts[0], parts[1]
        return None

    parts = line.split(",")
    if len(parts) < 2:
        return None
    first = parts[0].strip()
    if first == "" or _DATE_FIELD.fullmatch(first):
        date_part, rest = first, parts[1:]
    else:
        date_part, rest = "", parts
    for end in range(len(rest) - 1, 0, -1):  # longest amount first
        amount_part = ",".join(rest[:end]).strip()
        note = ",".join(rest[end:]).strip()
        if note and amount_part and _signed_amount(amount_part):
            return date_part, amount_part, note
    return None


def parse_manual_entry(line: str, today: date, source: Source = Source.MANUAL) -> Draft:
    """Manual entries are expenses unless the amount or the note starts with '+'."""
    draft = Draft(source=source, raw=line)
    fields = split_manual(line)
    if fields is None:
        return draft  # amount stays None -> caller asks for clarification

    date_part, amount_part, note = fields
    if date_part:
        try:
            date_parts = [int(x) for x in date_part.split("/")]
            if len(date_parts) not in (2, 3):
                raise ValueError("Use dd/mm or dd/mm/yyyy.")
            day, month = date_parts[:2]
            year = date_parts[2] if len(date_parts) == 3 else today.year
            if year < 100:
                year += 2000
            draft.date = date(year, month, day)
        except ValueError:
            draft.date = None

    parsed = _signed_amount(amount_part)
    sign = -1
    if note.startswith("+"):
        sign, note = 1, note[1:].strip()
    if parsed and parsed[0]:
        sign = parsed[0]
    draft.amount = sign * parsed[1] if parsed else None
    draft.description = note
    return draft
