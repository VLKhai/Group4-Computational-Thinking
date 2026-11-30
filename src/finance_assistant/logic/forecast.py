"""Stage E — forecast each category from past months and warn early (Report §8, §9).

The same idea as TCP's round-trip-time estimator, with alpha chosen per category:

    E1  est[m+1] = (1 - alpha) * est[m] + alpha * actual[m]
        dev[m+1] = (1 - beta)  * dev[m] + beta  * |actual[m] - est[m]|
    E2  alert    = est + k * dev           (warn when this month's spending passes it)
    E3  alpha    = the backtested best, accepted only inside ACCEPT_BAND, when it beats
                   "repeat last month" and there are at least MIN_MONTHS; otherwise the
                   reasoned prior 0.4 (a one-semester memory window).

E0 (P11) finds payments that repeat every month, so they can be expected exactly.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import date

from finance_assistant.models import Transaction, TxStatus, TxType
from finance_assistant.text_utils import normalize_text

PRIOR_ALPHA = 0.4
ACCEPT_BAND = (0.3, 0.6)
MIN_MONTHS = 6  # to trust a backtested alpha
MIN_HISTORY = 3  # to forecast at all
BETA = 0.25
K = 2


@dataclass
class Forecast:
    category: str  # 'Food/Coffee', 'Transport', ...
    months: int  # past months used
    alpha: float
    alpha_reason: str
    estimate: int  # expected spending this month, VND
    alert_level: int  # estimate + K * deviation
    spent: int  # spending so far this month
    above_alert: bool


@dataclass
class Recurring:
    merchant: str
    amount: int
    type: str  # Income | Expense
    day: int  # usual day of the month
    months: int  # consecutive months seen


def _forecasts(alpha: float, data: list[float]) -> list[float]:
    """Forecast for months 1..n-1, each made only from earlier months."""
    est, out = data[0], []
    for x in data[1:]:
        out.append(est)
        est = (1 - alpha) * est + alpha * x
    return out


def _mae(alpha: float, data: list[float]) -> float:
    pairs = list(zip(_forecasts(alpha, data), data[1:]))
    return sum(abs(p - x) for p, x in pairs) / len(pairs)


def choose_alpha(data: list[float]) -> tuple[float, str]:
    """E3: the simulated alpha when the cross-checks accept it, else the reasoned prior."""
    if len(data) < MIN_MONTHS:
        return PRIOR_ALPHA, f"fewer than {MIN_MONTHS} months: reasoned prior"
    err, best = min((_mae(a / 100, data), a / 100) for a in range(1, 101))
    if not ACCEPT_BAND[0] <= best <= ACCEPT_BAND[1]:
        return PRIOR_ALPHA, f"simulated {best:.2f} outside {ACCEPT_BAND}: reasoned prior"
    if err >= _mae(1.0, data):
        return PRIOR_ALPHA, "simulation does not beat 'repeat last month': reasoned prior"
    return best, f"simulated (MAE {err / 1000:.1f}k)"


def estimate(data: list[float], alpha: float) -> tuple[float, float]:
    """E1: run the estimator over past months; returns (estimate, deviation) for the next one."""
    est, dev = data[0], 0.0
    for x in data[1:]:
        dev = (1 - BETA) * dev + BETA * abs(x - est)
        est = (1 - alpha) * est + alpha * x
    return est, dev


def spending_by_key(valid: list[Transaction]) -> dict[str, int]:
    """This month's expenses per category and per Food subcategory ('Food/Coffee')."""
    totals: dict[str, int] = {}
    for t in valid:
        if t.status is not TxStatus.CONFIRMED or t.type is not TxType.EXPENSE or not t.category:
            continue
        totals[t.category] = totals.get(t.category, 0) + t.amount
        if t.subcategory:
            key = f"{t.category}/{t.subcategory}"
            totals[key] = totals.get(key, 0) + t.amount
    return totals


def forecast_categories(
    past_months: dict[str, list[int]], valid: list[Transaction]
) -> list[Forecast]:
    """E1–E3 for every category with at least MIN_HISTORY past months (oldest first)."""
    spent = spending_by_key(valid)
    result = []
    for key, history in past_months.items():
        if len(history) < MIN_HISTORY:
            continue
        data = [float(x) for x in history]
        alpha, reason = choose_alpha(data)
        est, dev = estimate(data, alpha)
        alert = est + K * dev
        now = spent.get(key, 0)
        # Rounded to 1,000 VND: more digits would suggest a precision the method doesn't have.
        result.append(Forecast(key, len(data), alpha, reason, int(round(est, -3)),
                               int(round(alert, -3)), now, now > alert))
    return result


def detect_recurring(transactions: list[Transaction], min_months: int = 3) -> list[Recurring]:
    """E0 (P11): the same merchant and amount around the same day in consecutive months."""
    groups: dict[tuple[str, int, str], list[date]] = {}
    for t in transactions:
        if t.status is TxStatus.EXCLUDED or t.type not in (TxType.INCOME, TxType.EXPENSE):
            continue
        key = (normalize_text(t.merchant), t.amount, t.type.value)
        groups.setdefault(key, []).append(t.date)

    found = []
    for (merchant, amount, kind), dates in groups.items():
        by_month = {(d.year, d.month): d for d in sorted(dates)}
        months = sorted(by_month)
        run = best = 1
        for prev, cur in zip(months, months[1:]):
            consecutive = (cur[0] * 12 + cur[1]) - (prev[0] * 12 + prev[1]) == 1
            same_day = abs(by_month[cur].day - by_month[prev].day) <= 3
            run = run + 1 if consecutive and same_day else 1
            best = max(best, run)
        if merchant and best >= min_months:
            days = sorted(d.day for d in by_month.values())
            found.append(Recurring(merchant, amount, kind, days[len(days) // 2], best))
    return found
