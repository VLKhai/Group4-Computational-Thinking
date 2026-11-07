# ADR 0005 — No paid LLM

- **Status:** Accepted by the team leader; to be confirmed with the team
- **Date:** 2026-11-02

## Context

ADR 0001 planned an LLM fallback for hard images and unknown merchants. Paid API access has a
cost the team chose not to take on, three weeks remain, and the project keeps personal data
local. R4 asks for at least one justified AI/ML capability, not specifically an LLM.

## Decision

- The AI capabilities are OCR for images and speech-to-text for voice, running without a paid
  service.
- A low-confidence or unreadable image asks the user to retake or enter it. An unknown merchant
  asks the user for a category, and the choice is remembered.
- Advice sentences come from templates.
- A local model through Ollama may be tried only after OCR works, and only kept if measured as
  better than OCR alone.

Alternatives considered: the Claude API (paid), a free tier from a cloud provider (data leaves the
device, quota could affect the demo), and Ollama as the main path (depends on each machine).

## Consequences

- No cost, no API key and no network dependency for AI during the demo.
- Receipt data stays on the machine running the API.
- Hard images need more manual entry. Report this limitation with numbers from the evaluation.
