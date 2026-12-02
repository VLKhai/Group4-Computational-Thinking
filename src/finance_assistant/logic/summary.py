"""C1 — Monthly summary and C2 — budget status (Report §2.2 definitions)."""

from __future__ import annotations

from calendar import monthrange
from collections import defaultdict
from datetime import date

from finance_assistant.models import (
    BudgetLevel,
    CategoryStatus,
    MonthlySummary,
    Transaction,
    TxType,
)


def category_level(spent: int, limit: int) -> BudgetLevel:
    """OK (< 80%), Warning (80–100%), Over budget (> 100%)."""
    if limit <= 0:
        return BudgetLevel.OVER if spent > 0 else BudgetLevel.OK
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


def budget_status(
    valid: list[Transaction], budget: dict[str, int], today: date | None = None
) -> list[CategoryStatus]:
    """C2 for every category, plus the C3 pace check (P12) when `today` is known."""
    spent: dict[str, int] = defaultdict(int)
    for r in valid:
        if r.type is TxType.EXPENSE and r.category:
            spent[r.category] += r.amount
    statuses = []
    for c, limit in budget.items():
        level = category_level(spent[c], limit)
        percent = (
            round(spent[c] / limit * 100, 1)
            if limit > 0
            else (100.0 if spent[c] > 0 else 0.0)
        )
        status = CategoryStatus(c, spent[c], limit, percent, level)
        if today is not None:
            # Income arrives once a month, so a steady pace spends limit * day / days_in_month.
            days = monthrange(today.year, today.month)[1]
            status.expected_by_today = round(limit * today.day / days)
            status.ahead_of_pace = level is BudgetLevel.OK and spent[c] > status.expected_by_today
        statuses.append(status)
    return statuses
