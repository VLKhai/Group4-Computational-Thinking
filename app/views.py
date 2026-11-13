"""Building blocks for the Streamlit app: cards, tables and the tile menu.

Every number shown comes from the pipeline report; these functions only lay it out.
"""

from __future__ import annotations

from html import escape
from pathlib import Path

import streamlit as st

from finance_assistant.models import BudgetLevel, TxStatus, TxType
from finance_assistant.pipeline import answer_question

APP_DIR = Path(__file__).resolve().parent
CSS = (APP_DIR / "style.css").read_text(encoding="utf-8")
KPI_HTML = (APP_DIR / "kpi_cards.html").read_text(encoding="utf-8")
HERO_SVG = (APP_DIR / "hero.svg").read_text(encoding="utf-8")

CATEGORY_LABELS = {
    "Food": "🍜 Food",
    "Transport": "🛵 Transport",
    "Education": "📚 Education",
    "Entertainment": "🎬 Entertainment",
    "Shopping": "🛍️ Shopping",
    "Other": "📦 Other",
    "Income": "💵 Income",
}
LEVEL_CLASS = {BudgetLevel.OK: "ok", BudgetLevel.WARNING: "warn", BudgetLevel.OVER: "over"}
LEVEL_LABEL = {BudgetLevel.OK: "OK", BudgetLevel.WARNING: "Warning", BudgetLevel.OVER: "Over"}
STATUS_LABEL = {
    TxStatus.CONFIRMED: ("ok", "Counted"),
    TxStatus.EXCLUDED: ("muted", "Excluded"),
    TxStatus.NEEDS_CLARIFICATION: ("warn", "Needs answer"),
}
QUESTION_LABEL = {
    "missing_field": "Missing info",
    "ambiguous": "Unclear",
    "unreadable": "Unreadable",
    "transfer": "Own transfer",
    "duplicate": "Duplicate",
    "unknown_category": "Unknown category",
    "routed": "Re-routed",
}
# Only these kinds can be answered in-app (logic/answers.py); the rest are notices.
ANSWER_HINT = {
    "ambiguous": "income or repayment",
    "missing_field": "a date, e.g. 12/10",
    "unknown_category": "a category, e.g. Food/Coffee",
}


def vnd(amount: int) -> str:
    return f"{amount:,} ₫"


def section(title: str) -> None:
    st.markdown(f'<div class="sec-title">{title}</div>', unsafe_allow_html=True)


def kpi_card(label: str, amount: int, note: str, delay: float, tone: str = "") -> str:
    return (
        f'<div class="k {tone}" style="animation-delay:{delay}s,0s"><div class="l">{label}</div>'
        f'<div class="v" data-to="{amount}">0 ₫</div><div class="s">{note}</div></div>'
    )


def show_kpis(s) -> None:
    shortfall = vnd(s.savings_goal - s.remaining)
    goal_note = "Goal reached 🎯" if s.goal_achieved else f"{shortfall} to go"
    cards = (
        kpi_card("Income", s.total_income, "Money in", 0)
        + kpi_card("Expenses", s.total_expenses, "Money out", 0.08)
        + kpi_card("Remaining", s.remaining, "Income − expenses", 0.16,
                   "good" if s.remaining >= 0 else "bad")
        + kpi_card("Savings goal", s.savings_goal, goal_note, 0.24,
                   "good" if s.goal_achieved else "bad")
    )
    st.iframe(KPI_HTML.replace("__CARDS__", cards), height=135)


def budget_html(statuses) -> str:
    rows = []
    for i, b in enumerate(statuses):
        cls = LEVEL_CLASS[b.level]
        rows.append(
            f'<div class="brow"><div class="top">'
            f"<span>{CATEGORY_LABELS.get(b.category, escape(b.category))}</span>"
            f'<span class="chip {cls}">{LEVEL_LABEL[b.level]}</span>'
            f'<span class="money">{vnd(b.spent)} / {vnd(b.limit)}</span>'
            f'<span class="pct {cls}">{b.percent:.0f}%</span></div>'
            f'<div class="bar"><i class="{cls}" style="width:{min(b.percent, 100):.0f}%;'
            f'animation-delay:{0.3 + i * 0.08:.2f}s"></i></div></div>'
        )
    return '<div class="glass">' + "".join(rows) + "</div>"


def advice_icon(text: str) -> str:
    t = text.lower()
    if "coffee" in t:
        return "☕"
    if "delivery" in t or "grab" in t:
        return "🍱"
    if "goal" in t:
        return "🎯"
    if "limit" in t:
        return "⚠️"
    return "💡"


def advice_html(advice: list[str]) -> str:
    tips = "".join(
        f'<div class="tip" style="animation-delay:{0.2 + i * 0.1:.1f}s,0s">'
        f"{advice_icon(a)}&nbsp; {escape(a)}</div>"
        for i, a in enumerate(advice)
    )
    return f'<div class="glass">{tips}</div>'


def transactions_html(transactions) -> str:
    rows = []
    for t in sorted(transactions, key=lambda t: t.date):
        income = t.type is TxType.INCOME
        # A transfer's direction is gone once it is paired, so it gets no sign.
        sign = "" if t.type is TxType.TRANSFER else "+" if income else "−"
        status_cls, status_text = STATUS_LABEL[t.status]
        if t.type is TxType.TRANSFER:
            status_cls, status_text = "info", "Transfer"
        category = CATEGORY_LABELS.get(t.category or "", escape(t.category or "—"))
        if t.subcategory:
            category += f" · {escape(t.subcategory)}"
        rows.append(
            f'<tr class="{"excluded" if t.status is TxStatus.EXCLUDED else ""}">'
            f"<td>{t.date:%d/%m}</td><td>{escape(t.merchant or t.description)}</td>"
            f"<td>{category}</td>"
            f'<td>{", ".join(escape(s.value) for s in t.sources)}</td>'
            f'<td class="amt {"in" if income else ""}">{sign}{vnd(t.amount)}</td>'
            f'<td><span class="chip {status_cls}">{status_text}</span></td></tr>'
        )
    head = (
        "<tr><th>Date</th><th>Description</th><th>Category</th><th>Source</th>"
        '<th style="text-align:right">Amount</th><th>Status</th></tr>'
    )
    return f'<div class="glass tx-wrap"><table class="tx">{head}{"".join(rows)}</table></div>'


def show_questions(report, budget, prefs) -> None:
    if not report.questions:
        st.markdown('<div class="glass">✅ Nothing needs your attention.</div>',
                    unsafe_allow_html=True)
    for i, q in enumerate(report.questions):
        label = QUESTION_LABEL.get(q.kind, q.kind)
        answerable = q.transaction_id and q.kind in ANSWER_HINT
        with st.container(key=f"{'q' if answerable else 'note'}_{i}"):
            st.markdown(
                f'<p class="qtext"><span class="chip {"warn" if answerable else "info"}">'
                f"{label}</span>"
                f"&nbsp; {escape(q.message)}</p>",
                unsafe_allow_html=True,
            )
            if not answerable:
                continue
            col_in, col_btn = st.columns([4, 1], vertical_alignment="bottom")
            answer = col_in.text_input(
                "Your answer",
                key=f"answer_{q.transaction_id}_{q.kind}",
                placeholder=f"Type {ANSWER_HINT[q.kind]}",
                label_visibility="collapsed",
            )
            if col_btn.button("Submit", key=f"submit_{q.transaction_id}_{q.kind}",
                              width="stretch"):
                try:
                    st.session_state.report = answer_question(report, q, answer, budget, prefs)
                    st.rerun()
                except ValueError as exc:
                    st.error(str(exc))


def hero_card(user: str | None) -> str:
    """The illustration panel on the left of the home menu."""
    greeting = f"Welcome back, {escape(user)} 👋" if user else "Welcome 👋"
    note = (
        "Your month is ready. Pick a tile to dig in."
        if user
        else "Every đồng in one place: cleaned, counted and explained. Sign in to start."
    )
    return (
        f'<div class="hero-card">{HERO_SVG}'
        f'<div class="hero-text"><div class="hero-hi">{greeting}</div>'
        f'<div class="hero-note">{note}</div></div></div>'
    )


def tile(key: str, icon: str, title: str, text: str, locked: bool, delay: float) -> bool:
    """A menu tile; the whole card is one invisible button. Returns True when clicked."""
    with st.container(key=f"tile_{key}"):
        lock = '<span class="lock">🔒</span>' if locked else ""
        st.markdown(
            f'<div class="tile" style="animation-delay:{delay:.2f}s">{lock}'
            f'<div class="tile-ic">{icon}</div><div class="tile-t">{title}</div>'
            f'<div class="tile-d">{text}</div></div>',
            unsafe_allow_html=True,
        )
        return st.button(title, key=f"go_{key}", width="stretch")
