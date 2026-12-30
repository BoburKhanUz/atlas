# 0016. AI calls run as background jobs

- Status: accepted
- Date: 2026-12-19
- Decided by: the owner (B12 part 1: 2026-12-11; part 2: 2026-12-13, both as recommended) and the engineer (the mechanics, within those decisions)
- Supersedes: ADR 0011

## Context

ADR 0011 kept the three AI calls inside the request through the cutover: the garment
analysis of an upload, the stylist's answer and the stylist's ranking and explanation of
generated outfits. A phone waited for the provider (measured with a 3 s stand-in: about
3.1–3.3 s per answer), a slow provider held a request and a connection for up to 50 s,
the reverse proxy had to allow more than 60 s, and the phone carried a 70 s receive
timeout for these routes. ADR 0011 planned a stage of its own for the move after the
cutover; that stage is B12 (`docs/plan/B12.md`, `docs/plan/B12-2.md`).

## Decision

No AI provider is called inside a request. Each AI operation is admitted in the request
and done by the worker (`lookly worker`) as a River job on its own queue:

| Operation | Request answers | Job (queue, workers, attempts) | Client reads |
|---|---|---|---|
| Garment analysis | `POST /wardrobe/items` → 202 with the upload | `analysis`, 4, 6 | `GET /wardrobe/uploads` |
| Stylist's answer | `POST /stylist/chat` → 202 with the stored message (`answering`) | `stylist`, 8, 3 | the conversation; `POST /stylist/messages/{id}/retry` on the last failed message |
| Stylist's choice among the outfits | `POST /outfits/generate` → 200 with the engine's outfits and a `pickId` | `outfit_pick`, 4, 2 | `GET /outfits/picks/{id}` (`pending`, `done`, `none`) |

Home's own request for today's outfit (`automatic: true`, owner decision 2026-12-19)
asks for no choice: it gets the engine's outfits with `pickId` null and takes no unit.

- **Admission does every immediate refusal** (ownership, the switch, the rollout, the
  day's limit, the per-user count at once) and takes the day's unit in the request,
  before the one transaction that stores the work and inserts its job; a failed
  transaction gives the unit back. A job that gives up gives the unit back exactly
  once, in the transaction that ends the work; a done job keeps it. (Since 2026-12-30
  an answer the provider gave and the server refused gives the unit back within a daily
  bound only: `docs/architecture/backend.md`, *Quotas*.)
- **The clients poll with growing waits** while something waits, and stop when it ends
  or the user moves on (the app: `docs/architecture/mobile-app.md`). There is no push
  notification and no streaming.
- **The stylist's choice never reorders the outfits** and never fails the generation: the
  engine's order and explanations are the answer; the chosen outfit is labelled
  "Stilist tanlovi" and its explanation replaced when the stylist wrote one.
- **Guards end work whose job was lost**, so nothing waits for ever: the hourly end of
  analysing uploads, and the stylist's guard (every five minutes) for answers and
  choices left pending.
- **What the provider is asked is kept only while its job runs**; the ended choice is
  cleared a day after its generation (`docs/ai/privacy.md`).

## Consequences

- The answers no longer depend on the provider's time: measured with the same 3 s
  stand-in, the upload went from 3.3 s to 0.23 s, the stylist's message from 3.1 s to
  3 ms and the generation from 3.1 s to 0.1 s (p50; `B12.md` and `B12-2.md`, Results).
- The worker needs the AI keys and settings the API has (deployment notes). It is now on
  the path of every AI feature: a stopped worker leaves uploads analysing, messages
  answering and choices pending until the guards end them, with the unit back.
- No request needs a proxy timeout above the upload's 90 s; the phone keeps a 70 s
  receive timeout for the upload only, for slow connections (`NetworkTimeouts.upload`).
- The contract changed for all three operations, and both clients moved with it (the
  website has no user pages since ADR 0012).
- The development mock makes no stylist's choice (`pickId` null), so the device
  journeys do not see the label; the controller and screen tests do.

## Alternatives considered

- **Jobs behind the same synchronous contract** (the request waits for its own job).
  Rejected in ADR 0011 for the same reason: the waiting stays, with a queue added.
- **Push notifications or server-sent events instead of polling.** Rejected for now:
  a push service, device tokens and their privacy notice for answers that usually arrive
  within seconds while the screen is open (B12 out of scope).
- **Reordering the outfits by the stylist's choice once it arrives.** Rejected by the
  owner (B12-2 Decision 2): outfits moving under the user's finger.
