# ADR 0005 — Claude API as the LLM provider

- **Status:** Proposed — needs team agreement
- **Date:** 2026-11-02

## Context

Pair work needs one LLM from Week 2: reading hard receipt images (`readers/ocr.py`) and
suggesting a category for unknown merchants (`logic/classify.py`). Both need a model with image
input and structured output. Numbers shown to the user stay deterministic (ADR 0001).

## Decision

- Use the Claude API through the official `anthropic` SDK, with `claude-opus-5-5` by default.
  `LLM_MODEL` in `.env` changes the model without a code change.
- Create clients only through `finance_assistant/llm.py`, so timeout and key handling stay in
  one place. Refusals may be retried on another model by the API's default fallback.
- Keep the key in `.env` on the machine running the API. Never put it in the app, the repo or a
  group chat. Share it only through a private channel, and rotate it if it leaks.
- Tests use a fake client, so CI needs no key and spends nothing.

## Consequences

- Receipt images and merchant names leave the device when the LLM is used. Mask account numbers
  first and say so in the Risk Pack.
- Calls cost money ($4 input and $20 output per million tokens at this model's list price, checked
  on 2026-11-02). Set a spending limit on the key and keep the LLM as a fallback only.
- If no key is set, callers raise `LLMNotConfigured` and must ask the user instead of failing.
