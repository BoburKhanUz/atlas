//go:build integration

package httpapi_test

import (
	"context"
	"fmt"
	"net/http"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5"
)

// Every AI provider call leaves a record (B8.4): through the stylist chat
// against a stand-in of OpenAI, a refused call and an answered one each
// leave one, with the part, provider, model, outcome, error code and
// tokens, and nothing of the user or the text.
func TestEachAIProviderCallLeavesARecord(t *testing.T) {
	t.Parallel()
	w := newChatWorld(t, chatOptions{}, failsWith(http.StatusUnauthorized), grounded())
	w.is(w.chat(map[string]any{"message": "Ertaga nima kiyay?"}, ""), http.StatusServiceUnavailable, "AI_UNAVAILABLE")
	w.is(w.chat(map[string]any{"message": "Ertaga nima kiyay?"}, ""), http.StatusOK, "")

	rows, err := w.pool.Query(context.Background(), `SELECT to_jsonb(c) - 'id' - 'at' - 'latencyMs' FROM "AiCall" c ORDER BY c."id"`)
	if err != nil {
		t.Fatal(err)
	}
	records, err := pgx.CollectRows(rows, pgx.RowTo[map[string]any])
	if err != nil {
		t.Fatal(err)
	}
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
