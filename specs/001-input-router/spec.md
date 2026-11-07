# Spec 001: Input router with fallback (R5)

- **Owner:** Nguyễn Đăng Khoa
- **Status:** Implemented on branch `week2/khoa-router`, not yet reviewed by the team

## Problem

Each text item must say which reader handles it. A bank SMS pasted into the Type tab cannot be
read, and one item with an impossible date makes `/api/analyze` reject the whole request with
HTTP 422, so the other entries are not analysed either.

## User stories

1. As a student, I paste any entry into one box, so I don't have to know its format first.
2. As a student, an entry in the wrong tab is still read, and I am told how it was read.
3. As a student, one bad line asks me to fix that line, and the rest of my month still shows.

## Functional requirements

| ID | Requirement |
|---|---|
| FR1 | `auto` items are routed by shape: bank message, then `date \| amount \| note`, then a spoken-style sentence. |
| FR2 | If the chosen reader finds no amount or raises `ValueError`, the router tries the reader the text's shape points to. |
| FR3 | A `routed` question tells the user when a declared channel was overridden. `auto` items need no notice. |
| FR4 | An item no reader can use produces an `unreadable` question naming it. It is never dropped silently and never stops other items. |
| FR5 | The router never guesses a number. Text shaped like a bank message only goes to the bank reader, and sentence routing needs exactly one spoken amount and no dd/mm date. |
| FR6 | `receipt` items were already confirmed by the user, so they use only their own reader. |
| FR7 | The report lists one route per item: requested channel, reader used (or none), whether a fallback happened. The API returns it and Test Lab shows it. |
| FR8 | An unknown channel name is still an error (HTTP 422 from the API). |

## Acceptance scenarios

Numbers come from `docs/use-cases.md` UC1, UC3 and UC9.

| Input | Expected |
|---|---|
| `auto`: `VCB: TK 0123xxx -45,000VND luc 08:12 05/10/2026. ND: HIGHLANDS COFFEE` | Bank reader, expense 45,000 |
| `auto`: `12/10 \| 35k \| an trua can tin` | Manual reader, expense 35,000 |
| `auto`: `hom nay an trua can tin 35 nghin` | Voice reader, expense 35,000 |
| `manual`: the bank message above | Bank reader, expense 45,000, `routed` question |
| `bank`: `12/10 \| 35k \| an trua can tin` | Manual reader, expense 35,000, `routed` question |
| `bank` with date 99/99/2026 and `ND: an 30k`, plus one good item | `unreadable` for that item; 30,000 is not used; the good item is counted |
| `auto`: `12/10 35k an trua` | `unreadable` (would otherwise lose the date) |
| `auto`: `an trua 35k cafe 20k` | `unreadable` (two amounts) |
| `auto`: `xin chao` | `unreadable` |
| `receipt`: a bank message | `unreadable`, no fallback |

## Out of scope

- Images and audio: those keep their own endpoints (`/api/receipt`, `/api/voice`).
- Answering questions in the app: Khải's backend comes first (plan, week of 09/11).
- Improving the readers themselves. See the limitations below.

## Known limitations

- A sentence with no sign is read as an expense, so `me gui 3 trieu` under `auto` becomes an
  expense of 3,000,000. This is how `parse_transcript` already behaves.
- The `unreadable` message says the amount could not be read, even when the date is what failed.
- Items declared as `voice` still go straight to the voice reader, so these checks do not apply
  to them until a reader fails.
