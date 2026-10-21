"""C1 — Monthly summary and C2 — budget status (Report §2.2 definitions)."""

from __future__ import annotations

from collections import defaultdict

from finance_assistant.models import (
    BudgetLevel,
    CategoryStatus,
    MonthlySummary,
    Transaction,
    TxType,
)


def category_level(spent: int, limit: int) -> BudgetLevel:
    """OK (< 80%), Warning (80–100%), Over budget (> 100%)."""
    p = spent / limit
    if p < 0.80:
        return BudgetLevel.OK
    if p <= 1.00:
        return BudgetLevel.WARNING
    return BudgetLevel.OVER


def monthly_summary(valid: list[Transaction], savings_goal: int) -> MonthlySummary:
    income = sum(r.amount for r in valid if r.type is TxType.INCOME)
    expenses = sum(r.amount for r in valid if r.type is TxType.EXPENSE)
    return MonthlySummary(income, expenses, income - expenses, savings_goal)


def budget_status(valid: list[Transaction], budget: dict[str, int]) -> list[CategoryStatus]:
    spent: dict[str, int] = defaultdict(int)
    for r in valid:
        if r.type is TxType.EXPENSE and r.category:
            spent[r.category] += r.amount
    return [
        CategoryStatus(c, spent[c], limit, round(spent[c] / limit * 100, 1),
                       category_level(spent[c], limit))
        for c, limit in budget.items()
    ]
