from datetime import date

from finance_assistant.logic.dedup import remove_duplicates, similar
from finance_assistant.models import Question, Source, Transaction, TxType


def tx(id_, amount, merchant, source, d=date(2026, 10, 5), type_=TxType.EXPENSE):
    return Transaction(id_, d, amount, type_, merchant, merchant, sources=[source])


def test_highlands_receipt_and_vcb_message_merge_into_one():
    # Report §3.4 / §5 trace: receipt + VCB -45,000 (05/10) -> counted once
    q: list[Question] = []
    out = remove_duplicates(
        [
            tx("T02", 45_000, "HIGHLANDS COFFEE", Source.BANK),
            tx("T09", 45_000, "Highlands Coffee 12 Nguyen Hue", Source.RECEIPT),
        ],
        q,
    )
    assert [r.id for r in out] == ["T02"]
    assert set(out[0].sources) == {Source.BANK, Source.RECEIPT}
    assert [x.kind for x in q] == ["duplicate"] and "T02" in q[0].message


def test_questions_follow_transaction_kept_after_merge():
    q = [
        Question("missing_field", "When did it happen?", "T1"),
        Question("missing_field", "When did it happen?", "T2"),
    ]
    out = remove_duplicates(
        [
            tx("T1", 45_000, "highlands", Source.BANK),
            tx("T2", 45_000, "highlands", Source.RECEIPT),
        ],
        q,
    )
    assert [r.id for r in out] == ["T1"]
    assert [(question.kind, question.transaction_id) for question in q] == [
        ("missing_field", "T1"),
        ("duplicate", "T1"),
    ]


def test_same_source_never_merged():
    out = remove_duplicates(
        [tx("T1", 35_000, "an trua", Source.MANUAL), tx("T2", 35_000, "an trua", Source.MANUAL)], []
    )
    assert len(out) == 2


def test_different_date_or_amount_not_merged():
    a = tx("T1", 45_000, "highlands", Source.BANK)
    later_receipt = tx("T2", 45_000, "highlands", Source.RECEIPT, date(2026, 10, 6))
    assert (
        len(
            remove_duplicates([a, later_receipt], [])
        )
        == 2
    )
    assert len(remove_duplicates([a, tx("T3", 50_000, "highlands", Source.RECEIPT)], [])) == 2


def test_different_merchant_not_merged():
    out = remove_duplicates(
        [
            tx("T1", 45_000, "HIGHLANDS COFFEE", Source.BANK),
            tx("T2", 45_000, "Phuc Long", Source.RECEIPT),
        ],
        [],
    )
    assert len(out) == 2


def test_transfer_pair_survives_for_b3():
    out = remove_duplicates(
        [
            tx("T1", 500_000, "Nap tien vi MoMo", Source.BANK),
            tx("T2", 500_000, "Nap tien vi MoMo", Source.SCREENSHOT, type_=TxType.INCOME),
        ],
        [],
    )
    assert len(out) == 2


def test_accents_ignored():
    assert similar("Phở 24", "PHO 24")
