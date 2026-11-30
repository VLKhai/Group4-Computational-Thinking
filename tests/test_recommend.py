"""tests/test_recommend.py - Tests for greedy recommendation logic.
Owned by Pair B (Hoàng Thiện Nhân, Bùi Viết Thành).

Validates:
- Report §2.5 / Slide 14 / Use Case UC12 figures:
  * Food overspent by 200,000 VND
  * Coffee reduction saves 220,000 VND (covers overspend alone)
  * GrabFood substitution saves 150,000 VND
  * Greedy ordering: largest saving (220,000) precedes smaller (150,000)
- In-app scenario for UC12 (Report §3.4 / data/samples/scenarios.json)
"""

import re
from datetime import date

import pytest

from finance_assistant.logic.recommend import recommend
from finance_assistant.logic.summary import budget_status, monthly_summary
from finance_assistant.models import (
    Preferences,
    Transaction,
    TxType,
)


@pytest.fixture
def october_scenario():
    """Sets up the October 2026 worked example from Report §2.4 & §2.5."""
    budget = {
        "Food": 1_000_000,
        "Transport": 300_000,
        "Education": 400_000,
        "Entertainment": 300_000,
        "Shopping": 300_000,
        "Other": 200_000,
    }

    prefs = Preferences(
        savings_goal=500_000,
        priority={
            "Food/Meals": "Essential",
            "Food/Coffee": "Low",
            "Food/Delivery": "Low",
            "Transport": "Essential",
            "Education": "Essential",
            "Entertainment": "Low",
            "Shopping": "Low",
            "Other": "Essential",
        },
        own_accounts=[{"provider": "Vietcombank", "number_suffix": "0123"}],
    )

    transactions = [
        # Income (3,000,000 VND)
        Transaction(
            "T01", date(2026, 10, 1), 3_000_000, TxType.INCOME, "Parents", category="Income"
        ),
        # Coffee: 8 cups = 400,000 VND (6 at Highlands 45k, 2 at Phuc Long 65k)
        Transaction(
            "T02", date(2026, 10, 5), 45_000, TxType.EXPENSE, "Highlands Coffee",
            category="Food", subcategory="Coffee"
        ),
        Transaction(
            "T03", date(2026, 10, 8), 45_000, TxType.EXPENSE, "Highlands Coffee",
            category="Food", subcategory="Coffee"
        ),
        Transaction(
            "T04", date(2026, 10, 12), 45_000, TxType.EXPENSE, "Highlands Coffee",
            category="Food", subcategory="Coffee"
        ),
        Transaction(
            "T05", date(2026, 10, 16), 45_000, TxType.EXPENSE, "Highlands Coffee",
            category="Food", subcategory="Coffee"
        ),
        Transaction(
            "T06", date(2026, 10, 20), 45_000, TxType.EXPENSE, "Highlands Coffee",
            category="Food", subcategory="Coffee"
        ),
        Transaction(
            "T07", date(2026, 10, 24), 45_000, TxType.EXPENSE, "Highlands Coffee",
            category="Food", subcategory="Coffee"
        ),
        Transaction(
            "T08", date(2026, 10, 11), 65_000, TxType.EXPENSE, "Phúc Long",
            category="Food", subcategory="Coffee"
        ),
        Transaction(
            "T09", date(2026, 10, 25), 65_000, TxType.EXPENSE, "Phúc Long",
            category="Food", subcategory="Coffee"
        ),
        # Delivery: 2 orders = 370,000 VND (avg 185k)
        Transaction(
            "T21", date(2026, 10, 14), 185_000, TxType.EXPENSE, "GrabFood",
            category="Food", subcategory="Delivery"
        ),
        Transaction(
            "T22", date(2026, 10, 27), 185_000, TxType.EXPENSE, "GrabFood",
            category="Food", subcategory="Delivery"
        ),
        # Meals: 11 transactions = 430,000 VND (1 transfer of 80k + 10 canteen lunches at 35k)
        Transaction(
            "T10", date(2026, 10, 8), 80_000, TxType.EXPENSE, "Lunch transfer",
            category="Food", subcategory="Meals"
        ),
        *[
            Transaction(
                f"T{i}", date(2026, 10, i), 35_000, TxType.EXPENSE, "Canteen",
                description="canteen lunch", category="Food", subcategory="Meals"
            )
            for i in range(11, 21)
        ],
        # Transport: 240,000 VND (80% of 300,000 limit -> Warning)
        Transaction(
            "T23", date(2026, 10, 2), 240_000, TxType.EXPENSE, "Petrolimex", category="Transport"
        ),
        # Other expenses: Total = 760,000 VND
        Transaction(
            "T27", date(2026, 10, 7), 250_000, TxType.EXPENSE, "Fahasa", category="Education"
        ),
        Transaction(
            "T28", date(2026, 10, 18), 220_000, TxType.EXPENSE, "CGV", category="Entertainment"
        ),
        Transaction(
            "T29", date(2026, 10, 20), 190_000, TxType.EXPENSE, "Shopee", category="Shopping"
        ),
        Transaction(
            "T30", date(2026, 10, 3), 100_000, TxType.EXPENSE, "Viettel", category="Other"
        ),
    ]

    summary = monthly_summary(transactions, prefs.savings_goal)
    status = budget_status(transactions, budget)
    return transactions, status, summary, prefs


def test_greedy_recommend_coffee_220k(october_scenario):
    """Report §2.5 / Slide 14 / UC12: Coffee cut saves 220,000 VND."""
    valid, status, summary, prefs = october_scenario
    advice = recommend(valid, status, summary, prefs)

    coffee_lines = [line for line in advice if "Coffee" in line or "coffee" in line]
    assert len(coffee_lines) == 1, "Expected one coffee recommendation"
    assert "220,000" in coffee_lines[0]
    assert "4 cups" in coffee_lines[0] or "Highlands" in coffee_lines[0]


def test_greedy_stops_once_the_overspend_is_covered(october_scenario):
    """Report §3.4: take options only until the overspend is covered (fewest changes).

    The coffee cut (220,000) already covers Food's 200,000 overspend, so the GrabFood swap
    (150,000) is not suggested.
    """
    valid, status, summary, prefs = october_scenario
    advice = recommend(valid, status, summary, prefs)

    assert not any("GrabFood" in line or "Delivery" in line for line in advice)
    assert any("enough to cover Food" in line for line in advice)


def test_greedy_adds_the_next_cut_when_one_is_not_enough(october_scenario):
    """Largest saving first; the 150,000 GrabFood swap follows when coffee alone falls short."""
    valid, status, summary, prefs = october_scenario
    budget = {s.category: s.limit for s in status} | {"Food": 700_000}  # Food 500,000 over
    advice = recommend(valid, budget_status(valid, budget), summary, prefs)

    coffee_idx = next(i for i, line in enumerate(advice) if "220,000" in line)
    delivery_idx = next(i for i, line in enumerate(advice) if "150,000" in line)
    assert coffee_idx < delivery_idx, "Option saving 220k must come before option saving 150k"
    assert "canteen lunch" in advice[delivery_idx]


def test_advice_is_short(october_scenario):
    """Advice is one headline, the chosen cuts and one warning line: at most four lines."""
    valid, status, summary, prefs = october_scenario
    advice = recommend(valid, status, summary, prefs)

    assert len(advice) <= 4
    assert advice[0].startswith("Savings goal reached")
    assert "Food is 200,000 VND over its limit" in advice[0]
    assert advice[-1] == "Close to the limit: Transport (80%). Slow down there."


def test_uc12_scenario_action_with_vnd():
    """UC12 / scenarios.json: Over budget generates concrete action matching regex."""
    budget = {"Food": 1_000_000}
    prefs = Preferences(
        savings_goal=500_000,
        priority={"Food/Coffee": "Low", "Food/Meals": "Essential"},
        own_accounts=[],
    )
    transactions = [
        Transaction(
            "T1", date(2026, 10, 3), 400_000, TxType.EXPENSE, "cafe highlands",
            category="Food", subcategory="Coffee"
        ),
        Transaction(
            "T2", date(2026, 10, 5), 800_000, TxType.EXPENSE, "an trua can tin",
            category="Food", subcategory="Meals"
        ),
    ]
    summary = monthly_summary(transactions, prefs.savings_goal)
    status = budget_status(transactions, budget)

    advice = recommend(transactions, status, summary, prefs)
    pattern = re.compile(r"(?i)(cut|reduce|switch|replace|save).*\d")
    assert any(pattern.search(line) for line in advice)
