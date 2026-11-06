"""Streamlit UI (R6). Run: streamlit run app/streamlit_app.py"""

from __future__ import annotations

import sys
from dataclasses import asdict
from pathlib import Path

import pandas as pd
import streamlit as st

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from finance_assistant.config import load_keywords, load_user  # noqa: E402
from finance_assistant.pipeline import answer_question, load_items, run  # noqa: E402

st.set_page_config(page_title="Smart Finance Assistant", page_icon="💰", layout="wide")
st.title("💰 Smart Personal Finance Assistant")
st.caption("CSC10014 Computational Thinking — Group 4")

budget, prefs = load_user()
keywords = load_keywords()

sample = (ROOT / "data" / "samples" / "worked_example.txt").read_text(encoding="utf-8")
raw = st.text_area(
    "Inputs — one per line: `bank :: ...`, `manual :: dd/mm | amount | note`, `voice :: ...`",
    value=sample,
    height=220,
)

if st.button("Analyse", type="primary"):
    st.session_state.report = run(load_items(raw), budget, prefs, keywords)

report = st.session_state.get("report")
if report is not None:

    s = report.summary
    c1, c2, c3, c4 = st.columns(4)
    c1.metric("Income", f"{s.total_income:,} ₫")
    c2.metric("Expenses", f"{s.total_expenses:,} ₫")
    c3.metric("Remaining", f"{s.remaining:,} ₫")
    c4.metric("Savings goal", f"{s.savings_goal:,} ₫", "achieved" if s.goal_achieved else "not yet")

    st.subheader("Transactions")
    st.dataframe(pd.DataFrame([asdict(t) for t in report.transactions]), use_container_width=True)

    st.subheader("Budget status")
    st.dataframe(pd.DataFrame([asdict(b) for b in report.budget]), use_container_width=True)

    st.subheader("Recommendations")
    for a in report.advice:
        st.write("• " + a)

    if report.questions:
        st.subheader("Needs your attention")
        for q in report.questions:
            st.warning(f"[{q.kind}] {q.message}")
            if q.transaction_id:
                answer = st.text_input("Your answer", key=f"answer_{q.transaction_id}_{q.kind}")
                if st.button("Submit answer", key=f"submit_{q.transaction_id}_{q.kind}"):
                    try:
                        st.session_state.report = answer_question(report, q, answer, budget, prefs)
                        st.rerun()
                    except ValueError as exc:
                        st.error(str(exc))
