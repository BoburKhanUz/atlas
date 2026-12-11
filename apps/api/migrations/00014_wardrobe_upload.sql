-- B12 part 1, the upload's analysis in the worker (docs/plan/B12.md; owner
-- decisions of 2026-12-11): an accepted upload is kept here, with its stored
-- pictures, until its analysis is done; then it becomes the wardrobe item
-- with the same id and its row goes. "state" is analysing, failed (the AI
-- failed after its retries: the user may try again) or rejected (no single
-- garment: the app shows a notice and removes it). "reason" says why a
-- failed or rejected upload ended. "chargedDay" is the day of the AI quota
-- unit the upload holds, cleared when the unit is given back. "sample" (the
-- picture's middle square at 32x32, RGB) and "hintName" (the file's name, at
-- most 255 characters) are what the development mock reads when the analysis
-- runs without a provider; the photo as sent is never kept. The row goes with
-- its account.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."WardrobeUpload" (
    id text NOT NULL,
    "userId" text NOT NULL,
    state text NOT NULL,
    reason text,
    "storageKey" text NOT NULL,
    "displayKey" text NOT NULL,
    "thumbnailKey" text NOT NULL,
    width integer NOT NULL,
    height integer NOT NULL,
    "mimeType" text NOT NULL,
    bytes integer NOT NULL,
    sha256 text NOT NULL,
    sample bytea NOT NULL,
    "hintName" text NOT NULL,
    "chargedDay" date,
    "createdAt" timestamp(3) without time zone DEFAULT public.atlas_now() NOT NULL,
    "updatedAt" timestamp(3) without time zone DEFAULT public.atlas_now() NOT NULL,
    CONSTRAINT "WardrobeUpload_pkey" PRIMARY KEY (id),
    CONSTRAINT "WardrobeUpload_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT "WardrobeUpload_sample_check" CHECK (octet_length(sample) = 3072),
    CONSTRAINT "WardrobeUpload_hintName_check" CHECK (char_length("hintName") <= 255),
    CONSTRAINT "WardrobeUpload_state_check" CHECK (state IN ('analysing', 'failed', 'rejected')),
    -- "reason IS NOT NULL" keeps a missing reason from making the check
    -- unknown, which PostgreSQL lets through.
    CONSTRAINT "WardrobeUpload_reason_check" CHECK (
        (state = 'analysing' AND reason IS NULL)
        OR (state = 'failed' AND reason IS NOT NULL AND reason = 'ai_unavailable')
        OR (state = 'rejected' AND reason IS NOT NULL AND reason IN ('multiple_garments', 'no_garment', 'unclear', 'image_rejected'))
    )
);
CREATE INDEX "WardrobeUpload_userId_createdAt_id_idx" ON public."WardrobeUpload" USING btree ("userId", "createdAt", id);
CREATE INDEX "WardrobeUpload_rejected_updatedAt_idx" ON public."WardrobeUpload" USING btree ("updatedAt") WHERE (state = 'rejected');

-- +goose Down
-- Drops every upload still being analysed or waiting for its user (their
-- files are left to the sweep): never run in production without a fresh
-- backup and the owner's approval (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP TABLE public."WardrobeUpload";
