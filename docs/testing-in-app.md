# Test your module in the app

## Set up the LLM key

Only needed for work that calls the LLM. Copy `.env.example` to `.env`, put the key from Khoa in
`LLM_API_KEY`, then check it with:

```bash
PYTHONPATH=src python -m finance_assistant.llm
```

On Windows PowerShell, run ```='src'``` first. Never commit `.env` or paste the key in
chat. Use `finance_assistant/llm.py` to create clients, and mock it in tests.

## Start the API

```bash
uvicorn --app-dir src finance_assistant.api:app --reload --host 0.0.0.0
```

`--reload` picks up Python changes when you save.

## Open the app

Choose one:

- **Android emulator or phone:** install the APK and run it. On a real phone, open Settings
  (top right of Home) and set the server to `http://<your-computer-ip>:8000`. The phone and
  computer must be on the same Wi-Fi.
- **Chrome (no Android tools needed):** install Flutter, then
  `cd mobile && flutter run -d chrome`. The camera button is hidden; use Gallery.

Build the APK with `cd mobile && flutter build apk --debug`. It is written to
`mobile/build/app/outputs/flutter-apk/`.

## Check your work

Open **Test Lab**, press **Run all**, then tap your scenario to see expected and actual values
and the transactions after each pipeline stage.

| Your module | Test Lab scenario | Also try in the app |
|---|---|---|
| `logic/dedup.py` | Receipt + bank message counted once | Open the scenario's data in the app |
| `logic/transfers.py` | VCB -500k and MoMo +500k excluded; "tra tien" | Needs your attention on Home |
| `logic/classify.py` | Unknown merchant asks for a category | Add a record with an unknown name |
| `logic/recommend.py` | Over budget gives an action with VND | Advice on Home |
| `readers/voice.py` | Three voice notes; "Yesterday" | Add > Voice: record or upload audio |
| `readers/ocr.py` | No scenario yet, it needs a real image | Add > Scan: choose a photo |

Scan and record show "... is not built yet" until `read_image` and `transcribe` stop raising
`NotImplementedError`. No API or app change is needed after that.

## Add a scenario

Add an entry to `data/samples/scenarios.json`. Check types are in `check_report`
(`src/finance_assistant/api.py`). Use synthetic data only, and take expected numbers from the
report, use cases or benchmark, not from your code's output.

## Not in the app yet

Questions are shown but can't be answered. That flow (D2) needs an API endpoint and buttons
when pair A builds it.
