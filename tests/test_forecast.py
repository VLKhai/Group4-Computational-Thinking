"""Stage E forecast (P9), E0 recurring payments (P11), C3 pace check (P12), and reading the
printed receipt date day first."""

from datetime import date
from unittest.mock import MagicMock, patch

import pytest
from fastapi.testclient import TestClient

from finance_assistant.api import app
from finance_assistant.logic.forecast import (
    PRIOR_ALPHA,
    choose_alpha,
    detect_recurring,
    estimate,
    forecast_categories,
)
from finance_assistant.logic.recommend import recommend
from finance_assistant.logic.summary import budget_status, monthly_summary
from finance_assistant.models import Preferences, Source, Transaction, TxType

# Report §8: coffee March–October in thousand VND.
COFFEE = [240, 260, 250, 520, 260, 380, 400, 410]


def tx(day, amount, merchant="x", category="Food", sub=None, kind=TxType.EXPENSE):
    return Transaction(f"T{day:%m%d}{amount}", day, amount, kind, merchant, category=category,
                       subcategory=sub)


def test_matches_the_reports_simulation():
    alpha, reason = choose_alpha(COFFEE)
    assert alpha == pytest.approx(0.43) and reason.startswith("simulated")
    est, dev = estimate([float(x) for x in COFFEE], 0.4)
    assert round(est) == 383 and round(est + 2 * dev) == 510  # Nov estimate and alert


def test_short_history_falls_back_to_the_prior():
    assert choose_alpha(COFFEE[:5]) == (PRIOR_ALPHA, "fewer than 6 months: reasoned prior")


def test_flat_history_rejects_an_edge_alpha():
    alpha, reason = choose_alpha([100, 100, 100, 100, 100, 100, 100])
    assert alpha == PRIOR_ALPHA and "outside" in reason


def test_forecast_flags_spending_above_the_alert_level():
    past = {"Food/Coffee": [x * 1000 for x in COFFEE[:7]], "Transport": [1, 2]}
    october = [tx(date(2026, 10, d), 100_000, sub="Coffee") for d in (1, 5, 9, 13, 17, 21)]
    (coffee,) = forecast_categories(past, october)  # Transport: too few months to forecast
    assert coffee.months == 7 and coffee.spent == 600_000
    assert coffee.estimate % 1000 == 0 and coffee.above_alert


def test_recurring_payment_needs_three_consecutive_months_on_a_similar_day():
    rent = [tx(date(2026, m, d), 2_000_000, "Tien nha", "Other") for m, d in
            ((8, 1), (9, 2), (10, 1))]
    gift = [tx(date(2026, m, 15), 100_000, "Qua", "Shopping") for m in (8, 10, 11)]  # gap
    (found,) = detect_recurring(rent + gift)
    assert (found.merchant, found.amount, found.months, found.day) == ("tien nha", 2_000_000, 3, 1)


def test_pace_check_warns_before_the_80_percent_line():
    spent = [tx(date(2026, 10, 5), 200_000, category="Entertainment")]
    (status,) = budget_status(spent, {"Entertainment": 300_000}, today=date(2026, 10, 10))
    assert status.level.value == "OK"  # 67%, under the warning line
    assert status.expected_by_today == 96_774 and status.ahead_of_pace


def test_advice_names_pace_and_forecast_alerts_within_four_lines():
    prefs = Preferences(500_000, {}, [])
    valid = [tx(date(2026, 10, 1), 3_000_000, category="Income", kind=TxType.INCOME),
             tx(date(2026, 10, 3), 200_000, category="Entertainment"),
             *[tx(date(2026, 10, d), 100_000, sub="Coffee") for d in (1, 5, 9, 13, 17, 21)]]
    status = budget_status(valid, {"Entertainment": 300_000, "Food": 1_000_000},
                           today=date(2026, 10, 10))
    forecasts = forecast_categories({"Food/Coffee": [x * 1000 for x in COFFEE[:7]]}, valid)
    advice = recommend(valid, status, monthly_summary(valid, 500_000), prefs, forecasts)
    assert len(advice) <= 4
    assert any(line.startswith("Higher than usual this month: Food · Coffee") for line in advice)
    pace = next(line for line in advice if "ahead of a steady pace" in line.lower())
    assert "Entertainment (200,000 vs 96,774 by today)" in pace


def test_api_forecasts_the_sample_month():
    client = TestClient(app)
    sample = client.get("/api/sample").json()
    totals = sample["month_totals"]
    months = sorted(totals)
    past = {k: [totals[m][k] for m in months] for k in totals[months[0]]}
    report = client.post("/api/analyze", json={
        "items": sample["items"], "today": sample["today"], "past_months": past,
    }).json()
    coffee = next(f for f in report["forecast"] if f["category"] == "Food/Coffee")
    assert coffee["months"] == 7 and coffee["estimate"] > 0
    assert report["spending"]["Food"] > 0
    assert any(b["ahead_of_pace"] for b in report["budget"])


def _groq_answer(content: str):
    message = MagicMock()
    message.choices = [MagicMock(message=MagicMock(content=content))]
    return message


def test_printed_receipt_date_is_read_day_first(tmp_path, monkeypatch):
    """The model once turned '02/11/2026' into 2026-02-11; the printed text now wins."""
    from PIL import Image

    from finance_assistant.readers import ocr

    image = tmp_path / "r.png"
    Image.new("RGB", (10, 10), "white").save(image)
    monkeypatch.setenv("GROQ_API_KEY", "test")
    monkeypatch.setenv("GROQ_RECEIPT_FALLBACK", "true")
    answer = ('{"merchant": "THE COFFEE HOUSE", "date_text": "02/11/2026", '
              '"date": "2026-02-11", "total_amount": 55000}')
    with patch("groq.Groq") as groq:
        groq.return_value.chat.completions.create.return_value = _groq_answer(answer)
        draft = ocr._read_with_groq(image, Source.RECEIPT)
    assert draft.date == date(2026, 11, 2) and draft.amount == -55_000


def test_groq_receipt_fallback_is_disabled_unless_opted_in(monkeypatch, tmp_path):
    from finance_assistant.readers import ocr

    monkeypatch.setenv("GROQ_API_KEY", "test")
    monkeypatch.delenv("GROQ_RECEIPT_FALLBACK", raising=False)
    assert ocr._read_with_groq(tmp_path / "unused.png", Source.RECEIPT) is None


def test_rate_limited_key_falls_back_to_the_next(tmp_path, monkeypatch):
    """A busy free-tier key must not stop receipt reading when a backup key exists."""
    import httpx
    from groq import RateLimitError
    from PIL import Image

    from finance_assistant.readers import ocr

    image = tmp_path / "r.png"
    Image.new("RGB", (10, 10), "white").save(image)
    monkeypatch.setenv("GROQ_API_KEY", "first")
    monkeypatch.setenv("GROQ_API_KEY_2", "second")
    monkeypatch.setenv("GROQ_RECEIPT_FALLBACK", "true")
    busy = RateLimitError("busy", response=httpx.Response(
        429, request=httpx.Request("POST", "https://api.groq.com")), body=None)
    answer = _groq_answer('{"merchant": "WINMART", "date_text": "31/10/2026", '
                          '"date": "2026-10-31", "total_amount": 125300}')
    used = []

    def client(api_key, **_):
        used.append(api_key)
        fake = MagicMock()
        fake.chat.completions.create.side_effect = busy if api_key == "first" else None
        fake.chat.completions.create.return_value = answer
        return fake

    with patch("groq.Groq", side_effect=client):
        draft = ocr._read_with_groq(image, Source.RECEIPT)
    assert used == ["first", "second"]
    assert (draft.amount, draft.date) == (-125_300, date(2026, 10, 31))
