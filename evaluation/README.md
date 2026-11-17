# Evaluation Pack

- `benchmark/worked_example.json` contains the hand-labelled 36-item report example.
- `benchmark/unseen.json` is a separate 20-item, self-authored text holdout. Keep it out of parser and keyword tuning.
- `run_eval.py` runs both sets and prints a JSON report. Pass `--output path.json` to save it.

## Metrics

The runner reports the project success criteria from `docs/use-cases.md`:

- **S1:** exact amount, date, and transaction direction extraction.
- **S2:** receipt amount/date accuracy against `data/ocr_samples/ground_truth.csv`; it is marked unavailable when the local Tesseract setup is missing.
- **S3:** duplicate notices and excluded internal transfer records against the labels.
- **S4:** exact confirmed income and expense totals against the labelled transactions.
- **S5:** unreadable inputs produce a question instead of disappearing.
- **S6:** category accuracy against the per-item labels.
- **S7:** savings recommendations include an action and VND amount, with total suggested savings covering overspending.
- **S8:** deterministic text pipeline runtime, with a 2-second target.

The output includes per-field accuracy (including description) to help locate extraction errors. A failing metric is reported rather than hidden; the current labels may reveal inconsistencies between the example, its expected output, and the code.

Run from the repository root:

```powershell
python evaluation/run_eval.py
python evaluation/run_eval.py --output evaluation/results/latest.json
```

## Error taxonomy (start)

`extraction` · `normalisation` · `duplicate-missed` · `false-merge` · `transfer-missed` ·
`misclassified` · `silent-drop`
