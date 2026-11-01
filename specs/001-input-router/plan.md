# Plan 001: Input router with fallback

## Approach

Deterministic rules in a new module, `src/finance_assistant/router.py`. The design principle in
the course brief is to use deterministic logic where correctness matters, and the shape of these
inputs is regular. ADR 0005 also rules out a paid LLM.

## Changes

| File | Change |
|---|---|
| `src/finance_assistant/router.py` | New: `detect_channel`, `route_item`, `Route`, `Routed` |
| `src/finance_assistant/pipeline.py` | Use `route_item`; add `Report.routes`; add `routed` questions |
| `src/finance_assistant/api.py` | Accept `auto`; drop the all-or-nothing 422; return `routes`; add `routes` check |
| `data/samples/scenarios.json` | New Test Lab scenarios |
| `mobile/lib/api.dart` | Parse `routes` |
| `mobile/lib/screens/add_sheet.dart` | New Auto tab |
| `mobile/lib/screens/home.dart` | Style for `routed` questions |
| `mobile/lib/screens/lab.dart` | Routing section |
| `docs/architecture/README.md` | Mermaid diagrams |

## Decision flow

```mermaid
flowchart TD
    A[Item: channel + text] --> B{channel}
    B -- receipt --> C[Receipt reader]
    B -- auto --> D[detect_channel]
    B -- bank, manual, voice --> E[Declared reader]
    E --> F{Amount read?}
    F -- yes --> G[Use draft]
    F -- no or ValueError --> D
    D --> H{Shape found and not already tried?}
    H -- no --> I[unreadable question]
    H -- yes --> J[Detected reader]
    J --> K{Amount read?}
    K -- yes --> L[Use draft; routed question if a channel was overridden]
    K -- no or ValueError --> I
    C --> M{Amount read?}
    M -- yes --> G
    M -- no or ValueError --> I
```

## Interface

`POST /api/analyze` accepts `channel: "auto"`. The response gains:

```json
{"routes": [{"requested": "manual", "used": "bank", "fallback": true}]}
```

`used` is `null` when no reader could use the item. A bad bank date now returns HTTP 200 with an
`unreadable` question instead of HTTP 422.

## Testing

Test first with pytest (`tests/test_router.py`, `tests/test_api.py`), using the spec's acceptance
table as expected values. The app is checked with `flutter analyze`, `flutter test` and a run in
Chrome against the real API.
