from datetime import date

from finance_assistant.logic.classify import classify
from finance_assistant.logic.summary import budget_status, category_level, monthly_summary
from finance_assistant.models import BudgetLevel, Question, Transaction, TxType


def tx(amount, type_=TxType.EXPENSE, category="Food"):
    return Transaction("T", date(2026, 10, 1), amount, type_, "m", category=category)


def test_category_level_thresholds():
    # Report §2.2: OK < 80%, Warning 80–100%, Over > 100%
    assert category_level(790, 1000) is BudgetLevel.OK
    assert category_level(800, 1000) is BudgetLevel.WARNING
    assert category_level(1000, 1000) is BudgetLevel.WARNING
    assert category_level(1001, 1000) is BudgetLevel.OVER


def test_worked_example_totals():
    # Report §2.5: income 3,000,000; expenses 2,200,000; balance 800,000 >= goal 500,000
    valid = [tx(3_000_000, TxType.INCOME, "Income"), tx(1_200_000), tx(1_000_000, category="Other")]
    s = monthly_summary(valid, 500_000)
    assert (s.total_income, s.total_expenses, s.remaining) == (3_000_000, 2_200_000, 800_000)
    assert s.goal_achieved


def test_budget_status_food_over():
    status = {b.category: b for b in budget_status([tx(1_200_000)], {"Food": 1_000_000})}
    assert status["Food"].percent == 120.0
    assert status["Food"].level is BudgetLevel.OVER


def test_classify_uses_user_history_for_unknown_merchant():
    record = Transaction(
        "T", date(2026, 10, 1), 50_000, TxType.EXPENSE, "tiem banh mai",
        description="tiem banh mai",
    )
    questions: list[Question] = []

    classify(
        record,
        keywords={},
        questions=questions,
        history={"tiem banh mai": "Food/Meals"},
    )

    assert (record.category, record.subcategory) == ("Food", "Meals")
    assert questions == []


def test_budget_status_zero_limit_does_not_divide_by_zero():
    statuses = {b.category: b for b in budget_status([tx(50_000)], {"Food": 0, "Other": 0})}
    assert statuses["Food"].level is BudgetLevel.OVER
    assert statuses["Food"].percent == 100.0
    assert statuses["Other"].level is BudgetLevel.OK
    assert statuses["Other"].percent == 0.0
