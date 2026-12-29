//go:build integration

package httpapi_test

import (
	"context"
	"fmt"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/golden"
)

// Every AI provider call leaves a record (B8.4): through the stylist's
// answer against a stand-in of OpenAI, a refused call and an answered one
// each leave one, with the part, provider, model, outcome, error code and
// tokens, and nothing of the user or the text.
func TestEachAIProviderCallLeavesARecord(t *testing.T) {
	t.Parallel()
	w := newChatWorld(t, chatOptions{}, failsWith(http.StatusUnauthorized), grounded())
	// The job's first attempt is refused, its second answered.
	w.chat(map[string]any{"message": "Ertaga nima kiyay?"})

	records := aiCalls(t, w.api)
	want := []string{
		"map[costUsd:<nil> errorCode:auth feature:stylist_chat inputTokens:<nil> model:gpt-stylist-test outcome:error outputTokens:<nil> provider:openai]",
		"map[costUsd:<nil> errorCode:<nil> feature:stylist_chat inputTokens:900 model:gpt-stylist-test outcome:ok outputTokens:120 provider:openai]",
	}
	if got := fmt.Sprint(records); got != "["+strings.Join(want, " ")+"]" {
		t.Errorf("records:\n%s\nwant:\n%s", got, strings.Join(want, "\n"))
	}
	if w.calls() != 2 {
		t.Errorf("the stand-in was asked %d times, want 2", w.calls())
	}
	for _, word := range []string{w.user, w.m.email, "Ertaga"} {
		if strings.Contains(fmt.Sprint(records), word) {
			t.Errorf("the records hold %q", word)
		}
	}
}

// aiCalls are the AI call records, the oldest first, without the id, time
// and time taken.
func aiCalls(t *testing.T, a *api) []map[string]any {
	t.Helper()
	rows, err := a.pool.Query(context.Background(), `SELECT to_jsonb(c) - 'id' - 'at' - 'latencyMs' FROM "AiCall" c ORDER BY c."id"`)
	if err != nil {
		t.Fatal(err)
	}
	records, err := pgx.CollectRows(rows, pgx.RowTo[map[string]any])
	if err != nil {
		t.Fatal(err)
	}
	return records
}

// A provider slower than the stylist's attempt: the attempt's own time
// limit ends the call, and its record is a timeout (not a caller who left).
func TestACallTheAttemptsTimeLimitEndsIsRecordedAsATimeout(t *testing.T) {
	t.Parallel()
	w := newChatWorld(t, chatOptions{deadline: 1500 * time.Millisecond, delay: 3 * time.Second}, grounded())
	sent := w.send(map[string]any{"message": "Salom"}, "")
	w.is(sent, http.StatusAccepted, "")
	if err := w.stylist.Answer(context.Background(), sentMessage(t, sent)["id"].(string), true); err != nil {
		t.Fatal(err)
	}
	want := "[map[costUsd:<nil> errorCode:timeout feature:stylist_chat inputTokens:<nil> model:gpt-stylist-test outcome:timeout outputTokens:<nil> provider:openai]]"
	if got := fmt.Sprint(aiCalls(t, w.api)); got != want {
		t.Errorf("records %s, want %s", got, want)
	}
}

// The mock answers without a provider and leaves no record.
func TestTheMockLeavesNoRecord(t *testing.T) {
	t.Parallel()
	w := newChatWorld(t, chatOptions{mock: true})
	w.chat(map[string]any{"message": "Salom"})
	if got := aiCalls(t, w.api); len(got) != 0 {
		t.Errorf("the mock left records: %v", got)
	}
}

// Each colour analysis (the app's own, no model asked) that counts against
// the day's leaves a record: one that made a profile and one whose selfie
// showed too little skin. No tokens and no cost. A file its header refuses
// is not counted and leaves none (no free way to fill the records).
func TestEachCountedColourAnalysisLeavesARecord(t *testing.T) {
	t.Parallel()
	g := golden.LoadColor(t)
	a := newAPI(t, apiOptions{colorProfile: true})
	m := a.mobileRegister(nil)
	a.is(a.do(analyzeCall(t, m, filePart("s.png", "image/png", []byte("not a picture at all")))), http.StatusUnprocessableEntity, "INVALID_IMAGE")
	a.is(a.do(analyzeCall(t, m, filePart("selfie.png", "image/png", selfiePNG(t, g, "largest")))), http.StatusOK, "")
	a.is(a.do(analyzeCall(t, m, filePart("s.png", "image/png", selfiePNG(t, g, "skin in two cells, under the central share")))), http.StatusUnprocessableEntity, "SKIN_NOT_VISIBLE")
	want := "[map[costUsd:<nil> errorCode:<nil> feature:color_analysis inputTokens:<nil> model:color-analysis-v2 outcome:ok outputTokens:<nil> provider:deterministic]" +
		" map[costUsd:<nil> errorCode:invalid_request feature:color_analysis inputTokens:<nil> model:color-analysis-v2 outcome:error outputTokens:<nil> provider:deterministic]]"
	if got := fmt.Sprint(aiCalls(t, a)); got != want {
		t.Errorf("records:\n%s\nwant:\n%s", got, want)
	}
	// The monitoring still sees the refused file (as the Next.js server's).
	if !strings.Contains(a.logs(), `"feature":"color_analysis","provider":"deterministic","model":"color-analysis-v2","outcome":"error"`) {
		t.Errorf("the refused file is not told to the monitoring: %s", a.logs())
	}
}
