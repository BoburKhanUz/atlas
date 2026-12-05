-- The AI budget warnings (B8.4, docs/plan/B8.md story 20, D3): each sent
-- e-mail is an audit entry, which is also how a check knows it was sent.

-- name: TryLockBudgetWarnings :one
-- One check at a time: held until the caller's transaction ends.
SELECT pg_try_advisory_xact_lock(hashtext('lookly.ai_budget_warnings')) AS locked;

-- name: ActiveSuperAdmins :many
-- The Super Admins who can sign in: not disabled, their invite accepted.
SELECT id, email, name FROM "AdminUser"
 WHERE role = 'super_admin' AND "disabledAt" IS NULL AND "inviteHash" IS NULL AND "passwordHash" IS NOT NULL
 ORDER BY "createdAt", id;

-- name: BudgetWarningSent :one
-- Whether the admin got the month's warning of this threshold or a higher
-- one.
SELECT EXISTS (
  SELECT 1 FROM "AdminAuditLog"
   WHERE action = sqlc.arg(action)::text AND "targetId" = sqlc.arg(admin_id)::text
     AND details->>'month' = sqlc.arg(month)::text AND (details->>'threshold')::int >= sqlc.arg(threshold)::int
) AS sent;
