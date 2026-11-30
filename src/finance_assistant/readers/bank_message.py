"""Bank SMS / app-notification parser (VI + EN templates, Report §3.2).

The full template is `<bank>: TK|Account <acc> <±amount>VND luc|at <hh:mm> <dd/mm/yyyy>.
ND|Desc: <desc>`. People also paste or type it loosely: lowercase, a short bank name
('vietcom', 'vcb'), no time, a date without the year, or no 'ND:'. Those still read; a
message without a date is left undated so the pipeline asks for it.
"""

from __future__ import annotations

import re
from datetime import date

from finance_assistant.models import Draft, Source
from finance_assistant.text_utils import canonical_bank, parse_amount

_HEAD = re.compile(
    r"^\s*(?P<bank>[^\W\d_][\w ]{0,30}?)\s*:\s*(?:STK|TK|Account|Tai khoan)\s*(?P<acc>[\w*.]+)",
    re.IGNORECASE,
)
_AMOUNT = re.compile(
    r"(?P<sign>[+-])\s*(?P<amount>\d[\d,.]*)\s*(?P<unit>vnd|đ|d|k|tr|trieu)?(?![\w])",
    re.IGNORECASE,
)
_TIME = re.compile(r"\b(?:luc|lúc|at)?\s*\d{1,2}[:h]\d{2}(?::\d{2})?\b", re.IGNORECASE)
_DATE = re.compile(r"\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b")
_DESC = re.compile(r"\b(?:ND|Desc|Noi dung|Nội dung)\s*:\s*(?P<desc>.*)", re.IGNORECASE)


def parse_bank_message(text: str, today: date | None = None) -> Draft:
    draft = Draft(source=Source.BANK, raw=text)
    head = _HEAD.search(text)
    if not head:
        return draft
    rest = text[head.end():]
    amount_match = _AMOUNT.search(rest)
    if not amount_match:
        return draft
    unit = (amount_match["unit"] or "").lower()
    digits = amount_match["amount"]
    if unit in ("k", "tr", "trieu"):
        value = parse_amount(digits + unit)
    else:  # VND amounts use ',' or '.' only as thousands separators
        value = int(digits.replace(",", "").replace(".", ""))
    if not value:
        return draft
    draft.amount = value if amount_match["sign"] == "+" else -value

    after = rest[amount_match.end():]
    desc = _DESC.search(after)
    before_desc = after[: desc.start()] if desc else after
    date_match = _DATE.search(before_desc)
    if date_match:
        day, month, year = date_match.groups()
        year_value = int(year) if year else (today or date.today()).year
        if year_value < 100:
            year_value += 2000
        draft.date = date(year_value, int(month), int(day))  # ValueError if impossible
    if desc:
        draft.description = desc["desc"].strip()
    else:  # whatever is left once the time and date are taken out
        leftover = _TIME.sub(" ", _DATE.sub(" ", before_desc))
        draft.description = " ".join(leftover.strip(" .,;").split())
    draft.account = f"{canonical_bank(head['bank'])} {head['acc']}"
    return draft
