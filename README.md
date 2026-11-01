# Smart Personal Finance Assistant

CSC10014 Computational Thinking 2026 — **Group 4**, HCMUS.

Turns a month of scattered money records — voice notes, manual entries and evidence
(bank SMS, receipts, e-wallet screenshots) — into one clean transaction list, a monthly
summary, per-category budget status and concrete savings advice. It asks the user instead
of guessing when something is missing, unreadable or ambiguous.

**Approach:** hybrid — deterministic rules for every number, AI only for reading hard inputs
(see [ADR 0001](docs/adr/0001-hybrid-approach.md) and [ADR 0005](docs/adr/0005-llm-provider.md)). Scope: one user, one calendar month,
VND only, six categories (Food, Transport, Education, Entertainment, Shopping, Other).

## Setup

Requires Python 3.10+. Flutter is needed only to work on the app.

```bash
python -m venv .venv
# Windows
.venv\Scripts\activate
# macOS / Linux
source .venv/bin/activate

pip install -r requirements-dev.txt
cp .env.example .env          # only needed for OCR / speech-to-text
```

## Run

```bash
uvicorn --app-dir src finance_assistant.api:app --reload --host 0.0.0.0  # API for the app
python evaluation/run_eval.py        # pipeline on the sample, printed to the terminal
pytest                               # tests
ruff check src tests app evaluation  # lint
```

To run the app and test your module in its Test Lab, see
[docs/testing-in-app.md](docs/testing-in-app.md).

## Project structure

```
mobile/                 Flutter Android app
app/                    Earlier Streamlit prototype
config/                 Budget/preferences example, keyword dictionary
data/samples/           Synthetic inputs (worked example from the proposal)
data/raw/               Your real data — gitignored, never committed
src/finance_assistant/
  models.py             Transaction, Draft, Question, ... (Report §3.3)
  readers/              Stage A: bank SMS, manual entry, voice, OCR
  logic/                Stages B–D: normalise, dedup, transfers, classify, summary, advice
  pipeline.py           MonthlyFinanceReport (Report §3.4)
  api.py                FastAPI layer used by the app
tests/                  pytest
evaluation/             Benchmark + evaluation script
docs/                   Architecture, ADRs, risk pack, team logbook
```

## Roadmap (Report §4 implementation plan)

- [x] Phase 1 — Data model + parsers for bank messages and manual entries
- [ ] Phase 2 — Dedup, internal-transfer and clarification rules (transfer keywords done)
- [x] Phase 3 — Keyword classifier + summary + budget status
- [ ] Phase 4 — Greedy recommendation algorithm
- [ ] Phase 5 — OCR for images; speech-to-text for voice
- [ ] Phase 6 — Full interface (microphone button, uploads)

## Team

| Student ID | Name |
|---|---|
| 23125084 | Nguyễn Đăng Khoa (leader) |
| 19125095 | Phan Đình Huy |
| 23125083 | Võ Lâm Khải |
| 23125035 | Hoàng Đôn Thiện Hòa |
| 25125031 | Hoàng Thiện Nhân |
| 25125047 | Lê Quang Nhật |
| 25125065 | Bùi Viết Thành |
| 20125123 | Hoàng Thanh Tùng |

## Rules for contributors

- Work on a branch, open a PR into `main`; CI must pass.
- Never commit `.env`, API keys or real financial data.
- Log AI-tool usage in [docs/logbook/ai-usage.md](docs/logbook/ai-usage.md).
