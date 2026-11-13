"""Streamlit UI (R6). Run: streamlit run app/streamlit_app.py

Opens on a tile menu. Every feature sits behind sign-in: tapping a tile while signed out
shows the sign-in / create-account screen, then goes straight to that feature.
"""

from __future__ import annotations

import sys
from html import escape
from pathlib import Path

import streamlit as st

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

import views  # noqa: E402

from finance_assistant.accounts import create_account, sign_in  # noqa: E402
from finance_assistant.api import list_scenarios, run_scenario  # noqa: E402
from finance_assistant.config import load_keywords, load_user  # noqa: E402
from finance_assistant.models import BudgetLevel  # noqa: E402
from finance_assistant.pipeline import load_items, run  # noqa: E402

USERS = ROOT / "data" / "users.json"
SAMPLE = ROOT / "data" / "samples" / "worked_example.txt"
PAGE_TITLES = {
    "report": "📊 Monthly report",
    "add": "➕ Add records",
    "transactions": "📋 Transactions",
    "budget": "🎯 Budget",
    "advice": "💡 Advice",
    "questions": "❓ Needs attention",
    "testlab": "🧪 Test Lab",
    "soon": "📷 Receipts & voice",
}

st.set_page_config(page_title="Smart Finance Assistant", page_icon="💰", layout="wide")
st.markdown(f"<style>{views.CSS}</style>", unsafe_allow_html=True)

budget, prefs = load_user()
keywords = load_keywords()
state = st.session_state
state.setdefault("page", "home")
state.setdefault("user", None)


def go(page: str) -> None:
    """Open a page; while signed out, remember it and ask the user to sign in first."""
    if page != "home" and state.user is None:
        state.pending, state.page = page, "auth"
    else:
        state.page = page
    st.rerun()


def analyse(text: str) -> None:
    state.raw = text
    state.report = run(load_items(text), budget, prefs, keywords)


def signed_in(name: str) -> None:
    state.user = name
    if "report" not in state:  # tiles show real numbers as soon as the user is in
        analyse(SAMPLE.read_text(encoding="utf-8"))
    go(state.pop("pending", "home"))


def top_bar() -> None:
    left, right = st.columns([3, 1], vertical_alignment="center")
    with left:
        st.markdown(
            '<div class="hero"><h1><span class="icon">💰</span> Smart Personal Finance Assistant'
            "</h1><p>Turns bank messages, notes and receipts into one clear monthly report · "
            "CSC10014 Computational Thinking — Group 4</p></div>",
            unsafe_allow_html=True,
        )
    with right, st.container(key="userbar"):
        if state.user:
            st.markdown(f'<div class="hello">Hi, <b>{escape(state.user)}</b> 👋</div>',
                        unsafe_allow_html=True)
            if st.button("Sign out", key="signout"):
                for key in ("user", "report", "raw", "lab"):
                    state.pop(key, None)
                state.page = "home"
                st.rerun()
        elif state.page != "auth" and st.button("Sign in", key="signin_top"):
            go("auth")


def page_header(page: str) -> None:
    back, title = st.columns([1, 10], vertical_alignment="center")
    if back.button("← Home", key="back"):
        go("home")
    title.markdown(f'<div class="page-title">{PAGE_TITLES[page]}</div>', unsafe_allow_html=True)


def home() -> None:
    report = state.get("report")
    locked = state.user is None
    if report:
        over = [b for b in report.budget if b.level is BudgetLevel.OVER]
        stats = {
            "report": f"Remaining {views.vnd(report.summary.remaining)} · goal "
                      + ("reached 🎯" if report.summary.goal_achieved else "not yet"),
            "transactions": f"{len(report.transactions)} items",
            "budget": f"{over[0].category} at {over[0].percent:.0f}%" if over else "All on track",
            "advice": f"{len(report.advice)} tips",
            "questions": f"{len(report.questions)} to check",
        }
    else:
        stats = {
            "report": "Income, expenses, what is left and your savings goal",
            "transactions": "Every record, cleaned and de-duplicated",
            "budget": "Spending against each category's limit",
            "advice": "Concrete ways to save, with VND amounts",
            "questions": "Things the assistant will not guess",
        }
    tiles = [
        [("report", "📊", "Monthly report", stats["report"])],
        [("add", "➕", "Add records", "Bank SMS, notes and voice text"),
         ("transactions", "📋", "Transactions", stats["transactions"])],
        [("budget", "🎯", "Budget", stats["budget"]),
         ("advice", "💡", "Advice", stats["advice"])],
        [("questions", "❓", "Needs attention", stats["questions"]),
         ("testlab", "🧪", "Test Lab", f"{len(list_scenarios())} ready-made scenarios")],
        [("soon", "📷", "Receipts & voice", "Coming soon")],
    ]
    art, menu = st.columns([0.9, 1.1], gap="medium")
    with art:
        st.markdown(views.hero_card(state.user), unsafe_allow_html=True)
    with menu:
        st.markdown('<div class="menu-q">What would you like to do?</div>',
                    unsafe_allow_html=True)
        n = 0
        for row in tiles:
            for col, (key, icon, title, text) in zip(st.columns(len(row), gap="small"), row):
                with col:
                    if views.tile(key, icon, title, text, locked, 0.05 + n * 0.05):
                        go(key)
                n += 1


def auth() -> None:
    _, mid, _ = st.columns([1, 1.3, 1])
    with mid, st.container(key="authcard"):
        st.markdown(
            '<div class="auth-title">Welcome 👋</div>'
            '<div class="auth-sub">Sign in to continue, or create an account if you are new.</div>',
            unsafe_allow_html=True,
        )
        sign_in_tab, sign_up_tab = st.tabs(["Sign in", "Create account"])
        with sign_in_tab, st.form("signin"):
            email = st.text_input("Email")
            password = st.text_input("Password", type="password")
            if st.form_submit_button("Sign in", width="stretch"):
                try:
                    signed_in(sign_in(USERS, email, password))
                except ValueError as exc:
                    st.error(str(exc))
        with sign_up_tab, st.form("signup"):
            name = st.text_input("Name")
            new_email = st.text_input("Email", key="new_email")
            new_password = st.text_input("Password (at least 8 characters)", type="password")
            again = st.text_input("Confirm password", type="password")
            if st.form_submit_button("Create account", width="stretch"):
                if new_password != again:
                    st.error("The two passwords do not match.")
                else:
                    try:
                        signed_in(create_account(USERS, name, new_email, new_password))
                    except ValueError as exc:
                        st.error(str(exc))
        if st.button("← Back to menu", key="auth_back", type="tertiary"):
            state.pop("pending", None)
            go("home")


def add_records() -> None:
    views.section("Inputs")
    raw = st.text_area(
        "One item per line: `bank :: ...`, `manual :: dd/mm | amount | note`, `voice :: ...`",
        value=state.get("raw") or SAMPLE.read_text(encoding="utf-8"),
        height=320,
    )
    if st.button("✨ Analyse", type="primary"):
        analyse(raw)
        st.toast(f"Analysed {len(state.report.transactions)} transactions", icon="✅")
        go("report")


def test_lab() -> None:
    scenarios = list_scenarios()
    if st.button(f"▶ Run all {len(scenarios)} scenarios", type="primary"):
        state.lab = [(s, run_scenario(s["id"])) for s in scenarios]
    if "lab" not in state:
        st.markdown(
            '<div class="glass">Each scenario feeds fixed inputs through the real pipeline and '
            "compares the result with numbers from the report and use cases.</div>",
            unsafe_allow_html=True,
        )
        return
    passed = sum(r["passed"] for _, r in state.lab)
    views.section(f"{passed} / {len(state.lab)} passed")
    for i, (s, r) in enumerate(state.lab):
        with st.container(key=f"lab_{'pass' if r['passed'] else 'fail'}_{i}"):
            chip = '<span class="chip ok">PASS</span>' if r["passed"] else (
                '<span class="chip over">FAIL</span>')
            st.markdown(
                f'<p class="qtext">{chip}&nbsp; <b>{escape(s["title"])}</b> '
                f'<span class="lab-meta">{escape(s["module"])} · {s["use_case"]}</span></p>',
                unsafe_allow_html=True,
            )
            with st.expander("Checks"):
                for c in r["checks"]:
                    mark = "✅" if c["passed"] else "❌"
                    st.markdown(f"{mark} `{c['type']}` expected `{c['expected']}`, "
                                f"got `{c['actual']}`")


def soon() -> None:
    st.markdown(
        '<div class="glass">📷 <b>Receipt scanning</b> (OCR) and 🎙️ <b>voice notes</b> '
        "(speech-to-text) are being built in weeks 3–4. Until then, type a voice note as text "
        "in <b>Add records</b> with <code>voice :: hom nay an trua 35 nghin</code>.</div>",
        unsafe_allow_html=True,
    )


top_bar()
page = state.page
if page == "home":
    home()
elif page == "auth":
    auth()
else:
    page_header(page)
    report = state.report
    if page == "report":
        views.section("Monthly overview")
        views.show_kpis(report.summary)
        left, right = st.columns([1.25, 1], gap="medium")
        with left:
            views.section("Budget by category")
            st.markdown(views.budget_html(report.budget), unsafe_allow_html=True)
        with right:
            views.section("Recommendations")
            st.markdown(views.advice_html(report.advice), unsafe_allow_html=True)
    elif page == "add":
        add_records()
    elif page == "transactions":
        st.markdown(views.transactions_html(report.transactions), unsafe_allow_html=True)
    elif page == "budget":
        st.markdown(views.budget_html(report.budget), unsafe_allow_html=True)
    elif page == "advice":
        st.markdown(views.advice_html(report.advice), unsafe_allow_html=True)
    elif page == "questions":
        views.show_questions(report, budget, prefs)
    elif page == "testlab":
        test_lab()
    elif page == "soon":
        soon()
