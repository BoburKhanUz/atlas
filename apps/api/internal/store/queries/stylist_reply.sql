-- The stylist's answers prepared by the worker (docs/plan/B12-2.md): a
-- user's message is stored answering, its job prepares the answer and ends
-- it answered or failed.

-- name: CreateAskedMessage :exec
-- A user's message whose answer is to be prepared, at the transaction's time.
INSERT INTO "AiMessage" ("id", "conversationId", "role", "content", "metadataJson", "createdAt", "replyState", "chargedDay", "askedAt")
VALUES (sqlc.arg(id), sqlc.arg(conversation_id), 'user', sqlc.arg(content), sqlc.arg(metadata_json), atlas_now(),
        'answering', sqlc.narg(charged_day), atlas_now());

-- name: CreateAskedConversation :exec
-- A new conversation, started by a message whose answer comes later.
INSERT INTO "AiConversation" ("id", "userId", "title", "contextJson", "createdAt", "updatedAt")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(title), sqlc.arg(context_json), atlas_now(), atlas_now());

-- name: TouchAskedConversation :execrows
-- The conversation, when it is still the user's, changed now.
UPDATE "AiConversation" SET "updatedAt" = GREATEST(atlas_now(), "updatedAt")
 WHERE "id" = sqlc.arg(id) AND "userId" = sqlc.arg(user_id);

-- name: AnsweringInConversation :one
-- Whether a message of the conversation waits for its answer.
SELECT EXISTS (
  SELECT 1 FROM "AiMessage"
   WHERE "conversationId" = sqlc.arg(conversation_id) AND "replyState" = 'answering')::boolean;

-- name: CountAnsweringOfUser :one
-- How many of the user's messages wait for their answer.
SELECT count(*)::int FROM "AiMessage" m
  JOIN "AiConversation" c ON c."id" = m."conversationId"
 WHERE c."userId" = sqlc.arg(user_id) AND m."replyState" = 'answering';

-- name: AskedMessageOfUser :one
-- A message of the user's, as its sender sees it, with whether it is its
-- conversation's last.
SELECT m."id", m."conversationId", m."content", m."createdAt", m."replyState", m."replyReason",
       NOT EXISTS (
         SELECT 1 FROM "AiMessage" later
          WHERE later."conversationId" = m."conversationId"
            AND (later."createdAt", later."id") > (m."createdAt", m."id"))::boolean AS last
  FROM "AiMessage" m
  JOIN "AiConversation" c ON c."id" = m."conversationId" AND c."userId" = sqlc.arg(user_id)
 WHERE m."id" = sqlc.arg(id) AND m."role" = 'user';

-- name: LockAskedMessageOfUser :one
-- A message of the user's, locked until the transaction ends, with whether
-- it is its conversation's last.
SELECT m."id", m."replyState",
       NOT EXISTS (
         SELECT 1 FROM "AiMessage" later
          WHERE later."conversationId" = m."conversationId"
            AND (later."createdAt", later."id") > (m."createdAt", m."id"))::boolean AS last
  FROM "AiMessage" m
  JOIN "AiConversation" c ON c."id" = m."conversationId" AND c."userId" = sqlc.arg(user_id)
 WHERE m."id" = sqlc.arg(id) AND m."role" = 'user'
   FOR UPDATE OF m;

-- name: RestartAskedMessage :exec
-- A failed message answered again, holding a new unit (none for the mock).
UPDATE "AiMessage" SET "replyState" = 'answering', "replyReason" = NULL, "chargedDay" = sqlc.narg(charged_day),
       "askedAt" = atlas_now(), "refusedAnswer" = false
 WHERE "id" = sqlc.arg(id);

-- name: MessageToAnswer :one
-- A message still waiting for its answer, with its conversation's owner.
SELECT m."id", m."conversationId", c."userId", m."content", m."metadataJson", m."createdAt", m."chargedDay"
  FROM "AiMessage" m
  JOIN "AiConversation" c ON c."id" = m."conversationId"
 WHERE m."id" = sqlc.arg(id) AND m."replyState" = 'answering';

-- name: LockMessageToAnswer :one
-- The message, still waiting for its answer, locked until the transaction
-- ends.
SELECT m."id", m."chargedDay", m."refusedAnswer" FROM "AiMessage" m
 WHERE m."id" = sqlc.arg(id) AND m."replyState" = 'answering'
   FOR UPDATE;

-- name: MarkMessageAnswerRefused :exec
-- An attempt got an answer the server refused and the job goes on: the unit
-- goes back within the day's bound, however the job ends.
UPDATE "AiMessage" SET "refusedAnswer" = true
 WHERE "id" = sqlc.arg(id) AND "replyState" = 'answering';

-- name: HistoryBefore :many
-- The messages of a conversation before the given one, the newest first:
-- what the stylist reads of the conversation. A message whose answer failed
-- is left out (it has no answer to follow it).
SELECT m."role", m."content", m."metadataJson" FROM "AiMessage" m
 WHERE m."conversationId" = sqlc.arg(conversation_id)
   AND (m."createdAt", m."id") < (sqlc.arg(created_at)::timestamp(3), sqlc.arg(id)::text)
   AND m."replyState" IS DISTINCT FROM 'failed'
 ORDER BY m."createdAt" DESC, m."id" DESC LIMIT sqlc.arg(row_limit);

-- name: CreateAnswer :one
-- The answer to a message, after it: at the transaction's time, and at least
-- a millisecond after the message. It returns the answer's time.
INSERT INTO "AiMessage" ("id", "conversationId", "role", "content", "metadataJson", "createdAt")
SELECT sqlc.arg(id), asked."conversationId", 'assistant', sqlc.arg(content), sqlc.arg(metadata_json),
       GREATEST(atlas_now(), asked."createdAt" + interval '1 millisecond')
  FROM "AiMessage" asked WHERE asked."id" = sqlc.arg(asked_id)
RETURNING "createdAt";

-- name: EndAskedMessage :exec
-- The answer's end: answered, or failed with its reason; the unit it held is
-- no longer held.
UPDATE "AiMessage" SET "replyState" = sqlc.arg(state)::text, "replyReason" = sqlc.narg(reason), "chargedDay" = NULL
 WHERE "id" = sqlc.arg(id);

-- name: AbandonedAskedMessages :many
-- Messages still waiting for their answer that were sent (or retried)
-- before the given time and have no answer job left that can still run, at
-- most row_limit, oldest first. A job still marked running whose attempt
-- began more than stuck_seconds ago (by the database's own clock, River's)
-- cannot run: its worker stopped during it, and River would give it back
-- only after an hour.
SELECT m."id", c."userId" FROM "AiMessage" m
  JOIN "AiConversation" c ON c."id" = m."conversationId"
 WHERE m."replyState" = 'answering' AND m."askedAt" < sqlc.arg(before)::timestamp(3)
   AND NOT EXISTS (
     SELECT 1 FROM river.river_job j
      WHERE j.kind = 'stylist_answer' AND j.args->>'messageId' = m."id"
        AND j.state IN ('available', 'pending', 'retryable', 'running', 'scheduled')
        AND NOT (j.state = 'running' AND j.attempted_at < now() - make_interval(secs => sqlc.arg(stuck_seconds)::double precision)))
 ORDER BY m."askedAt"
 LIMIT sqlc.arg(row_limit);

-- name: AskedMessageStillAbandoned :one
-- Whether the message, locked by the caller, still waits since before the
-- given time with no answer job that can still run (as
-- AbandonedAskedMessages reads it).
SELECT EXISTS (
  SELECT 1 FROM "AiMessage" m
   WHERE m."id" = sqlc.arg(id) AND m."replyState" = 'answering' AND m."askedAt" < sqlc.arg(before)::timestamp(3)
     AND NOT EXISTS (
       SELECT 1 FROM river.river_job j
        WHERE j.kind = 'stylist_answer' AND j.args->>'messageId' = m."id"
          AND j.state IN ('available', 'pending', 'retryable', 'running', 'scheduled')
          AND NOT (j.state = 'running' AND j.attempted_at < now() - make_interval(secs => sqlc.arg(stuck_seconds)::double precision))))::boolean;

-- name: StylistNow :one
-- The database's time (atlas_now(): the tests' clock).
SELECT atlas_now()::timestamp(3) AS now;
