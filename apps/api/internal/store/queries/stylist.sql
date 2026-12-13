-- The stylist chat's conversations and messages
-- (apps/web/src/app/api/v1/stylist).

-- name: ConversationOfUser :one
-- A conversation, when it is the user's.
SELECT "id", "title", "createdAt", "updatedAt" FROM "AiConversation"
 WHERE "id" = sqlc.arg(id) AND "userId" = sqlc.arg(user_id);

-- name: WardrobeForStylist :many
-- The user's items as the stylist's context reads them: the oldest first.
-- The limit is above what a wardrobe may hold (wardrobe.MaxItems).
SELECT "id", "category", "subcategory", "colors", "pattern", "material", "sleeveLength", "fit", "style", "season",
       "gender", "formality", "createdAt"
  FROM "WardrobeItem" WHERE "userId" = sqlc.arg(user_id) ORDER BY "createdAt", "id" LIMIT sqlc.arg(row_limit);

-- name: RecentMessages :many
-- The newest messages of a conversation of the user's, the newest first.
SELECT m."role", m."content", m."metadataJson" FROM "AiMessage" m
  JOIN "AiConversation" c ON c."id" = m."conversationId"
 WHERE m."conversationId" = sqlc.arg(conversation_id) AND c."userId" = sqlc.arg(user_id)
 ORDER BY m."createdAt" DESC, m."id" DESC LIMIT sqlc.arg(row_limit);

-- name: CreateConversation :exec
-- A new conversation; its last change is its first answer, a millisecond
-- after the user's message.
INSERT INTO "AiConversation" ("id", "userId", "title", "contextJson", "createdAt", "updatedAt")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(title), sqlc.arg(context_json), atlas_now(),
        atlas_now() + interval '1 millisecond');

-- name: TouchConversation :execrows
-- The conversation, when it is still the user's, changed with this answer.
UPDATE "AiConversation" SET "updatedAt" = atlas_now() + interval '1 millisecond'
 WHERE "id" = sqlc.arg(id) AND "userId" = sqlc.arg(user_id);

-- name: CreateMessage :exec
-- A message of the turn: the user's at the transaction's time (answered: the
-- answer is stored with it), the answer (later = 1) a millisecond after.
INSERT INTO "AiMessage" ("id", "conversationId", "role", "content", "metadataJson", "createdAt", "replyState")
VALUES (sqlc.arg(id), sqlc.arg(conversation_id), sqlc.arg(role)::text, sqlc.arg(content), sqlc.arg(metadata_json),
        atlas_now() + sqlc.arg(later)::int * interval '1 millisecond',
        CASE WHEN sqlc.arg(role)::text = 'user' THEN 'answered' END);

-- name: AnswerOfUser :one
-- A stored answer of one of the user's conversations (the replay of a
-- repeated request).
SELECT m."conversationId", m."content", m."metadataJson" FROM "AiMessage" m
  JOIN "AiConversation" c ON c."id" = m."conversationId" AND c."userId" = sqlc.arg(user_id)
 WHERE m."id" = sqlc.arg(id) AND m."role" = 'assistant';

-- name: ConversationsOfUser :many
-- The user's conversations, the latest changed first, each with its last
-- message.
SELECT c."id", c."title", c."updatedAt", last."content" AS last_content, last."role" AS last_role
  FROM "AiConversation" c
  LEFT JOIN "AiMessage" last ON last."id" = (
       SELECT m."id" FROM "AiMessage" m
        WHERE m."conversationId" = c."id"
        ORDER BY m."createdAt" DESC, m."id" DESC LIMIT 1)
 WHERE c."userId" = sqlc.arg(user_id)
 ORDER BY c."updatedAt" DESC, c."id" DESC LIMIT sqlc.arg(row_limit);

-- name: MessagesOfConversation :many
-- The newest messages of a conversation of the user's, the newest first
-- (the caller shows them oldest first).
SELECT m."id", m."role", m."content", m."metadataJson", m."createdAt" FROM "AiMessage" m
  JOIN "AiConversation" c ON c."id" = m."conversationId"
 WHERE m."conversationId" = sqlc.arg(conversation_id) AND c."userId" = sqlc.arg(user_id)
 ORDER BY m."createdAt" DESC, m."id" DESC LIMIT sqlc.arg(row_limit);

-- name: AnswerItems :many
-- The user's items named by stylist answers, with what an answer shows of
-- them (G2). Items deleted since are not found.
SELECT "id", "category", "subcategory", "colors" FROM "WardrobeItem"
 WHERE "userId" = sqlc.arg(user_id) AND "id" = ANY(sqlc.arg(ids)::text[]);

-- name: SavedOutfitsAmong :many
-- Which of the outfits named are the user's and saved (an answer's outfit
-- counts as saved while it is).
SELECT "id" FROM "Outfit"
 WHERE "userId" = sqlc.arg(user_id) AND "id" = ANY(sqlc.arg(ids)::text[]) AND "isSaved";

-- name: LockAnswerOfUser :one
-- A stylist answer of one of the user's conversations, locked until the
-- transaction ends (it is being saved as an outfit).
SELECT m."id", m."content", m."metadataJson" FROM "AiMessage" m
  JOIN "AiConversation" c ON c."id" = m."conversationId" AND c."userId" = sqlc.arg(user_id)
 WHERE m."id" = sqlc.arg(id) AND m."role" = 'assistant'
   FOR UPDATE OF m;

-- name: SetMessageMetadata :execrows
-- Only a message in a conversation of the user's.
UPDATE "AiMessage" m SET "metadataJson" = sqlc.arg(metadata_json)
  FROM "AiConversation" c
 WHERE m."id" = sqlc.arg(id) AND c."id" = m."conversationId" AND c."userId" = sqlc.arg(user_id);
