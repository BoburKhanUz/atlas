-- The AI content reports (Shikoyatlar; docs/plan/R4.md,
-- migrations/00018_ai_report.sql): the objects a user can report, the
-- reports and what the app reads back of them. atlas_now() is the UTC wall
-- clock; "createdAt" and "reviewedAt" are timestamptz, read as UTC.

-- name: ReportableAnswer :one
-- A stylist answer in one of the user's conversations.
SELECT m."id", m."conversationId", m."content", m."createdAt" FROM "AiMessage" m
  JOIN "AiConversation" c ON c."id" = m."conversationId" AND c."userId" = sqlc.arg(user_id)
 WHERE m."id" = sqlc.arg(id) AND m."role" = 'assistant';

-- name: QuestionBefore :one
-- The latest message of the user before a message of the conversation, in
-- the conversation's order (time, then id).
SELECT m."content" FROM "AiMessage" m
 WHERE m."conversationId" = sqlc.arg(conversation_id) AND m."role" = 'user'
   AND (m."createdAt", m."id") < (sqlc.arg(before_at)::timestamp, sqlc.arg(before_id)::text)
 ORDER BY m."createdAt" DESC, m."id" DESC LIMIT 1;

-- name: StylistChoice :one
-- A choice of the user's whose text is the stylist's and still shown: done,
-- from a generation of the last day (as PickOfUser reads it), with the
-- stylist's explanation. Such a choice may be reported, and marks an outfit
-- saved with exactly its text.
SELECT g."pickExplanation"::text AS explanation, g."occasion", g."at" FROM "OutfitGeneration" g
 WHERE g."pickId" = sqlc.arg(pick_id)::text AND g."userId" = sqlc.arg(user_id) AND g."pickState" = 'done'
   AND g."pickExplanation" IS NOT NULL
   AND g."at" > (atlas_now() AT TIME ZONE 'UTC') - interval '1 day';

-- name: ReportableOutfit :one
-- An outfit of the user's whose explanation the server marked as the
-- stylist's, with the answer or choice it came from.
SELECT o."explanation"::text AS explanation, o."name", o."stylistSource"::text AS source, o."stylistSourceId"::text AS source_id
  FROM "Outfit" o
 WHERE o."id" = sqlc.arg(id) AND o."userId" = sqlc.arg(user_id)
   AND o."stylistSource" IS NOT NULL AND o."explanation" IS NOT NULL;

-- name: AiReportOfSubject :one
-- The user's report of one AI text, when there is one.
SELECT "id", "kind", "reason", "createdAt" FROM "AiReport"
 WHERE "userId" = sqlc.arg(user_id) AND "subjectKind" = sqlc.arg(subject_kind) AND "subjectId" = sqlc.arg(subject_id)
   AND "subjectAt" IS NOT DISTINCT FROM sqlc.narg(subject_at)::timestamp;

-- name: AiReportClock :one
-- The database's now and the Tashkent day's midnight (UTC+5), as instants.
SELECT (atlas_now() AT TIME ZONE 'UTC')::timestamptz AS now,
       ((((atlas_now() + interval '5 hours')::date)::timestamp - interval '5 hours') AT TIME ZONE 'UTC')::timestamptz AS midnight;

-- name: AiReportTimesSince :many
-- When the user's reports since an instant were made, the newest first.
SELECT "createdAt" FROM "AiReport"
 WHERE "userId" = sqlc.arg(user_id) AND "createdAt" >= sqlc.arg(since)
 ORDER BY "createdAt" DESC;

-- name: InsertAiReport :one
INSERT INTO "AiReport" ("id", "userId", "kind", "objectId", "subjectKind", "subjectId", "subjectAt", "reason", "note", "content", "createdAt")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(kind), sqlc.arg(object_id), sqlc.arg(subject_kind), sqlc.arg(subject_id),
        sqlc.narg(subject_at)::timestamp, sqlc.arg(reason), sqlc.narg(note), sqlc.arg(content)::jsonb, atlas_now() AT TIME ZONE 'UTC')
RETURNING "id", "kind", "reason", "createdAt";

-- name: ReportedAnswersAmong :many
-- Which of the answers named the user reported (through an outfit saved
-- from one too).
SELECT "subjectId" FROM "AiReport"
 WHERE "userId" = sqlc.arg(user_id) AND "subjectKind" = 'stylist_answer' AND "subjectId" = ANY(sqlc.arg(ids)::text[]);

-- name: AiTextReported :one
-- Whether the user reported the answer or choice (subject_kind,
-- subject_id): a saved outfit's text is the one it came from.
SELECT EXISTS (
  SELECT 1 FROM "AiReport"
   WHERE "userId" = sqlc.arg(user_id) AND "subjectKind" = sqlc.arg(subject_kind) AND "subjectId" = sqlc.arg(subject_id)
     AND "subjectAt" IS NULL)::boolean;

-- name: ColorAnalysisReported :one
-- Whether the user reported the colour profile's current analysis.
SELECT EXISTS (
  SELECT 1 FROM "AiReport" r JOIN "ColorProfile" c ON c."id" = r."subjectId" AND c."createdAt" = r."subjectAt"
   WHERE r."userId" = sqlc.arg(user_id) AND r."subjectKind" = 'color_profile' AND c."id" = sqlc.arg(profile_id)
     AND c."userId" = sqlc.arg(user_id))::boolean;
