# BA1 — Size passport

Started at `a973725` (2026-12-20). The first part of the buying advisor (see `README.md`,
"Release path"). The owner accepted the idea from the feature research of 2026-12-20
("Ha yoqdi, boshla"). BA2, the check before buying (a screenshot of a garment in a shop
compared with the user's wardrobe and sizes), follows as its own stage: it needs a new AI
prompt, which the owner approves separately with a cost cap for its paid test calls.

## Problem

Most clothes in Uzbekistan are bought online from Telegram shops, Uzum Market and
Wildberries, and from Turkish, European and Chinese brands. Each uses its own size
system (RU numbers, EU numbers, letters, jeans inches, kids' heights, shoe sizes), and a
returned garment is slow or impossible to refund. People ask sellers "qaysi o‘lcham
keladi?" and type their measurements again for every shop, and for their husband or
wife and children too. None of the Uzbek wardrobe apps (Dresso AI, Sevil, Garderob AI,
LIBAS AI) keeps sizes.

## Solution

1. **"O‘lcham pasporti" in Profile.** A row in Profile opens a list of people: the user
   and up to seven others (spouse, children, parents, others). The list is empty at
   first and says what the passport is for, with "O‘zimni qo‘shish".
2. **A person** has a name (1–40 characters), who they are to the user (men, turmush
   o‘rtog‘im, farzandim, ota-onam, boshqa), a body type that picks the size system
   (ayol, erkak, qiz bola, o‘g‘il bola) and measurements in centimetres, each optional:
   height, chest (bust), waist, hips, inside leg and foot length. A "Qanday o‘lchanadi?"
   sheet explains each measurement in one line.
3. **Sizes are worked out on the server** from the measurements by the rules below and
   shown per garment kind: tops and dresses, trousers and skirts, jeans, shoes. Each
   shows the systems shoppers meet here: letter, RU, EU; jeans W/L; shoes EU and the foot
   length in cm (Chinese shops and Uzum list insole length). Children get the height
   size used by RU and EU shops.
4. **Honesty about sizes.** Every size screen says "Brendga qarab bir o‘lcham farq
   qilishi mumkin — do‘kon jadvali bilan solishtiring". A measurement that falls within
   1 cm of the next size says "Ikki o‘lcham orasida — kattarog‘ini oling".
5. **"Nusxalash".** A person's measurements and sizes are copied as one short text, to
   paste to a seller in Telegram. (A share sheet comes with R2, which adds sharing.)
6. **Free.** The passport uses no AI and costs nothing to run.

## Decisions (recorded defaults; the owner may change them)

- Up to 8 people per account (the user and seven others); at most one "men" (self).
- Free for everyone, also after B11: it is the reason to come back before buying; the
  paid part of the buying advisor is BA2's AI check.
- Measurements only, no photo: a body photo would be personal data of a new kind.
- The privacy policy needs a line that the user may store sizes of family members,
  including children; the text goes to the lawyer with the policy under review. Until
  then the passport may be built and tested but not released to production (the
  release waits on the lawyer anyway).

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
| Children's clothes | the smallest of 50, 56, 62, … (6 cm steps) not below the height | EN 13402 height sizes (RU and EU shops use the same) |

"Within 1 cm of the next size" means the measurement plus 1 cm (0.2 cm for the foot,
where 1 cm is a size and a half) already gives the next size by the same rule. A size whose measurement is missing is absent, and the app asks
for that measurement. Accepted ranges: height 45–230, chest 40–180, waist 35–180, hips
40–190, inside leg 20–110, foot length 8–35 cm (one decimal for the foot, whole
centimetres for the rest).

## User stories

1. As a user I add myself with my measurements and see my sizes for tops, trousers,
   jeans and shoes in letters, RU, EU and W/L.
2. As a user I add my husband or wife and my children; a child gets the height size.
3. As a user I change a measurement and the sizes change; I clear it and the size goes.
4. As a user I copy a person's sizes and paste them to a seller.
5. As a user I delete a person; deleting my account deletes everyone in my passport.
6. As a user with 8 people I am told the passport is full.

## API

- `GET /api/v1/sizes` → `{people: [SizePerson]}`: self first, then oldest first.
- `POST /api/v1/sizes` (SizePersonCreate) → 201 `{person: SizePerson}`. A ninth person: 409
  `CONFLICT` "O‘lcham pasportiga ko‘pi bilan 8 kishi qo‘shiladi"; a second "self": 409
  `CONFLICT` "Pasportda siz allaqachon borsiz".
- `PATCH /api/v1/sizes/{id}` (SizePersonPatch; a null measurement clears it) → 200
  `{person: SizePerson}`. The app sends every measurement the form shows and `null` for
  the ones it hides, so turning an adult into a child clears the adult measurements (a
  child's form has only height and foot).
- `DELETE /api/v1/sizes/{id}` → 200 `{ok: true}` (as other deletions). Another user's id: 404 `NOT_FOUND`.
- SizePerson: `id`, `name`, `relation` (self, spouse, child, parent, other), `body`
  (woman, man, girl, boy), the six measurements (nullable numbers), and `sizes`:
  `tops {letter, ru, eu, between}`, `bottoms {ru, between}`, `jeans {w, l}`,
  `shoes {eu, footCm, between}`, `kids {height, between}`; each nullable. Adults get no
  `kids`; children get only `kids` and `shoes`.
- Measurements outside the ranges, a foot length with more than one decimal, a name of 0
  or over 40 characters (members the contract does not name are ignored, as elsewhere):
  400 `VALIDATION_ERROR`.

## Data

Table `SizePerson` (migration 00017): `id` text, `userId` (cascades with the user),
`name`, `relation`, `body`, the six measurements, `createdAt`, `updatedAt`; CHECKs on
`relation`, `body` and the ranges; a unique partial index for one self per user. The
size of each person is computed on read, never stored, so a rule fix applies to
everyone at once.

## Out of scope

- BA2, the AI check before buying, and sizes in the stylist's prompt (prompt changes need
  the owner's approval).
- A share sheet (R2 adds sharing); the passport's text goes through the clipboard.
- Brand-specific size charts; bra, hats, gloves and rings.
- The admin panel (no admin view of measurements).

## Test seams

- `internal/sizes`: table tests with hand-worked values at every interval boundary,
  every letter, missing measurements and the "between" flag.
- HTTP handlers over `httptest` on PostgreSQL 16 with contract validation: create,
  list order, patch and clear, delete, the 8-person and one-self limits, ownership,
  account cascade, malformed bodies.
- App: repository mapping, the controller's states, the list (each person's card shows
  their sizes, so there is no separate detail screen) and the form screens at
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
