"""Manual entry parser. Fixed format: `dd/mm | amount | note` (empty date = today)."""

from __future__ import annotations

from datetime import date

from finance_assistant.models import Draft, Source
from finance_assistant.text_utils import parse_amount


def parse_manual_entry(line: str, today: date, source: Source = Source.MANUAL) -> Draft:
    """Manual entries are expenses unless the note starts with '+'."""
    draft = Draft(source=source, raw=line)
    parts = [p.strip() for p in line.split("|")]
    if len(parts) != 3:
        return draft  # amount stays None -> caller asks for clarification

    date_part, amount_part, note = parts
    if date_part:
        try:
            day, month = (int(x) for x in date_part.split("/")[:2])
            draft.date = date(today.year, month, day)
        except ValueError:
            draft.date = None

    sign = -1
    if note.startswith("+"):
        sign, note = 1, note[1:].strip()
    amount = parse_amount(amount_part)
    draft.amount = sign * amount if amount is not None else None
    draft.description = note
    return draft
