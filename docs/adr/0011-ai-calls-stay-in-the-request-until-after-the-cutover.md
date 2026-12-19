# 0011. AI calls stay in the request until after the cutover

- Status: superseded by 0016 (2026-12-19): no AI call is left in a request since B12 part 2; the upload's analysis moved first, on 2026-12-12 (see Update)
- Date: 2026-11-27
- Decided by: the engineer (within the owner-approved plan, stage B6)

## Context

Three operations wait for an AI provider inside the request: the garment analysis of an
upload (`POST /wardrobe/items`, up to about 30 s with one retry), the stylist's answer
(`POST /stylist/chat`, deadline 50 s) and the optional ranking of generated outfits
(`POST /outfits/generate`, budget 25 s). The audit of the Next.js API listed this as a
defect to fix in Go: "River jobs; the API returns a job state"
(`.claude/skills/lookly-go-backend/references/porting.md`).

The contract (`docs/api/openapi.json`) answers all three synchronously: the upload's
201 carries the detection, the chat's 200 carries the assistant's message. The mobile
app, the web app and the browser specs are written to that. The Go backend replaces the
Next.js API in one step behind the same contract (ADR 0002, ADR 0003).

## Decision

Stage B6 ports the three operations as they are: the provider is called inside the
request, with the same deadlines, retries and refunds. What bounds the cost of waiting
is ported or already there: per-attempt timeouts and one retry, the daily quotas, the
in-flight caps of the upload (B4), the per-user limit of generation (B5), and the
request's own time limit at the gate.

Moving these calls to background jobs with a job state is a change of the contract and
of both clients (a pending state on three screens, polling or push). It is planned as a
stage of its own after the cutover, when there is one server and one place to change.

## Consequences

- B6 changes no screen and no client code; the browser specs for AI run unchanged
  against Go.
- A slow provider still holds a request, a connection and a database-free goroutine for
  up to the deadline. The reverse proxy's timeouts must stay above 60 s for these three
  routes (deployment notes).
- The porting note's row is reworded: not done in B6, with a pointer here.

## Alternatives considered

- **Jobs now, in B6.** Rejected: three contract changes, two client changes and new
  screens inside a stage whose exit criterion is "the same specs pass against Go"; a
  regression could not be told from a difference of the port.
- **Jobs behind the same synchronous contract** (the request waits for its own job).
  Rejected: the waiting is the same, with a queue added; it buys retries the clients
  cannot see.

## Update (2026-12-12): the upload's analysis moved to the worker

Stage B12 part 1 (`docs/plan/B12.md`, owner decisions of 2026-12-11) moved the first of
the three calls, the garment analysis of an upload, as this decision planned:

- `POST /wardrobe/items` admits the photo (the immediate refusals, the blur check, the
  day's unit), stores it as an *upload* and answers `202`; a River job on its own queue
  (`analysis`, 4 workers, 6 attempts over about sixteen minutes) analyses it. A done
  analysis turns the upload into the item with the same id in one transaction; no
  single garment ends it `rejected` (removed with a notice); a provider that keeps
  failing ends it `failed`, with "Qayta urinish" (`POST /wardrobe/uploads/{id}/retry`).
  At most ten of one user's uploads analyse at once, and an hourly job ends any upload
  whose job was lost (B12.md, Implementation notes).
- `GET /wardrobe/uploads` lists what is not an item yet; the app reads it with growing
  waits while something is analysing. No push notification.
- Measured with a 3 s stand-in provider on the seeded wardrobe: the upload's answer went
  from 3.3 s (p50) to 0.23 s (B12.md, Results).
- The reverse proxy's long timeout is no longer needed for the upload route; it stays for
  `POST /stylist/chat` and `POST /outfits/generate`, which still wait in the request
  until the later parts of B12.

## Update (2026-12-19): superseded by ADR 0016

Stage B12 part 2 (`docs/plan/B12-2.md`, owner decisions of 2026-12-13) moved the other
two calls: the stylist's answer (`POST /stylist/chat` answers 202) and the stylist's
choice among generated outfits, which replaced the in-request ranking (`pickId`,
`GET /outfits/picks/{id}`). No request waits for an AI provider, and the reverse
proxy's long timeout is no longer needed for any route. ADR 0016 records the decision
as it now stands.
