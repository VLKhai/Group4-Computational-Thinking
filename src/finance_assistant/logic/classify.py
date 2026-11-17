"""B4 — Classify: keyword dictionary -> user's past choice -> ask user."""

from __future__ import annotations

import re

from finance_assistant.models import Question, Transaction, TxType
from finance_assistant.text_utils import normalize_text


def classify(
    r: Transaction,
    keywords: dict[str, list[str]],
    questions: list[Question],
    history: dict[str, str] | None = None,
) -> None:
    if r.type is TxType.INCOME:
        r.category = "Income"
        return

    text = normalize_text(f"{r.merchant} {r.description}")
    # Longest keyword wins, so 'grab bike' beats a shorter accidental match
    best = None
    for key, words in keywords.items():
        for w in words:
            # Match whole words/phrases: e.g. "com" must not classify "computer" as Food.
            pattern = rf"(?<!\w){re.escape(normalize_text(w))}(?!\w)"
            if re.search(pattern, text) and (best is None or len(w) > len(best[1])):
                best = (key, w)
    remembered = (history or {}).get(text) or (history or {}).get(
        normalize_text(r.merchant)
    )
    key = best[0] if best else remembered

    if key is None:
        r.category = "Other"
        questions.append(Question(
            "unknown_category", f"Which category is '{r.merchant}'? Filed as Other for now.", r.id
        ))
        return
    r.category, _, sub = key.partition("/")
    r.subcategory = sub or None
