# P1: Admin insights (analytics, AI quality, client errors)

Started at `b9bdec9` (2026-12-06). Owner decisions, 2026-12-06: start P1 and finish it in
one go; client error reports are kept 90 days. Recorded defaults:
- Activity days stay at 62 days. The privacy policy already promises that.
- P1.4, the feature switches, was first held back (a switch nothing reads would be dead
  code), then decided by the owner on 2026-12-07 (relayed by the mobile session, which
  builds the app's part): see "P1.4 Funksiyalar" below. Started at `43465b3`.

## Goal

The admin panel answers three questions without a database console:
- How many people use Lookly, and do they come back?
- How good are the AI calls?
- Which errors do the apps hit?

## Behaviour

### P1.1 Analitika (GET /api/admin/v1/analytics, any admin)

Fixed windows of Tashkent days, today included, computed on request in one read-only snapshot.
Counts and shares only: no user, no text.

- **Active users.** Distinct users with an active day in the window:
  - today;
  - the last 7 days;
  - the last 30 days.

  `stickiness` is the average daily active users over the last 30 days divided by the
  30-day count. It is null when the 30-day count is 0. Today counts as one of the 30
  days, so early in the day the figure reads a little low. "Active" means what it means on
  the dashboard: a sign-in or a session refresh that day (`UserActiveDay`).
- **Series.** For each of the last 30 days: active users and new accounts.
- **Retention.** Eight weekly sign-up cohorts. The newest cohort is the 7 days ending
  yesterday. For each cohort:
  - its size;
  - the users active exactly 1, 7 and 30 days after their sign-up day.

  A day-N figure is null until day N has ended for every member: the cohort's last
  sign-up day + N must be yesterday or earlier. Active days are kept 62 days, and the
  oldest cohort starts 56 days ago, so no measurable day has been pruned yet.
- **Clients.** Users who signed in or refreshed in the last 30 days, through the web and
  through the mobile app: a user who used both counts in both. The source is a session
  created in the window and its family's `clientType`. Android and iOS are not split:
  the app does not send `X-Lookly-Platform` yet (P0.5), and nothing stores it.
- **Funnel.** The accounts created in the last 30 days, and how many of them have:
  - a profile;
  - at least one wardrobe item;
  - at least one outfit generation;
  - at least one outfit saved now (one saved and later removed does not count);
  - at least one message to the stylist.

  Each step is counted by itself, as a share of the accounts; the steps are not
  required in order.

### P1.2 AI sifati (two new fields in GET /api/admin/v1/ai)

- `latency`: for each part, over the period's successful calls (outcome ok): the median
  and the 95th percentile of `latencyMs`, and the number of calls. A part with no
  successful call shows nulls.
- `errorCodes`: the period's failed calls grouped by part, outcome and error code
  (missing: `unknown`), most frequent first, at most 10 rows. A failure means what
  it means everywhere else: outcome not ok, except `cancelled` and a colour analysis's
  `invalid_request` or `error`.

### P1.3 Xatoliklar (stored reports; GET /api/admin/v1/client-errors, any admin)

- `POST /api/v1/client-errors` keeps logging every report, and now also stores it in a
  new `ClientError` table. What is stored:
  - the time received;
  - platform, kind, fatal;
  - app version and OS version;
  - the scrubbed error type and message;
  - the normalised route;
  - the time it occurred.

  The stack is not stored (least data); it stays in the log line. There is no user or
  session link: the route is public.
- A storing failure is logged and the request still answers 200 (`{"ok": true}`),
  because the log line was written.
- The hourly cleanup deletes reports older than 90 days.
- The admin page, for a period (today, 7d, 30d):
  - the reports against the period before it, of the same length so far;
  - the fatal reports;
  - reports per platform;
  - the 10 most frequent app versions;
  - an hourly (today) or daily series;
  - the 20 most frequent error groups. A group is platform, kind, error type and the
    first 200 characters of the message. For each group: its count, fatal count, and the
    time and app version of its last report received.

### P1.4 Funksiyalar (the feature switches; owner decisions of 2026-12-07)

- **The switches.** Four switches in Tizim sozlamalari, the same for Android, iOS and the
  website. Each is on unless turned off; the stored keys are `features.stylist`,
  `features.colorProfile`, `features.visionAi` and `features.outfitAi`.
  - Saved with `PUT /api/admin/v1/settings/features`, by a Super Admin only, and audited
    like every setting.
  - Turning one off asks first and says what users lose.
  - Every server picks up a change within 15 seconds: the policy cache, refreshed at
    once after a save. A server that has not read the policy since it started counts
    every switch as on (fail-open); after that, a failed read keeps the last policy
    read, so a switch that is off stays off.
- **Stilist suhbati.** When off, `POST /api/v1/stylist/chat` is refused with 503
  `FEATURE_DISABLED` ("Bu bo‘lim vaqtincha ishlamayapti."), before anything is claimed
  or stored. Past conversations stay readable.
- **Rang profili.** Changed 2026-12-28 (`docs/plan/CP-color-profile.md`): off unless
  stored as on *and* allowed by the server's `LOOKLY_COLOR_PROFILE_ENABLED`; not
  fail-open. When off, the analysis and the read are refused the same way and nothing
  uses a saved profile; it can still be deleted.
- **Kiyim tahlilida AI.** When off, clothing is still added and analysed without AI (the
  mock analysis, as with the server's own `AI_VISION_ENABLED` off). The monitoring
  records the reason `admin_disabled`.
- **Obraz izohlarida AI.** When off, outfits keep the engine's order and explanation (as
  with `AI_OUTFIT_AI_ENABLED` off). The monitoring records the reason `admin_disabled`.
- **The AI needs both switches.** The AI runs only when the server's own switch and the
  panel's switch are both on. The panel shows the server's switches, read only.
- **What the app reads.** `GET /api/v1/app/version` gains `features: {stylist,
  colorProfile}` (absent from older servers, which means on for the stylist and, since
  2026-12-28, off for the colour profile). The app shows a section
  that is off in place, with the message above and its action disabled. The app's part
  is the mobile session's.

### Menu

Analitika comes right after Boshqaruv paneli; Xatoliklar right after AI markazi. Both are
shown to both roles.

## Out of scope

- Splitting by Android and iOS. That waits for P0.5, when the app sends its platform.
- CSV export and per-user drill-down.
- Alerts.
- Push notifications and support requests (P2).

## Tests (seams)

- **Go integration** (`apps/api/internal/httpapi`):
  - each answer from seeded rows on a fixed database clock;
  - cohort nulls;
  - the funnel;
  - the clients split;
  - latency percentiles;
  - the error-code rows and the failure rule;
  - client error storage, scrubbed text and no stack;
  - the 90-day cleanup;
  - the limits: 20 groups, 10 app versions, 10 error codes, the message cut at 200;
  - roles: both roles may read; signed out gets 401;
  - the admin privacy scanner, which covers new admin GETs automatically.
- **Contract tests**: the new schemas.
- **P1.4**: Go unit tests for the switches' keys and fail-open (`appsettings`,
  `apppolicy`), the analyzer's and the ranker's non-AI path, and the version check's
  `features`; Go integration tests for the save, the audit, the roles, the refusals and
  the reads that stay allowed; Playwright `admin-features.spec.ts`.
- **Playwright**: the Analitika and Xatoliklar pages and the AI quality card render the
  answers and pass the contract check, including at phone width.
- **Web unit**: the error-code label for `unknown`. The pages reuse the existing
  formatting helpers, so no new helper needed its own test.

## State

P1.1–P1.3 built and tested (2026-12-06). The generated Dart client was regenerated by
the mobile session for the new text of `POST /api/v1/client-errors`, and applied with
the owner's approval. The privacy policy draft names the stored reports (version
`2026-12-06.1-draft`; `MinConsentVersion` unchanged, so nobody is asked to accept
again). P1.4 (feature switches): server, panel and contract built 2026-12-07; the app's
part is built by the mobile session on the same contract. Production does not exist
yet.
