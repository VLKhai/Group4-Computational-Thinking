"""Voice channel: speech-to-text, then reuse the manual-entry parser (Report §2.3).

Speech-to-text runs locally with faster-whisper (ADR 0003), so audio never leaves the machine
running the API. `WHISPER_MODEL` picks the model size; the first call downloads it.
"""

from __future__ import annotations

import os
import re
from datetime import date, timedelta
from functools import lru_cache

from finance_assistant.models import Draft, Source
from finance_assistant.readers.manual_entry import parse_manual_entry
from finance_assistant.text_utils import normalize_text

# '35 nghin', '1.5tr', '35.000 dong', and a million with its rest: '1 trieu 2', '1 trieu 200
# nghin' and '1 trieu 200.000' all mean 1,200,000.
_AMOUNT_IN_SPEECH = re.compile(
    r"(\d+(?:[.,]\d+)?)\s*(k|nghin|ngan|tr|trieu|cu)\b"
    r"(?:\s*(\d{1,3}(?:[.,]\d{3})?)\b(?:\s*(k|nghin|ngan)\b)?)?(?:\s*(?:dong|vnd)\b)?"
    r"|(\d{1,3}(?:[.,]\d{3})+|\d{4,})\s*(?:dong|vnd|d)?\b"
)
_PUNCTUATION = re.compile(r"[.,!?;:]")
# The app prefixes a note with the day it was recorded, so 'hom qua' keeps its meaning later.
_RECORDED_ON = re.compile(r"^@(\d{4}-\d{2}-\d{2})\s*")
_RELATIVE_DAYS = {"hom kia": 2, "hom qua": 1}
_SPOKEN_DATE = re.compile(
    r"\bngay (\d{1,2})(?: thang |/)(\d{1,2})(?:(?: nam |/)(\d{4}))?\b"
    r"|\b(\d{1,2})/(\d{1,2})(?:/(\d{4}))?\b"
)
_INCOME_WORDS = ("nhan luong", "tien luong", "nhan tien", "duoc cho", "duoc tang", "thu nhap",
                 "hoan tien")
# Not "da"/"mat": without accents they collide with "da banh", "kham mat".
_FILLER = re.compile(r"\b(?:toi|minh|vua|het|tieu)\b")

# Biases Whisper towards digits and the words and shops people mention with money.
_PROMPT = (
    "Hôm qua ăn trưa 35 nghìn. Đổ xăng 50k. Nhận lương 5 triệu. "
    "Cà phê Highlands 45.000 đồng. GrabFood, Shopee, Circle K, MoMo."
)


class SpeechUnavailable(RuntimeError):
    """The speech model can't run on the machine hosting the API."""


@lru_cache(maxsize=1)
def _model():
    try:
        from faster_whisper import WhisperModel
    except ImportError as exc:
        raise SpeechUnavailable("Install faster-whisper to turn voice notes into text.") from exc
    name = os.getenv("WHISPER_MODEL", "small")
    try:
        return WhisperModel(name, device="cpu", compute_type="int8")
    except Exception as exc:  # first use downloads the model, which needs the internet
        raise SpeechUnavailable(f"The speech model '{name}' could not be loaded.") from exc


def transcribe(audio_path: str) -> str:
    """Vietnamese speech in any common audio format -> text ('' when nothing was said)."""
    segments, _ = _model().transcribe(
        audio_path, language="vi", beam_size=5, vad_filter=True, initial_prompt=_PROMPT
    )
    return " ".join(s.text.strip() for s in segments).strip()


def _amount(m: re.Match) -> int:
    if m.group(5):  # a plain number of dong: '35.000', '35000'
        return int(m.group(5).replace(".", "").replace(",", ""))
    value = float(m.group(1).replace(",", "."))
    unit = 1_000_000 if m.group(2) in {"tr", "trieu", "cu"} else 1_000
    rest = m.group(3)
    if not rest or unit != 1_000_000:
        return round(value * unit)
    if rest.isdigit():
        # '1 trieu 200 nghin' adds 200,000; bare '1 trieu 2' / '1 trieu 25' mean 1.2 / 1.25 million
        rest_amount = int(rest) * 1_000 if m.group(4) else int(rest.ljust(3, "0")) * 1_000
    else:  # '1 trieu 200.000'
        rest_amount = int(rest.replace(".", "").replace(",", ""))
    return round(value * unit) + rest_amount


def _spoken_date(text: str, today: date) -> tuple[date | None, str]:
    """Find 'hom qua', 'ngay 12 thang 10' or '12/10' and return it with the text left over."""
    # 'hom nay' is the day of the note itself, which only the app's recording date knows.
    text = text.replace("hom nay", " ")
    for phrase, days in _RELATIVE_DAYS.items():
        if phrase in text:
            return today - timedelta(days=days), text.replace(phrase, " ")
    m = _SPOKEN_DATE.search(text)
    if m:
        day, month, year = m.groups()[:3] if m.group(1) else m.groups()[3:]
        try:
            found = date(int(year) if year else today.year, int(month), int(day))
        except ValueError:
            return None, text
        return found, text[: m.start()] + " " + text[m.end():]
    return None, text


def parse_transcript(transcript: str, today: date) -> Draft:
    """'hom qua an trua can tin 35 nghin' -> expense of 35,000 dated yesterday."""
    text = normalize_text(transcript)
    recorded = _RECORDED_ON.match(text)
    if recorded:
        today = date.fromisoformat(recorded.group(1))
        text = text[recorded.end():]
    when, text = _spoken_date(text, today)

    m = _AMOUNT_IN_SPEECH.search(text)
    if not m:
        return Draft(source=Source.VOICE, raw=transcript)
    note = _PUNCTUATION.sub(" ", text[: m.start()] + " " + text[m.end():])
    note = " ".join(_FILLER.sub(" ", note).split())
    sign = "+" if any(w in note for w in _INCOME_WORDS) else ""
    draft = parse_manual_entry(f" | {_amount(m)} | {sign}{note}", today, source=Source.VOICE)
    # A typed note with no date stays undated, so the pipeline asks when it happened.
    draft.date = when or (today if recorded else None)
    draft.raw = transcript
    return draft
