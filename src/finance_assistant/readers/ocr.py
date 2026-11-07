"""Receipt / screenshot reader: OCR; low confidence asks the user (ADR 0005).

TODO(phase 5): Tesseract or PaddleOCR.
"""

from __future__ import annotations

from finance_assistant.models import Draft, Source


def read_image(image_path: str, source: Source = Source.RECEIPT) -> Draft:
    raise NotImplementedError("OCR reader is planned for phase 5")
