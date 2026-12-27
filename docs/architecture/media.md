# Media (wardrobe images)

Code (Go, `apps/api`): `internal/storage` (the local and R2 drivers, key rules),
`internal/imaging` (decoding, orientation, variants), `internal/media` (signed URLs),
`internal/wardrobe` (`upload.go` upload, `sweep.go` sweep),
`internal/idempotency`, and the routes in `internal/httpapi` (`server_upload.go`,
`server_media.go`). The TypeScript implementation (`apps/web/src/lib/storage/`,
`src/server/idempotency.ts`, `src/server/media/maintenance.ts`) was removed in B7.6
(git history at e57764f).

## Upload contract — `POST /api/v1/wardrobe/items` (multipart)

- `file`: JPEG, PNG or WebP (declared type and decoded content both checked);
  ≤ 8 MB; request ≤ 10 MB with `Content-Length`; ≤ 40 MP, and ≤ 450 MB of memory
  by the header's estimate (ADR 0009, 2026-12-27).
- Dimensions after EXIF orientation: shortest side ≥ 256 px, every side ≤ 8000 px.
- Errors: 415 `UNSUPPORTED_IMAGE_FORMAT` (HEIC/HEIF/AVIF — detected by
  content even when mislabelled — GIF, wrong declared type), 422
  `IMAGE_DIMENSIONS`, 422 `INVALID_IMAGE` (corrupt bytes), 413
  `PAYLOAD_TOO_LARGE`. Clients convert HEIC to JPEG (mobile: longest side
  ≈ 2048 px, quality ≈ 85) — there is no server-side HEIC support.

## Variants

| Variant | Key | Format | Served |
|---|---|---|---|
| master | `users/<owner>/<uuid>.<jpg/png/webp>` | full resolution, orientation applied, EXIF/GPS/XMP stripped; JPEG q92 or PNG; a WebP becomes one of them (before 2026-12-27: lossless WebP) | never (AI pipeline, re-derivation) |
| display | `…/<uuid>_display.webp` | longest side ≤ 1600 px, WebP q82 | `url` |
| thumb | `…/<uuid>_thumb.webp` | longest side ≤ 400 px, WebP q75 (Phase 2 `_thumb.jpg` still read) | `thumbnailUrl` |

`WardrobeImage` also records `mimeType`, `bytes` and `sha256` of the upload.
Images uploaded before variants existed have no `displayKey` and are served
from the master (the TypeScript backfill, `scripts/backfill-display-variants.ts`,
went in B7.6).
Deleting an item deletes all variants; deleting an account deletes the owner
directory. A failed upload removes whatever it wrote.

## Image object in responses

`{ id, url, thumbnailUrl, urlExpiresAt, isPrimary, width, height }` — URLs are
HMAC-signed and expire (`MEDIA_URL_TTL_SECONDS`, default 1 h); they differ on
every response, so clients cache by `id` + variant. With `PUBLIC_BASE_URL`
set they are absolute and built only from that setting (never from the Host
header); otherwise relative.

## Idempotency-Key

Optional header on the upload (8–128 chars `[A-Za-z0-9_-]`), per user, 24 h:

| Situation | Response |
|---|---|
| first request | processed normally |
| same key + same payload (file bytes, filename, form fields), completed | 202 with the original upload as it is now (analysing, failed, rejected or done; B12), `Idempotent-Replayed: true` |
| same key, different payload | 409 `IDEMPOTENCY_KEY_MISMATCH` |
| same key, still processing | 409 `IDEMPOTENCY_IN_PROGRESS`, `Retry-After: 5` |
| earlier attempt failed | key released — the retry is processed |
| claim older than 5 min (crashed request) | taken over; the original request can no longer complete (its transaction rolls back) |
| original upload (or the item it became) deleted meanwhile | 404 |

## Sweep

The Go worker sweeps stored files hourly and once at every start
(`internal/wardrobe/sweep.go`, `internal/jobs`): it deletes files no image row
references, keeps recent ones (an upload writes files before its row commits) and never
deletes a file name it does not recognise. The TypeScript scripts (`storage-sweep.ts`,
`backfill-display-variants.ts`) went with the Next.js server in B7.6 (git history at
e57764f); every image the Go server stores has its display variant.
