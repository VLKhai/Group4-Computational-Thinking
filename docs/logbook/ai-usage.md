# AI tool usage log

Course policy: AI output is not evidence by itself; we verify and test everything we use.

| Date | Member | Tool | Used for | How we verified |
|---|---|---|---|---|
| 21/10/2026 | | Claude Code | Initial repository scaffold (structure, parsers, tests) | Ran `pytest` (20 passed); reviewed code against Report §2–3 |
| 23/10/2026 | Khoa | Claude Code | Draft of use cases / success criteria (R1); issue-creation script for the plan | Checked each use case against Report §2.4–2.5; targets marked *(proposed)* for team review |
| 02/11/2026 | Khoa | Claude Code | FastAPI layer and Flutter app with Test Lab (ADR 0004) | Ran `pytest`, `flutter analyze` and `flutter test`; checked the APK on an Android emulator against the real API |
| 02/11/2026 | Khoa | Claude Code | LLM settings and setup check (ADR 0005); removed generated files from the repo | Ran `pytest` with a fake API transport; the check has not yet run against the real API because no key is available |
| 02/11/2026 | Khoa | Claude Code | Applied the decision to use no paid LLM across docs, config and the plan (ADR 0005) | Ran `pytest` and `ruff`; searched the repo for remaining LLM references |
| 02/11/2026 | Khoa | Claude Code | Spec, plan, router, app changes and diagrams for R5 (`specs/001-input-router`) | Tests written first; ran `pytest`, `ruff`, `flutter analyze`, `flutter test`; ran the web build against the real API in Chrome |
