-- BA2, the buying advisor (docs/plan/BA2.md, owner decisions of
-- 2026-12-24): a purchase check is one photo of a garment the user thinks of
-- buying, its analysis and the corrections the user made. It is never a
-- wardrobe item: the result is worked out from the wardrobe on every read
-- and is not stored. "state" is analysing, ready (the attributes are set),
-- failed (the AI failed after its retries: the user may try again) or
-- rejected (no single garment); "reason" says why a failed or rejected check
-- ended, as an upload's. "chargedDay" is the day of the purchase-check unit
-- the check holds while it is analysing, cleared when the analysis ends.
-- "sample" and "hintName" are what the development mock reads (never used
-- in production: a check is not analysed by the mock there). The attributes
-- and the confidences are an item's, in the same text forms;
-- "correctionLog" is the user's corrections, which become the item's log on
-- "Sotib oldim". "boughtAt" and "addedItemId" mark a check added to the
-- wardrobe: its files are the item's from then on, and deleting the check
-- (by the user or after 7 days) removes the row only; the item may be
-- deleted later ("addedItemId" then becomes NULL, "boughtAt" stays). No
-- price, brand or shop is stored. The row goes with its account; its files
-- are under the user's storage prefix, removed with the account's.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."PurchaseCheck" (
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
    category text,
    subcategory text,
    colors text DEFAULT '[]'::text NOT NULL,
    pattern text,
    material text,
    "sleeveLength" text,
    fit text,
    style text,
    season text DEFAULT '[]'::text NOT NULL,
    gender text,
    formality text,
    confidences text DEFAULT '{}'::text NOT NULL,
    "wasCorrected" boolean DEFAULT false NOT NULL,
    "correctionLog" text DEFAULT '[]'::text NOT NULL,
    "analysisProvider" text,
    "analysisModel" text,
    "analysisVersion" text,
    "analysisRawConfidences" text,
    "analyzedAt" timestamp(3) without time zone,
    "boughtAt" timestamp(3) without time zone,
    "addedItemId" text,
    "createdAt" timestamp(3) without time zone DEFAULT public.atlas_now() NOT NULL,
    "updatedAt" timestamp(3) without time zone DEFAULT public.atlas_now() NOT NULL,
    CONSTRAINT "PurchaseCheck_pkey" PRIMARY KEY (id),
    CONSTRAINT "PurchaseCheck_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT "PurchaseCheck_addedItemId_fkey" FOREIGN KEY ("addedItemId") REFERENCES public."WardrobeItem"(id) ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT "PurchaseCheck_sample_check" CHECK (octet_length(sample) = 3072),
    CONSTRAINT "PurchaseCheck_hintName_check" CHECK (char_length("hintName") <= 255),
    CONSTRAINT "PurchaseCheck_state_check" CHECK (state IN ('analysing', 'ready', 'failed', 'rejected')),
    -- "reason IS NOT NULL" keeps a missing reason from making the check
    -- unknown, which PostgreSQL lets through.
    CONSTRAINT "PurchaseCheck_reason_check" CHECK (
        (state IN ('analysing', 'ready') AND reason IS NULL)
        OR (state = 'failed' AND reason IS NOT NULL AND reason = 'ai_unavailable')
        OR (state = 'rejected' AND reason IS NOT NULL AND reason IN ('multiple_garments', 'no_garment', 'unclear', 'image_rejected'))
    ),
    CONSTRAINT "PurchaseCheck_ready_check" CHECK (state <> 'ready' OR (category IS NOT NULL AND "analyzedAt" IS NOT NULL)),
    CONSTRAINT "PurchaseCheck_charged_check" CHECK ("chargedDay" IS NULL OR state = 'analysing'),
    CONSTRAINT "PurchaseCheck_bought_check" CHECK ("boughtAt" IS NOT NULL OR "addedItemId" IS NULL),
    CONSTRAINT "PurchaseCheck_bought_ready_check" CHECK ("boughtAt" IS NULL OR state = 'ready')
);
CREATE INDEX "PurchaseCheck_userId_createdAt_id_idx" ON public."PurchaseCheck" USING btree ("userId", "createdAt", id);
CREATE INDEX "PurchaseCheck_createdAt_idx" ON public."PurchaseCheck" USING btree ("createdAt");
CREATE INDEX "PurchaseCheck_addedItemId_idx" ON public."PurchaseCheck" USING btree ("addedItemId") WHERE ("addedItemId" IS NOT NULL);

-- +goose Down
-- Drops every purchase check (the files of those not added are left to the
-- sweep): never run in production without a fresh backup and the owner's
-- approval (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP TABLE public."PurchaseCheck";
