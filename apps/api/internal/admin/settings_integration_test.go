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
	"lookly/internal/dbtest"
	"lookly/migrations"
)

// The settings service checks the role itself too (the gate refuses an
// Admin first): an Admin's save is refused before the limit is taken or
// anything is written.
func TestOnlyASuperAdminSavesSettings(t *testing.T) {
	t.Parallel()
	pool := dbtest.Empty(t)
	ctx := context.Background()
	if err := migrations.Apply(ctx, pool); err != nil {
		t.Fatal(err)
	}
	reader := appsettings.New(pool, slog.New(slog.NewJSONHandler(io.Discard, nil)))
	// No limiter: a refusal by role must not reach it.
	s := admin.NewSettings(admin.New(admin.Config{Pool: pool}), nil, reader)
	link := "https://play.google.com/x"
	_, err := s.Save(ctx, admin.Identity{AdminID: "a1", Email: "helper@lookly.uz", Role: admin.Admin}, map[string]*string{appsettings.KeyGooglePlayURL: &link})
	var e *apierr.Error
	if !errors.As(err, &e) || e.Code != apierr.Forbidden {
		t.Fatalf("an Admin's save: %v, want FORBIDDEN", err)
	}
	var settings, audits int
	if err := pool.QueryRow(ctx, `SELECT (SELECT count(*) FROM "AppSetting" WHERE key = 'store.googlePlayUrl'), (SELECT count(*) FROM "AdminAuditLog")`).Scan(&settings, &audits); err != nil {
		t.Fatal(err)
	}
	if settings != 0 || audits != 0 {
		t.Errorf("a refused save wrote %d settings and %d audit entries", settings, audits)
	}
}
