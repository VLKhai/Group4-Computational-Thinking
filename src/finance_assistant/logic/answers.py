"""D2 — Apply the user's answer to a clarification question (R5: Q&A loop).

The system never guesses silently: a question stays open until the answer is valid.
Supported kinds: ambiguous (tra tien), unknown_category, missing_field.
"""

from __future__ import annotations

import re
from datetime import date

from finance_assistant.models import (
    CATEGORIES,
    FOOD_SUBCATEGORIES,
    Question,
    Transaction,
    TxStatus,
    TxType,
)
from finance_assistant.text_utils import normalize_text

_INCOME = {"income", "thu nhap", "thu", "yes", "co"}
_REPAYMENT = {"repayment", "shared", "tra no", "chia tien", "no", "khong"}


def _valid_category(key: str) -> bool:
    cat, _, sub = key.partition("/")
    return cat in CATEGORIES and (not sub or (cat == "Food" and sub in FOOD_SUBCATEGORIES))


def _parse_date(text: str, default_year: int) -> date:
    m = re.fullmatch(r"\s*(\d{1,2})/(\d{1,2})(?:/(\d{4}))?\s*", text)
    if not m:
        raise ValueError("Please answer with a date like 12/10 or 12/10/2026.")
    return date(int(m[3] or default_year), int(m[2]), int(m[1]))  # ValueError if invalid


def apply_answer(
    tx: Transaction, question: Question, answer: str, history: dict[str, str] | None = None
) -> None:
    """Update `tx` in place. Raises ValueError if the answer is not usable (question stays open)."""
    a = normalize_text(answer)
    if question.kind == "ambiguous":
        if a in _INCOME:
            tx.type, tx.status, tx.category = TxType.INCOME, TxStatus.CONFIRMED, "Income"
        elif a in _REPAYMENT:
            tx.status = TxStatus.EXCLUDED  # money back for shared spending: not income
        else:
            raise ValueError("Please answer 'income' or 'repayment'.")
    elif question.kind == "unknown_category":
        key = answer.strip()
        if not _valid_category(key):
            raise ValueError(f"Choose one of {CATEGORIES} (Food also: {FOOD_SUBCATEGORIES}).")
        tx.category, _, sub = key.partition("/")
        tx.subcategory = sub or None
        if history is not None:  # remembered for next time (B4: past choice)
            history[normalize_text(f"{tx.merchant} {tx.description}")] = key
    elif question.kind == "missing_field":
        tx.date = _parse_date(answer, tx.date.year)
    else:
        raise ValueError(f"'{question.kind}' questions cannot be answered in-app yet.")
