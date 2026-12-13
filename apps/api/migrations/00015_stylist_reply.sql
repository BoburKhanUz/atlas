-- B12 part 2, the stylist's answer in the worker (docs/plan/B12-2.md; owner
-- decisions of 2026-12-13): a user's message is stored when it is sent and
-- its answer is prepared by a job. "replyState" is the answer's state, on a
-- user's message only: answering (its job prepares it), answered, or failed
-- (the AI failed after the job's attempts, or the stylist was switched off:
-- the user may try again while it is the conversation's last message).
-- "replyReason" says why an answer failed. "chargedDay" is the day of the
-- stylist quota unit an answering message holds (null for the development
-- mock), cleared when the answer ends: used by an answer, given back by a
-- failure. "askedAt" is when the message was sent or last retried (the end
-- of answers whose job is gone reads it). The messages stored before this
-- migration were all answered in their request.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."AiMessage"
    ADD COLUMN "replyState" text,
    ADD COLUMN "replyReason" text,
    ADD COLUMN "chargedDay" date,
    ADD COLUMN "askedAt" timestamp(3) without time zone;
UPDATE public."AiMessage" SET "replyState" = 'answered' WHERE role = 'user';
-- "IS NOT NULL" keeps a missing value from making a check unknown, which
-- PostgreSQL lets through.
ALTER TABLE public."AiMessage"
    ADD CONSTRAINT "AiMessage_replyState_check" CHECK (
        (role = 'user' AND "replyState" IS NOT NULL AND (
            ("replyState" = 'answering' AND "replyReason" IS NULL AND "askedAt" IS NOT NULL)
            OR ("replyState" = 'answered' AND "replyReason" IS NULL AND "chargedDay" IS NULL)
            OR ("replyState" = 'failed' AND "replyReason" IS NOT NULL
                AND "replyReason" IN ('ai_unavailable', 'stylist_disabled') AND "chargedDay" IS NULL)))
        OR (role <> 'user' AND "replyState" IS NULL AND "replyReason" IS NULL AND "chargedDay" IS NULL AND "askedAt" IS NULL)
    );
CREATE INDEX "AiMessage_answering_askedAt_idx" ON public."AiMessage" USING btree ("askedAt") WHERE ("replyState" = 'answering');

-- +goose Down
-- Forgets every answer's state (a message still answering then looks like an
-- old one without its answer): never run in production without a fresh
-- backup and the owner's approval (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP INDEX public."AiMessage_answering_askedAt_idx";
ALTER TABLE public."AiMessage"
    DROP CONSTRAINT "AiMessage_replyState_check",
    DROP COLUMN "askedAt",
    DROP COLUMN "chargedDay",
    DROP COLUMN "replyReason",
    DROP COLUMN "replyState";
