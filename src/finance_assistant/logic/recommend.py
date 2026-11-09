"""D1 — Greedy recommendations: the algorithm computes numbers, a template writes the sentence.

Greedy spending reduction for low-priority sub-categories (Report §2.5, §3.4; Use Case UC12):
- Reduce: keep ceil(count / 2) at cheapest merchant price -> saves (spent - target_cost) VND.
- Substitute: replace expensive delivery with essential alternative -> saves (avg - alt) VND.
- Sort options by saving DESC, select to cover overspending.
"""

from __future__ import annotations

import math

from finance_assistant.models import (
    BudgetLevel,
    CategoryStatus,
    MonthlySummary,
    Preferences,
    Transaction,
    TxStatus,
    TxType,
)


def recommend(
    valid: list[Transaction],
    status: list[CategoryStatus],
    summary: MonthlySummary,
    prefs: Preferences,
) -> list[str]:
    advice: list[str] = []

    # 1. Savings goal message (Report §2.5)
    over_statuses = [s for s in status if s.level is BudgetLevel.OVER]
    if summary.goal_achieved:
        if over_statuses:
            over_parts = [
                f"{s.category} went over its limit by {s.spent - s.limit:,} VND"
                for s in over_statuses
            ]
            advice.append(
                f"You reached your savings goal ({summary.remaining:,} / {summary.savings_goal:,} "
                f"VND), but {', and '.join(over_parts)}."
            )
        else:
            advice.append(
                f"You reached your savings goal "
                f"({summary.remaining:,} / {summary.savings_goal:,} VND)."
            )
    else:
        gap = summary.savings_goal - summary.remaining
        if over_statuses:
            over_parts = [
                f"{s.category} went over its limit by {s.spent - s.limit:,} VND"
                for s in over_statuses
            ]
            advice.append(
                f"You are {gap:,} VND short of your savings goal, and {', and '.join(over_parts)}."
            )
        else:
            advice.append(f"You are {gap:,} VND short of your savings goal.")

    # 2. Greedy options for over-budget categories (Report §3.4, UC12)
    confirmed_expenses = [
        t for t in valid if t.status is TxStatus.CONFIRMED and t.type is TxType.EXPENSE
    ]

    for s in over_statuses:
        over = s.spent - s.limit
        cat_expenses = [t for t in confirmed_expenses if t.category == s.category]

        # Find essential alternative within same category (e.g. Food/Meals -> canteen lunch)
        essential_txs = [
            t
            for t in cat_expenses
            if prefs.priority.get(f"{s.category}/{t.subcategory}") == "Essential"
            or (t.subcategory is None and prefs.priority.get(s.category) == "Essential")
        ]
        if essential_txs:
            min_essential = min(essential_txs, key=lambda t: t.amount)
            essential_price = min_essential.amount
            essential_name = min_essential.description or min_essential.merchant or "canteen lunch"
        else:
            essential_price = 35_000
            essential_name = "canteen lunch"

        # Group expenses by subcategory (or category if no subcategory)
        subcategories = {t.subcategory for t in cat_expenses if t.subcategory}
        if not subcategories:
            subcategories = {None}

        options: list[dict] = []

        for sub in subcategories:
            priority_key = f"{s.category}/{sub}" if sub else s.category
            is_low = (
                prefs.priority.get(priority_key) == "Low"
                or (sub and prefs.priority.get(sub) == "Low")
                or prefs.priority.get(s.category) == "Low"
            )
            if not is_low:
                continue

            sub_txs = [t for t in cat_expenses if t.subcategory == sub] if sub else cat_expenses
            if not sub_txs:
                continue

            count = len(sub_txs)
            spent = sum(t.amount for t in sub_txs)
            min_tx = min(sub_txs, key=lambda t: t.amount)
            cheapest_price = min_tx.amount
            cheapest_merchant = min_tx.merchant or "cheapest store"

            # Check if this subcategory is delivery / substitute
            avg_price = spent // count
            is_delivery = sub and (
                "delivery" in sub.lower() or "grab" in sub.lower() or "shopee" in sub.lower()
            )

            if is_delivery and avg_price > essential_price:
                saving_sub = avg_price - essential_price
                merchant_name = sub_txs[0].merchant or "delivery"
                order_label = "orders" if count > 1 else "order"
                sub_label = sub or "Delivery"
                msg = (
                    f"{sub_label} (low priority): {count} {merchant_name} {order_label}, "
                    f"{spent:,} VND. Replacing one with a {essential_name} ({essential_price:,}) "
                    f"saves a further {saving_sub:,} VND."
                )
                options.append({
                    "saving": saving_sub,
                    "strategy": "substitute",
                    "subcategory": sub_label,
                    "msg": msg,
                })
            else:
                # Reduce strategy
                if count > 1:
                    target_count = math.ceil(count / 2)
                    target_cost = target_count * cheapest_price
                    saving_red = spent - target_cost
                else:
                    target_count = 1
                    saving_red = spent // 2
                    target_cost = spent - saving_red

                if saving_red > 0:
                    unit_word = "cups" if sub and "coffee" in sub.lower() else "purchases"
                    sub_label = sub or s.category
                    covers = (
                        f", which alone covers the {s.category} overspending"
                        if saving_red >= over
                        else ""
                    )
                    msg = (
                        f"{sub_label} (low priority): {count} purchases, {spent:,} VND. "
                        f"Cutting to {target_count} {unit_word} at {cheapest_merchant} "
                        f"({target_cost:,}) saves {saving_red:,} VND{covers}."
                    )
                    options.append({
                        "saving": saving_red,
                        "strategy": "reduce",
                        "subcategory": sub_label,
                        "msg": msg,
                    })

        # Greedy sort: Sort options by saving descending (biggest saving first)
        options.sort(key=lambda o: o["saving"], reverse=True)

        for opt in options:
            advice.append(opt["msg"])

    # 3. Warning categories (Report §2.5, §3.4)
    for s in status:
        if s.level is BudgetLevel.WARNING:
            advice.append(
                f"{s.category} has reached {s.percent:.0f}% of its limit — "
                f"watch {s.category.lower()} spending."
            )

    return advice
