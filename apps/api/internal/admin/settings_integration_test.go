//go:build integration

package admin_test

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"testing"

	"lookly/internal/admin"
	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/config"
	"lookly/internal/dbtest"
	"lookly/internal/ratelimit"
	"lookly/migrations"
)

// noLimiter fails the test when it is asked: a save refused before the
// limit must not reach it.
type noLimiter struct{ t *testing.T }

func (l noLimiter) Take(context.Context, ...ratelimit.Hit) (ratelimit.Decision, error) {
	l.t.Error("the limiter was asked")
	return ratelimit.Decision{Allowed: true}, nil
}

func (l noLimiter) Refund(context.Context, ...ratelimit.Hit) error { return nil }

// The settings service checks the role itself too (the gate refuses an
// Admin first), and saves only the keys it knows: a refused save takes no
// limit and writes nothing.
func TestOnlyASuperAdminSavesSettingsItKnows(t *testing.T) {
	t.Parallel()
	pool := dbtest.Empty(t)
	ctx := context.Background()
	if err := migrations.Apply(ctx, pool); err != nil {
		t.Fatal(err)
	}
	reader := appsettings.New(pool, slog.New(slog.NewJSONHandler(io.Discard, nil)), config.Test)
	if _, err := pool.Exec(ctx, `INSERT INTO "AppSetting" (key, value) VALUES ('other.key', 'kept')`); err != nil {
		t.Fatal(err)
	}
	s := admin.NewSettings(admin.New(admin.Config{Pool: pool}), noLimiter{t}, reader)
	link := "https://play.google.com/x"
	_, err := s.Save(ctx, admin.Identity{AdminID: "a1", Email: "helper@lookly.uz", Role: admin.Admin}, map[string]*string{appsettings.KeyGooglePlayURL: &link})
	var e *apierr.Error
	if !errors.As(err, &e) || e.Code != apierr.Forbidden {
		t.Fatalf("an Admin's save: %v, want FORBIDDEN", err)
	}
	// A key that is not a setting, even to clear it.
	_, err = s.Save(ctx, admin.Identity{AdminID: "a2", Email: "owner@lookly.uz", Role: admin.SuperAdmin}, map[string]*string{"other.key": nil})
	if err == nil {
		t.Fatal("a save of an unknown key was taken")
	}
	var settings, audits int
	if err := pool.QueryRow(ctx, `SELECT (SELECT count(*) FROM "AppSetting" WHERE key IN ('store.googlePlayUrl', 'other.key') AND value <> 'kept'), (SELECT count(*) FROM "AdminAuditLog")`).Scan(&settings, &audits); err != nil {
		t.Fatal(err)
	}
	var kept int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "AppSetting" WHERE key = 'other.key'`).Scan(&kept); err != nil {
		t.Fatal(err)
	}
	if settings != 0 || audits != 0 || kept != 1 {
		t.Errorf("a refused save wrote %d settings and %d audit entries", settings, audits)
	}
}
