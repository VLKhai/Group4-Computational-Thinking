# Feature Specification: Voice-based Transaction Input (Speech-to-Text)

## 1\. Overview

This feature allows users of the Smart Personal Finance Assistant app to use their voice (microphone) to input financial transaction information. The system will record audio, transcribe it to text (Speech-to-Text), handle relative time logic in the utterance, and forward the data to the NLP pipeline to create a complete transaction.

## 2\. User Story

* **As a** user of the personal finance app,  
* **I want to** be able to press a microphone button and speak my expense details (e.g., "Yesterday I spent 35 thousand on pho"),  
* **So that** the app automatically recognizes and records the transaction without requiring manual keyboard input.

## 3\. Functional Requirements (FR)

* **FR1 \- Microphone Integration:** The Flutter app must provide an interface/button to activate the microphone, request recording permissions, and capture the audio stream from the user.  
* **FR2 \- Speech-to-Text Transcription:** The system integrates a speech recognition model (Vosk or Whisper) to accurately convert the audio file/stream into Vietnamese text. The final technology choice will be finalized in `ADR 0003`.  
* **FR3 \- Temporal Logic Handling:** The source code must detect and process relative time keywords such as "hôm qua" (yesterday), "hôm nay" (today), and automatically convert them into exact dates based on the "current date" (the day the voice was recorded).  
* **FR4 \- NLP Pipeline Integration:** Connect the text output (transcript) of the Speech-to-Text module into the system's common transaction processing pipeline.

## 4\. Non-Functional Requirements (NFR)

* **NFR1 \- Stability on Real Hardware:** The recording and processing feature must operate reliably end-to-end on a physical Android smartphone (tested via APK file and Wi-Fi connection).  
* **NFR2 \- Fallback Mechanism:** If the voice recognition module performs poorly or slowly, the system must still allow the user to directly input text (transcript) into the Voice tab (following the team's risk mitigation rules).

## 5\. Acceptance Criteria (AC)

* **AC1:** The voice recording feature works well, recognizing and returning the exact Vietnamese sentence spoken by the user.  
* **AC2:** The test case containing the keyword "Yesterday" (Hôm qua) is accurately resolved by the system into the actual date and achieves a "pass" status.  
* **AC3:** Passes the test with the `unseen.json` dataset (approx. 20 items): When the user speaks any sentence from the test set, the system generates an accurate transaction in the app.