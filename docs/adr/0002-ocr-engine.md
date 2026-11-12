# ADR 0002 — OCR Engine Selection

- **Status:** Accepted
- **Date:** 2026-11-04

## Context

The Smart Personal Finance Assistant needs OCR to extract transaction information
from receipt images. The initial requirements are:

- Merchant name
- Transaction date
- Total amount, specifically the amount associated with `TOTAL`,
  `Tổng cộng`, or equivalent labels

Two OCR engines were evaluated: Tesseract and PaddleOCR.

## Options

1. **Tesseract** — A lightweight OCR engine with Vietnamese and English language support.
2. **PaddleOCR** — A deep-learning OCR framework with Vietnamese language support.

## Evaluation

Both engines were tested on the same eight synthetic receipt images.
The samples represented different merchants, date formats, total labels,
currency formats, and image conditions (including low contrast, blur,
and slight rotation).

The evaluation measured whether each engine correctly extracted the
merchant, date, and total amount. Processing time was also recorded.

| Metric | Tesseract | PaddleOCR |
|---|---:|---:|
| Receipts tested | 8 | 8 |
| Merchant accuracy | 8/8 (100%) | 8/8 (100%) |
| Date accuracy | 8/8 (100%) | 8/8 (100%) |
| Total amount accuracy | 8/8 (100%) | 8/8 (100%) |
| Average processing time | 0.423 sec | 1.949 sec |

### Observations

- Both engines extracted all three required fields correctly in this test.
- Tesseract was approximately 4.6 times faster on average.
- Tesseract generally recognised Vietnamese total labels well, although
  some accents were omitted.
- PaddleOCR also recognised the amounts but occasionally distorted
  Vietnamese text labels.
- PaddleOCR required a separate Linux Docker environment for this
  Intel Mac setup because of local runtime compatibility issues.

## Decision

Choose **Tesseract** as the initial OCR engine.

It achieved the same field-level accuracy as PaddleOCR in the test
while providing significantly faster processing and a simpler runtime
for this project.

The implementation will use Tesseract with both Vietnamese and English
language data (`vie+eng`).

The receipt parser will prioritise amounts associated with total labels
rather than selecting arbitrary monetary values such as subtotals,
discounts, or change.

## Consequences

### Positive

- Faster receipt processing in the initial evaluation.
- Lightweight integration using `pytesseract`.
- Supports Vietnamese and English OCR.
- Avoids the additional runtime and deployment complexity of PaddleOCR.

### Limitations

- The evaluation used only eight synthetic receipts, not real-world
  photographed receipts.
- OCR quality may decrease with poor lighting, unusual layouts,
  handwriting, or heavily distorted images.
- OCR output still requires deterministic parsing and validation.
- Uncertain or missing fields should be returned for user correction
  rather than silently guessed.

### Future work

Test the selected engine with real Highlands Coffee receipts and
additional receipt layouts. Reconsider PaddleOCR if real-world testing
shows that Tesseract has insufficient accuracy.
