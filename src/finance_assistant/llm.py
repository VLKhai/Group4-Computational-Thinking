"""Shared LLM access (ADR 0005). Check your setup: python -m finance_assistant.llm

The LLM only reads hard inputs and suggests; it never produces a number the user sees
without validation (ADR 0001). Tests must mock it, so CI needs no key.
"""

from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path

import anthropic
from dotenv import load_dotenv

ENV_FILE = Path(__file__).resolve().parents[2] / ".env"
DEFAULT_MODEL = "claude-opus-5-5"
DEFAULT_TIMEOUT_SECONDS = 20.0


class LLMNotConfigured(RuntimeError):
    """No usable key. Callers fall back to asking the user instead of failing."""


@dataclass(frozen=True)
class LLMSettings:
    api_key: str
    model: str
    timeout_seconds: float


def load_settings() -> LLMSettings:
    load_dotenv(ENV_FILE)
    provider = os.getenv("LLM_PROVIDER") or "anthropic"
    if provider != "anthropic":
        raise LLMNotConfigured(f"Unsupported LLM_PROVIDER: {provider}")
    api_key = os.getenv("LLM_API_KEY")
    if not api_key:
        raise LLMNotConfigured("LLM_API_KEY is not set. Copy .env.example to .env and fill it in.")
    return LLMSettings(
        api_key=api_key,
        model=os.getenv("LLM_MODEL") or DEFAULT_MODEL,
        timeout_seconds=float(os.getenv("LLM_TIMEOUT_SECONDS") or DEFAULT_TIMEOUT_SECONDS),
    )


def make_client(settings: LLMSettings) -> anthropic.Anthropic:
    return anthropic.Anthropic(api_key=settings.api_key, timeout=settings.timeout_seconds)


def check() -> str:
    """Make one small request and return a message saying whether the setup works."""
    try:
        settings = load_settings()
    except LLMNotConfigured as exc:
        return f"NOT CONFIGURED: {exc}"
    try:
        make_client(settings).beta.messages.create(
            model=settings.model,
            max_tokens=256,
            betas=["server-side-fallback-2026-07-01"],
            fallbacks="default",
            messages=[{"role": "user", "content": "Reply with OK."}],
        )
    except anthropic.AuthenticationError:
        return "FAILED: the API key was rejected."
    except anthropic.NotFoundError:
        return f"FAILED: model {settings.model} was not found."
    except anthropic.RateLimitError:
        return "FAILED: rate limit or quota reached."
    except anthropic.APIStatusError as exc:
        return f"FAILED: API error {exc.status_code}."
    except anthropic.APIConnectionError:
        return "FAILED: could not reach the API. Check your network."
    return f"OK: {settings.model} answered."


if __name__ == "__main__":
    print(check())
