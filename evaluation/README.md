# Evaluation Pack

- `benchmark/` — labelled test inputs with expected outputs (start from the 36-item worked example).
- `run_eval.py` — runs the pipeline on the benchmark and prints metrics.

## Planned metrics (Report §4)

- Extraction accuracy (amount, date, merchant, sign) on the example items.
- No double counting after cleaning.
- Totals exactly match Report §2.5 (income 3,000,000; expenses 2,200,000; Food 120%; Transport 80%).
- Every recommendation has a concrete action and a VND amount covering the overspend.
- Baseline vs main algorithm comparison (Report §3.4).

## Error taxonomy (start)

`extraction` · `normalisation` · `duplicate-missed` · `false-merge` · `transfer-missed` ·
`misclassified` · `silent-drop`
