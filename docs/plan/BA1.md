# BA1 — Size passport

Started at `a973725` (2026-12-20). The first part of the buying advisor (see `README.md`,
"Release path"). The owner accepted the idea from the feature research of 2026-12-20
("Ha yoqdi, boshla"). BA2, the check before buying (a screenshot of a garment in a shop
compared with the user's wardrobe and sizes), follows as its own stage: it needs a new AI
prompt, which the owner approves separately with a cost cap for its paid test calls.

## Problem

Most clothes in Uzbekistan are bought online from Telegram shops, Uzum Market and
Wildberries, and from Turkish, European and Chinese brands. Each uses its own size
system (RU numbers, EU numbers, letters, jeans inches, shoe sizes), and a returned
garment is slow or impossible to refund. People ask sellers "qaysi o‘lcham keladi?" and
type their measurements again for every shop. None of the Uzbek wardrobe apps (Dresso
AI, Sevil, Garderob AI, LIBAS AI) keeps sizes.

## Solution

**Owner decision, 2026-12-20 ("Hisobda ko‘pchilik? Shaxsiy AI stilist?"):** Lookly is a
personal stylist, so the passport is the user's own, one per account. The first build
(family members and children, `ee3a9b4`) was rejected and reworked before any release.

1. **"O‘lcham pasporti" in Profile.** A row in Profile opens the user's passport. Empty
   at first, it says what the passport is for, with "O‘lchamlarni kiritish".
2. **The passport** has a body type that picks the size system (ayol, erkak) and the
   user's measurements in centimetres, each optional: height, chest (bust), waist, hips,
   inside leg and foot length. A "Qanday o‘lchanadi?" sheet explains each measurement in
   one line.
3. **Sizes are worked out on the server** from the measurements by the rules below and
   shown per garment kind: tops and dresses, trousers and skirts, jeans, shoes. Each
   shows the systems shoppers meet here: letter, RU, EU; jeans W/L; shoes EU and the foot
   length in cm (Chinese shops and Uzum list insole length). Height gives no size; it is
   kept because sellers ask for it, and goes into the copied text.
4. **Honesty about sizes.** Every size screen says "Brendga qarab bir o‘lcham farq
   qilishi mumkin — do‘kon jadvali bilan solishtiring". A measurement that falls within
   1 cm of the next size says "Ikki o‘lcham orasida — kattarog‘ini oling".
5. **"Nusxalash".** The measurements and sizes are copied as one short text, to paste to
   a seller in Telegram. (A share sheet comes with R2, which adds sharing.)
6. **Free.** The passport uses no AI and costs nothing to run.

## Decisions

- One passport per account, the user's own (owner decision, 2026-12-20).
- Measurements only, no photo (owner: "Aha", 2026-12-20): a body photo would be personal
  data of a new kind.
- Free for everyone, also after B11 (recorded default, asked again 2026-12-20): it is the
  reason to come back before buying; the paid part of the buying advisor is BA2's AI
  check.
- The privacy policy needs a line that the user's body measurements are stored to work
  out sizes and are deleted with the account; the text goes to the lawyer with the policy
  under review. The release waits on the lawyer anyway.

## Size rules

Commercial size tables disagree by up to one size, so the rules use the standards and
the two most consistent published tables, and the app says the result is approximate.

| Size | Rule | Source |
|---|---|---|
| RU tops (woman, man) | the even number nearest half the chest girth: N = 2·⌊(chest + 2) / 4⌋ (44 ↔ 86–<90 cm) | GOST 23060-78 chest intervals (44 ↔ 86–90) |
| EU tops, woman | RU − 6 (RU 44 = EU 38) | EN 13402-3 (EU 34 = bust 80) with GOST (RU 40 = bust 80) |
| EU tops, man | RU (both are half the chest girth) | EN 13402-3, men's jackets |
| Letter, woman | RU 40–42 XS, 44 S, 46 M, 48–50 L, 52–54 XL, 56–58 XXL, 60–62 3XL; other RU sizes have no letter | NSTU size table (40–54); 56–62 continue its two-size steps |
| Letter, man | RU 44 XS, 46 S, 48 M, 50 L, 52 XL, 54 XXL, 56 3XL; other RU sizes have no letter | Skillbox table (48 M, 50 L, 52 XL) |
| RU trousers, woman | from hips: N = 2·⌊(hips − 4) / 4⌋ (44 ↔ 92–<96 cm) | Skillbox women's table (44: hips 92–96) |
| RU trousers, man | from waist: N = 2·⌊(waist + 12) / 4⌋ (48 ↔ 84–<88 cm) | Skillbox men's table (48: waist 84–88) |
| Jeans W, L | waist and inside leg in inches, rounded: W = round(waist / 2.54), L = round(inside leg / 2.54) | inch definition |
| Shoes EU | (foot length + 1.5 cm) × 1.5, rounded to the nearest half size (a quarter rounds up) | Paris point (2/3 cm) with the usual 1.5 cm allowance |
| Shoes, foot length | foot length in cm to one decimal | — |

"Within 1 cm of the next size" means the measurement plus 1 cm (0.2 cm for the foot,
where 1 cm is a size and a half) already gives the next size by the same rule. A size whose measurement is missing is absent, and the app asks
for that measurement. Accepted ranges (adults): height 100–230, chest 60–180, waist
45–180, hips 60–190, inside leg 50–110, foot length 15–35 cm (one decimal for the foot,
whole centimetres for the rest).

## User stories

1. As a user I enter my measurements and see my sizes for tops, trousers, jeans and
   shoes in letters, RU, EU and W/L.
2. As a user I change a measurement and the sizes change; I clear it and the size goes.
3. As a user I copy my sizes and paste them to a seller.
4. As a user I clear my passport; deleting my account deletes it.

## API

- `GET /api/v1/sizes` → `{passport: SizePassport | null}` (null: nothing entered yet).
- `PUT /api/v1/sizes` (SizePassportPut: `body` required, each measurement optional or
  null) → 200 `{passport: SizePassport}`. It replaces the whole passport: a measurement
  that is absent or null is cleared.
- `DELETE /api/v1/sizes` → 200 `{ok: true}`, also when there was nothing to clear.
- SizePassport: `body` (woman, man), the six measurements (nullable numbers), and
  `sizes`: `tops {letter, ru, eu, between}`, `bottoms {ru, between}`, `jeans {w, l}`,
  `shoes {eu, footCm, between}`; each nullable.
- No body, an unknown body, measurements outside the ranges or a foot length with more
  than one decimal (members the contract does not name are ignored, as elsewhere): 400
  `VALIDATION_ERROR`.

## Data

Table `SizePassport` (migration 00017, rewritten before any deployment): `userId`
(primary key, cascades with the user), `body`, the six measurements (the foot in
millimetres), `createdAt`, `updatedAt`; CHECKs on `body` and the ranges. Sizes are
computed on read, never stored, so a rule fix applies to everyone at once.

## Out of scope

- BA2, the AI check before buying, and sizes in the stylist's prompt (prompt changes need
  the owner's approval).
- A share sheet (R2 adds sharing); the passport's text goes through the clipboard.
- Brand-specific size charts; bra, hats, gloves and rings.
- The admin panel (no admin view of measurements).

## Test seams

- `internal/sizes`: table tests with hand-worked values at every interval boundary,
  every letter, missing measurements and the "between" flag.
- HTTP handlers over `httptest` on PostgreSQL 16 with contract validation: empty read,
  put, replace and clear, delete, one passport per user, account cascade, malformed
  bodies, signed out.
- App: repository mapping, the controller's states, the passport and form screens at
  320×568 and the 1.6 text cap, the Profile row, copying the text.

## Slices

1. **BA1.1 Size rules** — `apps/api/internal/sizes` (pure) and its tests. Done when the
   table tests pass.
2. **BA1.2 Server** — migration 00017, contract, sqlc queries, service, handlers,
   integration and schema tests; the Dart client regenerated. Done when the Go gate and
   `generate_api.sh --check` pass.
3. **BA1.3 App** — `features/sizes` (data, domain, presentation), route, Profile row,
   widget tests. Done when the mobile gate passes.
4. **BA1.4 Close** — review on both axes, security gate (personal data, ownership),
   screenshots for the owner, docs and GLOSSARY.
