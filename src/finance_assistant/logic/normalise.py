"""B1 — Normalise a Draft into a Transaction (positive VND, typed by sign)."""

from __future__ import annotations

from finance_assistant.models import Draft, Transaction, TxType


def normalise(draft: Draft, tx_id: str) -> Transaction:
    assert draft.amount is not None and draft.date is not None, "validate before normalising"
    return Transaction(
        id=tx_id,
        date=draft.date,
        amount=abs(draft.amount),
        type=TxType.INCOME if draft.amount > 0 else TxType.EXPENSE,
        merchant=draft.description.strip(),
        description=draft.description,
        account=draft.account,
        sources=[draft.source],
    )
