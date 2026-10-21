"""Receipt / screenshot reader: OCR first, multimodal LLM only on low confidence.

TODO(phase 5): Tesseract/PaddleOCR + LLM fallback (keys from .env, with timeout).
"""

from __future__ import annotations

from finance_assistant.models import Draft, Source


def read_image(image_path: str, source: Source = Source.RECEIPT) -> Draft:
    raise NotImplementedError("OCR reader is planned for phase 5")
