"""B2 — Remove duplicates (Report §2.2, §3.4).

Duplicate = same amount + same date + similar merchant + *different source*
(e.g. a Highlands receipt and the VCB -45,000 message for the same coffee).

Rules that keep the step safe:
  * Records from the same source are never merged: two 35k lunches typed by hand
    on one day are two lunches.
  * Income and expense never merge, so a transfer pair (VCB -500k / MoMo +500k)
    survives for B3.
  * Each record is merged at most once, and the merge is always announced.
"""

from __future__ import annotations

import re
from collections import defaultdict
from difflib import SequenceMatcher

from finance_assistant.models import Question, Transaction
from finance_assistant.text_utils import normalize_text

# Words that carry no merchant identity in bank descriptions.
_STOPWORDS = {"chuyen", "tien", "thanh", "toan", "nd", "tt", "payment", "to", "the", "va", "and"}
_JACCARD_MIN = 0.5  # tunable; see evaluation (false-merge vs duplicate-missed)


def _tokens(text: str) -> set[str]:
    return {t for t in re.split(r"[^a-z0-9]+", normalize_text(text)) if t and t not in _STOPWORDS}


def similar(a: str, b: str) -> bool:
    """Deterministic merchant similarity on accent-free tokens."""
    ta, tb = _tokens(a), _tokens(b)
    if not ta or not tb:
        # Nothing to compare (e.g. receipt with no merchant): fall back to raw characters.
        return SequenceMatcher(None, normalize_text(a), normalize_text(b)).ratio() >= 0.8
    inter = len(ta & tb)
    return inter / len(ta | tb) >= _JACCARD_MIN or inter == min(len(ta), len(tb))


def _merge(keep: Transaction, drop: Transaction) -> None:
    for s in drop.sources:
        if s not in keep.sources:
            keep.sources.append(s)
    # Keep the more informative text (a receipt's merchant beats a bank's raw narration).
    if len(drop.merchant) > len(keep.merchant):
        keep.merchant = drop.merchant
    if len(drop.description) > len(keep.description):
        keep.description = drop.description


def remove_duplicates(records: list[Transaction], questions: list[Question]) -> list[Transaction]:
    groups: dict[tuple[int, object, object], list[Transaction]] = defaultdict(list)
    for r in records:  # O(n) grouping, so the whole step is O(n) for small groups
        groups[(r.amount, r.date, r.type)].append(r)

    dropped: set[str] = set()
    for group in groups.values():
        for i, a in enumerate(group):
            if a.id in dropped:
                continue
            for b in group[i + 1:]:
                if b.id in dropped or set(a.sources) & set(b.sources):
                    continue
                if similar(a.merchant, b.merchant):
                    _merge(a, b)
                    dropped.add(b.id)
                    duplicate_questions: set[int] = set()
                    has_missing_date = any(
                        question.kind == "missing_field" and question.transaction_id == a.id
                        for question in questions
                    )
                    for question in questions:
                        if question.transaction_id == b.id:
                            if question.kind == "missing_field" and has_missing_date:
                                duplicate_questions.add(id(question))
                            else:
                                question.transaction_id = a.id
                                if question.kind == "missing_field":
                                    has_missing_date = True
                    if duplicate_questions:
                        questions[:] = [q for q in questions if id(q) not in duplicate_questions]
                    questions.append(Question(
                        "duplicate",
                        f"These two records appear to be the same purchase, so they were "
                        f"merged into {a.id} and counted once.",
                        a.id,
                    ))
    return [r for r in records if r.id not in dropped]
