from datetime import date
from pathlib import Path

from finance_assistant.config import load_keywords, load_user
from finance_assistant.models import TxStatus
from finance_assistant.pipeline import load_items, run

SAMPLE = Path(__file__).resolve().parents[1] / "data" / "samples" / "worked_example.txt"


def test_pipeline_runs_on_sample():
    budget, prefs = load_user()
    items = load_items(SAMPLE.read_text(encoding="utf-8"))
    report = run(items, budget, prefs, load_keywords(), today=date(2026, 10, 20))

    by_desc = {t.description: t for t in report.transactions}
    assert by_desc["Nap tien vi MoMo"].status is TxStatus.EXCLUDED
    assert by_desc["HIGHLANDS COFFEE"].subcategory == "Coffee"
    assert report.summary.total_income == 3_000_000
    assert not any(q.kind == "missing_field" for q in report.questions)
