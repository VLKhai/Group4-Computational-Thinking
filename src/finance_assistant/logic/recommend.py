"""D1 — Greedy recommendations: the algorithm computes numbers, a template writes the sentence.

Greedy spending reduction for low-priority sub-categories (Report §2.5, §3.4; Use Case UC12):
- Reduce: keep ceil(count / 2) at the cheapest price seen -> saves (spent - target_cost) VND.
- Substitute: replace one delivery order with the cheapest essential meal -> saves (avg - alt).
- Sort options by saving DESC and take them only until the overspend is covered, so the user
  gets the fewest changes that solve the problem instead of every possible cut.

The output is deliberately short (at most MAX_LINES): one headline, the chosen cuts, and one
line naming the categories close to their limit.
"""

from __future__ import annotations

import math
from dataclasses import dataclass

from finance_assistant.logic.forecast import Forecast
from finance_assistant.models import (
    BudgetLevel,
    CategoryStatus,
    MonthlySummary,
    Preferences,
    Transaction,
    TxStatus,
    TxType,
)

MAX_LINES = 4
DEFAULT_ESSENTIAL = (35_000, "canteen lunch")


@dataclass
class Option:
    saving: int
    message: str


def _is_low(category: str, sub: str | None, prefs: Preferences) -> bool:
    keys = [f"{category}/{sub}", sub] if sub else []
    return any(prefs.priority.get(k) == "Low" for k in [*keys, category] if k)


def _essential_alternative(expenses: list[Transaction], prefs: Preferences) -> tuple[int, str]:
    """The cheapest essential purchase in the same category, e.g. a canteen lunch."""
    essential = [
        t for t in expenses
        if prefs.priority.get(f"{t.category}/{t.subcategory}") == "Essential"
        or (t.subcategory is None and prefs.priority.get(t.category or "") == "Essential")
    ]
    if not essential:
        return DEFAULT_ESSENTIAL
    cheapest = min(essential, key=lambda t: t.amount)
    return cheapest.amount, cheapest.description or cheapest.merchant or DEFAULT_ESSENTIAL[1]


def _options(category: str, expenses: list[Transaction], prefs: Preferences) -> list[Option]:
    """Every cut the greedy step may choose from, within one category."""
    essential_price, essential_name = _essential_alternative(expenses, prefs)
    groups: dict[str | None, list[Transaction]] = {}
    for t in expenses:
        groups.setdefault(t.subcategory, []).append(t)

    options: list[Option] = []
    for sub, txs in groups.items():
        if not _is_low(category, sub, prefs):
            continue
        label = sub or category
        count, spent = len(txs), sum(t.amount for t in txs)
        cheapest = min(txs, key=lambda t: t.amount)
        is_delivery = bool(sub) and any(w in sub.lower() for w in ("delivery", "grab", "shopee"))
        if is_delivery and spent // count > essential_price:
            saving = spent // count - essential_price
            options.append(Option(saving, (
                f"{label} (low priority): replace one {txs[0].merchant or 'delivery'} order "
                f"with a {essential_name} to save {saving:,} VND."
            )))
            continue
        if count > 1:
            keep = math.ceil(count / 2)
            saving = spent - keep * cheapest.amount
        else:
            keep, saving = 0, spent // 2
        if saving <= 0:
            continue
        unit = "cup" if sub and "coffee" in sub.lower() else "purchase"
        unit += "" if keep == 1 else "s"
        where = f" at {cheapest.merchant}" if cheapest.merchant and count > 1 else ""
        action = (
            f"cut from {count} to {keep} {unit}{where}" if count > 1 else "cut it by half"
        )
        options.append(Option(saving, f"{label} (low priority): {action} to save {saving:,} VND."))
    return options


def _greedy(options: list[Option], target: int) -> list[Option]:
    """Biggest saving first, stopping as soon as the target is covered."""
    chosen, total = [], 0
    for option in sorted(options, key=lambda o: o.saving, reverse=True):
        if total >= target:
            break
        chosen.append(option)
        total += option.saving
    return chosen


def recommend(
    valid: list[Transaction],
    status: list[CategoryStatus],
    summary: MonthlySummary,
    prefs: Preferences,
    forecasts: list[Forecast] | None = None,
) -> list[str]:
    over = [s for s in status if s.level is BudgetLevel.OVER]
    warn = [s for s in status if s.level is BudgetLevel.WARNING]
    expenses = [t for t in valid if t.status is TxStatus.CONFIRMED and t.type is TxType.EXPENSE]

    # 1. One headline: the savings goal and what went over.
    goal = (
        f"Savings goal reached ({summary.remaining:,} / {summary.savings_goal:,} VND)"
        if summary.goal_achieved
        else f"{summary.savings_goal - summary.remaining:,} VND short of your savings goal"
    )
    overs = ", ".join(f"{s.category} is {s.spent - s.limit:,} VND over its limit" for s in over)
    joiner = ", but " if summary.goal_achieved else ", and "
    advice = [f"{goal}{joiner}{overs}." if overs else f"{goal}."]

    # 2. Greedy cuts: just enough to cover each overspend (or the gap to the goal).
    cuts: list[Option] = []
    for s in over:
        in_category = [t for t in expenses if t.category == s.category]
        chosen = _greedy(_options(s.category, in_category, prefs), s.spent - s.limit)
        if chosen and sum(o.saving for o in chosen) >= s.spent - s.limit and len(chosen) == 1:
            chosen[0].message = chosen[0].message[:-1] + f", enough to cover {s.category}."
        cuts.extend(chosen)
    if not over and not summary.goal_achieved:
        everywhere = [
            o for category in {t.category for t in expenses if t.category}
            for o in _options(category, [t for t in expenses if t.category == category], prefs)
        ]
        cuts = _greedy(everywhere, summary.savings_goal - summary.remaining)
    advice.extend(o.message for o in cuts)

    # 3. E2 adaptive alert: spending already above its usual level (forecast + k * deviation).
    above = [f for f in forecasts or [] if f.above_alert]
    # Name the most specific category: 'Food · Delivery' already explains a high 'Food'.
    flagged = {f.category for f in above}
    above = [f for f in above if not any(o.startswith(f"{f.category}/") for o in flagged)]
    if above:
        parts = ", ".join(
            f"{f.category.replace('/', ' · ')} {f.spent:,} (usual {f.estimate:,}, "
            f"alert {f.alert_level:,})" for f in above
        )
        advice.append(f"Higher than usual this month: {parts} VND.")

    # 4. One line for categories near their limit or ahead of a steady pace (C3, P12).
    pace = [s for s in status if s.ahead_of_pace]
    notes = []
    if warn:
        notes.append("close to the limit: " + ", ".join(
            f"{s.category} ({s.percent:.0f}%)" for s in warn))
    if pace:
        notes.append("ahead of a steady pace: " + ", ".join(
            f"{s.category} ({s.spent:,} vs {s.expected_by_today:,} by today)" for s in pace))
    if notes:
        line = "; ".join(notes)
        advice.append(f"{line[0].upper()}{line[1:]}. Slow down there.")

    return advice[:MAX_LINES]
