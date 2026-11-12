# Processed public finance dataset derivatives

This folder contains cleaned, project-accessible derivatives. Original downloads remain unchanged in `data/raw/` (which Git ignores). Files here are not automatically loaded into the app.

## Files

- `indian_narrations_clean.csv` — 859 unique labelled narrations. Exact duplicate `(text, category)` rows were removed; Unicode normalized to NFC and whitespace collapsed. Income and internal-transfer labels use `expected_type`; project categories are mapped separately.
- `lazyfinance_expenses/train.jsonl`, `validation.jsonl`, `test_clean.jsonl`, `test_apple_speech.jsonl` — normalized expense-parsing examples. Original splits and IDs are retained. Test splits are evaluation-only; do not train on them. Empty expected fields remain null, and non-expense records are marked `Unknown`. `test_apple_speech.jsonl` contains owner-recorded speech transcripts (no audio), not synthetic utterances.
- `sfindset_balanced_sample_10000.csv` — deterministic sample of 2,000 rows per each of the five transaction modes, after removing 109 exact duplicate rows. Unique `sample_id` values are generated because 3,962 source transaction IDs repeat across distinct rows; collisions are flagged. Account/name fields are omitted and numeric account/source/destination identifiers are replaced with stable tokens. Rows are sorted by ISO date.

## Sources and licenses

- Indian synthetic narrations: [Hugging Face dataset](https://huggingface.co/datasets/Sumeetgpt/indian-transaction-categorization-synthetic), MIT.
- Expense parsing examples: [Hugging Face dataset](https://huggingface.co/datasets/LazyFinance/ExpenseDataset), CC BY 4.0.
- SFinDSet: [Kaggle dataset](https://www.kaggle.com/datasets/muhammadnuraddeenado/sfindset-for-systematic-detection-of-fincrimes), LGPL-3.0 ([license text](https://www.gnu.org/licenses/lgpl-3.0.html)). Keep the attribution and license with copies or derivatives.

## Limits for this app

The app currently expects Vietnamese inputs and VND amounts. These sources are English/Portuguese/Indian narrations and/or amounts with no explicit VND basis. Do not pass their amounts into VND reports or claim they are Vietnamese transaction records. Use them as external classification, extraction, and structured-data examples; the SFinDSet transfer modes are candidates and do not prove a transfer is between accounts owned by one user. The original project plan says the final project data should be self-generated, so confirm with the team before adding these external examples to the final benchmark or report.


