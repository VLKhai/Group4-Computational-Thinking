"""Bank SMS / app-notification parser (VI + EN templates, Report §3.2)."""

from __future__ import annotations

import re
from datetime import datetime

from finance_assistant.models import Draft, Source

# <bank>: TK|Account <acc> <±amount>VND luc|at <hh:mm> <dd/mm/yyyy>. ND|Desc: <desc>
BANK_RE = re.compile(
    r"(?P<bank>\w+):\s*(?:TK|Account)\s+(?P<acc>\S+)\s+"
    r"(?P<sign>[+-])(?P<amount>[\d,.]+)\s*VND\s+(?:luc|at)\s+"
    r"(?P<time>\d{2}:\d{2})\s+(?P<date>\d{2}/\d{2}/\d{4})\.\s*(?:ND|Desc):\s*(?P<desc>.*)",
    re.IGNORECASE,
)


def parse_bank_message(text: str) -> Draft:
    draft = Draft(source=Source.BANK, raw=text)
    m = BANK_RE.search(text)
    if not m:
        return draft
    amount = int(m["amount"].replace(",", "").replace(".", ""))
    draft.amount = amount if m["sign"] == "+" else -amount
    draft.date = datetime.strptime(m["date"], "%d/%m/%Y").date()
    draft.description = m["desc"].strip()
    draft.account = m["acc"]
    return draft
