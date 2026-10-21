"""Voice channel: speech-to-text, then reuse the manual-entry parser (Report §2.3).

TODO(phase 5): implement `transcribe` with Vosk or Whisper.
"""

from __future__ import annotations

import re
from datetime import date

from finance_assistant.models import Draft, Source
from finance_assistant.readers.manual_entry import parse_manual_entry
from finance_assistant.text_utils import normalize_text

_AMOUNT_IN_SPEECH = re.compile(r"(\d+(?:[.,]\d+)?)\s*(k|nghin|ngan|tr|trieu)\b")


def transcribe(audio_path: str) -> str:
    raise NotImplementedError("Speech-to-text is planned for phase 5")


def parse_transcript(transcript: str, today: date) -> Draft:
    """'hom nay an trua can tin 35 nghin' -> manual entry '| 35nghin | an trua can tin'."""
    text = normalize_text(transcript)
    m = _AMOUNT_IN_SPEECH.search(text)
    if not m:
        return Draft(source=Source.VOICE, raw=transcript)
    amount = m.group(1) + m.group(2)
    note = (text[: m.start()] + text[m.end():]).replace("hom nay", "").strip()
    # Empty date = today. TODO: handle 'hom qua' and spoken dates.
    draft = parse_manual_entry(f" | {amount} | {note}", today, source=Source.VOICE)
    draft.raw = transcript
    return draft
