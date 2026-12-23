-- R4, the AI content reports (Shikoyatlar; docs/plan/R4.md, owner decisions
-- of 2026-12-23):
-- * "Outfit"."stylistSource" and "stylistSourceId": the mark the server sets
--   at save time when a saved outfit's explanation is the stylist's own
--   text, with the answer (stylist_answer, the message's id) or the choice
--   (outfit_choice, the pickId) it came from. Never taken from the app; an
--   explanation cannot change after it is saved, so the mark stays true.
-- * "AiReport": a user's report of one AI text. It names the reported
--   object ("kind", "objectId") and the text it is ("subjectKind",
--   "subjectId", and for a colour profile the analysis's time
--   "subjectAt"): a saved outfit's text is the answer's or the choice's it
--   came from, so one user reports one text once (the unique index).
--   "content" is the copy of what was reported, read by the server (the
--   admin's view outlives the outfit, the colour profile and the choice's
--   day); "note" is the user's optional note. A report goes with its
--   account; a reviewed one a year after its review (the maintenance).
--   Times are on the database clock (atlas_now(), UTC).
--
-- Outfits saved from a stylist answer before this migration are marked:
-- the answer names the outfit (its metadata's savedOutfitId), and the
-- outfit's explanation is the answer's text, whole or cut where the save
-- cut it (at 2000 UTF-16 units, whole characters). Outfits saved with a
-- choice's text cannot be proven and stay unmarked.
--
-- "Outfit" is locked (ACCESS EXCLUSIVE, from its ALTER to the commit)
-- while the check reads the table and the backfill runs: fast at today's
-- data size, and accepted. The lock timeout makes the migration fail
-- rather than queue saves behind a long transaction.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."Outfit"
    ADD COLUMN "stylistSource" text,
    ADD COLUMN "stylistSourceId" text;
ALTER TABLE public."Outfit"
    ADD CONSTRAINT "Outfit_stylistSource_check" CHECK (
        ("stylistSource" IS NULL AND "stylistSourceId" IS NULL)
        OR ("stylistSource" IS NOT NULL AND "stylistSource" IN ('stylist_answer', 'outfit_choice')
            AND "stylistSourceId" IS NOT NULL AND char_length("stylistSourceId") BETWEEN 1 AND 64));

UPDATE public."Outfit" o
   SET "stylistSource" = 'stylist_answer', "stylistSourceId" = m.id
  FROM public."AiMessage" m
  JOIN public."AiConversation" c ON c.id = m."conversationId"
 WHERE m.role = 'assistant' AND c."userId" = o."userId"
   AND (CASE WHEN m."metadataJson" IS JSON OBJECT THEN m."metadataJson"::jsonb ->> 'savedOutfitId' END) = o.id
   AND o.explanation IS NOT NULL AND starts_with(m.content, o.explanation)
   AND (o.explanation = m.content
        -- The UTF-16 length: a character past U+FFFF is two units.
        OR (char_length(o.explanation)
              + char_length(regexp_replace(o.explanation, '[^\U00010000-\U0010FFFF]', '', 'g')) <= 2000
            AND char_length(substr(m.content, 1, char_length(o.explanation) + 1))
              + char_length(regexp_replace(substr(m.content, 1, char_length(o.explanation) + 1), '[^\U00010000-\U0010FFFF]', '', 'g')) > 2000));

CREATE TABLE public."AiReport" (
    id text NOT NULL,
    "userId" text NOT NULL,
    kind text NOT NULL,
    "objectId" text NOT NULL,
    "subjectKind" text NOT NULL,
    "subjectId" text NOT NULL,
    "subjectAt" timestamp(3) without time zone,
    reason text NOT NULL,
    note text,
    content jsonb NOT NULL,
    "createdAt" timestamp with time zone NOT NULL,
    "reviewedAt" timestamp with time zone,
    "reviewedBy" text,
    CONSTRAINT "AiReport_pkey" PRIMARY KEY (id),
    CONSTRAINT "AiReport_kind_check" CHECK (
        (kind = 'stylist_answer' AND "subjectKind" = 'stylist_answer')
        OR (kind = 'outfit_choice' AND "subjectKind" = 'outfit_choice')
        OR (kind = 'saved_outfit' AND "subjectKind" IN ('stylist_answer', 'outfit_choice'))
        OR (kind = 'color_profile' AND "subjectKind" = 'color_profile')),
    CONSTRAINT "AiReport_subjectAt_check" CHECK (("subjectKind" = 'color_profile') = ("subjectAt" IS NOT NULL)),
    CONSTRAINT "AiReport_ids_check" CHECK (char_length("objectId") BETWEEN 1 AND 64 AND char_length("subjectId") BETWEEN 1 AND 64),
    CONSTRAINT "AiReport_reason_check" CHECK (reason IN ('offensive', 'dangerous', 'wrong', 'other')),
    CONSTRAINT "AiReport_note_check" CHECK (note IS NULL OR char_length(note) BETWEEN 1 AND 500),
    CONSTRAINT "AiReport_content_check" CHECK (jsonb_typeof(content) = 'object' AND content ->> 'kind' = kind),
    CONSTRAINT "AiReport_review_check" CHECK ("reviewedAt" IS NOT NULL OR "reviewedBy" IS NULL),
    CONSTRAINT "AiReport_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT "AiReport_reviewedBy_fkey" FOREIGN KEY ("reviewedBy") REFERENCES public."AdminUser"(id) ON UPDATE CASCADE ON DELETE SET NULL
);
CREATE UNIQUE INDEX "AiReport_subject_key" ON public."AiReport" USING btree ("userId", "subjectKind", "subjectId", "subjectAt") NULLS NOT DISTINCT;
CREATE INDEX "AiReport_userId_createdAt_idx" ON public."AiReport" USING btree ("userId", "createdAt");
CREATE INDEX "AiReport_createdAt_id_idx" ON public."AiReport" USING btree ("createdAt" DESC, id DESC);
-- The admin list's default, the open reports, newest first.
CREATE INDEX "AiReport_open_createdAt_id_idx" ON public."AiReport" USING btree ("createdAt" DESC, id DESC) WHERE ("reviewedAt" IS NULL);
CREATE INDEX "AiReport_reviewedAt_idx" ON public."AiReport" USING btree ("reviewedAt") WHERE ("reviewedAt" IS NOT NULL);

-- +goose Down
-- Drops every report and the outfits' stylist marks: never run in
-- production without a fresh backup and the owner's approval (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP TABLE public."AiReport";
ALTER TABLE public."Outfit" DROP CONSTRAINT "Outfit_stylistSource_check";
ALTER TABLE public."Outfit" DROP COLUMN "stylistSourceId";
ALTER TABLE public."Outfit" DROP COLUMN "stylistSource";
