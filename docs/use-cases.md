# Problem Boundary (R1)

> Draft by Khoa, Week 1 — to be reviewed with Khải. Targets marked *(proposed)* need team agreement.

## Target user

Vietnamese university students and young employees (18–25) who receive and spend money through
several channels — bank transfers, e-wallets (MoMo, ZaloPay), cash, receipts and payment
screenshots — and do not know at the end of the month how much they spent, where it went, or
whether they can still save.

## Pain points

1. Records are scattered across apps, SMS, paper receipts and memory (cash).
2. The same purchase shows up twice (receipt + bank SMS); top-ups to one's own e-wallet look like spending.
3. Existing apps need manual categorisation or bank API access.
4. Generic advice ("spend less") is not actionable.

## Use cases

Each use case is a test scenario. "Capability" maps to the course requirements
(R2 deterministic, R3 data/retrieval, R4 AI, R5 routing, R7 safeguards).

| ID | User wants to… | Example input | Expected system behaviour | Capability |
|---|---|---|---|---|
| UC1 | Log a cash expense by typing | `12/10, 35k, an trua can tin` | Expense 35,000, 12/10, Food – Meals | R2 parser |
| UC2 | Log a cash expense by voice | "Hôm nay ăn trưa căn tin 35 nghìn" | Same record as UC1, date = today | R4 speech-to-text → R2 parser |
| UC3 | Import a bank SMS / notification (VI or EN) | `VCB: TK 0123xxx -45,000VND luc 08:12 05/10/2026. ND: HIGHLANDS COFFEE` | Expense 45,000, 05/10, Highlands Coffee, Food – Coffee | R2 regex templates |
| UC4 | Upload a receipt photo | Highlands receipt, "Phin Sua Da – 45,000 VND" | Amount from the line next to "Total / Tổng cộng", date, merchant | R4 OCR |
| UC5 | Upload an app screenshot | GrabFood order 185,000; Shopee; CGV; MoMo | Merchant and amount extracted, Delivery / Shopping / Entertainment | R4 OCR + R2 templates |
| UC6 | Not double-count one purchase | Highlands receipt + VCB −45,000 same day | Merged into one record; user is told | R2 dedup |
| UC7 | Not count moving money between own accounts | VCB −500,000 "Nap tien vi MoMo" + MoMo +500,000 | Marked Transfer, excluded from income and expenses | R2 transfer rules |
| UC8 | Decide about ambiguous incoming money | MoMo +150,000 from NGUYEN VAN A, "tra tien" | Not counted; asks "income or repayment?" | R5 clarification |
| UC9 | Be told when evidence is unusable | Blurry receipt; manual entry with no date | Asks to retake/re-enter; empty date → today + notice. Never drops silently | R7 validation |
| UC10 | Have an unknown merchant categorised | "Tiem banh Mai" | Keywords → past choice → user chooses; choice remembered | R3 dictionary + R5 clarification |
| UC11 | See the month at a glance | All confirmed records + budget | Income, expenses, balance, savings status; per-category spent / % / OK–Warning–Over | R2 arithmetic |
| UC12 | Get concrete savings advice | Food 120%, Coffee 8 cups 400,000 | "Cut coffee to 4 cups → save 220,000 VND" — action + VND amount covering the overspend | R2 greedy + template |

## Non-goals

- No connection to bank or e-wallet APIs; no automatic syncing.
- No investments, loans, debts between friends, taxes or multi-currency (VND only).
- No multi-user / family budgets; one user, one calendar month at a time.
- No financial product recommendations (funds, credit cards).
- The assistant never moves money or makes payments.
- No app-store release; an Android prototype (Flutter, ADR 0004) is enough.

## Constraints

- Languages: Vietnamese (with or without accents) and English.
- Six fixed categories (Food with Meals / Coffee / Delivery, Transport, Education, Entertainment, Shopping, Other).
- Every number shown to the user is computed by deterministic code.
- Receipt and speech processing are local by default. An optional Groq receipt fallback is
  available only when explicitly enabled; enabling it sends receipt images to Groq.
- Runs on a student laptop; free/offline tools first (Tesseract, Vosk/Whisper).

## Success criteria

Measured by `evaluation/run_eval.py` on the worked example (36 items) and the unseen set (Week 4).

| # | Criterion | Target |
|---|---|---|
| S1 | Field extraction accuracy (amount, date, sign) — bank SMS and manual entries | ≥ 98% *(proposed)* |
| S2 | Field extraction accuracy — receipt photos and screenshots | ≥ 85% *(proposed)* |
| S3 | Duplicates and internal transfers handled (no double counting) | 100% on benchmark |
| S4 | Monthly totals and budget status match hand-computed values (Report §2.5) | Exact match |
| S5 | Unreadable / missing / ambiguous items produce a clarification message | 100% (0 silent drops) |
| S6 | Category accuracy on confirmed expenses | ≥ 90% *(proposed)* |
| S7 | Every recommendation has an action and a VND amount; together they cover the overspend | 100% |
| S8 | Process 36 text items end-to-end | < 2 s (excluding OCR) *(proposed)* |
