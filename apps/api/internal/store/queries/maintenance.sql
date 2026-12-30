-- name: LockDeadFamilies :exec
-- Families revoked, or past their absolute limit, for more than 30 days,
-- locked in id order BEFORE any session row: the session protocol locks a
-- family first, then its sessions (docs/architecture/sessions.md), so the
-- cleanup never holds a session while waiting for its family.
SELECT "id" FROM "SessionFamily"
 WHERE "revokedAt" < atlas_now() - interval '30 days'
    OR "absoluteExpiresAt" < atlas_now() - interval '30 days'
 ORDER BY "id"
   FOR UPDATE;

-- name: ClearStaleSuccessorCiphertexts :execrows
-- A ciphertext only serves a replay within 60 s of its rotation.
--
-- These rows belong to live families too, whose family lock the cleanup does
-- not hold. SKIP LOCKED: a row someone holds (a refresh or a revocation of
-- that family, which clears its ciphertexts itself) is left to them or to
-- the next run, so the cleanup never waits for a session row while it holds
-- another one.
UPDATE "Session" SET "successorTokenEnc" = NULL
 WHERE "id" IN (
   SELECT "id" FROM "Session"
    WHERE "successorTokenEnc" IS NOT NULL
      AND "rotatedAt" < atlas_now() - interval '60 seconds'
    ORDER BY "id"
      FOR UPDATE SKIP LOCKED);

-- name: DeleteOldRotatedSessions :execrows
-- Rotated rows (never a live tail) rotated more than 30 days ago, of families
-- that are not themselves deleted below. SKIP LOCKED for the same reason.
DELETE FROM "Session"
 WHERE "id" IN (
   SELECT "id" FROM "Session"
    WHERE "replacedById" IS NOT NULL
      AND "revokedAt" < atlas_now() - interval '30 days'
      AND "familyId" NOT IN (
        SELECT "id" FROM "SessionFamily"
         WHERE "revokedAt" < atlas_now() - interval '30 days'
            OR "absoluteExpiresAt" < atlas_now() - interval '30 days')
    ORDER BY "id"
      FOR UPDATE SKIP LOCKED);

-- name: CountSessionsOfDeadFamilies :one
SELECT count(*) FROM "Session"
 WHERE "familyId" IN (
   SELECT "id" FROM "SessionFamily"
    WHERE "revokedAt" < atlas_now() - interval '30 days'
       OR "absoluteExpiresAt" < atlas_now() - interval '30 days');

-- name: DeleteDeadFamilies :execrows
-- Families revoked, or past their absolute limit, for more than 30 days;
-- their sessions go with them (ON DELETE CASCADE).
DELETE FROM "SessionFamily"
 WHERE "revokedAt" < atlas_now() - interval '30 days'
    OR "absoluteExpiresAt" < atlas_now() - interval '30 days';

-- name: DeleteExpiredResetTokens :execrows
DELETE FROM "PasswordResetToken" WHERE "expiresAt" <= atlas_now();

-- name: DeleteOldPhoneCodes :execrows
-- SMS codes (B9) a day after they expired: kept that long for abuse
-- investigation (the address they were asked from), then removed.
DELETE FROM "PhoneCode" WHERE "expiresAt" <= atlas_now() - interval '1 day';

-- name: DeleteOldEmailCodes :execrows
-- E-mail codes (B9) a day after they expired, as the SMS codes.
DELETE FROM "EmailCode" WHERE "expiresAt" <= atlas_now() - interval '1 day';

-- name: DeleteExpiredMethodProofs :execrows
-- The codes that prove a way to sign in (AP), an hour after they expired: the
-- row of one still to be mailed counts as expired. One in use is skipped. No
-- index: the table holds about an hour of them.
DELETE FROM "MethodProof" WHERE id IN (
    SELECT id FROM "MethodProof" WHERE "expiresAt" <= atlas_now() - interval '1 hour' FOR UPDATE SKIP LOCKED);

-- name: DeleteUnsentAccountMails :execrows
-- The mails about a change of an account (AP) that could not be sent in a
-- day: their job has given up by then. No index, as above.
DELETE FROM "AccountMail" WHERE "createdAt" <= atlas_now() - interval '1 day';

-- name: DeleteExpiredIdempotencyKeys :execrows
DELETE FROM "IdempotencyKey" WHERE "expiresAt" <= atlas_now();

-- name: DeleteExpiredWeatherCache :execrows
DELETE FROM "WeatherCache" WHERE "expiresAt" <= atlas_now();

-- name: DeleteOldActiveDays :execrows
-- Active days are kept 62 Tashkent days, today included: enough for the
-- dashboard's 30 kun and the 30 days before it.
DELETE FROM "UserActiveDay" WHERE "day" < (atlas_now() + interval '5 hours')::date - 61;

-- name: DeleteOldAdminAuditEntries :execrows
-- The admin audit log is kept 2 years (owner decision D4, docs/plan/B8.md).
-- Entries are only ever added, so nothing else holds these rows. The cutoff
-- is worked out on the UTC clock and converted explicitly (atlas_now() is a
-- UTC timestamp without a zone): the connection's time zone never moves it.
DELETE FROM "AdminAuditLog" WHERE at < (atlas_now() - interval '2 years') AT TIME ZONE 'UTC';

-- name: DeleteOldAICalls :execrows
-- AI call records are kept 13 months (docs/plan/B8.md): a year of the AI
-- centre's figures and the month before it. Only ever added, as the audit log.
DELETE FROM "AiCall" WHERE at < (atlas_now() - interval '13 months') AT TIME ZONE 'UTC';

-- name: DeleteOldClientErrors :execrows
-- Stored client error reports are kept 90 days (docs/plan/P1-admin-insights.md,
-- owner decision of 2026-12-06).
DELETE FROM "ClientError" WHERE at < (atlas_now() - interval '90 days') AT TIME ZONE 'UTC';

-- name: DeleteOldAiReports :execrows
-- AI content reports a year after their review (docs/plan/R4.md, the
-- default the privacy policy states); open reports stay until reviewed, and
-- every report goes with its account.
DELETE FROM "AiReport" WHERE "reviewedAt" < (atlas_now() - interval '1 year') AT TIME ZONE 'UTC';

-- name: DeleteExpiredTelegramSignIns :execrows
-- Attempts to sign in through the bot that were left to expire (TG2): the
-- number shared and the Telegram id go with them. One in use is skipped. No
-- index: the table holds about an hour of attempts.
DELETE FROM "TelegramSignIn" WHERE id IN (
    SELECT id FROM "TelegramSignIn" WHERE coalesce("provenUntil", "codeExpiresAt", "openUntil") <= atlas_now()
     FOR UPDATE SKIP LOCKED);

-- name: DeleteExpiredTelegramLinks :execrows
-- Attempts to link a Telegram account in the profile, once they expired
-- (TG3). One in use is skipped. No index: the table holds about an hour of
-- attempts.
DELETE FROM "TelegramLink" WHERE "userId" IN (
    SELECT "userId" FROM "TelegramLink" WHERE coalesce("codeExpiresAt", "openUntil") <= atlas_now()
     FOR UPDATE SKIP LOCKED);

-- name: DeleteOldTelegramNotices :execrows
-- The bot's messages a week after they ended (TG3): by then nothing they
-- were about can come up again.
DELETE FROM "TelegramNotice" WHERE id IN (
    SELECT id FROM "TelegramNotice" WHERE "endedAt" < atlas_now() - interval '7 days'
     FOR UPDATE SKIP LOCKED);

-- name: DeleteOldTelegramUpdates :execrows
-- The numbers of the updates of the Telegram bot after two days: Telegram
-- keeps an update it could not deliver for one, so none comes again later.
DELETE FROM "TelegramUpdate" WHERE "receivedAt" < atlas_now() - interval '2 days';

-- name: DeleteEndedAdminSessions :execrows
-- Admin sessions 30 days after they ended: revoked, or expired, whichever
-- came first (LEAST skips a NULL revocation; "sign out everywhere" also
-- revokes sessions that had already expired). A session that ended by being
-- idle counts from its expiry, at most 11.5 hours later. SKIP LOCKED: a
-- session a sign-in step or a revocation holds is left to the next run, so
-- the cleanup never waits for a row while it holds another.
DELETE FROM "AdminSession"
 WHERE id IN (
   SELECT id FROM "AdminSession"
    WHERE LEAST("revokedAt", "expiresAt") < (atlas_now() - interval '30 days') AT TIME ZONE 'UTC'
    ORDER BY id
      FOR UPDATE SKIP LOCKED);

-- name: DeleteExpiredRateLimitBuckets :execrows
-- Windows that have ended. SKIP LOCKED: a bucket an attempt is using right
-- now is left to the next run, so the cleanup never waits for a row while it
-- holds another (an attempt locks several buckets, in key order).
DELETE FROM "RateLimitBucket"
 WHERE "key" IN (
   SELECT "key" FROM "RateLimitBucket"
    WHERE "resetAt" <= atlas_now()
    ORDER BY "key"
      FOR UPDATE SKIP LOCKED);

-- name: ClearOldOutfitPicks :execrows
-- The stylist's choice among a generation's outfits (B12 part 2) is read for
-- a day: from records older than that, the ended choice is cleared (its id,
-- state, reason, the chosen outfit and the stylist's explanation), so the
-- record again holds no text (docs/ai/privacy.md). A choice still pending is
-- the guard's to end (internal/outfits EndAbandonedPicks), not cleared here.
UPDATE "OutfitGeneration"
   SET "pickId" = NULL, "pickState" = NULL, "pickReason" = NULL, "pickTempId" = NULL, "pickExplanation" = NULL
 WHERE "pickState" IN ('done', 'none') AND "at" < (atlas_now() - interval '1 day') AT TIME ZONE 'UTC';
