"""B2 — Remove duplicates: same amount + same date + similar merchant + different source.

TODO(phase 2): group by (amount, date), merge pairs, add a `duplicate` Question.
"""

from __future__ import annotations

from finance_assistant.models import Question, Transaction


def remove_duplicates(records: list[Transaction], questions: list[Question]) -> list[Transaction]:
    return records
