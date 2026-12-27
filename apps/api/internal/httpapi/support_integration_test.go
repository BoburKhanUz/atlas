//go:build integration

package httpapi_test

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/appsettings"
	"lookly/internal/config"
	"lookly/internal/contracttest"
	"lookly/internal/dbtest"
	"lookly/internal/httpapi"
	"lookly/migrations"
)

// GET /api/v1/app/support: the contacts of the app's "About and help"
// screen, public, never cached, each one null when not set or not valid.

func supportHandler(t *testing.T, pool *pgxpool.Pool) http.Handler {
	t.Helper()
	log := slog.New(slog.NewJSONHandler(io.Discard, nil))
	s := httpapi.NewServer(httpapi.Services{Settings: appsettings.New(pool, log, config.Test)})
	return httpapi.New(s, log, &httpapi.Gate{})
}

func TestTheSupportContactsAreServedAsStored(t *testing.T) {
	t.Parallel()
	pool := dbtest.Empty(t)
	ctx := context.Background()
	if err := migrations.Apply(ctx, pool); err != nil {
		t.Fatal(err)
	}
	h := supportHandler(t, pool)
	for _, c := range []struct {
		name  string
		setup string
		want  string
	}{
		{"as seeded", ``, `{"email":"support@lookly.uz","faqUrl":"https://lookly.uz/#savollar","telegram":null}`},
		{"a Telegram username added", `INSERT INTO "AppSetting" (key, value) VALUES ('support.telegram', 'lookly_uz')`,
			`{"email":"support@lookly.uz","faqUrl":"https://lookly.uz/#savollar","telegram":"lookly_uz"}`},
		{"stored values that are not valid", `UPDATE "AppSetting" SET value = CASE key WHEN 'support.email' THEN 'not an address'
			WHEN 'support.telegram' THEN '@lookly_uz' ELSE 'http://lookly.uz/' END`,
			`{"email":null,"faqUrl":null,"telegram":null}`},
		{"nothing stored", `DELETE FROM "AppSetting"`, `{"email":null,"faqUrl":null,"telegram":null}`},
	} {
		if c.setup != "" {
			if _, err := pool.Exec(ctx, c.setup); err != nil {
				t.Fatalf("%s: %v", c.name, err)
			}
		}
		// No session, no client header: the screen is shown signed out too.
		w := do(h, http.MethodGet, "/api/v1/app/support", nil, nil)
		if w.Code != http.StatusOK || strings.TrimSpace(w.Body.String()) != c.want {
			t.Errorf("%s: %d %s, want 200 %s", c.name, w.Code, w.Body, c.want)
		}
		if cc := w.Header().Get("Cache-Control"); cc != "no-store" {
			t.Errorf("%s: Cache-Control %q, want no-store (the owner's edits show at once)", c.name, cc)
		}
		if ct := w.Header().Get("Content-Type"); ct != "application/json" {
			t.Errorf("%s: Content-Type %q", c.name, ct)
		}
		contracttest.Response(t, http.MethodGet, "/api/v1/app/support", w.Code, w.Header(), w.Body.Bytes())
	}
}

func TestTheSupportContactsWhenTheDatabaseFails(t *testing.T) {
	t.Parallel()
	pool := dbtest.Empty(t) // no migrations: the table is not there
	w := do(supportHandler(t, pool), http.MethodGet, "/api/v1/app/support", nil, http.Header{"X-Atlas-Client": {"mobile"}})
	if w.Code != http.StatusInternalServerError {
		t.Fatalf("%d %s, want 500", w.Code, w.Body)
	}
	if e := decodeEnvelope(t, w); e.Code != "INTERNAL" || strings.Contains(w.Body.String(), "AppSetting") {
		t.Errorf("%+v", e)
	}
	contracttest.Response(t, http.MethodGet, "/api/v1/app/support", w.Code, w.Header(), w.Body.Bytes())
}

// GET /api/v1/app/landing: the website's store links, public, never
// cached, each null when not set or not valid.
func TestTheStoreLinksAreServedAsStored(t *testing.T) {
	t.Parallel()
	pool := dbtest.Empty(t)
	ctx := context.Background()
	if err := migrations.Apply(ctx, pool); err != nil {
		t.Fatal(err)
	}
	h := supportHandler(t, pool)
	for _, c := range []struct{ name, setup, want string }{
		{"as seeded", ``, `{"appStore":null,"googlePlay":null}`},
		{"both set", `INSERT INTO "AppSetting" (key, value) VALUES ('store.googlePlayUrl', 'https://play.google.com/store/apps/details?id=uz.lookly.app'),
			('store.appStoreUrl', 'https://apps.apple.com/uz/app/lookly/id1')`,
			`{"appStore":"https://apps.apple.com/uz/app/lookly/id1","googlePlay":"https://play.google.com/store/apps/details?id=uz.lookly.app"}`},
		{"stored values that are not valid", `UPDATE "AppSetting" SET value = CASE key WHEN 'store.googlePlayUrl' THEN 'http://play.google.com/x'
			WHEN 'store.appStoreUrl' THEN 'https://apps.apple.com.evil.uz/x' ELSE value END`, `{"appStore":null,"googlePlay":null}`},
	} {
		if c.setup != "" {
			if _, err := pool.Exec(ctx, c.setup); err != nil {
				t.Fatalf("%s: %v", c.name, err)
			}
		}
		// No session, no client header: the website asks as anyone.
		w := do(h, http.MethodGet, "/api/v1/app/landing", nil, nil)
		if w.Code != http.StatusOK || strings.TrimSpace(w.Body.String()) != c.want {
			t.Errorf("%s: %d %s, want 200 %s", c.name, w.Code, w.Body, c.want)
		}
		if cc := w.Header().Get("Cache-Control"); cc != "no-store" {
			t.Errorf("%s: Cache-Control %q, want no-store", c.name, cc)
		}
		contracttest.Response(t, http.MethodGet, "/api/v1/app/landing", w.Code, w.Header(), w.Body.Bytes())
	}
}

func TestTheStoreLinksWhenTheDatabaseFails(t *testing.T) {
	t.Parallel()
	pool := dbtest.Empty(t) // no migrations: the table is not there
	w := do(supportHandler(t, pool), http.MethodGet, "/api/v1/app/landing", nil, nil)
	if w.Code != http.StatusInternalServerError {
		t.Fatalf("%d %s, want 500", w.Code, w.Body)
	}
	if e := decodeEnvelope(t, w); e.Code != "INTERNAL" || strings.Contains(w.Body.String(), "AppSetting") {
		t.Errorf("%+v", e)
	}
	contracttest.Response(t, http.MethodGet, "/api/v1/app/landing", w.Code, w.Header(), w.Body.Bytes())
}
