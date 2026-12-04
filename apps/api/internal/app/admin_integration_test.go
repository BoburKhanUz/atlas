//go:build integration

package app_test

import (
	"context"
	"strings"
	"testing"
	"time"

	"lookly/internal/auth"
)

// The server command creates the first Super Admin with the password from
// the environment and no authenticator yet, refuses a second one with the
// same e-mail, and recovers an admin: a new password, the authenticator and
// any invite cleared, enabled again, their sessions ended. Each run writes
// an audit entry without the password.
func TestAdminCommandCreatesASuperAdminAndResetsIt(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := schemaDB(t)
	env := func(password string) func(string) (string, bool) {
		return appEnv(pool, map[string]string{"ADMIN_PASSWORD": password})
	}

	code, stdout, stderr := runAdmin(t, env(adminPassword), "create", "--email", " Boss@Lookly.UZ ", "--name=  Bobur  ")
	if want := "created Super Admin boss@lookly.uz (password not shown); the authenticator is set at the first sign-in\n"; code != 0 || stdout != want {
		t.Fatalf("create: exit %d, stdout %q, stderr %s", code, stdout, stderr)
	}
	var id, name, role, hash string
	var secret []byte
	if err := pool.QueryRow(ctx, `SELECT id, name, role, "passwordHash", "totpSecret" FROM "AdminUser" WHERE email = 'boss@lookly.uz'`).Scan(&id, &name, &role, &hash, &secret); err != nil {
		t.Fatal(err)
	}
	if name != "Bobur" || role != "super_admin" || !auth.VerifyPassword(adminPassword, hash) || secret != nil {
		t.Errorf("stored: name %q, role %q, password matches %v, secret %v", name, role, auth.VerifyPassword(adminPassword, hash), secret)
	}

	code, stdout, stderr = runAdmin(t, env(adminPassword), "create", "--email", "boss@lookly.uz", "--name", "Other")
	if code != 1 || stdout != "" || !strings.Contains(stderr, "boss@lookly.uz is already an admin") {
		t.Errorf("second create: exit %d, stdout %q, stderr %q", code, stdout, stderr)
	}

	code, stdout, stderr = runAdmin(t, env(adminPassword), "reset", "--email", "nobody@lookly.uz")
	if code != 1 || !strings.Contains(stderr, "nobody@lookly.uz is not an admin") {
		t.Errorf("reset of a stranger: exit %d, stdout %q, stderr %q", code, stdout, stderr)
	}

	// The admin set an authenticator, has an invite pending, is disabled and
	// has two live sessions and an ended one.
	for _, sql := range []string{
		`UPDATE "AdminUser" SET "totpSecret" = '\x01', "totpConfirmedAt" = now(), "totpLastStep" = 7,
			"inviteHash" = '\x02', "inviteExpiresAt" = now(), "disabledAt" = now() WHERE id = $1`,
		`INSERT INTO "AdminSession" (id, "adminId", "tokenHash", stage, "expiresAt") VALUES
			('s1', $1, '\x11', 'active', now() + interval '1 hour'), ('s2', $1, '\x12', 'code', now() + interval '1 hour')`,
		`INSERT INTO "AdminSession" (id, "adminId", "tokenHash", stage, "expiresAt", "revokedAt") VALUES
			('s3', $1, '\x13', 'active', now() + interval '1 hour', now() - interval '1 day')`,
	} {
		if _, err := pool.Exec(ctx, sql, id); err != nil {
			t.Fatal(err)
		}
	}
	const newPassword = "another-secret-pass-3"
	code, stdout, stderr = runAdmin(t, env(newPassword), "reset", "--email", "BOSS@lookly.uz")
	if want := "reset admin boss@lookly.uz (password not shown): sessions ended 2; the authenticator is set again at the next sign-in\n"; code != 0 || stdout != want {
		t.Fatalf("reset: exit %d, stdout %q, stderr %s", code, stdout, stderr)
	}
	if strings.Contains(stdout+stderr, newPassword) {
		t.Error("the new password was printed")
	}
	var confirmed, invite, disabled *time.Time
	var step *int64
	if err := pool.QueryRow(ctx, `SELECT "passwordHash", "totpSecret", "totpConfirmedAt", "totpLastStep", "inviteExpiresAt", "disabledAt" FROM "AdminUser" WHERE id = $1`, id).
		Scan(&hash, &secret, &confirmed, &step, &invite, &disabled); err != nil {
		t.Fatal(err)
	}
	if !auth.VerifyPassword(newPassword, hash) || secret != nil || confirmed != nil || step != nil || invite != nil || disabled != nil {
		t.Errorf("after reset: new password %v, secret %v, confirmed %v, step %v, invite %v, disabled %v",
			auth.VerifyPassword(newPassword, hash), secret, confirmed, step, invite, disabled)
	}
	var live int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "AdminSession" WHERE "revokedAt" IS NULL`).Scan(&live); err != nil || live != 0 {
		t.Errorf("%d live sessions (%v), want 0", live, err)
	}

	rows, err := pool.Query(ctx, `SELECT "adminId", "adminEmail", action, "targetType", "targetId", "targetLabel", details::text FROM "AdminAuditLog" ORDER BY id`)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	var got []string
	for rows.Next() {
		var adminID *string
		var email, action, targetType, targetID, label, details string
		if err := rows.Scan(&adminID, &email, &action, &targetType, &targetID, &label, &details); err != nil {
			t.Fatal(err)
		}
		if adminID != nil || targetID != id {
			t.Errorf("%s: adminId %v, targetId %q", action, adminID, targetID)
		}
		if strings.Contains(details, "pass") {
			t.Errorf("%s: details mention a password: %s", action, details)
		}
		got = append(got, strings.Join([]string{email, action, targetType, label, details}, " | "))
	}
	want := []string{
		`server command | admin.created_by_command | admin | boss@lookly.uz | {"role": "super_admin"}`,
		`server command | admin.reset_by_command | admin | boss@lookly.uz | {"sessionsEnded": 2}`,
	}
	if strings.Join(got, "\n") != strings.Join(want, "\n") {
		t.Errorf("audit log:\n%s\nwant\n%s", strings.Join(got, "\n"), strings.Join(want, "\n"))
	}
}
