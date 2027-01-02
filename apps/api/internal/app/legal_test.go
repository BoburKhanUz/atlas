package app_test

import (
	"context"
	"encoding/json"
	"net"
	"strings"
	"testing"
	"time"

	"lookly/internal/app"
	"lookly/internal/config/configtest"
	"lookly/internal/legal"
)

// finalLegalTexts are final legal texts written for these tests (no real
// legal text), with the change applied to their only paragraph.
func finalLegalTexts(t *testing.T, paragraph string) legal.Texts {
	t.Helper()
	const version = "2027-01-10.1"
	raw, err := json.Marshal(map[string]any{
		"version": version, "effectiveDate": "2027-01-10", "draft": false,
		"documents": []any{map[string]any{
			"id": "privacy", "title": "Fixture policy",
			"sections": []any{map[string]any{"heading": "Fixture", "paragraphs": []string{paragraph}}},
		}},
	})
	if err != nil {
		t.Fatal(err)
	}
	return legal.Texts{Version: version, Documents: raw}
}

// draftLegalTexts are texts counsel has not approved, written for these tests:
// a draft version, marked as a draft.
func draftLegalTexts(t *testing.T) legal.Texts {
	t.Helper()
	texts := finalLegalTexts(t, "Fixture text.")
	version := texts.Version + "-draft"
	raw := strings.Replace(string(texts.Documents), `"draft":false`, `"draft":true`, 1)
	raw = strings.Replace(raw, `"`+texts.Version+`"`, `"`+version+`"`, 1)
	return legal.Texts{Version: version, Documents: []byte(raw)}
}

// productionVars is a valid production configuration whose database is down.
func productionVars(t *testing.T) map[string]string {
	return configtest.Env(map[string]string{
		"LOOKLY_ENV":        "production",
		"LOOKLY_HTTP_ADDR":  freeAddr(t),
		"DATABASE_URL":      "postgresql://lookly@127.0.0.1:1/lookly?sslmode=disable", // nothing listens there
		"STORAGE_LOCAL_DIR": t.TempDir(),
		"AI_LLM_PROVIDER":   "mock", "AI_VISION_PROVIDER": "mock", "AI_ALLOW_MOCK_IN_PRODUCTION": "1",
	})
}

// refused runs a command that must refuse to start for the legal texts: exit
// 2 at once, one message naming the reason, nothing listening. A command
// that starts instead is stopped after two seconds and reported.
func refused(t *testing.T, name string, run func(ctx context.Context, stdout, stderr *syncBuffer) int, addr, reason string) {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	stdout, stderr, done := &syncBuffer{}, &syncBuffer{}, make(chan int, 1)
	go func() { done <- run(ctx, stdout, stderr) }()
	var code int
	select {
	case code = <-done:
	case <-time.After(time.Second):
		if c, err := net.DialTimeout("tcp", addr, 200*time.Millisecond); err == nil {
			c.Close()
			t.Errorf("%s: it listens on the address", name)
		}
		code = <-done
		t.Errorf("%s: still running after a second (exit %d once stopped)", name, code)
	}
	msg := stderr.String()
	if code != 2 || !strings.Contains(msg, "LOOKLY_ENV=production") || !strings.Contains(msg, reason) ||
		!strings.Contains(msg, "docs/release/legal-update.md") || strings.Count(msg, "\n") != 1 {
		t.Errorf("%s: exit %d, stderr %q, stdout %q", name, code, msg, stdout.String())
	}
}

// No command that serves users starts in production with draft texts (D7).
func TestProductionRefusesDraftLegalTexts(t *testing.T) {
	t.Parallel()
	for _, args := range [][]string{{"serve"}, {"worker"}, {"demo-seed", "--manifest", "/nonexistent/manifest.json"}} {
		vars := productionVars(t)
		refused(t, args[0], func(ctx context.Context, stdout, stderr *syncBuffer) int {
			return app.RunWithLegalTexts(ctx, args, env(vars), draftLegalTexts(t), stdout, stderr)
		}, vars["LOOKLY_HTTP_ADDR"], `the version "2027-01-10.1-draft" is a draft`)
	}
}

func TestProductionRefusesLegalTextsThatAreNotFinal(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		texts  legal.Texts
		reason string
	}{
		"a placeholder":    {finalLegalTexts(t, "Provided by [Kompaniya nomi]."), `"[Kompaniya nomi]" at documents[0].sections[0].paragraphs[0]`},
		"unreadable texts": {legal.Texts{Version: "2027-01-10.1", Documents: []byte("not json")}, "the legal texts cannot be read"},
		"no texts":         {legal.Texts{Version: "2027-01-10.1"}, "the legal texts cannot be read"},
	} {
		for _, command := range []string{"serve", "worker"} {
			vars := productionVars(t)
			refused(t, name+", "+command, func(ctx context.Context, stdout, stderr *syncBuffer) int {
				return app.RunWithLegalTexts(ctx, []string{command}, env(vars), c.texts, stdout, stderr)
			}, vars["LOOKLY_HTTP_ADDR"], c.reason)
		}
	}
}

// listens runs serve until it listens, then stops it, and returns its log.
func listens(t *testing.T, vars map[string]string, run func(ctx context.Context, stdout, stderr *syncBuffer) int) string {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	stdout, stderr, done := &syncBuffer{}, &syncBuffer{}, make(chan int, 1)
	go func() { done <- run(ctx, stdout, stderr) }()
	deadline := time.Now().Add(5 * time.Second)
	for {
		if c, err := net.DialTimeout("tcp", vars["LOOKLY_HTTP_ADDR"], 100*time.Millisecond); err == nil {
			c.Close()
			break
		}
		select {
		case code := <-done:
			cancel()
			t.Fatalf("serve exited %d: %s%s", code, stderr.String(), stdout.String())
		default:
		}
		if time.Now().After(deadline) {
			cancel()
			t.Fatalf("serve did not start: %s%s", stderr.String(), stdout.String())
		}
		time.Sleep(20 * time.Millisecond)
	}
	cancel()
	<-done
	return stdout.String()
}

// Final texts, a URL among them, start production.
func TestProductionStartsWithFinalLegalTexts(t *testing.T) {
	t.Parallel()
	vars := productionVars(t)
	texts := finalLegalTexts(t, "See https://example.com/privacy.")
	log := listens(t, vars, func(ctx context.Context, stdout, stderr *syncBuffer) int {
		return app.RunWithLegalTexts(ctx, []string{"serve"}, env(vars), texts, stdout, stderr)
	})
	if !strings.Contains(log, `"msg":"starting"`) {
		t.Errorf("log %s", log)
	}
}

// Production, staging and test servers start with the texts they are built with.
func TestEveryServerStartsWithTheCurrentLegalTexts(t *testing.T) {
	t.Parallel()
	for _, environment := range []string{"production", "staging", "test"} {
		vars := productionVars(t)
		vars["LOOKLY_ENV"] = environment
		listens(t, vars, func(ctx context.Context, stdout, stderr *syncBuffer) int {
			return app.Run(ctx, []string{"serve"}, env(vars), stdout, stderr)
		})
	}
}
