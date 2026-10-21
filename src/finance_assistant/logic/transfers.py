"""B3 — Mark internal transfers (Excluded) and ambiguous incoming money (NeedsClarification).

TODO(phase 2): opposite-sign matching across own accounts within 1 day.
"""

from __future__ import annotations

from finance_assistant.models import Question, Transaction, TxStatus, TxType
from finance_assistant.text_utils import normalize_text

TRANSFER_KEYWORDS = ("nap tien", "top up")
REPAYMENT_KEYWORDS = ("tra tien", "tra no")


def mark_internal_transfers(
    records: list[Transaction], own_accounts: list[dict], questions: list[Question]
) -> list[Transaction]:
    for r in records:
        text = normalize_text(r.description)
        if any(k in text for k in TRANSFER_KEYWORDS):
            r.type, r.status = TxType.TRANSFER, TxStatus.EXCLUDED
            questions.append(Question(
                "transfer",
                "Transfer between your own accounts. It is not counted as income or expense.",
                r.id,
            ))
        elif r.type is TxType.INCOME and any(k in text for k in REPAYMENT_KEYWORDS):
            r.status = TxStatus.NEEDS_CLARIFICATION
            questions.append(Question(
                "ambiguous",
                "Is this income or a repayment for shared spending? "
                "It is not included until you confirm.",
                r.id,
            ))
    return records
