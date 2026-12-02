import json
from datetime import date
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from finance_assistant.api import app
from finance_assistant.models import Draft, Source

client = TestClient(app)
SCENARIOS = Path(__file__).resolve().parents[1] / "data" / "samples" / "scenarios.json"


def analyze(*items, today="2026-10-20"):
    payload = [{"channel": c, "content": t} for c, t in items]
    return client.post("/api/analyze", json={"items": payload, "today": today})


def test_sign_up_then_sign_in(tmp_path, monkeypatch):
    monkeypatch.setattr("finance_assistant.api.USERS", tmp_path / "users.json")
    account = {"name": "Khoa", "email": "khoa@example.com", "password": "secret123"}
    assert client.post("/api/signup", json=account).json() == {"name": "Khoa"}

    again = client.post("/api/signup", json=account)
    assert again.status_code == 422
    assert "already exists" in again.json()["detail"]["message"]

    login = {"email": "KHOA@example.com", "password": "secret123"}
    assert client.post("/api/signin", json=login).json() == {"name": "Khoa"}
    wrong = client.post("/api/signin", json=login | {"password": "secret124"})
    assert wrong.status_code == 401
    assert wrong.json()["detail"]["message"] == "Wrong email or password."


def test_sample_analyses_to_pipeline_totals():
    sample = client.get("/api/sample").json()
    response = client.post("/api/analyze", json=sample)
    assert response.status_code == 200
    data = response.json()
    assert data["summary"]["total_income"] == 3_000_000
    assert data["summary"]["total_expenses"] == 2_255_000
    assert data["outside_month"] == []
    assert sum(d["amount"] for d in data["daily_expenses"]) == 2_255_000


def test_answer_endpoint_updates_transaction_and_recalculates_totals():
    items = [{
        "channel": "bank",
        "content": "VCB: TK 0123xxx +150,000VND luc 16:00 21/10/2026. ND: tra tien",
    }]
    response = client.post("/api/answer", json={
        "items": items,
        "today": "2026-10-20",
        "answers": [{"kind": "ambiguous", "transaction_id": "T01", "answer": "income"}],
    })
    assert response.status_code == 200
    data = response.json()
    assert data["summary"]["total_income"] == 150_000
    assert data["transactions"][0]["type"] == "Income"
    assert not [q for q in data["questions"] if q["kind"] == "ambiguous"]


def test_receipt_channel_keeps_its_source():
    data = analyze(("receipt", "05/10 | 45000 | Highlands Coffee")).json()
    assert data["transactions"][0]["sources"] == ["Receipt"]
    assert data["summary"]["total_expenses"] == 45_000


def test_entry_outside_the_month_is_flagged():
    data = analyze(("manual", "05/10 | 35k | an trua"), today="2026-11-01").json()
    assert data["month"] == "2026-11"
    assert data["outside_month"] == ["T01"]


def test_invalid_date_in_bank_message_asks_about_that_item_only():
    good = "VCB: TK 0123xxx -45,000VND luc 08:12 05/10/2026. ND: HIGHLANDS"
    bad = "VCB: TK 0123xxx -45,000VND luc 08:12 99/99/2026. ND: an 30k"
    response = analyze(("bank", good), ("bank", bad))
    assert response.status_code == 200
    data = response.json()
    assert data["summary"]["total_expenses"] == 45_000
    assert [q["kind"] for q in data["questions"]].count("unreadable") == 1
    assert data["routes"][1] == {"requested": "bank", "used": None, "fallback": False}


def test_auto_channel_routes_each_item():
    bank = "VCB: TK 0123xxx -45,000VND luc 08:12 05/10/2026. ND: HIGHLANDS COFFEE"
    data = analyze(("auto", bank), ("auto", "12/10 | 35k | an trua can tin")).json()
    assert [r["used"] for r in data["routes"]] == ["bank", "manual"]
    assert data["summary"]["total_expenses"] == 80_000
    assert not [q for q in data["questions"] if q["kind"] == "routed"]


def test_wrong_channel_is_read_and_the_user_is_told():
    bank = "VCB: TK 0123xxx -45,000VND luc 08:12 05/10/2026. ND: HIGHLANDS COFFEE"
    data = analyze(("manual", bank)).json()
    assert data["routes"] == [{"requested": "manual", "used": "bank", "fallback": True}]
    assert data["summary"]["total_expenses"] == 45_000
    routed = [q for q in data["questions"] if q["kind"] == "routed"]
    assert len(routed) == 1
    assert routed[0]["transaction_id"] == "T01"
    assert "a bank message" in routed[0]["message"]


def test_rejects_unknown_channel_and_empty_request():
    assert analyze(("fax", "hello")).status_code == 422
    assert client.post("/api/analyze", json={"items": []}).status_code == 422


def test_rejects_non_image_receipt():
    files = {"file": ("note.txt", b"hello", "text/plain")}
    assert client.post("/api/receipt", files=files).status_code == 415


def test_rejects_oversized_upload():
    files = {"file": ("big.png", b"0" * (10 * 1024 * 1024 + 1), "image/png")}
    assert client.post("/api/receipt", files=files).status_code == 413


def test_receipt_rejects_corrupt_image():
    image = {"file": ("r.png", b"not an image", "image/png")}
    response = client.post("/api/receipt", files=image)
    assert response.status_code == 400
    assert "valid readable image" in response.json()["detail"]["message"]


def test_receipt_without_tesseract_data_is_a_clear_503(monkeypatch):
    import pytesseract

    def fail(path, source):
        raise pytesseract.TesseractError(1, "Failed loading language 'vie'")

    monkeypatch.setattr("finance_assistant.api.read_image", fail)
    response = client.post("/api/receipt", files={"file": ("r.png", b"png", "image/png")})
    assert response.status_code == 503
    assert "by hand" in response.json()["detail"]["message"]


def test_voice_errors_are_explained(monkeypatch):
    from finance_assistant.readers.voice import SpeechUnavailable

    audio = {"file": ("a.wav", b"wav", "audio/wav")}

    def missing(path):
        raise SpeechUnavailable("Install faster-whisper to turn voice notes into text.")

    monkeypatch.setattr("finance_assistant.api.transcribe", missing)
    response = client.post("/api/voice", files=audio)
    assert response.status_code == 503
    assert "faster-whisper" in response.json()["detail"]["message"]

    def broken(path):
        raise ValueError("Invalid data found when processing input")

    monkeypatch.setattr("finance_assistant.api.transcribe", broken)
    response = client.post("/api/voice", files=audio)
    assert response.status_code == 400
    assert "type the note" in response.json()["detail"]["message"]


def test_finished_readers_reach_the_app_without_api_changes(monkeypatch):
    draft = Draft(Source.RECEIPT, "raw", amount=-45_000, date=date(2026, 10, 5), description="Cafe")
    monkeypatch.setattr("finance_assistant.api.read_image", lambda path, source: draft)
    monkeypatch.setattr("finance_assistant.api.transcribe", lambda path: "an trua 35 nghin")

    image = {"file": ("r.png", b"png", "image/png")}
    assert client.post("/api/receipt", files=image).json() == {
        "amount": -45_000, "date": "2026-10-05", "description": "Cafe", "readable": True,
    }
    audio = {"file": ("a.wav", b"wav", "audio/wav")}
    assert client.post("/api/voice", files=audio).json() == {"transcript": "an trua 35 nghin"}


@pytest.mark.parametrize("scenario", ["router-auto", "router-fallback"])
def test_router_scenarios_pass(scenario):
    data = client.post(f"/api/scenarios/{scenario}/run").json()
    assert data["passed"], data["checks"]


def test_unknown_scenario_is_404():
    assert client.post("/api/scenarios/nope/run").status_code == 404


@pytest.mark.parametrize(
    "scenario", [s["id"] for s in json.loads(SCENARIOS.read_text("utf-8"))["scenarios"]]
)
def test_every_scenario_runs_and_traces_all_stages(scenario):
    # Whether its checks pass depends on who has finished; it must always run.
    data = client.post(f"/api/scenarios/{scenario}/run").json()
    assert [s["stage"] for s in data["trace"]] == [
        "A-B1 Read + normalise", "B2 Dedup", "B3 Transfers", "B4 Classify",
    ]
    assert all(isinstance(c["passed"], bool) for c in data["checks"])


def test_config_returns_priority_and_keywords():
    data = client.get("/api/config").json()
    assert "budget" in data
    assert "savings_goal" in data
    assert "priority" in data
    assert "keywords" in data


def test_analyze_respects_savings_goal_and_custom_categories():
    settings = {
        "savings_goal": 2_000_000,
        "budget": {"Pets": 200_000, "Other": 200_000},
        "priority": {"Pets": "Low", "Other": "Essential"},
        "keywords": {"Pets": ["petshop"], "Other": ["dien"]},
    }
    response = client.post(
        "/api/analyze",
        json={
            "items": [
                {"channel": "manual", "content": "01/10 | +3000000 | salary"},
                {"channel": "manual", "content": "05/10 | 250000 | Petshop"},
            ],
            "today": "2026-10-20",
            "settings": settings,
        },
    )
    assert response.status_code == 200
    data = response.json()
    assert data["summary"]["savings_goal"] == 2_000_000
    assert data["summary"]["goal_achieved"] is True
    assert [b["category"] for b in data["budget"]] == ["Pets", "Other"]
    pets = data["budget"][0]
    assert pets["spent"] == 250_000
    assert pets["level"] == "Over budget"
    assert any("Pets (low priority)" in line for line in data["advice"])


def test_preview_remember_and_answer_with_custom_category(tmp_path, monkeypatch):
    monkeypatch.setattr(
        "finance_assistant.config.HISTORY_PATH",
        tmp_path / "classification_history.json",
    )
    settings = {
        "budget": {"Pets": 300_000, "Other": 200_000},
        "priority": {"Pets": "Low", "Other": "Essential"},
        "keywords": {"Pets": ["petshop"], "Other": []},
    }
    preview_res = client.post(
        "/api/preview",
        json={
            "items": [{"channel": "manual", "content": "05/10 | 90k | Petshop"}],
            "today": "2026-10-20",
            "settings": settings,
        },
    )
    assert preview_res.status_code == 200
    assert preview_res.json()["items"][0]["category"] == "Pets"

    remember_res = client.post(
        "/api/remember-category",
        json={
            "merchant": "Meow Clinic",
            "category": "pets",
            "valid_categories": ["Pets", "Other"],
        },
    )
    assert remember_res.status_code == 200
    assert remember_res.json() == {"category": "Pets"}

    answer_res = client.post(
        "/api/answer",
        json={
            "items": [{"channel": "manual", "content": "06/10 | 120k | Unknown Vet"}],
            "today": "2026-10-20",
            "answers": [{"kind": "unknown_category", "transaction_id": "T01", "answer": "Pets"}],
            "settings": settings,
        },
    )
    assert answer_res.status_code == 200
    tx = answer_res.json()["transactions"][0]
    assert tx["category"] == "Pets"


def test_analyze_rejects_reserved_category_name():
    response = client.post(
        "/api/analyze",
        json={
            "items": [{"channel": "manual", "content": "05/10 | 50k | test"}],
            "today": "2026-10-20",
            "settings": {"budget": {"Income": 100_000, "Other": 200_000}},
        },
    )
    assert response.status_code == 422
