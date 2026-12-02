"""HTTP API for the mobile app (R6).

Run: uvicorn --app-dir src finance_assistant.api:app --reload --host 0.0.0.0
For a phone, `python scripts/serve_phone.py` also serves the web app over HTTPS.

Every endpoint calls the real module, so finished work shows up in the app with no API change.
A module that is not built yet answers 501 and names itself.
"""

from __future__ import annotations

import json
import os
import re
import tempfile
from collections import defaultdict
from collections.abc import Mapping
from dataclasses import asdict
from datetime import date
from pathlib import Path
from typing import Annotated, Literal

import pytesseract
from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

from finance_assistant.accounts import create_account, sign_in
from finance_assistant.config import load_history, load_keywords, load_user
from finance_assistant.logic.forecast import spending_by_key
from finance_assistant.models import Preferences, Source, TxStatus, TxType
from finance_assistant.pipeline import (
    Report,
    answer_question,
    load_items,
    preview,
    remember_category,
    run,
)
from finance_assistant.readers.ocr import read_image
from finance_assistant.readers.voice import SpeechUnavailable, transcribe
from finance_assistant.text_utils import normalize_text

ROOT = Path(__file__).resolve().parents[2]
SAMPLE = ROOT / "data" / "samples" / "worked_example.txt"
SCENARIOS = ROOT / "data" / "samples" / "scenarios.json"
SAMPLE_PAST = ROOT / "data" / "samples" / "past_months.json"
WEB_BUILD = ROOT / "mobile" / "build" / "web"
USERS = ROOT / "data" / "users.json"  # shared with the Streamlit prototype; gitignored

load_dotenv(ROOT / ".env")
if os.getenv("TESSERACT_CMD"):
    pytesseract.pytesseract.tesseract_cmd = os.environ["TESSERACT_CMD"]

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


class UserSettingsOverride(BaseModel):
    savings_goal: int | None = Field(default=None, ge=0)
    budget: dict[str, Annotated[int, Field(gt=0)]] | None = Field(default=None, max_length=50)
    priority: dict[str, Literal["Essential", "Low"]] | None = Field(default=None, max_length=100)
    keywords: dict[str, list[str]] | None = Field(default=None, max_length=100)


class AnalyzeRequest(BaseModel):
    items: list[Item] = Field(min_length=1, max_length=500)
    today: date | None = None
    answers: list["ClarificationAnswer"] = Field(default_factory=list, max_length=500)
    # Spending of earlier months per category, oldest first, for the forecast (stage E).
    past_months: dict[str, list[Annotated[int, Field(ge=0)]]] = Field(
        default_factory=dict, max_length=20
    )
    settings: UserSettingsOverride | None = None


class ClarificationAnswer(BaseModel):
    kind: Literal["ambiguous", "unknown_category", "missing_field"]
    transaction_id: str = Field(min_length=1, max_length=30)
    answer: str = Field(min_length=1, max_length=300)


class AnswerRequest(AnalyzeRequest):
    answers: list[ClarificationAnswer] = Field(min_length=1, max_length=500)


class PreviewRequest(BaseModel):
    items: list[Item] = Field(min_length=1, max_length=50)
    today: date | None = None
    settings: UserSettingsOverride | None = None


class RememberRequest(BaseModel):
    merchant: str = Field(min_length=1, max_length=200)
    category: str = Field(min_length=1, max_length=80)
    valid_categories: list[str] | None = None
    valid_subcategories: dict[str, list[str]] | None = None


class SignInRequest(BaseModel):
    email: str = Field(max_length=200)
    password: str = Field(max_length=200)


class SignUpRequest(SignInRequest):
    name: str = Field(max_length=100)


def _serialize(report: Report, today: date) -> dict:
    """The month under analysis is the month of `today`."""
    month = today.isoformat()[:7]
    daily: dict[str, int] = defaultdict(int)
    for t in report.transactions:
        if t.status is TxStatus.CONFIRMED and t.type is TxType.EXPENSE:
            daily[t.date.isoformat()] += t.amount
    return {
        "month": month,
        "summary": {**asdict(report.summary), "goal_achieved": report.summary.goal_achieved},
        "budget": report.budget,
        "transactions": report.transactions,
        "advice": report.advice,
        "questions": report.questions,
        "routes": report.routes,
        "daily_expenses": [{"date": d, "amount": a} for d, a in sorted(daily.items())],
        "outside_month": [t.id for t in report.transactions if t.date.isoformat()[:7] != month],
        "forecast": report.forecast,
        "recurring": report.recurring,
        # The app stores this per month, so later months can be forecast from it.
        "spending": spending_by_key(
            [t for t in report.transactions if t.date.isoformat()[:7] == month]
        ),
    }


_RESERVED_CATEGORIES = {"income", "transfer"}


def _clean_budget(raw: Mapping[str, int], default_other: int) -> dict[str, int]:
    cleaned: dict[str, int] = {}
    seen: set[str] = set()
    for key, limit in raw.items():
        name = key.strip()
        lower = name.casefold()
        if not name or "/" in name or lower in _RESERVED_CATEGORIES:
            raise HTTPException(
                status_code=422,
                detail={"message": f"Invalid category name: '{key}'."},
            )
        if lower in seen:
            raise HTTPException(
                status_code=422,
                detail={"message": f"Duplicate category name: '{name}'."},
            )
        seen.add(lower)
        cleaned[name] = limit
    if "other" not in seen:
        cleaned["Other"] = default_other
    return cleaned


def _extract_subcategories(
    valid_categories: list[str], *mappings: Mapping[str, object]
) -> dict[str, list[str]]:
    subs: dict[str, list[str]] = defaultdict(list)
    allowed = {c.casefold(): c for c in valid_categories}
    for mapping in mappings:
        for key in mapping:
            cat, sep, sub = key.partition("/")
            sub = sub.strip()
            if not sep or not sub:
                continue
            canonical = allowed.get(cat.strip().casefold())
            if canonical and sub not in subs[canonical]:
                subs[canonical].append(sub)
    return dict(subs)


def _resolve_user_config(
    settings: UserSettingsOverride | None,
) -> tuple[
    dict[str, int],
    Preferences,
    dict[str, list[str]],
    list[str] | None,
    dict[str, list[str]] | None,
]:
    budget, prefs = load_user()
    keywords = load_keywords()
    if settings is None:
        return budget, prefs, keywords, None, None

    if settings.budget is not None:
        budget = _clean_budget(settings.budget, budget.get("Other", 200_000))
    priority = settings.priority if settings.priority is not None else prefs.priority
    savings_goal = (
        settings.savings_goal if settings.savings_goal is not None else prefs.savings_goal
    )
    prefs = Preferences(
        savings_goal=savings_goal,
        priority=priority,
        own_accounts=prefs.own_accounts,
    )
    if settings.keywords is not None:
        cleaned_kw: dict[str, list[str]] = {}
        for key, words in settings.keywords.items():
            seen_w: list[str] = []
            for word in words:
                norm = normalize_text(word)
                if norm and norm not in seen_w:
                    seen_w.append(norm)
            cleaned_kw[key.strip()] = seen_w
        keywords = cleaned_kw

    if settings.budget is None and settings.priority is None and settings.keywords is None:
        return budget, prefs, keywords, None, None
    valid_categories = list(budget.keys())
    valid_subcategories = _extract_subcategories(valid_categories, priority, keywords)
    return budget, prefs, keywords, valid_categories, valid_subcategories


def _filtered_history(valid_categories: list[str] | None) -> dict[str, str] | None:
    if valid_categories is None:
        return None
    allowed = {c.casefold() for c in valid_categories}
    return {
        k: v
        for k, v in load_history().items()
        if v.partition("/")[0].casefold() in allowed
    }


def _analyze(
    items: list[tuple[str, str]],
    today: date,
    trace: list[dict] | None = None,
    answers: list[ClarificationAnswer] | None = None,
    past_months: dict[str, list[int]] | None = None,
    settings: UserSettingsOverride | None = None,
) -> Report:
    budget, prefs, keywords, valid_categories, valid_subcategories = _resolve_user_config(settings)
    history = _filtered_history(valid_categories)
    report = run(items, budget, prefs, keywords, today=today, trace=trace,
                 history=history, past_months=past_months)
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
            report = answer_question(
                report,
                question,
                saved.answer,
                budget,
                prefs,
                history=history,
                valid_categories=valid_categories,
                valid_subcategories=valid_subcategories,
            )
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


@app.post("/api/signup")
def signup(request: SignUpRequest) -> dict:
    """Accounts only unlock the app; they don't own separate data (see accounts.py)."""
    try:
        name = create_account(USERS, request.name, request.email, request.password)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail={"message": str(exc)}) from exc
    return {"name": name}


@app.post("/api/signin")
def signin(request: SignInRequest) -> dict:
    try:
        return {"name": sign_in(USERS, request.email, request.password)}
    except ValueError as exc:
        raise HTTPException(status_code=401, detail={"message": str(exc)}) from exc


@app.get("/api/config")
def get_config() -> dict:
    budget, prefs = load_user()
    month = date.today().isoformat()[:7]
    return {
        "month": month,
        "budget": budget,
        "savings_goal": prefs.savings_goal,
        "priority": prefs.priority,
        "keywords": load_keywords(),
    }


@app.get("/api/sample")
def get_sample() -> dict:
    items = load_items(SAMPLE.read_text(encoding="utf-8"))
    return {
        "items": [{"channel": c, "content": t} for c, t in items],
        "today": SAMPLE_TODAY,
        # Synthetic earlier months, so the sample also shows the forecast (stage E).
        "month_totals": json.loads(SAMPLE_PAST.read_text(encoding="utf-8"))["month_totals"],
    }


@app.post("/api/analyze")
def analyze(request: AnalyzeRequest) -> dict:
    items = [(i.channel, i.content) for i in request.items]
    today = request.today or date.today()
    report = _analyze(
        items,
        today,
        answers=request.answers,
        past_months=request.past_months,
        settings=request.settings,
    )
    return _serialize(report, today)


@app.post("/api/preview")
def preview_items(request: PreviewRequest) -> dict:
    """How new items would be read, so the user confirms them before they are added."""
    items = [(i.channel, i.content) for i in request.items]
    _, _, keywords, valid_categories, _ = _resolve_user_config(request.settings)
    return {
        "items": preview(
            items,
            keywords,
            request.today or date.today(),
            history=_filtered_history(valid_categories),
        )
    }


@app.post("/api/remember-category")
def remember(request: RememberRequest) -> dict:
    """Store the category the user picked while confirming a new item (B4: past choice)."""
    try:
        return {
            "category": remember_category(
                request.merchant,
                request.category,
                valid_categories=request.valid_categories,
                valid_subcategories=request.valid_subcategories,
            )
        }
    except ValueError as exc:
        raise HTTPException(status_code=422, detail={"message": str(exc)}) from exc


@app.post("/api/answer")
def answer(request: AnswerRequest) -> dict:
    """Rebuild the report from its inputs and apply the saved clarification answers."""
    items = [(i.channel, i.content) for i in request.items]
    today = request.today or date.today()
    report = _analyze(
        items,
        today,
        answers=request.answers,
        past_months=request.past_months,
        settings=request.settings,
    )
    return _serialize(report, today)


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
        except (pytesseract.TesseractNotFoundError, pytesseract.TesseractError) as exc:
            # Only reached when Tesseract is missing AND the Groq vision call gave nothing.
            raise HTTPException(
                status_code=503,
                detail={"message": "The receipt could not be read right now: the vision model "
                        "did not answer (busy, or GROQ_API_KEY missing in .env) and Tesseract is "
                        "not installed. Try again in a minute or enter it by hand."},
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
        except SpeechUnavailable as exc:
            raise HTTPException(status_code=503, detail={"message": str(exc)}) from exc
        except Exception as exc:  # the audio decoder raises several unrelated error types
            raise HTTPException(
                status_code=400,
                detail={"message": "The recording could not be read. Try again or type the note."},
            ) from exc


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
    today = date.fromisoformat(scenario["today"])
    report = _analyze(items, today, trace)
    checks = [check_report(report, c) for c in scenario["checks"]]
    return {
        "passed": all(c["passed"] for c in checks),
        "checks": checks,
        "trace": trace,
        "report": _serialize(report, today),
    }


# `flutter build web` output, so a phone browser opens the app from the API's own address.
# Mounted last so it never shadows an /api route.
if WEB_BUILD.is_dir():
    app.mount("/", StaticFiles(directory=WEB_BUILD, html=True), name="web")
