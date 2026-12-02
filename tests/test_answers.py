from datetime import date
from pathlib import Path

import pytest

from finance_assistant.config import load_history, load_keywords, load_user, save_history
from finance_assistant.logic.answers import canonical_category
from finance_assistant.pipeline import answer_question, load_items, run

SAMPLE = Path(__file__).resolve().parents[1] / "data" / "samples" / "worked_example.txt"
TODAY = date(2026, 10, 20)
AMBIGUOUS_BANK_LINE = (
    "\nbank :: VCB: TK 0123xxx +150,000VND luc 09:00 "
    "12/10/2026. ND: NGUYEN VAN A tra tien\n"
)


def _report(extra=""):
    budget, prefs = load_user()
    items = load_items(SAMPLE.read_text(encoding="utf-8") + extra)
    return budget, prefs, run(items, budget, prefs, load_keywords(), today=TODAY)


def test_tra_tien_confirmed_as_income_is_added():
    # Report §2.4: MoMo +150,000 "tra tien" is not counted until the user confirms it
    budget, prefs, r = _report(AMBIGUOUS_BANK_LINE)
    q = next(q for q in r.questions if q.kind == "ambiguous")
    before = r.summary.total_income
    r2 = answer_question(r, q, "income", budget, prefs)
    assert r2.summary.total_income == before + 150_000
    assert q not in r2.questions


def test_repayment_answer_stays_out_of_income():
    budget, prefs, r = _report(AMBIGUOUS_BANK_LINE)
    q = next(q for q in r.questions if q.kind == "ambiguous")
    r2 = answer_question(r, q, "repayment", budget, prefs)
    assert r2.summary.total_income == r.summary.total_income


def test_invalid_answer_keeps_question_open():
    budget, prefs, r = _report(
        "\nbank :: VCB: TK 0123xxx +150,000VND luc 09:00 "
        "12/10/2026. ND: tra tien\n"
    )
    q = next(q for q in r.questions if q.kind == "ambiguous")
    with pytest.raises(ValueError):
        answer_question(r, q, "maybe", budget, prefs)
    assert q in r.questions


def test_missing_date_answer_updates_transaction():
    budget, prefs, r = _report("\nmanual ::  | 40k | cafe with friends\n")
    q = next(q for q in r.questions if q.kind == "missing_field")
    r2 = answer_question(r, q, "10/10", budget, prefs)
    tx = next(t for t in r2.transactions if t.id == q.transaction_id)
    assert tx.date == date(2026, 10, 10)


def test_unknown_category_answer_saved_to_history():
    budget, prefs, r = _report("\nmanual :: 14/10 | 60k | quan abc\n")
    q = next(q for q in r.questions if q.kind == "unknown_category")
    hist: dict[str, str] = {}
    r2 = answer_question(r, q, "Food/Meals", budget, prefs, hist)
    tx = next(t for t in r2.transactions if t.id == q.transaction_id)
    assert (tx.category, tx.subcategory) == ("Food", "Meals")
    assert hist == {"quan abc": "Food/Meals"}


def test_classification_history_round_trip(tmp_path):
    history_path = tmp_path / "classification_history.json"
    history = {"quan abc": "Food/Meals"}

    save_history(history, history_path)

    assert load_history(history_path) == history


def test_canonical_category_accepts_custom_categories():
    assert canonical_category("pets", valid_categories=["Food", "Pets", "Other"]) == "Pets"
    assert (
        canonical_category(
            "drinks/tea",
            valid_categories=["Drinks", "Other"],
            valid_subcategories={"Drinks": ["Tea", "Coffee"]},
        )
        == "Drinks/Tea"
    )
    assert canonical_category("Shopping", valid_categories=["Pets", "Other"]) is None
