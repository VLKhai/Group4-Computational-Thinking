# ADR 0004 — Flutter Android app over a FastAPI layer

- **Status:** Proposed — needs team agreement
- **Date:** 2026-11-02

## Context

R6 asks for a user-facing interface connected to the real backend and does not require a
stack. The plan named Streamlit, but the product is a phone app. The pipeline is Python and
does not run on Android, and every pair needs a way to try its module in the real app.

## Decision

- `mobile/`: Flutter app, built for Android and also runnable in Chrome.
- `src/finance_assistant/api.py`: a thin FastAPI layer over the pipeline and readers. The app
  only displays what it returns; it computes no totals itself.
- The app reaches the API over the network (emulator, or the same Wi-Fi for a real phone).
  LLM keys stay on the server, never in the APK.
- Test Lab tab: scenarios in `data/samples/scenarios.json` run the real pipeline and show their
  checks and a snapshot after each stage. An unbuilt reader answers HTTP 501 and names itself.

## Consequences

- A module works in the app as soon as it is implemented, with no UI change.
- Adds Flutter to the setup of anyone working on the UI. Pipeline work needs only Python, plus
  the shared APK or Chrome build to see the result.
- A computer must be running the API, so the app is not usable offline. Its API has no login and
  must only run on a trusted network.
- `app/streamlit_app.py` remains as an earlier prototype until the team decides to remove it.
