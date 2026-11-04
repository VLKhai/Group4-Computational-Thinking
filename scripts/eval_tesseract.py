from pathlib import Path
from time import perf_counter

import pytesseract
from PIL import Image

SAMPLES = Path("data/ocr_samples")
RESULTS = Path("evaluation/results")
RESULTS.mkdir(parents=True, exist_ok=True)

output = []

for path in sorted(SAMPLES.glob("receipt_*.png")):
    image = Image.open(path)

    start = perf_counter()
    text = pytesseract.image_to_string(
        image,
        lang="vie+eng",
        config="--psm 6",
    )
    elapsed = perf_counter() - start

    output.append(f"===== {path.name} ({elapsed:.3f}s) =====\n{text}\n")
    print(output[-1])

(RESULTS / "tesseract_raw.txt").write_text(
    "\n".join(output),
    encoding="utf-8",
)

print(f"Saved results to {RESULTS / 'tesseract_raw.txt'}")
