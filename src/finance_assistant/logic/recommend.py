"""D1 — Greedy recommendations: the algorithm computes numbers, a template writes the sentence.

TODO(phase 4): reduce / substitute options for low-priority sub-categories,
sorted by saving DESC until the overspend is covered (Report §3.4).
"""

from __future__ import annotations

from finance_assistant.models import (
    BudgetLevel,
    CategoryStatus,
    MonthlySummary,
    Preferences,
    Transaction,
)


def recommend(
    valid: list[Transaction],
    status: list[CategoryStatus],
    summary: MonthlySummary,
    prefs: Preferences,
) -> list[str]:
    advice = []
    if summary.goal_achieved:
        advice.append(
            f"You reached your savings goal ({summary.remaining:,} / {summary.savings_goal:,} VND)."
        )
    else:
        gap = summary.savings_goal - summary.remaining
        advice.append(f"You are {gap:,} VND short of your savings goal.")
    for s in status:
        if s.level is BudgetLevel.OVER:
            advice.append(f"{s.category} went over its limit by {s.spent - s.limit:,} VND.")
        elif s.level is BudgetLevel.WARNING:
            advice.append(f"{s.category} has reached {s.percent:.0f}% of its limit.")
    return advice
