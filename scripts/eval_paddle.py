from pathlib import Path
from time import perf_counter

from paddleocr import PaddleOCR

SAMPLES = Path("data/ocr_samples")
RESULTS = Path("evaluation/results")
RESULTS.mkdir(parents=True, exist_ok=True)

print("Loading PaddleOCR...")
ocr = PaddleOCR(
    lang="vi",
    device="cpu",
    use_doc_orientation_classify=False,
    use_doc_unwarping=False,
    use_textline_orientation=False,
)

output = []

for path in sorted(SAMPLES.glob("receipt_*.png")):
    start = perf_counter()
    results = ocr.predict(str(path))
    elapsed = perf_counter() - start

    lines = []
    for result in results:
        lines.extend(result["rec_texts"])

    text = "\n".join(lines)
    block = f"===== {path.name} ({elapsed:.3f}s) =====\n{text}\n"

    output.append(block)
    print(block)

(RESULTS / "paddle_raw.txt").write_text(
    "\n".join(output),
    encoding="utf-8",
)

print(f"Saved results to {RESULTS / 'paddle_raw.txt'}")
