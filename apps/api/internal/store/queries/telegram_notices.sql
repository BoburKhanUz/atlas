-- The bot's messages to the linked users (docs/plan/TG-telegram-bot.md, "TG3
-- design"; migration 00029): what is due is found in the rows that already
-- exist, kept once per user and key, then sent (internal/notices). Nothing
-- is looked for of a Telegram account the bot cannot write to.

-- name: AddLinkedNotice :exec
-- A word to the Telegram account that was just linked.
INSERT INTO "TelegramNotice" ("userId", kind, key, "expiresAt")
VALUES (sqlc.arg(user_id), 'linked', sqlc.arg(key), atlas_now() + interval '1 hour');

-- name: AddUnlinkedNotice :exec
-- A word to the Telegram account that just lost the link made at linked_at.
INSERT INTO "TelegramNotice" ("userId", kind, key, "telegramId", "expiresAt")
VALUES (sqlc.arg(user_id), 'unlinked', 'unlinked:' || (extract(epoch FROM sqlc.arg(linked_at)::timestamp) * 1000)::bigint,
        sqlc.arg(telegram_id)::bigint, atlas_now() + interval '1 hour')
ON CONFLICT ("userId", key) DO NOTHING;

-- name: AddEmailNotice :exec
-- A word to the linked Telegram account that the account has a first address
-- (kind email_added) or another one (email_changed) now, whatever becomes of
-- the link. The caller holds the user's row.
INSERT INTO "TelegramNotice" ("userId", kind, key, "telegramId", "expiresAt")
SELECT t."userId", sqlc.arg(kind), 'email-changed:' || (extract(epoch FROM atlas_now()) * 1000)::bigint, t."telegramId", atlas_now() + interval '1 hour'
  FROM "TelegramAccount" t WHERE t."userId" = sqlc.arg(user_id) AND t."blockedAt" IS NULL
ON CONFLICT ("userId", key) DO NOTHING;

-- name: KeepSignInNotices :exec
-- The sign-ins the Telegram account was not told of yet go to it whatever
-- becomes of its link and of its switch: who signed in may be who changes
-- them. The caller holds the user's row.
INSERT INTO "TelegramNotice" ("userId", kind, key, data, "telegramId", "expiresAt")
SELECT f."userId", 'sign_in', 'sign-in:' || f.id, jsonb_build_object('at', f."createdAt"), sqlc.arg(telegram_id)::bigint, f."createdAt" + interval '1 hour'
  FROM "SessionFamily" f
 WHERE f."userId" = sqlc.arg(user_id)::text AND f."createdAt" > atlas_now() - interval '1 hour' AND f."createdAt" > sqlc.arg(linked_at)::timestamp
ON CONFLICT ("userId", key) DO UPDATE SET "telegramId" = EXCLUDED."telegramId"
 WHERE "TelegramNotice".state = 'waiting' AND "TelegramNotice"."telegramId" IS NULL;

-- name: TryTelegramNoticesLock :one
-- One run at a time in the whole system, so the pace is one. The session's
-- lock: the caller keeps the connection, and lets go with the next query.
SELECT pg_try_advisory_lock(hashtextextended('lookly:telegram-notices', 0));

-- name: ReleaseTelegramNoticesLock :exec
SELECT pg_advisory_unlock(hashtextextended('lookly:telegram-notices', 0));

-- name: EndTelegramNotices :one
-- What came too late is dropped. A message whose worker went away while it
-- was sent may have arrived: it is not sent again.
WITH ended AS (
    UPDATE "TelegramNotice" SET state = CASE state WHEN 'waiting' THEN 'dropped' ELSE 'unsure' END, "endedAt" = atlas_now(), "telegramId" = NULL
     WHERE (state = 'waiting' AND "expiresAt" <= atlas_now()) OR (state = 'sending' AND "dueAt" <= atlas_now() - interval '2 minutes')
    RETURNING state)
SELECT count(*) FILTER (WHERE state = 'dropped') AS dropped, count(*) FILTER (WHERE state = 'unsure') AS unsure FROM ended;

-- name: CollectSignInNotices :execrows
-- The sessions that began after the link was made: the one the link was
-- made with is not news. An account that is being changed is left for the
-- next minute: the change may write the same messages (KeepSignInNotices),
-- and the two would wait for each other.
INSERT INTO "TelegramNotice" ("userId", kind, key, data, "expiresAt")
SELECT f."userId", 'sign_in', 'sign-in:' || f.id, jsonb_build_object('at', f."createdAt"), f."createdAt" + interval '1 hour'
  FROM "SessionFamily" f JOIN "TelegramAccount" t ON t."userId" = f."userId" JOIN "User" u ON u.id = f."userId"
 WHERE f."createdAt" > atlas_now() - interval '1 hour' AND f."createdAt" > t."linkedAt" AND t."newSignIn" AND t."blockedAt" IS NULL
   FOR KEY SHARE OF u SKIP LOCKED
ON CONFLICT ("userId", key) DO NOTHING;

-- name: CollectPaymentNotices :execrows
-- The payments of the last six hours, renewals too: the events that say a
-- payment arrived, for a store also moves the end while the charge fails.
-- Not a test purchase's, nor one refunded since. Only read: the payments know
-- nothing of the bot.
INSERT INTO "TelegramNotice" ("userId", kind, key, data, "expiresAt")
SELECT e."userId", 'payment', 'payment:' || e.id, jsonb_build_object('at', s."endsAt" AT TIME ZONE 'UTC'), e.at AT TIME ZONE 'UTC' + interval '6 hours'
  FROM "SubscriptionEvent" e
  JOIN "Subscription" s ON s.id = e."subscriptionId"
  JOIN "TelegramAccount" t ON t."userId" = e."userId"
 WHERE e.paid AND s.environment = 'production' AND s.state = 'active'
   AND e.at > (atlas_now() - interval '6 hours') AT TIME ZONE 'UTC' AND e.at AT TIME ZONE 'UTC' > t."linkedAt"
   AND s."endsAt" > atlas_now() AT TIME ZONE 'UTC' AND t.premium AND t."blockedAt" IS NULL
ON CONFLICT ("userId", key) DO NOTHING;

-- name: CollectPremiumEndNotices :execrows
-- Premium that ends within three days, once for each end. Whether it does,
-- and does not renew itself, the subscriptions say before it is sent. Not in
-- Google's grace period: Google goes on charging, and says so to the user.
INSERT INTO "TelegramNotice" ("userId", kind, key, data, "expiresAt")
SELECT s."userId", 'premium_end', 'premium-end:' || extract(epoch FROM max(s."endsAt"))::bigint,
       jsonb_build_object('at', max(s."endsAt") AT TIME ZONE 'UTC'),
       least(atlas_now() + interval '1 day', max(s."endsAt") AT TIME ZONE 'UTC')
  FROM "Subscription" s JOIN "TelegramAccount" t ON t."userId" = s."userId"
 WHERE s.state = 'active' AND s.environment = 'production' AND t.premium AND t."blockedAt" IS NULL AND s."endsAt" > atlas_now() AT TIME ZONE 'UTC'
 GROUP BY s."userId"
HAVING max(s."endsAt") <= (atlas_now() + interval '3 days') AT TIME ZONE 'UTC' AND NOT bool_or(s."autoRenew" OR coalesce(s."storeState" = 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD', false))
ON CONFLICT ("userId", key) DO NOTHING;

-- name: CollectAnalysisNotices :execrows
-- The photos analysed since the last message about them, in the last hour
-- and since the link was made: once none is being analysed and a minute has
-- passed, so a wardrobe sent at once is one message. A garment of a
-- purchase check keeps the check's own time and is not counted.
INSERT INTO "TelegramNotice" ("userId", kind, key, data, "expiresAt")
SELECT done."userId", 'analysis', 'analysis:' || (extract(epoch FROM max(done.at)) * 1000)::bigint,
       jsonb_build_object('at', max(done.at), 'added', count(*) FILTER (WHERE done.added), 'failed', count(*) FILTER (WHERE NOT done.added)),
       atlas_now() + interval '1 hour'
  FROM (SELECT w."userId", w."createdAt" AS at, true AS added FROM "WardrobeItem" w
          JOIN "TelegramAccount" a ON a."userId" = w."userId" AND a."garmentAnalysis" AND a."blockedAt" IS NULL
         WHERE w."analyzedAt" = w."createdAt" AND w."createdAt" > atlas_now() - interval '1 hour'
        UNION ALL
        SELECT u."userId", u."updatedAt", false FROM "WardrobeUpload" u
          JOIN "TelegramAccount" a ON a."userId" = u."userId" AND a."garmentAnalysis" AND a."blockedAt" IS NULL
         WHERE u.state <> 'analysing' AND u."updatedAt" > atlas_now() - interval '1 hour') done
  JOIN "TelegramAccount" t ON t."userId" = done."userId"
 WHERE done.at > t."linkedAt"
   AND done.at > coalesce((SELECT max((n.data->>'at')::timestamp) FROM "TelegramNotice" n WHERE n."userId" = done."userId" AND n.kind = 'analysis'), '-infinity')
   AND NOT EXISTS (SELECT 1 FROM "WardrobeUpload" u WHERE u."userId" = done."userId" AND u.state = 'analysing')
 GROUP BY done."userId"
HAVING max(done.at) <= atlas_now() - interval '1 minute'
ON CONFLICT ("userId", key) DO NOTHING;

-- name: CollectMorningNotices :execrows
-- The morning outfits of today (Asia/Tashkent, UTC+5 all year) whose time
-- has come and is not ninety minutes past.
INSERT INTO "TelegramNotice" ("userId", kind, key, data, "expiresAt")
SELECT t."userId", 'morning', 'morning:' || to_char(today.day, 'YYYY-MM-DD'), jsonb_build_object('at', today.day),
       today.day + make_interval(mins => t."morningMinute" + 90) - interval '5 hours'
  FROM "TelegramAccount" t, (SELECT date_trunc('day', atlas_now() + interval '5 hours') AS day, atlas_now() + interval '5 hours' AS wall) today
 WHERE t."morningOutfit" AND t."blockedAt" IS NULL AND today.wall >= today.day + make_interval(mins => t."morningMinute")
   AND today.wall < today.day + make_interval(mins => t."morningMinute" + 90)
ON CONFLICT ("userId", key) DO NOTHING;

-- name: DueTelegramNotices :many
-- What waits and may be sent now, what cannot wait first. The end of
-- Premium is said between 09:00 and 21:00 (Tashkent).
SELECT n.id FROM "TelegramNotice" n
 WHERE n.state = 'waiting' AND n."dueAt" <= atlas_now() AND n."expiresAt" > atlas_now()
   AND (n.kind <> 'premium_end' OR extract(hour FROM atlas_now() + interval '5 hours') BETWEEN 9 AND 20)
 ORDER BY array_position(ARRAY['linked', 'sign_in', 'email_added', 'email_changed', 'unlinked', 'payment', 'premium_end', 'analysis', 'morning'], n.kind), n."dueAt", n.id
 LIMIT sqlc.arg(row_limit);

-- name: TelegramNoticeToSend :one
SELECT n."userId", n.kind, n.data, coalesce(p.language, 'uz')::text AS language, t."morningCity"
  FROM "TelegramNotice" n
  LEFT JOIN "TelegramAccount" t ON t."userId" = n."userId"
  LEFT JOIN "UserPreferences" p ON p."userId" = n."userId"
 WHERE n.id = $1 AND n.state = 'waiting' AND (n."telegramId" IS NOT NULL OR (t."userId" IS NOT NULL AND t."blockedAt" IS NULL));

-- name: ClaimTelegramNotice :one
-- The last look before Telegram is asked, which is told whom to send to: no
-- row when the message is not to be sent any more. One that names its
-- Telegram account asks nothing of the link, but that it did not block the
-- bot; a Telegram account that is linked again is not told that it is not. "dueAt" is then since when
-- it is being sent.
UPDATE "TelegramNotice" n SET state = 'sending', tries = n.tries + 1, "dueAt" = atlas_now()
  FROM "User" u LEFT JOIN "TelegramAccount" t ON t."userId" = u.id
 WHERE n.id = $1 AND n.state = 'waiting' AND n."expiresAt" > atlas_now() AND u.id = n."userId" AND u."blockedAt" IS NULL
   AND CASE WHEN n."telegramId" IS NOT NULL
       THEN NOT EXISTS (SELECT 1 FROM "TelegramAccount" o WHERE o."telegramId" = n."telegramId" AND (n.kind = 'unlinked' OR o."blockedAt" IS NOT NULL))
       ELSE t."linkedAt" <= n."createdAt" AND t."blockedAt" IS NULL AND CASE n.kind WHEN 'linked' THEN true WHEN 'sign_in' THEN t."newSignIn" WHEN 'morning' THEN t."morningOutfit"
            WHEN 'analysis' THEN t."garmentAnalysis" ELSE t.premium END END
RETURNING coalesce(n."telegramId", t."telegramId")::bigint AS "telegramId", n.tries;

-- name: DropTelegramNotice :exec
UPDATE "TelegramNotice" SET state = 'dropped', "endedAt" = atlas_now(), "telegramId" = NULL WHERE id = $1 AND state = 'waiting';

-- name: FinishTelegramNotice :exec
-- How the sending ended: sent, dropped or unsure.
UPDATE "TelegramNotice" SET state = sqlc.arg(state), "endedAt" = atlas_now(), "telegramId" = NULL WHERE id = sqlc.arg(id) AND state = 'sending';

-- name: ReturnTelegramNotice :exec
-- Telegram surely did not take it: it waits again.
UPDATE "TelegramNotice" SET state = 'waiting', "dueAt" = atlas_now() + make_interval(secs => sqlc.arg(seconds)::double precision)
 WHERE id = sqlc.arg(id) AND state = 'sending';

-- name: TelegramMayBeSent :one
-- Whether the bot works and Telegram has not asked to wait.
SELECT ("webhookWorks" AND ("sendAfter" IS NULL OR "sendAfter" <= atlas_now()))::boolean FROM "TelegramBot" WHERE id = 1;

-- name: HoldTelegramNotices :exec
UPDATE "TelegramBot" SET "sendAfter" = atlas_now() + make_interval(secs => sqlc.arg(seconds)::double precision) WHERE id = 1 AND "botId" = sqlc.arg(bot_id);
