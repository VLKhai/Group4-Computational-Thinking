"""HTTP API for the mobile app (R6).

Run: uvicorn --app-dir src finance_assistant.api:app --reload --host 0.0.0.0

Every endpoint calls the real module, so finished work shows up in the app with no API change.
A module that is not built yet answers 501 and names itself.
"""

from __future__ import annotations

import json
import re
import tempfile
from collections import defaultdict
from dataclasses import asdict
from datetime import date
from pathlib import Path
from typing import Literal

from fastapi import FastAPI, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from finance_assistant.config import load_keywords, load_month, load_user
from finance_assistant.models import Source, TxStatus, TxType
from finance_assistant.pipeline import Report, answer_question, load_items, run
from finance_assistant.readers.ocr import read_image
from finance_assistant.readers.voice import transcribe

ROOT = Path(__file__).resolve().parents[2]
SAMPLE = ROOT / "data" / "samples" / "worked_example.txt"
SCENARIOS = ROOT / "data" / "samples" / "scenarios.json"

# The sample's undated entries belong to its month, so it is analysed as of this date.
SAMPLE_TODAY = date(2026, 10, 20)
MAX_UPLOAD_BYTES = 10 * 1024 * 1024
IMAGE_SUFFIXES = {"image/jpeg": ".jpg", "image/png": ".png", "image/webp": ".webp"}

app = FastAPI(title="Smart Personal Finance Assistant")
# `flutter run -d chrome` serves the app from a random localhost port.
app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=r"http://(localhost|127\.0\.0\.1)(:\d+)?",
    allow_methods=["*"],
    allow_headers=["*"],
)


class Item(BaseModel):
    channel: Literal[
        "auto", "bank", "manual", "voice", "receipt", "screenshot", "platform_text"
    ]
    content: str = Field(min_length=1, max_length=1000)


class AnalyzeRequest(BaseModel):
    items: list[Item] = Field(min_length=1, max_length=500)
    today: date | None = None
    answers: list["ClarificationAnswer"] = Field(default_factory=list, max_length=500)


class ClarificationAnswer(BaseModel):
    kind: Literal["ambiguous", "unknown_category", "missing_field"]
    transaction_id: str = Field(min_length=1, max_length=30)
    answer: str = Field(min_length=1, max_length=300)


class AnswerRequest(AnalyzeRequest):
    answers: list[ClarificationAnswer] = Field(min_length=1, max_length=500)


def _serialize(report: Report, month: str) -> dict:
    daily: dict[str, int] = defaultdict(int)
    for t in report.transactions:
        if t.status is TxStatus.CONFIRMED and t.type is TxType.EXPENSE:
            daily[t.date.isoformat()] += t.amount
    return {
        "summary": {**asdict(report.summary), "goal_achieved": report.summary.goal_achieved},
        "budget": report.budget,
        "transactions": report.transactions,
        "advice": report.advice,
        "questions": report.questions,
        "routes": report.routes,
        "daily_expenses": [{"date": d, "amount": a} for d, a in sorted(daily.items())],
        "outside_month": [t.id for t in report.transactions if t.date.isoformat()[:7] != month],
    }


def _analyze(
    items: list[tuple[str, str]],
    today: date,
    trace: list[dict] | None = None,
    answers: list[ClarificationAnswer] | None = None,
) -> Report:
    budget, prefs = load_user()
    report = run(items, budget, prefs, load_keywords(), today=today, trace=trace)
    for saved in answers or []:
        question = next(
            (
                q for q in report.questions
                if q.kind == saved.kind and q.transaction_id == saved.transaction_id
            ),
            None,
        )
        if question is None:
            raise HTTPException(
                status_code=409,
                detail={"message": "This question no longer matches the current transactions."},
            )
        try:
            report = answer_question(report, question, saved.answer, budget, prefs)
        except ValueError as exc:
            raise HTTPException(status_code=422, detail={"message": str(exc)}) from exc
    return report


def _not_built(module: str) -> HTTPException:
    return HTTPException(
        status_code=501, detail={"module": module, "message": f"{module} is not built yet."}
    )


async def _save_upload(file: UploadFile, suffix: str, directory: str) -> str:
    data = await file.read(MAX_UPLOAD_BYTES + 1)
    if len(data) > MAX_UPLOAD_BYTES:
        raise HTTPException(status_code=413, detail={"message": "The file is larger than 10 MB."})
    path = Path(directory) / f"upload{suffix}"
    path.write_bytes(data)
    return str(path)


def check_report(report: Report, check: dict) -> dict:
    """Compare one scenario expectation with the pipeline's real output."""
    kind, expected = check["type"], check["value"]
    if kind == "total_income":
        actual, passed = report.summary.total_income, report.summary.total_income == expected
    elif kind == "total_expenses":
        actual, passed = report.summary.total_expenses, report.summary.total_expenses == expected
    elif kind == "transaction_count":
        actual, passed = len(report.transactions), len(report.transactions) == expected
    elif kind == "first_date":
        actual = report.transactions[0].date.isoformat() if report.transactions else None
        passed = actual == expected
    elif kind == "question_kind":
        actual = sorted({q.kind for q in report.questions})
        passed = expected in actual
    elif kind == "advice_matches":
        actual = report.advice
        passed = any(re.search(expected, line) for line in report.advice)
    elif kind == "routes":
        actual = [r.used for r in report.routes]
        passed = actual == expected
    else:
        raise ValueError(f"Unknown check type: {kind}")
    return {"type": kind, "expected": expected, "actual": actual, "passed": passed}


def _load_scenarios() -> list[dict]:
    return json.loads(SCENARIOS.read_text(encoding="utf-8"))["scenarios"]


@app.get("/api/config")
def get_config() -> dict:
    budget, prefs = load_user()
    return {"month": load_month(), "budget": budget, "savings_goal": prefs.savings_goal}


@app.get("/api/sample")
def get_sample() -> dict:
    items = load_items(SAMPLE.read_text(encoding="utf-8"))
    return {"items": [{"channel": c, "content": t} for c, t in items], "today": SAMPLE_TODAY}


@app.post("/api/analyze")
def analyze(request: AnalyzeRequest) -> dict:
    items = [(i.channel, i.content) for i in request.items]
    report = _analyze(items, request.today or date.today(), answers=request.answers)
    return _serialize(report, load_month())


@app.post("/api/answer")
def answer(request: AnswerRequest) -> dict:
    """Rebuild the report from its inputs and apply the saved clarification answers."""
    items = [(i.channel, i.content) for i in request.items]
    report = _analyze(items, request.today or date.today(), answers=request.answers)
    return _serialize(report, load_month())


@app.post("/api/receipt")
async def receipt(file: UploadFile) -> dict:
    """Read a photo into a draft. The user confirms it before it joins the month."""
    suffix = IMAGE_SUFFIXES.get(file.content_type or "")
    if suffix is None:
        raise HTTPException(status_code=415, detail={"message": "Use a JPEG, PNG or WebP image."})
    with tempfile.TemporaryDirectory() as directory:
        path = await _save_upload(file, suffix, directory)
        try:
            draft = read_image(path, Source.RECEIPT)
        except NotImplementedError as exc:
            raise _not_built("readers/ocr.py") from exc
        except (OSError, ValueError) as exc:
            raise HTTPException(
                status_code=400,
                detail={"message": "The uploaded file is not a valid readable image."},
            ) from exc
    return {
        "amount": draft.amount,
        "date": draft.date,
        "description": draft.description,
        "readable": draft.amount is not None,
    }


@app.post("/api/voice")
async def voice(file: UploadFile) -> dict:
    """Turn a recording into text. The app shows it for editing before adding it."""
    suffix = Path(file.filename or "").suffix or ".m4a"
    with tempfile.TemporaryDirectory() as directory:
        path = await _save_upload(file, suffix, directory)
        try:
            return {"transcript": transcribe(path)}
        except NotImplementedError as exc:
            raise _not_built("readers/voice.py transcribe()") from exc


@app.get("/api/scenarios")
def list_scenarios() -> list[dict]:
    return [
        {k: s[k] for k in ("id", "module", "title", "use_case")} | {"items": s["items"]}
        for s in _load_scenarios()
    ]


@app.post("/api/scenarios/{scenario_id}/run")
def run_scenario(scenario_id: str) -> dict:
    """Run a scenario and return its checks, plus a snapshot after each pipeline stage."""
    scenario = next((s for s in _load_scenarios() if s["id"] == scenario_id), None)
    if scenario is None:
        raise HTTPException(status_code=404, detail={"message": "Unknown scenario."})
    items = [(i["channel"], i["content"]) for i in scenario["items"]]
    trace: list[dict] = []
    report = _analyze(items, date.fromisoformat(scenario["today"]), trace)
    checks = [check_report(report, c) for c in scenario["checks"]]
    return {
        "passed": all(c["passed"] for c in checks),
        "checks": checks,
        "trace": trace,
        "report": _serialize(report, load_month()),
    }
