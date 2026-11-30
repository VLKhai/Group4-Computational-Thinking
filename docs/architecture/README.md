# Architecture

```
User (web / chat): voice · manual entry · evidence
            │
            ▼
Reader layer   (src/finance_assistant/readers/)
  speech-to-text | regex (bank, manual) | OCR
            │  Draft
            ▼
Logic layer    (src/finance_assistant/logic/)
  B1 normalise → B2 dedup → B3 transfers → B4 classify → C1 summary → C2 budget → D1 advice
            │                          D2 clarification questions run alongside every step
            ▼
Output layer   (mobile/ via api.py)
  transactions · summary · budget status · advice · questions
```

| Sub-problem | Module | Status |
|---|---|---|
| R5 Routing | `router.py` | done for text; images and audio use their own endpoints |
| A2 Bank message | `readers/bank_message.py` | done (VI + EN) |
| A2 Manual entry | `readers/manual_entry.py` | done |
| A2 Voice | `readers/voice.py` | transcript parser done; STT TODO |
| A2 Images | `readers/ocr.py` | TODO (phase 5) |
| B1 Normalise | `logic/normalise.py` | done |
| B2 Dedup | `logic/dedup.py` | TODO (phase 2) |
| B3 Transfers | `logic/transfers.py` | keyword rules done; opposite-sign match TODO |
| B4 Classify | `logic/classify.py` | keywords done; remembering user choices TODO |
| C1/C2 Summary, budget | `logic/summary.py` | done |
| D1 Recommend | `logic/recommend.py` | basic; greedy TODO (phase 4) |

## System context

```mermaid
flowchart LR
    U([Student]) -- "text, photo, voice" --> A[Flutter app]
    A -- HTTP on a trusted network --> S[Finance Assistant API]
    S -- "totals, advice, questions" --> A
    S --> F[(Local config: budget, keywords)]
```

## Components

```mermaid
flowchart TD
    A[mobile: Flutter app] --> API[api.py]
    API --> P[pipeline.py]
    API --> O[readers/ocr.py]
    API --> V[readers/voice.py transcribe]
    P --> R[router.py]
    R --> RB[readers/bank_message.py]
    R --> RM[readers/manual_entry.py]
    R --> RV[readers/voice.py parse_transcript]
    P --> L[logic: normalise, dedup, transfers, classify, summary, recommend]
    P --> C[config.py]
```

## Sequence: a text item in the wrong tab

```mermaid
sequenceDiagram
    actor U as Student
    participant A as Flutter app
    participant API as api.py
    participant P as pipeline.py
    participant R as router.py
    U->>A: Pastes a bank SMS in the Type or paste tab
    A->>API: POST /api/analyze (channel manual)
    API->>P: run(items)
    P->>R: route_item(manual, text, today)
    R->>R: Manual reader finds no amount
    R->>R: detect_channel gives bank
    R-->>P: Draft, Route(manual, bank, fallback)
    P->>P: Add routed question, run logic stages
    P-->>API: Report with routes and questions
    API-->>A: 200 JSON
    A-->>U: Totals and "Read another way" card
```
