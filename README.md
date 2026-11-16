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

Requires Python 3.10+. Flutter is needed only to build or work on the app.

```bash
python -m venv .venv
# Windows
.venv\Scripts\activate
# macOS / Linux
source .venv/bin/activate

pip install -r requirements-dev.txt
cp .env.example .env          # optional: Tesseract path, Whisper model size
```

The AI readers run on the computer that hosts the API, with no paid service:

- **Voice (speech-to-text):** faster-whisper. The first voice note downloads the model
  (about 500 MB for `small`); set `WHISPER_MODEL` in `.env` to change its size.
- **Receipts (OCR):** [Tesseract](https://github.com/tesseract-ocr/tesseract) with the
  Vietnamese and English data (`vie.traineddata`, `eng.traineddata`). Without them, Scan asks
  the user to enter the receipt by hand.

## Use it on a phone

The app runs in the phone's browser; the computer runs the API and serves the app.

```bash
python scripts/serve_phone.py --build   # first time: build the web app, then serve it
python scripts/serve_phone.py           # later runs
```

1. Connect the phone to the same Wi-Fi as the computer.
2. Open the `https://<computer-ip>:8443` address the script prints.
3. The first time, the browser warns about the certificate: tap **Advanced → Proceed**. The
   page has to be HTTPS, because phone browsers only allow the microphone there.
4. After the welcome pages, create an account (name, email, password of 8+ characters) or
   sign in.

If the page doesn't load, allow Python through the Windows firewall for private networks.
`--build` needs `flutter` on the PATH; without it, build the web app on another machine
(`cd mobile && flutter build web`).

To try the same build on the computer itself, serve it without HTTPS (browsers allow the
microphone on `localhost`) and open <http://localhost:8000>:

```bash
cd mobile && flutter build web --release && cd ..
uvicorn --app-dir src finance_assistant.api:app --port 8000
```

Accounts only unlock the app: they are kept in `data/users.json` (gitignored, passwords
hashed), and everyone using the same browser sees the same records. The API endpoints
themselves are not protected, so only run the server on a network you trust.

## Run (development)

```bash
uvicorn --app-dir src finance_assistant.api:app --reload --host 0.0.0.0  # API for the app
cd mobile && flutter run -d chrome   # app in Chrome, with the Test Lab tab
python evaluation/run_eval.py        # pipeline on the sample, printed to the terminal
pytest                               # tests
ruff check src tests app evaluation  # lint
```

To run the app and test your module in its Test Lab, see
[docs/testing-in-app.md](docs/testing-in-app.md). Release builds hide the Test Lab; build with
`--dart-define=SHOW_LAB=true` to keep it.

## Project structure

```
mobile/                 Flutter app (web for phones, Android)
app/                    Earlier Streamlit prototype
config/                 Budget/preferences example, keyword dictionary
data/samples/           Synthetic inputs (worked example from the proposal)
data/raw/               Your real data — gitignored, never committed
scripts/serve_phone.py  HTTPS server for using the app on a phone
src/finance_assistant/
  models.py             Transaction, Draft, Question, ... (Report §3.3)
  router.py             Picks a reader for each input, with a fallback (R5)
  readers/              Stage A: bank SMS, manual entry, voice, OCR
  logic/                Stages B–D: normalise, dedup, transfers, classify, summary, advice
  pipeline.py           MonthlyFinanceReport (Report §3.4)
  accounts.py           Sign-up / sign-in with hashed passwords
  api.py                FastAPI layer used by the app
tests/                  pytest
evaluation/             Benchmark + evaluation script
docs/                   Architecture, ADRs, risk pack, team logbook
```

## Roadmap (Report §4 implementation plan)

- [x] Phase 1 — Data model + parsers for bank messages and manual entries
- [x] Phase 2 — Dedup, internal-transfer and clarification rules
- [x] Phase 3 — Keyword classifier + summary + budget status
- [x] Phase 4 — Greedy recommendation algorithm
- [x] Phase 5 — OCR for images; speech-to-text for voice
- [x] Phase 6 — Full interface (microphone button, uploads)
- [ ] Evaluation on unseen data, error analysis and an improvement cycle (R8)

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
