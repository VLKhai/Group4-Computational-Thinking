# Architecture

```
User (web / chat): voice · manual entry · evidence
            │
            ▼
Reader layer   (src/finance_assistant/readers/)
  speech-to-text | regex (bank, manual) | OCR | LLM fallback
            │  Draft
            ▼
Logic layer    (src/finance_assistant/logic/)
  B1 normalise → B2 dedup → B3 transfers → B4 classify → C1 summary → C2 budget → D1 advice
            │                          D2 clarification questions run alongside every step
            ▼
Output layer   (app/streamlit_app.py)
  transactions · summary · budget status · advice · questions
```

| Sub-problem | Module | Status |
|---|---|---|
| A2 Bank message | `readers/bank_message.py` | done (VI + EN) |
| A2 Manual entry | `readers/manual_entry.py` | done |
| A2 Voice | `readers/voice.py` | transcript parser done; STT TODO |
| A2 Images | `readers/ocr.py` | TODO (phase 5) |
| B1 Normalise | `logic/normalise.py` | done |
| B2 Dedup | `logic/dedup.py` | TODO (phase 2) |
| B3 Transfers | `logic/transfers.py` | keyword rules done; opposite-sign match TODO |
| B4 Classify | `logic/classify.py` | keywords done; LLM fallback TODO |
| C1/C2 Summary, budget | `logic/summary.py` | done |
| D1 Recommend | `logic/recommend.py` | basic; greedy TODO (phase 4) |

TODO: add system-context, component and sequence diagrams here.
