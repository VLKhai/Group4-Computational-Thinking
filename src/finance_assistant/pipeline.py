"""MonthlyFinanceReport (Report §3.4): A2 -> B1 -> B2 -> B3 -> B4 -> C1 + C2 -> D1, D2 alongside."""

from __future__ import annotations

from collections.abc import Mapping, Sequence
from copy import deepcopy
from dataclasses import dataclass, field
from datetime import date

from finance_assistant.config import load_history, save_history
from finance_assistant.logic.answers import apply_answer, canonical_category
from finance_assistant.logic.classify import classify
from finance_assistant.logic.dedup import remove_duplicates
from finance_assistant.logic.forecast import (
    Forecast,
    Recurring,
    detect_recurring,
    forecast_categories,
)
from finance_assistant.logic.normalise import normalise
from finance_assistant.logic.recommend import recommend
from finance_assistant.logic.summary import budget_status, monthly_summary
from finance_assistant.logic.transfers import (
    REPAYMENT_KEYWORDS,
    TRANSFER_KEYWORDS,
    mark_internal_transfers,
)
from finance_assistant.models import (
    CategoryStatus,
    MonthlySummary,
    Preferences,
    Question,
    Transaction,
    TxStatus,
    TxType,
)
from finance_assistant.router import CHANNEL_LABELS, Route, route_item
from finance_assistant.text_utils import normalize_text


@dataclass
class PreviewItem:
    """How one new item would be read, shown to the user before it joins the month."""

    channel: str
    used: str | None  # reader that understood it; None when nothing could
    readable: bool
    amount: int | None = None  # positive VND
    type: str | None = None  # Income | Expense | Transfer
    date: date | None = None
    needs_date: bool = False
    description: str = ""
    category: str | None = None  # 'Food/Coffee', 'Transport', 'Income', ...
    needs_category: bool = False
    ambiguous: bool = False  # incoming money that may be a repayment ('tra tien')


def preview(
    items: list[tuple[str, str]],
    keywords: dict[str, list[str]],
    today: date,
    history: dict[str, str] | None = None,
) -> list[PreviewItem]:
    """Read and classify items one by one without adding them (confirm-before-add, D2).

    The app shows the result and asks for a missing date or an unknown category at once,
    while the user still remembers the purchase, instead of later in a list of questions.
    """
    history = load_history() if history is None else history
    result = []
    for channel, content in items:
        routed = route_item(channel, content, today)
        draft = routed.draft
        if draft.amount is None:
            result.append(PreviewItem(channel, routed.route.used, readable=False))
            continue
        needs_date = draft.date is None
        draft.date = draft.date or today
        tx = normalise(draft, "preview")
        text = normalize_text(tx.description)
        is_transfer = any(k in text for k in TRANSFER_KEYWORDS)
        unknown: list[Question] = []
        if tx.type is TxType.EXPENSE and not is_transfer:
            classify(tx, keywords, unknown, history)
        category = "Income" if tx.type is TxType.INCOME else (
            None if is_transfer else f"{tx.category}/{tx.subcategory}" if tx.subcategory
            else tx.category
        )
        result.append(PreviewItem(
            channel=channel,
            used=routed.route.used,
            readable=True,
            amount=tx.amount,
            type=TxType.TRANSFER.value if is_transfer else tx.type.value,
            date=None if needs_date else tx.date,
            needs_date=needs_date,
            description=tx.description,
            category=category,
            needs_category=bool(unknown),
            ambiguous=tx.type is TxType.INCOME and any(k in text for k in REPAYMENT_KEYWORDS),
        ))
    return result


def remember_category(
    merchant: str,
    category: str,
    history: dict[str, str] | None = None,
    valid_categories: Sequence[str] | None = None,
    valid_subcategories: Mapping[str, Sequence[str]] | None = None,
) -> str:
    """Save the user's category for a merchant, as answering an unknown_category question does."""
    key = canonical_category(category, valid_categories, valid_subcategories)
    if key is None or not normalize_text(merchant):
        raise ValueError("Choose a valid category for a named merchant.")
    persist = history is None
    history = load_history() if history is None else history
    history[normalize_text(merchant)] = key
    if persist:
        save_history(history)
    return key


@dataclass
class Report:
    transactions: list[Transaction]
    summary: MonthlySummary
    budget: list[CategoryStatus]
    advice: list[str]
    questions: list[Question]
    routes: list[Route]
    forecast: list[Forecast] = field(default_factory=list)  # stage E (P9)
    recurring: list[Recurring] = field(default_factory=list)  # E0 (P11)
    # Kept so a clarification answer rebuilds the report with the same context.
    today: date | None = None
    past_months: dict[str, list[int]] = field(default_factory=dict)


def run(
    items: list[tuple[str, str]],
    budget: dict[str, int],
    prefs: Preferences,
    keywords: dict[str, list[str]],
    today: date | None = None,
    trace: list[dict] | None = None,
    history: dict[str, str] | None = None,
    past_months: dict[str, list[int]] | None = None,
) -> Report:
    """Run all stages. If `trace` is given, a snapshot after each stage is appended to it.

    `history` is the remembered merchant -> category choices (B4); `past_months` holds the
    spending of earlier months per category, oldest first, for the forecast (stage E).
    """

    def snapshot(stage: str) -> None:
        if trace is not None:
            trace.append({"stage": stage, "transactions": deepcopy(records)})

    today = today or date.today()
    history = load_history() if history is None else history
    records: list[Transaction] = []
    questions: list[Question] = []
    routes: list[Route] = []

    for channel, content in items:
        routed = route_item(channel, content, today)
        draft, route = routed.draft, routed.route
        routes.append(route)
        if draft.amount is None:
            questions.append(Question(
                "unreadable",
                f"The amount could not be read: '{content}'. Please re-enter it.",
            ))
            continue
        missing_date = draft.date is None
        if missing_date:
            draft.date = today
        record = normalise(draft, f"T{len(records) + 1:02d}")
        records.append(record)
        if missing_date:
            questions.append(Question(
                "missing_field",
                f"When did '{draft.description}' happen? Leaving it blank uses today's date.",
                record.id,
            ))
        if route.fallback:
            questions.append(Question(
                "routed",
                f"'{content}' did not match {CHANNEL_LABELS[channel]}, "
                f"so it was read as {CHANNEL_LABELS[route.used]}.",
                record.id,
            ))

    snapshot("A-B1 Read + normalise")
    records = remove_duplicates(records, questions)
    snapshot("B2 Dedup")
    records = mark_internal_transfers(records, prefs.own_accounts, questions)
    snapshot("B3 Transfers")
    for r in records:
        if r.status is TxStatus.CONFIRMED:
            classify(r, keywords, questions, history)
    snapshot("B4 Classify")

    return build_report(records, questions, budget, prefs, routes, today, past_months)


def build_report(
    records: list[Transaction],
    questions: list[Question],
    budget: dict[str, int],
    prefs: Preferences,
    routes: list[Route] | None = None,
    today: date | None = None,
    past_months: dict[str, list[int]] | None = None,
) -> Report:
    """Recalculate all summaries after the transaction set or a clarification changes.

    C1 + C2 (+ C3 pace when `today` is known) -> E0 recurring, E1–E3 forecast -> D1 advice.
    """
    past_months = past_months or {}
    valid = [r for r in records if r.status is TxStatus.CONFIRMED]
    summary = monthly_summary(valid, prefs.savings_goal)
    status = budget_status(valid, budget, today)
    forecasts = forecast_categories(past_months, valid)
    advice = recommend(valid, status, summary, prefs, forecasts)
    return Report(records, summary, status, advice, questions, routes or [], forecasts,
                  detect_recurring(records), today, past_months)


def answer_question(
    report: Report,
    question: Question,
    answer: str,
    budget: dict[str, int],
    prefs: Preferences,
    history: dict[str, str] | None = None,
    valid_categories: Sequence[str] | None = None,
    valid_subcategories: Mapping[str, Sequence[str]] | None = None,
) -> Report:
    """Apply a valid reply, close that question, and rebuild totals and advice."""
    persist_history = history is None
    history = load_history() if history is None else history
    tx = next((r for r in report.transactions if r.id == question.transaction_id), None)
    if tx is None:
        raise ValueError("This question is not linked to a transaction.")
    apply_answer(tx, question, answer, history, valid_categories, valid_subcategories)
    if persist_history and question.kind == "unknown_category":
        save_history(history)
    open_questions = [q for q in report.questions if q is not question]
    return build_report(report.transactions, open_questions, budget, prefs, report.routes,
                        report.today, report.past_months)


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
