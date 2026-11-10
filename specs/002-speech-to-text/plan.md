# Plan 002: Speech-to-text input with temporal logic and fallback

## Approach

Implement a hybrid speech-to-text pipeline combining Flutter hardware microphone recording with backend transcription (Vosk/Whisper per ADR 0003). To maintain high system availability and satisfy risk mitigation rules (NFR2), any API failure or network latency exceeding 5 seconds immediately triggers a UI fallback to manual text entry. Transcribed outputs pass through a deterministic `TemporalLogicProcessor` to resolve relative date expressions (such as "hôm qua" or "yesterday") into concrete ISO/formatted dates before forwarding cleaned text into the common NLP transaction pipeline.

## Changes

| File | Change |
|---|---|
| `specs/002-speech-to-text/spec.md` | New: Feature specification and Mermaid activity flow |
| `specs/002-speech-to-text/plan.md` | New: Execution plan and decision flowchart |
| `docs/adr/0003-speech-to-text-engine.md` | New: Architecture decision record comparing Vosk vs Whisper |
| `mobile/lib/widgets/voice_transaction_button.dart` | New: Long-press recording button widget with permission check and animated UI feedback |
| `mobile/lib/transcribe_service.dart` | New: HTTP client for STT endpoint with 5-second timeout and fallback exception triggers |
| `mobile/lib/temporal_logic_processor.dart` | New: Parsing module for relative time keywords (`hôm qua`, `yesterday`, `hôm nay`, `today`) |
| `mobile/lib/screens/add_sheet.dart` | Integrate `VoiceTransactionButton` and conditional manual text input fallback UI |
| `mobile/pubspec.yaml` | Add dependencies: `record`, `permission_handler`, `path_provider`, `http`, `intl` |
| `src/finance_assistant/readers/voice.py` | Update backend voice reader module to interface with NLP pipeline |

## Decision flow

```mermaid
flowchart TD
    A[User long-presses Mic Button] --> B{Permission granted?}
    B -- No --> C[Display permission request / error SnackBar]
    B -- Yes --> D[Record audio stream to temp file]
    D --> E[User releases button]
    E --> F[Send audio payload to STT API with 5s timeout]
    F --> G{API response OK < 5s?}
    G -- No / Timeout --> H[Fallback: Display manual text input field]
    H --> L[User submits text manually]
    G -- Yes --> I[Extract Vietnamese transcript]
    I --> J[Pass transcript to TemporalLogicProcessor]
    J --> K{Contains 'hôm qua' / 'yesterday'?}
    K -- Yes --> M[Calculate date: Today - 1 day & remove temporal keyword]
    M --> N[Forward cleaned transcript + resolved date to NLP Pipeline]
    K -- No --> N
    L --> J
    N --> O[Extract amount, merchant, category & create transaction]
    O --> P[Update UI with new transaction draft]
```

## Interface

The Flutter client submits captured audio files to the transcription service:

```http
POST /api/transcribe
Content-Type: multipart/form-data

audio_file: [binary payload (.m4a/.wav)]
```

Successful response (HTTP 200 OK):

```json
{
  "status": "success",
  "transcript": "Hôm qua tôi đi ăn phở 35 ngàn"
}
```

If the request exceeds the 5-second timeout threshold or returns an HTTP error status, the client catches the `SpeechToTextException` and gracefully updates the UI state to `_showFallbackInput = true`, replacing the microphone interface with a manual text field.

## Testing

1. **Unit Testing:** Run Dart unit tests (`mobile/test/temporal_logic_test.dart`) to verify relative date calculations for "hôm qua", "yesterday", "hôm nay", "today", and default fallback dates.
2. **Scenario Testing:** Execute evaluation on the test suite (`data/samples/unseen.json`) with ~20 items to ensure voice inputs properly extract valid financial transactions.
3. **Physical Device Integration:** Build the Android APK (`flutter build apk`) and test end-to-end recording, STT API response, temporal parsing, and fallback UI on a physical smartphone over Wi-Fi.