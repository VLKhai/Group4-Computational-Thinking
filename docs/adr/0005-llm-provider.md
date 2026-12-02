# ADR 0005 — No paid LLM

- **Status:** Accepted by the team leader; to be confirmed with the team
- **Date:** 2026-11-02

## Context

ADR 0001 planned an LLM fallback for hard images and unknown merchants. Paid API access has a
cost the team chose not to take on, three weeks remain, and the project keeps personal data
local. R4 asks for at least one justified AI/ML capability, not specifically an LLM.

## Decision

- By default, OCR for images and speech-to-text for voice run locally without a paid service.
- A low-confidence or unreadable image asks the user to retake or enter it. An unknown merchant
  asks the user for a category, and the choice is remembered.
- An optional Groq vision fallback is available for receipts only. It is disabled unless
  `GROQ_RECEIPT_FALLBACK=true` is set; enabling it sends receipt images to Groq.
- Advice sentences come from templates.
- A local model through Ollama may be tried only after OCR works, and only kept if measured as
  better than OCR alone.

Alternatives considered: the Claude API (paid), a cloud free tier as the default path (receipt
data leaves the machine and quota could affect the demo), and Ollama as the main path (depends on
each machine). The optional Groq fallback is an explicit override, not part of the default path.

## Consequences

- The default demo has no API key or network dependency for AI. Groq use requires explicit
  configuration and sends receipt images outside the machine running the API.
- Receipt data stays on the machine running the API.
- Hard images need more manual entry. Report this limitation with numbers from the evaluation.
