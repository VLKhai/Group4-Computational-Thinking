"""MonthlyFinanceReport (Report §3.4): A2 -> B1 -> B2 -> B3 -> B4 -> C1 + C2 -> D1, D2 alongside."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import date

from finance_assistant.logic.answers import apply_answer
from finance_assistant.logic.classify import classify
from finance_assistant.logic.dedup import remove_duplicates
from finance_assistant.logic.normalise import normalise
from finance_assistant.logic.recommend import recommend
from finance_assistant.logic.summary import budget_status, monthly_summary
from finance_assistant.logic.transfers import mark_internal_transfers
from finance_assistant.models import (
    CategoryStatus,
    Draft,
    MonthlySummary,
    Preferences,
    Question,
    Transaction,
    TxStatus,
)
from finance_assistant.readers.bank_message import parse_bank_message
from finance_assistant.readers.manual_entry import parse_manual_entry
from finance_assistant.readers.voice import parse_transcript


@dataclass
class Report:
    transactions: list[Transaction]
    summary: MonthlySummary
    budget: list[CategoryStatus]
    advice: list[str]
    questions: list[Question]


def read_item(channel: str, content: str, today: date) -> Draft:
    """Route one raw text item to its reader (R5 routing)."""
    if channel == "bank":
        return parse_bank_message(content)
    if channel == "manual":
        return parse_manual_entry(content, today)
    if channel == "voice":
        return parse_transcript(content, today)
    raise ValueError(f"Unknown channel: {channel}")


def run(
    items: list[tuple[str, str]],
    budget: dict[str, int],
    prefs: Preferences,
    keywords: dict[str, list[str]],
    today: date | None = None,
) -> Report:
    today = today or date.today()
    records: list[Transaction] = []
    questions: list[Question] = []

    for channel, content in items:
        draft = read_item(channel, content, today)
        if draft.amount is None:
            questions.append(Question(
                "unreadable",
                f"The amount could not be read: '{content}'. Please re-enter it.",
            ))
            continue
        missing_date = draft.date is None
        if missing_date:
            draft.date = today
        tx = normalise(draft, f"T{len(records) + 1:02d}")
        records.append(tx)
        if missing_date:  # linked to the record so the user's answer can fix it (D2)
            questions.append(Question(
                "missing_field",
                f"When did '{draft.description}' happen? Leaving it blank uses today's date.",
                tx.id,
            ))

    records = remove_duplicates(records, questions)
    records = mark_internal_transfers(records, prefs.own_accounts, questions)
    for r in records:
        if r.status is not TxStatus.EXCLUDED:
            classify(r, keywords, questions)

    return build_report(records, questions, budget, prefs)


def build_report(
    records: list[Transaction], questions: list[Question], budget: dict[str, int], prefs: Preferences
) -> Report:
    """C1 + C2 + D1 over the current records. Re-run after every answer (totals recomputed)."""
    valid = [r for r in records if r.status is TxStatus.CONFIRMED]
    summary = monthly_summary(valid, prefs.savings_goal)
    status = budget_status(valid, budget)
    advice = recommend(valid, status, summary, prefs)
    return Report(records, summary, status, advice, questions)


def answer_question(
    report: Report,
    question: Question,
    answer: str,
    budget: dict[str, int],
    prefs: Preferences,
    history: dict[str, str] | None = None,
) -> Report:
    """Apply the user's answer, close the question and recompute every total.

    Raises ValueError (report unchanged) if the answer is invalid or the question has no record.
    """
    tx = next((r for r in report.transactions if r.id == question.transaction_id), None)
    if tx is None:
        raise ValueError("This question is not linked to a transaction.")
    apply_answer(tx, question, answer, history)
    open_questions = [q for q in report.questions if q is not question]
    return build_report(report.transactions, open_questions, budget, prefs)


def load_items(text: str) -> list[tuple[str, str]]:
    """Parse the `<channel> :: <content>` sample format, skipping comments."""
    items = []
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        channel, _, content = line.partition("::")
        items.append((channel.strip(), content.strip()))
    return items
