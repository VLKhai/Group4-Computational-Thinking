from datetime import date

from finance_assistant.logic.transfers import match_opposite_transfers
from finance_assistant.models import Question, Transaction, TxStatus, TxType


def transaction(tx_id, day, amount, tx_type, account):
    return Transaction(tx_id, date(2026, 10, day), amount, tx_type, "transfer", account=account)


def test_matches_equal_opposite_transactions_within_one_day():
    records = [
        transaction("T1", 10, 500_000, TxType.EXPENSE, "VCB-0123"),
        transaction("T2", 11, 500_000, TxType.INCOME, "MoMo-456"),
    ]
    questions: list[Question] = []

    own = [{"number_suffix": "0123"}, {"number_suffix": "456"}]
    match_opposite_transfers(records, own, questions)

    assert all(record.status is TxStatus.EXCLUDED for record in records)
    assert all(record.type is TxType.TRANSFER for record in records)
    assert questions[0].kind == "transfer"


def test_does_not_match_same_account_or_more_than_one_day():
    same_account = [
        transaction("T1", 10, 500, TxType.EXPENSE, "0123"),
        transaction("T2", 10, 500, TxType.INCOME, "0123"),
    ]
    far_apart = [
        transaction("T3", 10, 500, TxType.EXPENSE, "0123"),
        transaction("T4", 12, 500, TxType.INCOME, "456"),
    ]
    questions: list[Question] = []
    own = [{"number_suffix": "0123"}, {"number_suffix": "456"}]

    match_opposite_transfers(same_account + far_apart, own, questions)

    assert all(record.status is TxStatus.CONFIRMED for record in same_account + far_apart)
    assert not questions
