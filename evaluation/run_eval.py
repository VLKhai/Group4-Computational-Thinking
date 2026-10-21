"""Run the pipeline on the sample and print the report. Usage: python evaluation/run_eval.py

TODO: load labelled cases from evaluation/benchmark/ and compute metrics.
"""

from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from finance_assistant.config import load_keywords, load_user  # noqa: E402
from finance_assistant.pipeline import load_items, run  # noqa: E402


def main() -> None:
    budget, prefs = load_user()
    items = load_items((ROOT / "data" / "samples" / "worked_example.txt").read_text("utf-8"))
    report = run(items, budget, prefs, load_keywords())

    for t in report.transactions:
        print(f"{t.id} {t.date:%d/%m} {t.type.value:8} {t.amount:>10,} "
              f"{t.category or '-'}/{t.subcategory or '-'} [{t.status.value}] {t.description}")
    s = report.summary
    print(f"\nIncome {s.total_income:,} | Expenses {s.total_expenses:,} "
          f"| Remaining {s.remaining:,}")
    for b in report.budget:
        print(f"  {b.category:13} {b.spent:>10,} / {b.limit:>10,}  "
              f"{b.percent:5.1f}%  {b.level.value}")
    print("\nAdvice:", *report.advice, sep="\n  ")
    print("\nQuestions:", *(f"[{q.kind}] {q.message}" for q in report.questions), sep="\n  ")


if __name__ == "__main__":
    main()
