"""Manual entry parser. Date is `dd/mm[/yyyy]`; an empty date means today."""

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
            date_parts = [int(x) for x in date_part.split("/")]
            if len(date_parts) not in (2, 3):
                raise ValueError("Use dd/mm or dd/mm/yyyy.")
            day, month = date_parts[:2]
            year = date_parts[2] if len(date_parts) == 3 else today.year
            draft.date = date(year, month, day)
        except ValueError:
            draft.date = None

    sign = -1
    if note.startswith("+"):
        sign, note = 1, note[1:].strip()
    amount = parse_amount(amount_part)
    draft.amount = sign * amount if amount is not None else None
    draft.description = note
    return draft
