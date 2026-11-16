# Test your module in the app

## Start the API

```bash
uvicorn --app-dir src finance_assistant.api:app --reload --host 0.0.0.0
```

`--reload` picks up Python changes when you save.

## Open the app

Choose one:

- **Phone browser:** `python scripts/serve_phone.py --build`, then open the printed
  `https://` address on the phone (see the main README). This is a release build, so the Test
  Lab is hidden unless you build with `--dart-define=SHOW_LAB=true`.
- **Android emulator or phone:** install the APK and run it. On a real phone, open Settings
  (top right of Home) and set the server to `http://<your-computer-ip>:8000`. The phone and
  computer must be on the same Wi-Fi.
- **Chrome (no Android tools needed):** install Flutter, then
  `cd mobile && flutter run -d chrome`. The camera button is hidden; use Gallery.

Build the APK with `cd mobile && flutter build apk --debug`. It is written to
`mobile/build/app/outputs/flutter-apk/`.

After the welcome pages the app asks you to sign in. Create any local account; it only unlocks
the app.

## Check your work

Open **Test Lab**, press **Run all**, then tap your scenario to see expected and actual values
and the transactions after each pipeline stage.

| Your module | Test Lab scenario | Also try in the app |
|---|---|---|
| `router.py` | One box; Wrong tab and broken input | Add > Auto: paste different formats |
| `logic/dedup.py` | Receipt + bank message counted once | Open the scenario's data in the app |
| `logic/transfers.py` | VCB -500k and MoMo +500k excluded; "tra tien" | Needs your attention on Home |
| `logic/classify.py` | Unknown merchant asks for a category | Add a record with an unknown name |
| `logic/recommend.py` | Over budget gives an action with VND | Advice on Home |
| `readers/voice.py` | Three voice notes; "Yesterday" | Add > Voice: record or upload audio |
| `readers/ocr.py` | No scenario yet, it needs a real image | Add > Scan: choose a photo |

Scan needs Tesseract with Vietnamese and English data; without it the app says so and asks
for the receipt by hand. Voice needs faster-whisper; the first note downloads the model.

## Add a scenario

Add an entry to `data/samples/scenarios.json`. Check types are in `check_report`
(`src/finance_assistant/api.py`). Use synthetic data only, and take expected numbers from the
report, use cases or benchmark, not from your code's output.
