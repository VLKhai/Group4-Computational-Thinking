"""Load user budget/preferences and the keyword dictionary from config/."""

from __future__ import annotations

import json
from pathlib import Path

from finance_assistant.models import Preferences

CONFIG_DIR = Path(__file__).resolve().parents[2] / "config"
HISTORY_PATH = CONFIG_DIR / "classification_history.json"


def _load(path: Path) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    data.pop("_comment", None)
    return data


def load_user(path: Path | None = None) -> tuple[dict[str, int], Preferences]:
    """Return (budget, preferences). Falls back to the example config."""
    if path is None:
        path = CONFIG_DIR / "user.json"
        if not path.exists():
            path = CONFIG_DIR / "user.example.json"
    data = _load(path)
    prefs = Preferences(
        savings_goal=data["savings_goal"],
        priority=data["priority"],
        own_accounts=data["own_accounts"],
    )
    return data["budget"], prefs


def load_month(path: Path | None = None) -> str:
    """Return the calendar month under analysis, as 'YYYY-MM'."""
    if path is None:
        path = CONFIG_DIR / "user.json"
        if not path.exists():
            path = CONFIG_DIR / "user.example.json"
    return _load(path)["month"]


def load_keywords(path: Path | None = None) -> dict[str, list[str]]:
    return _load(path or CONFIG_DIR / "keywords.json")


def load_history(path: Path | None = None) -> dict[str, str]:
    """Load remembered merchant categories, returning an empty history if absent."""
    history_path = path or HISTORY_PATH
    if not history_path.exists():
        return {}
    data = json.loads(history_path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or not all(
        isinstance(key, str) and isinstance(value, str) for key, value in data.items()
    ):
        raise ValueError(
            f"Classification history must be a string-to-string mapping: {history_path}"
        )
    return data


def save_history(history: dict[str, str], path: Path | None = None) -> None:
    """Persist remembered merchant categories locally."""
    history_path = path or HISTORY_PATH
    history_path.parent.mkdir(parents=True, exist_ok=True)
    history_path.write_text(
        json.dumps(history, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
