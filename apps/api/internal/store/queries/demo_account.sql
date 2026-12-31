-- The store reviewers' demo accounts (docs/plan/RV-store-reviewers.md,
-- migration 00034).

-- name: CreateDemoUser :exec
-- A demo account's user: an e-mail nobody proved and no password of its own.
INSERT INTO "User" ("id", "email", "name", "birthDate", "createdAt", "updatedAt")
VALUES (sqlc.arg(id), sqlc.arg(email)::text, sqlc.narg(name), sqlc.narg(birth_date), atlas_now(), atlas_now());

-- name: MarkDemoAccount :exec
-- In the transaction that made the user, never later.
INSERT INTO "DemoAccount" ("userId", "passwordHash") VALUES (sqlc.arg(user_id), sqlc.arg(password_hash));

-- name: DemoAccountByEmail :one
-- For the reviewers' sign-in: no row for any account that is not a demo one.
SELECT u."id", u."email", u."phone", u."name", u."blockedAt", d."passwordHash"
  FROM "DemoAccount" d JOIN "User" u ON u."id" = d."userId"
 WHERE u."email" = sqlc.arg(email)::text;

-- name: ShareDemoUser :one
-- The user's row before the demo account's: the account's deletion takes
-- them in this order.
SELECT "id" FROM "User" WHERE "id" = sqlc.arg(user_id) FOR SHARE;

-- name: ShareDemoPassword :one
-- Read while a session is being made, held FOR SHARE: a password change
-- waits for the session's family to exist and then ends it, or has committed
-- already and this read sees the new hash. No row: not a demo account.
SELECT "passwordHash" FROM "DemoAccount" WHERE "userId" = sqlc.arg(user_id) FOR SHARE;

-- name: SetDemoPassword :exec
UPDATE "DemoAccount" SET "passwordHash" = sqlc.arg(password_hash) WHERE "userId" = sqlc.arg(user_id);

-- name: IsDemoAccount :one
SELECT EXISTS (SELECT 1 FROM "DemoAccount" WHERE "userId" = sqlc.arg(user_id))::boolean AS demo;

-- name: DemoAccountsAmong :many
-- Which of the ids are demo accounts.
SELECT "userId" FROM "DemoAccount" WHERE "userId" = ANY(sqlc.arg(ids)::text[]);
