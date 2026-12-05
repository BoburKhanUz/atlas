//go:build integration

package aicalls_test

import (
	"bytes"
	"context"
	"log/slog"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/aicalls"
	"lookly/internal/config"
	"lookly/internal/dbtest"
	"lookly/migrations"
)

// The server's AI client tells both the monitoring log and the records.
var _ ai.Recorder = (*aicalls.Recorder)(nil)

type row struct {
	at                                time.Time
	feature, provider, model, outcome string
	errorCode                         *string
	latencyMs                         int
	inputTokens, outputTokens         *int
	cost                              *string
}

func rows(ctx context.Context, t *testing.T, pool *pgxpool.Pool) []row {
	t.Helper()
	q, err := pool.Query(ctx, `SELECT at, feature, provider, model, outcome, "errorCode", "latencyMs", "inputTokens", "outputTokens", "costUsd"::text FROM "AiCall" ORDER BY id`)
	if err != nil {
		t.Fatal(err)
	}
	defer q.Close()
	var out []row
	for q.Next() {
		var x row
		if err := q.Scan(&x.at, &x.feature, &x.provider, &x.model, &x.outcome, &x.errorCode, &x.latencyMs, &x.inputTokens, &x.outputTokens, &x.cost); err != nil {
			t.Fatal(err)
		}
		out = append(out, x)
	}
	if err := q.Err(); err != nil {
		t.Fatal(err)
	}
	return out
}

func f(v float64) *float64 { return &v }

func TestEveryCallWritesOneRecord(t *testing.T) {
	t.Parallel()
	pool := dbtest.Empty(t)
	ctx := context.Background()
	if err := migrations.Apply(ctx, pool); err != nil {
		t.Fatal(err)
	}
	dbtest.InstallTestClock(t, pool)
	at := time.Date(2026, 12, 5, 7, 30, 0, 0, time.UTC)
	dbtest.SetClock(t, pool, at)
	var log bytes.Buffer
	r := aicalls.New(pool, slog.New(slog.NewJSONHandler(&log, nil)))
	price := &config.AIPrice{InputUSDPerMTok: 2.5, OutputUSDPerMTok: 10}

	// A success with prices: tokens and cost (1200 in, 300 out:
	// 0.0030 + 0.0030 = 0.006 dollars).
	r.RecordCall(ctx, ai.CallRecord{Feature: ai.StylistChat, Provider: "openai", Model: "gpt-5-mini", Outcome: "ok",
		Latency: 1234567 * time.Microsecond, Attempts: 1, Usage: ai.Usage{InputTokens: f(1200), OutputTokens: f(300), TotalTokens: f(1500)}, Price: price})
	// A success without prices: tokens, no cost (never 0).
	r.RecordCall(ctx, ai.CallRecord{Feature: ai.ClothingAnalysis, Provider: "openai", Model: "gpt-5", Outcome: "ok",
		Latency: 2 * time.Second, Attempts: 1, Usage: ai.Usage{InputTokens: f(800), OutputTokens: f(50)}})
	// A timeout after two attempts, and another failure: no tokens, no cost.
	r.RecordCall(ctx, ai.CallRecord{Feature: ai.OutfitExplanation, Provider: "openai", Model: "gpt-5-mini", Outcome: string(ai.Timeout),
		Latency: 30 * time.Second, Attempts: 2, Price: price})
	r.RecordCall(ctx, ai.CallRecord{Feature: ai.ColorAnalysis, Provider: "openai", Model: "gpt-5", Outcome: string(ai.RateLimited),
		Latency: 150 * time.Millisecond, Attempts: 1, HTTPStatus: 429})
	r.RecordCall(ctx, ai.CallRecord{Feature: ai.StylistChat, Provider: "openai", Model: "gpt-5-mini", Outcome: "error", Latency: time.Millisecond})

	got := rows(ctx, t, pool)
	if len(got) != 5 {
		t.Fatalf("%d records, want 5", len(got))
	}
	str := func(p *string) string {
		if p == nil {
			return "<nil>"
		}
		return *p
	}
	num := func(p *int) int {
		if p == nil {
			return -1
		}
		return *p
	}
	want := []string{
		"stylist_chat openai gpt-5-mini ok <nil> 1235 1200 300 0.006000",
		"clothing_analysis openai gpt-5 ok <nil> 2000 800 50 <nil>",
		"outfit_explanation openai gpt-5-mini timeout timeout 30000 -1 -1 <nil>",
		"color_analysis openai gpt-5 error rate_limited 150 -1 -1 <nil>",
		"stylist_chat openai gpt-5-mini error error 1 -1 -1 <nil>",
	}
	for i, x := range got {
		line := strings.Join([]string{x.feature, x.provider, x.model, x.outcome, str(x.errorCode),
			strconv.Itoa(x.latencyMs), strconv.Itoa(num(x.inputTokens)), strconv.Itoa(num(x.outputTokens)), str(x.cost)}, " ")
		if line != want[i] {
			t.Errorf("record %d:\n got %s\nwant %s", i, line, want[i])
		}
		if !x.at.Equal(at) {
			t.Errorf("record %d at %s, want the database clock %s", i, x.at, at)
		}
	}
}

// A record that cannot be written is logged; the user's request goes on
// (RecordCall returns nothing to fail with), even when the request's own
// context was cancelled after the call.
func TestARecordIsWrittenAfterTheRequestEndsAndAFailureIsOnlyLogged(t *testing.T) {
	t.Parallel()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(context.Background(), pool); err != nil {
		t.Fatal(err)
	}
	var log bytes.Buffer
	r := aicalls.New(pool, slog.New(slog.NewJSONHandler(&log, nil)))
	cancelled, cancel := context.WithCancel(context.Background())
	cancel()
	r.RecordCall(cancelled, ai.CallRecord{Feature: ai.StylistChat, Provider: "openai", Model: "gpt-5-mini", Outcome: string(ai.Cancelled), Latency: time.Second})
	if got := rows(context.Background(), t, pool); len(got) != 1 || got[0].outcome != "error" || got[0].errorCode == nil || *got[0].errorCode != "cancelled" {
		t.Fatalf("the cancelled request's call: %+v", got)
	}

	if _, err := pool.Exec(context.Background(), `DROP TABLE "AiCall"`); err != nil {
		t.Fatal(err)
	}
	r.RecordCall(context.Background(), ai.CallRecord{Feature: ai.StylistChat, Provider: "openai", Model: "gpt-5-mini", Outcome: "ok"})
	if !strings.Contains(log.String(), "ai call record") || !strings.Contains(log.String(), `"level":"ERROR"`) {
		t.Errorf("the failed write was not logged:\n%s", log.String())
	}
}
