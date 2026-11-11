# Tasks 002: Speech-to-text input with temporal logic and fallback

## 1. Documentation & Architecture
- [x] Write feature specification (`spec.md`) and Mermaid activity diagram.
- [x] Write execution plan (`plan.md`) with system decision flow.
- [ ] Draft `ADR 0003`: Compare Vosk and Whisper, document the final engine decision.

## 2. Frontend (Flutter) - Core Recording (Task 1)
- [ ] Update `mobile/pubspec.yaml` with required dependencies: `record`, `permission_handler`, `path_provider`.
- [ ] Implement `VoiceTransactionButton` widget in `mobile/lib/widgets/voice_transaction_button.dart`.
- [ ] Add microphone permission requests and error handling (SnackBar).
- [ ] Add animated UI feedback (pulsing/color change) for the active recording state.

## 3. Network & Fallback Mechanism (Task 2)
- [ ] Update `mobile/pubspec.yaml` with `http` dependency.
- [ ] Implement `transcribeAudio` HTTP client in `mobile/lib/transcribe_service.dart`.
- [ ] Add a strict 5-second `timeout` to the API request to satisfy NFR2.
- [ ] Implement UI state fallback: Switch from the microphone button to a manual `TextField` if STT throws a timeout, network, or server exception.

## 4. Temporal Logic Parsing (Task 3)
- [ ] Update `mobile/pubspec.yaml` with `intl` dependency.
- [ ] Create `mobile/lib/temporal_logic_processor.dart`.
- [ ] Implement regex-based detection for "hom qua", "yesterday", "hom nay", "today".
- [ ] Implement date math (`DateTime.now().subtract()`) to resolve relative dates into `DD/MM/YYYY`.
- [ ] Write unit tests for temporal logic in `mobile/test/temporal_logic_test.dart`.

## 5. UI Integration & Pipeline
- [ ] Integrate the STT and Temporal Logic flow into `mobile/lib/screens/add_sheet.dart` (Voice Tab).
- [ ] Pass the cleaned transcript and resolved date to the backend API (`POST /api/analyze`).
- [ ] Update backend `src/finance_assistant/readers/voice.py` to accept and properly route the new input format.

## 6. Testing & Handover (Week 2 & 3)
- [ ] Collaborate with Khai to create the `data/samples/unseen.json` test dataset (~20 items).
- [ ] Run `flutter analyze` and `flutter test` to ensure CI passes.
- [ ] Build the Android APK (`flutter build apk`).
- [ ] Test the full pipeline (recording -> STT -> temporal parsing -> transaction creation) on a physical Android device over Wi-Fi.
- [ ] Log AI usage details in `docs/logbook/ai-usage.md`.