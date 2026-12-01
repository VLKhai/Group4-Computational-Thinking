# Receipt & screenshot capture — V3 design (not implemented)

Existing code: mobile/lib/screens/add_sheet.dart calls ApiClient.readReceipt (/api/receipt); ReceiptDraft has amount, date, description only. readers/ocr.py uses Tesseract vie+eng, PSM 6, average word confidence, then Groq on missing fields or low confidence. It merges drafts, not line items. Keep this endpoint compatible.

## Proposed flow
1. Capture single receipt, several overlapping images (20–30% overlap as a starting heuristic), or bank screenshot. Preview and classify document type. Allow manual override.
2. Preserve original resolution; rotate, crop, deskew, detect blur/glare locally, and request only problematic regions. Limit file size/pixel count; avoid upscaling as a substitute for missing information.
3. OCR overlapping tiles with coordinates; merge using spatial overlap and ordered text alignment. Repeated identical products at distinct positions are not duplicates. Extract merchant, date, receipt ID, line items, qty, unit price, line totals, discounts, taxes, final payable amount. Screenshot route extracts amount, direction, timestamp, status, reference; pending/failed transfers are not posted.
4. Validate currency, arithmetic, and final total; compare OCR and vision results, use per-field evidence and confidence. Missing values are null; never guess. Try local alternate preprocessing/PSM first, then optional consent-based vision on cropped uncertain regions. If cloud unavailable, keep draft. Model outputs are untrusted data; validate schema and ignore instructions in images.
5. Review shows only uncertain fields, original crops and alternatives. Save draft for later; drafts do not change ledger totals. If final total is confirmed, allow posting a single parent transaction with incomplete line-item metadata; itemization can be completed later without double counting.
6. Store draft metadata and image blobs in IndexedDB (web), app-private files/database (native); explicit delete and retention settings. Keep sensitive screenshots local by default; redact account numbers and personal details before optional cloud OCR. Use synthetic data for demo.

## API proposal
POST /api/capture/parse (multipart images + document type), returns draft_id, document_type, fields with value/confidence/evidence, line_items, reconciliation, status, issues. POST /api/capture/confirm validates user edits and idempotency key; integrate with current Item/Report pipeline through adapter. Do not send draft images to ledger endpoint. For mixed category purchases, use parent + allocations summing exactly to payable total, not parent plus separate counted expenses.

## Tests
Long receipt 30+ lines; multiple overlapping photos; same product twice; blur one price; unreadable total; VAT/discounts; inconsistent amount; screenshot successful/pending/failed; duplicate receipt/payment screenshot; offline/vision timeout; save/reload/delete draft; privacy consent; parent/allocations accounting. Measure exact total accuracy, line-item precision/recall, field error rate, fallback rate, median/p95 latency, user corrections and time to confirmation. Calibrate thresholds on labeled dev set and evaluate on held-out receipts.
