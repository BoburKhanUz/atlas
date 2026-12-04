package app_test

import (
	"bytes"
	"context"
	"strings"
	"testing"

	"lookly/internal/app"
	"lookly/internal/config/configtest"
)

const adminPassword = "panel-secret-pass-9"

func runAdmin(t *testing.T, getenv func(string) (string, bool), args ...string) (code int, stdout, stderr string) {
	t.Helper()
	var out, errs bytes.Buffer
	code = app.Run(context.Background(), append([]string{"admin"}, args...), getenv, &out, &errs)
	if strings.Contains(out.String(), adminPassword) || strings.Contains(errs.String(), adminPassword) {
		t.Errorf("the password was printed:\n%s\n%s", out.String(), errs.String())
	}
	return code, out.String(), errs.String()
}

// Usage and password errors stop before the database is opened (the
// configuration here names one that is never reached).
func TestAdminCommandRefusesBadArgumentsAndPasswordsBeforeTheDatabase(t *testing.T) {
	t.Parallel()
	withPassword := func(p string) func(string) (string, bool) {
		return configtest.Getenv(map[string]string{"ADMIN_PASSWORD": p})
	}
	good := withPassword(adminPassword)
	for _, c := range []struct {
		name   string
		getenv func(string) (string, bool)
		args   []string
		want   string
	}{
		{"no action", good, nil, "create or reset is required"},
		{"unknown action", good, []string{"delete", "--email", "a@b.uz"}, "create or reset is required"},
		{"unknown flag", good, []string{"create", "--email", "a@b.uz", "--name", "A", "--role", "admin"}, `unknown argument "--role"`},
		{"flag without value", good, []string{"create", "--name", "A", "--email"}, "--email needs a value"},
		{"no e-mail", good, []string{"create", "--name", "A"}, "--email is missing or not an e-mail address"},
		{"bad e-mail", good, []string{"create", "--email", "not-mail", "--name", "A"}, "--email is missing or not an e-mail address"},
		{"no name", good, []string{"create", "--email", "a@b.uz"}, "--name is missing"},
		{"blank name", good, []string{"create", "--email", "a@b.uz", "--name", "   "}, "--name is missing"},
		{"name too long", good, []string{"create", "--email", "a@b.uz", "--name", strings.Repeat("я", 101)}, "longer than 100 characters"},
		{"reset with a name", good, []string{"reset", "--email", "a@b.uz", "--name", "A"}, "reset takes no --name"},
		{"no password", configtest.Getenv(nil), []string{"create", "--email", "a@b.uz", "--name", "A"}, "ADMIN_PASSWORD is missing"},
		{"11 characters", withPassword("abcdefghij1"), []string{"create", "--email", "a@b.uz", "--name", "A"}, "ADMIN_PASSWORD is missing"},
		{"no digit", withPassword("abcdefghijkl"), []string{"reset", "--email", "a@b.uz"}, "ADMIN_PASSWORD is missing"},
		{"no letter", withPassword("123456789012"), []string{"reset", "--email", "a@b.uz"}, "ADMIN_PASSWORD is missing"},
		{"over 72 bytes", withPassword("a1" + strings.Repeat("ж", 36)), []string{"reset", "--email", "a@b.uz"}, "ADMIN_PASSWORD is missing"},
	} {
		code, stdout, stderr := runAdmin(t, c.getenv, c.args...)
		if code != 2 || stdout != "" || !strings.Contains(stderr, c.want) {
			t.Errorf("%s: exit %d, stdout %q, stderr %q; want 2 and %q", c.name, code, stdout, stderr, c.want)
		}
	}
	// A password at the limits is taken (the run then fails only on the
	// database this configuration cannot reach).
	for _, p := range []string{"abcdefghijk1", "a1" + strings.Repeat("ж", 35)} {
		if code, _, stderr := runAdmin(t, withPassword(p), "reset", "--email", "a@b.uz"); strings.Contains(stderr, "ADMIN_PASSWORD") {
			t.Errorf("%q refused (exit %d): %s", p, code, stderr)
		}
	}
}
