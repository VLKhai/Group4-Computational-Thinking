# Failure & Risk Pack

## Failure catalogue (start)

| Failure | Example | Safeguard |
|---|---|---|
| Unreadable amount | Blurry receipt | Ask to retake / enter manually |
| Missing date | `| 40k | cafe` | Use today + notify |
| Double counting | Receipt + bank message | B2 dedup |
| Transfer counted as spending | `Nap tien vi MoMo` | B3 exclude |
| Ambiguous income | `tra tien` from a person | Hold until user confirms |
| Unknown merchant | New shop | File as Other + ask |

## Privacy

- No bank APIs; data entered by the user only.
- Real data stays in `data/raw/` (gitignored). Only synthetic samples are committed.
- No data leaves the device for cloud AI (ADR 0005). Secrets only in `.env`.

## TODO

- Misleading text inside a receipt image must not change amounts without user confirmation.
- Red-team test cases.
