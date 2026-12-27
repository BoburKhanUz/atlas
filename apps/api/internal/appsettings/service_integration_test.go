//go:build integration

package appsettings_test

import (
	"bytes"
	"context"
	"encoding/json"
	"log/slog"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/appsettings"
	"lookly/internal/config"
	"lookly/internal/dbtest"
	"lookly/migrations"
)

func database(t *testing.T) *pgxpool.Pool {
	t.Helper()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(context.Background(), pool); err != nil {
		t.Fatal(err)
	}
	return pool
}

func exec(t *testing.T, pool *pgxpool.Pool, sql string, args ...any) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), sql, args...); err != nil {
		t.Fatalf("%s: %v", sql, err)
	}
}

func TestSupportReadsTheStoredContacts(t *testing.T) {
	t.Parallel()
	pool := database(t)
	var log bytes.Buffer
	svc := appsettings.New(pool, slog.New(slog.NewJSONHandler(&log, nil)), config.Test)
	ctx := context.Background()

	// As the migration seeds it: the website's address and FAQ, no Telegram.
	s, err := svc.Support(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if value(s.Email) != "support@lookly.uz" || s.Telegram != nil || value(s.FAQURL) != "https://lookly.uz/#savollar" {
		t.Fatalf("seeded: %+v", s)
	}

	// The owner adds a Telegram username and changes the address.
	exec(t, pool, `INSERT INTO "AppSetting" (key, value) VALUES ('support.telegram', 'lookly_uz')`)
	exec(t, pool, `UPDATE "AppSetting" SET value = 'yordam@lookly.uz', "updatedAt" = now() WHERE key = 'support.email'`)
	exec(t, pool, `INSERT INTO "AppSetting" (key, value) VALUES ('landing.storeUrl', 'not a support key')`)
	if s, err = svc.Support(ctx); err != nil {
		t.Fatal(err)
	}
	if value(s.Email) != "yordam@lookly.uz" || value(s.Telegram) != "lookly_uz" || value(s.FAQURL) != "https://lookly.uz/#savollar" {
		t.Fatalf("edited: %+v", s)
	}
	if log.Len() != 0 {
		t.Fatalf("valid values logged: %s", log.String())
	}

	// Values that are not valid are served as not set and logged by key,
	// never with the value.
	exec(t, pool, `UPDATE "AppSetting" SET value = '@lookly_uz' WHERE key = 'support.telegram'`)
	exec(t, pool, `UPDATE "AppSetting" SET value = 'http://lookly.uz/secret-draft' WHERE key = 'support.faqUrl'`)
	if s, err = svc.Support(ctx); err != nil {
		t.Fatal(err)
	}
	if value(s.Email) != "yordam@lookly.uz" || s.Telegram != nil || s.FAQURL != nil {
		t.Fatalf("invalid: %+v", s)
	}
	var keys []string
	for _, line := range strings.Split(strings.TrimSpace(log.String()), "\n") {
		var m map[string]any
		if err := json.Unmarshal([]byte(line), &m); err != nil {
			t.Fatalf("log line %q: %v", line, err)
		}
		if m["level"] != "WARN" {
			t.Errorf("level %v", m["level"])
		}
		keys = append(keys, m["key"].(string))
	}
	if strings.Join(keys, ",") != "support.faqUrl,support.telegram" {
		t.Errorf("logged keys %v", keys)
	}
	if strings.Contains(log.String(), "secret-draft") || strings.Contains(log.String(), "@lookly_uz") {
		t.Errorf("a stored value was logged: %s", log.String())
	}

	// Nothing stored: all three not set.
	exec(t, pool, `DELETE FROM "AppSetting"`)
	if s, err = svc.Support(ctx); err != nil || s.Email != nil || s.Telegram != nil || s.FAQURL != nil {
		t.Fatalf("nothing stored: %+v %v", s, err)
	}
}

func TestSupportWhenTheDatabaseFails(t *testing.T) {
	t.Parallel()
	pool := database(t)
	pool.Close()
	var log bytes.Buffer
	if s, err := appsettings.New(pool, slog.New(slog.NewJSONHandler(&log, nil)), config.Test).Support(context.Background()); err == nil {
		t.Fatalf("no error from a closed pool: %+v", s)
	}
}

// Staging never has payments on for everyone (owner decision, 2026-12-25):
// a stored "everyone" counts as off there, and holds elsewhere; the listed
// test accounts are served on both.
func TestStagingNeverSellsToEveryone(t *testing.T) {
	t.Parallel()
	pool := database(t)
	log := slog.New(slog.NewJSONHandler(&bytes.Buffer{}, nil))
	exec(t, pool, `INSERT INTO "AppSetting" (key, value) VALUES ('payments.price.monthly', '4900000'), ('payments.price.yearly', '49000000'),
		('payments.audience', 'everyone'), ('payments.testAccounts', 'cuser1')`)
	read := func(env config.Env) [2]appsettings.Billing {
		t.Helper()
		svc := appsettings.New(pool, log, env)
		p, err := svc.Policy(context.Background())
		if err != nil {
			t.Fatal(err)
		}
		all, err := svc.All(context.Background())
		if err != nil {
			t.Fatal(err)
		}
		return [2]appsettings.Billing{p.Billing, all.Policy.Billing}
	}
	for env, want := range map[config.Env]bool{config.Staging: false, config.Production: true, config.Development: true} {
		for i, b := range read(env) {
			if b.OnForEveryone() != want || b.OnFor("cuser1") != want || b.AudienceStored != appsettings.AudienceEveryone {
				t.Errorf("%s, read %d: everyone %v, the listed %v, stored %q", env, i, b.OnForEveryone(), b.OnFor("cuser1"), b.AudienceStored)
			}
		}
	}
	exec(t, pool, `UPDATE "AppSetting" SET value = 'listed' WHERE key = 'payments.audience'`)
	for i, b := range read(config.Staging) {
		if !b.OnFor("cuser1") || b.OnFor("cuser2") || b.OnForEveryone() {
			t.Errorf("staging, listed, read %d: %+v", i, b)
		}
	}
}
