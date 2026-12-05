-- The Adminlar page (B8.7d, docs/plan/B8.md: Adminlar): the admins and the
-- Super Admin's changes to them.

-- name: ListAdminAccounts :many
-- Every admin by name. Admins are a handful; the limit only bounds the
-- answer.
SELECT * FROM "AdminUser" ORDER BY name, email, id LIMIT 1000;

-- name: LockAdminAccounts :many
-- The admins a change is about (the acting one and the one acted on), in
-- id order, so two changes on the same pair wait for each other.
SELECT * FROM "AdminUser" WHERE id = ANY(sqlc.arg(ids)::text[]) ORDER BY id FOR UPDATE;

-- name: SetAdminRole :exec
UPDATE "AdminUser" SET role = sqlc.arg(role) WHERE id = sqlc.arg(id);

-- name: SetAdminDisabled :exec
-- disabled_at null enables the admin again.
UPDATE "AdminUser" SET "disabledAt" = sqlc.narg(disabled_at) WHERE id = sqlc.arg(id);

-- name: ClearAdminTotp :exec
-- The authenticator is removed: the next sign-in sets it again.
UPDATE "AdminUser" SET "totpSecret" = NULL, "totpConfirmedAt" = NULL, "totpLastStep" = NULL WHERE id = sqlc.arg(id);
