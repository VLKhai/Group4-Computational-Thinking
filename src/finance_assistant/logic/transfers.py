"""B3 — Mark internal transfers and ambiguous incoming money.

Opposite-sign transactions between configured own accounts are paired when their amounts match
and their dates are at most one day apart.
"""

from __future__ import annotations

from finance_assistant.models import Question, Transaction, TxStatus, TxType
from finance_assistant.text_utils import canonical_bank, normalize_text

TRANSFER_KEYWORDS = ("nap tien", "top up")
REPAYMENT_KEYWORDS = ("tra tien", "tra no")


def _digits(value: str) -> str:
    return "".join(char for char in value if char.isdigit())


def _is_own_account(account: str | None, own_accounts: list[dict]) -> bool:
    if not account:
        return False
    account_digits = _digits(account)
    account_text = account.casefold()
    for item in own_accounts:
        suffix = _digits(str(item.get("number_suffix", "")))
        # 'vietcom' in the settings and 'VCB' in an SMS both mean Vietcombank.
        provider = canonical_bank(str(item.get("provider", ""))).casefold()
        suffix_matches = bool(suffix) and suffix in account_digits
        provider_matches = bool(provider) and provider in account_text
        if suffix_matches or provider_matches:
            return True
    return False


def match_opposite_transfers(
    records: list[Transaction],
    own_accounts: list[dict],
    questions: list[Question],
) -> list[Transaction]:
    """Pair equal-value income/expense records from different own accounts."""
    candidates = [
        record
        for record in records
        if record.status is TxStatus.CONFIRMED
        and _is_own_account(record.account, own_accounts)
    ]
    used: set[str] = set()

    for left_index, left in enumerate(candidates):
        if left.id in used:
            continue
        for right in candidates[left_index + 1 :]:
            if right.id in used or left.amount != right.amount:
                continue
            if left.type is right.type or left.account.casefold() == right.account.casefold():
                continue
            if abs((left.date - right.date).days) > 1:
                continue

            left.type = right.type = TxType.TRANSFER
            left.status = right.status = TxStatus.EXCLUDED
            used.update((left.id, right.id))
            questions.append(Question(
                "transfer",
                "Matched opposite transactions between your own accounts "
                "within one day. They are not counted as income or expense.",
                left.id,
            ))
            break

    return records


def mark_internal_transfers(
    records: list[Transaction], own_accounts: list[dict], questions: list[Question]
) -> list[Transaction]:
    match_opposite_transfers(records, own_accounts, questions)
    for r in records:
        if r.status is TxStatus.EXCLUDED:
            continue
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
