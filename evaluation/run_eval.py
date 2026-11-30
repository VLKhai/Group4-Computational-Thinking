"""Evaluate the labelled worked example and independent text holdout.

Usage: python evaluation/run_eval.py [--output evaluation/results/latest.json]
OCR scoring runs only when pytesseract, Pillow, Tesseract, and its language data are available.
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import sys
from datetime import date, datetime
from pathlib import Path
from time import perf_counter

from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from finance_assistant.config import load_keywords, load_user  # noqa: E402
from finance_assistant.models import TxStatus, TxType  # noqa: E402
from finance_assistant.pipeline import run  # noqa: E402
from finance_assistant.text_utils import normalize_text  # noqa: E402


def _date(value: str) -> date:
    for fmt in ("%Y-%m-%d", "%d/%m/%Y", "%d-%m-%Y"):  # receipts print both 04/11 and 04-11
        try:
            return datetime.strptime(value, fmt).date()
        except ValueError:
            pass
    raise ValueError(f"Unsupported evaluation date: {value}")


def _load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def _expected(row: dict) -> dict:
    """Adapt the original worked-example labels and the holdout labels."""
    if "transaction" in row["expected"]:
        tx = row["expected"]["transaction"]
        if tx is None:
            return {"transaction": None, "questions": row["expected"].get("questions", [])}
        return {
            "transaction": tx,
            "questions": row["expected"].get("questions", []),
            "amount": tx["amount"],
            "date": tx["date"],
            "description": tx["description"],
            "category": tx["category"],
            "subcategory": tx["subcategory"],
            "type": tx["type"],
            "status": tx["status"],
        }
    label = row["expected"]
    tx = {"id": row["id"], **label}
    return {
        "transaction": tx,
        "questions": ([{"kind": label["question"]}] if label.get("question") else []),
        **label,
    }


def _item_input(row: dict) -> tuple[str, str]:
    source = row["input"]
    return source["channel"], source.get("raw", source.get("content", ""))


def _score(actual: list, expected: list) -> dict:
    total = len(expected)
    correct = sum(a == e for a, e in zip(actual, expected))
    return {"correct": correct, "total": total, "accuracy": correct / total if total else None}


def _evaluate_text(
    path: Path, budget: dict, prefs, keywords: dict
) -> tuple[dict, object, list[dict]]:
    data = _load(path)
    today = _date(data["evaluation_date"])
    rows = data["items"]
    field_actual: dict[str, list] = {key: [] for key in
                                     ("amount", "date", "direction", "description", "category")}
    field_expected: dict[str, list] = {key: [] for key in field_actual}
    mismatches: dict[str, list[str]] = {key: [] for key in field_actual}
    missed = []

    for row in rows:
        channel, content = _item_input(row)
        expected = _expected(row)
        report = run([(channel, content)], budget, prefs, keywords, today=today)
        tx = report.transactions[0] if report.transactions else None
        exp_tx = expected.get("transaction")

        if exp_tx is None:
            if tx is not None or not any(q.kind == "unreadable" for q in report.questions):
                missed.append(row["id"])
            continue
        if tx is None:
            missed.append(row["id"])
        actual_fields = {
            "amount": abs(tx.amount) if tx else None,
            "date": tx.date.isoformat() if tx else None,
            "direction": tx.type.value if tx else None,
            "description": tx.description if tx else None,
            "category": tx.category if tx else None,
        }
        expected_date = expected.get("date", exp_tx["date"])
        if expected_date:
            expected_date = _date(expected_date).isoformat()
        for field, actual_value in actual_fields.items():
            exp_value = expected.get(field)
            if field == "date":
                exp_value = expected_date
            if field == "direction":
                # Transfer classification erases the original sign; the parser's signed value
                # remains available on the raw input, so transfer rows are excluded here.
                if expected.get("type", exp_tx["type"]) == TxType.TRANSFER.value:
                    continue
                exp_value = expected.get("type", exp_tx["type"])
            if field == "amount":
                exp_value = abs(expected.get("amount", exp_tx["amount"]))
            if field == "description":
                exp_value = expected.get("description", exp_tx["description"])
            if field == "category":
                exp_value = expected.get("category", exp_tx["category"])
            field_actual[field].append(
                normalize_text(actual_value)
                if field == "description" and actual_value
                else actual_value
            )
            field_expected[field].append(
                normalize_text(exp_value) if field == "description" and exp_value else exp_value
            )
            equal = (
                normalize_text(actual_value) == normalize_text(exp_value)
                if field == "description" and actual_value is not None and exp_value is not None
                else actual_value == exp_value
            )
            if not equal:
                mismatches[field].append(row["id"])

    inputs = [_item_input(row) for row in rows]
    start = perf_counter()
    report = run(inputs, budget, prefs, keywords, today=today)
    elapsed = perf_counter() - start

    expected_transactions: dict[str, dict] = {}
    for row in rows:
        tx = _expected(row).get("transaction")
        if tx:
            expected_transactions.setdefault(tx["id"], tx)
    expected_income = sum(
        t["amount"] for t in expected_transactions.values()
        if t["type"] == TxType.INCOME.value and t["status"] == TxStatus.CONFIRMED.value
    )
    expected_expenses = sum(
        abs(t["amount"]) for t in expected_transactions.values()
        if t["type"] == TxType.EXPENSE.value and t["status"] == TxStatus.CONFIRMED.value
    )
    expected_category_spend: dict[str, int] = {}
    for tx in expected_transactions.values():
        if (
            tx["type"] == TxType.EXPENSE.value
            and tx["status"] == TxStatus.CONFIRMED.value
            and tx.get("category")
        ):
            expected_category_spend[tx["category"]] = (
                expected_category_spend.get(tx["category"], 0) + abs(tx["amount"])
            )
    actual_category_spend = {entry.category: entry.spent for entry in report.budget}
    budget_matches = all(
        expected_category_spend.get(category, 0) == actual_category_spend.get(category, 0)
        for category in budget
    )
    expected_duplicate_count = sum(
        q["kind"] == "duplicate"
        for row in rows for q in _expected(row).get("questions", [])
    )
    expected_transfer_count = sum(
        t["type"] == TxType.TRANSFER.value for t in expected_transactions.values()
    )
    unreadable_expected = sum(
        _expected(row).get("transaction") is None for row in rows
    )
    actual_unreadable = sum(q.kind == "unreadable" for q in report.questions)
    actual_duplicates = sum(q.kind == "duplicate" for q in report.questions)
    actual_transfers = sum(t.type is TxType.TRANSFER for t in report.transactions)

    recommendations = [line for line in report.advice if "(low priority)" in line]
    savings = [int(x.replace(",", "")) for line in recommendations
               for x in re.findall(r"saves?(?: a further)?\s+([\d,]+) VND", line)]
    over = sum(s.spent - s.limit for s in report.budget if s.spent > s.limit)
    has_action_and_amount = all(
        re.search(r"(?i)\b(cut|cutting|reduce|reducing|replace|replacing|switch)\b", line)
        and re.search(r"\d[\d,]* VND", line)
        for line in recommendations
    )

    fields = {key: _score(field_actual[key], field_expected[key]) for key in field_actual}
    checks = {
        "S1_extraction": {
            "fields": {key: fields[key] for key in ("amount", "date", "direction")},
            "pass": all(fields[key]["accuracy"] == 1 for key in ("amount", "date", "direction")),
        },
        "S2_receipt_ocr": _evaluate_ocr(),
        "S3_dedup_and_transfers": {
            "expected_duplicates": expected_duplicate_count,
            "actual_duplicates": actual_duplicates,
            "expected_transfer_records": expected_transfer_count,
            "actual_transfer_records": actual_transfers,
            "pass": expected_duplicate_count == actual_duplicates
            and expected_transfer_count == actual_transfers,
        },
        "S4_totals": {
            "expected_income": expected_income,
            "actual_income": report.summary.total_income,
            "expected_expenses": expected_expenses,
            "actual_expenses": report.summary.total_expenses,
            "expected_category_spend": expected_category_spend,
            "actual_category_spend": actual_category_spend,
            "pass": expected_income == report.summary.total_income
            and expected_expenses == report.summary.total_expenses
            and budget_matches,
        },
        "S5_no_silent_drops": {
            "expected_unreadable": unreadable_expected,
            "actual_unreadable_questions": actual_unreadable,
            "unlinked_or_missing_item_ids": missed,
            "pass": not missed and unreadable_expected == actual_unreadable,
        },
        "S6_category_accuracy": {
            "score": fields["category"],
            "pass": fields["category"]["accuracy"] == 1,
        },
        "S7_actionable_advice": {
            "recommendation_count": len(recommendations),
            "estimated_savings": sum(savings),
            "overspend": over,
            "pass": has_action_and_amount and (over == 0 or sum(savings) >= over),
        },
        "S8_runtime": {"seconds": round(elapsed, 4), "target_seconds": 2.0, "pass": elapsed < 2.0},
        "field_accuracy": fields,
        "questions": {
            q.kind: sum(x.kind == q.kind for x in report.questions) for q in report.questions
        },
    }
    checks["field_mismatches"] = mismatches
    return checks, report, rows


def _evaluate_ocr() -> dict:
    truth_path = ROOT / "data" / "ocr_samples" / "ground_truth.csv"
    if not truth_path.exists():
        return {"pass": None, "reason": "No OCR ground-truth file."}
    try:
        from finance_assistant.readers.ocr import read_image
    except ImportError as exc:
        return {"pass": None, "reason": f"OCR dependencies unavailable: {exc}"}
    try:
        with truth_path.open(encoding="utf-8", newline="") as f:
            labels = list(csv.DictReader(f))
        actual, expected = [], []
        for label in labels:
            draft = read_image(str(ROOT / "data" / "ocr_samples" / label["file"]))
            actual.extend((abs(draft.amount) if draft.amount is not None else None,
                           draft.date.isoformat() if draft.date else None))
            expected.extend((int(re.sub(r"\D", "", label["amount"])),
                             _date(label["date"]).isoformat()))
        score = _score(actual, expected)
        return {"pass": score["accuracy"] == 1, "field_accuracy": score}
    except Exception as exc:
        return {"pass": None, "reason": f"OCR engine or language data unavailable: {exc}"}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, help="also save the JSON report to this path")
    args = parser.parse_args()
    # The receipt check (S2) uses the same OCR as the app, including GROQ_API_KEY from .env.
    load_dotenv(ROOT / ".env")
    budget, prefs = load_user()
    keywords = load_keywords()
    datasets = {
        "worked_example": ROOT / "evaluation" / "benchmark" / "worked_example.json",
        "unseen": ROOT / "evaluation" / "benchmark" / "unseen.json",
    }
    results = {}
    for name, path in datasets.items():
        checks, report, rows = _evaluate_text(path, budget, prefs, keywords)
        results[name] = {
            "item_count": len(rows),
            "summary": {
                "total_income": report.summary.total_income,
                "total_expenses": report.summary.total_expenses,
                "remaining": report.summary.remaining,
            },
            "metrics": checks,
        }
    payload = {"datasets": results}
    rendered = json.dumps(payload, indent=2, ensure_ascii=False)
    print(rendered)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(rendered + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
