//go:build integration && perf

package httpapi_test

import (
	"fmt"
	"net/http"
	"slices"
	"testing"
	"time"
)

// The stylist's and the generation's answer times (docs/plan/B12-2.md,
// "Results"): how long a phone waits for POST /stylist/chat and for
// POST /outfits/generate to answer, on the seeded wardrobe of TestPerformance,
// with a provider that takes providerTakes (upload_answer_perf_test.go) to
// answer. Run it with
//
//	LOOKLY_TEST_DATABASE_URL=... go test -race=false -count=1 \
//	  -tags integration,nodynamic,perf -run 'TestChatAnswerTime|TestGenerateAnswerTime' -v ./internal/httpapi/
//
// Before B12 part 2 the stylist answered inside the request (200 with its
// answer) and the generation waited for the stylist to rank and explain the
// outfits; since then both answer at once and the worker asks the provider.
// The same file runs on the stage's start commit (0ffe0f1) with two lines
// changed, both for what came with the stylist's choice: the generation's
// world there is newRankingWorld (not newPickWorld), and its answers carry
// no pickId to check. The provider is a local stand-in (no paid
// call): its time is a stated assumption, not a measurement of a real model.
const answerRounds = 20 // timed requests of each kind, after 3 to warm up

func TestChatAnswerTime(t *testing.T) {
	w := newChatWorld(t, chatOptions{delay: providerTakes}, grounded())
	seedPerfUser(w.api, w.user)
	w.exec(`ANALYZE`)
	times, status := answerTimes(t, func(n int) answer {
		// Each message on a fresh day in a new conversation: the day's
		// limit, the rate and the three answers at a time are limits, not
		// what is measured.
		w.exec(`DELETE FROM "AiUsage"`)
		w.exec(`DELETE FROM "RateLimitBucket"`)
		w.exec(`DELETE FROM "AiConversation"`)
		return w.do(call{path: chatPath, mobile: true, bearer: w.m.accessToken, body: map[string]any{"message": "Bugun ishga nima kiyay?"},
			headers: map[string]string{"Idempotency-Key": fmt.Sprintf("perf-chat-%02d-0123456789abcdef", n)}})
	}, http.StatusOK, http.StatusAccepted)
	t.Logf("chat answer (%d, provider %s): p50 %s  p95 %s  max %s",
		status, providerTakes, roundTime(percentile(times, 50)), roundTime(percentile(times, 95)), roundTime(times[len(times)-1]))
}

func TestGenerateAnswerTime(t *testing.T) {
	// The answer the stylist gave before part 2: a valid ranking of the
	// engine's three outfits (since part 2 the request never waits for it).
	ranking := says(map[string]any{"selectedCandidate": "O2", "ranking": []string{"O2", "O1", "O3"},
		"explanation": "Oq futbolka va bej shim uchrashuvga tinch va toza ko‘rinish beradi.", "needsMoreInfo": false})
	w := newPickWorld(t, pickOptions{delay: providerTakes}, ranking)
	seedPerfUser(w.api, w.user)
	w.exec(`ANALYZE`)
	times, status := answerTimes(t, func(int) answer {
		w.exec(`DELETE FROM "AiUsage"`)
		w.exec(`DELETE FROM "RateLimitBucket"`)
		// No worker runs: the earlier rounds' choices would wait, and past
		// two a generation asks for none (MaxPendingPicksPerUser).
		w.exec(`DELETE FROM "OutfitGeneration"`)
		got := w.do(generateCall(w.m, map[string]any{"occasion": "date"}))
		if got.status == http.StatusOK && got.body["pickId"] == nil {
			t.Fatalf("no choice asked for: %s", got.raw)
		}
		return got
	}, http.StatusOK)
	t.Logf("generate answer (%d, provider %s): p50 %s  p95 %s  max %s",
		status, providerTakes, roundTime(percentile(times, 50)), roundTime(percentile(times, 95)), roundTime(times[len(times)-1]))
}

// answerTimes sends 3 warm-up and answerRounds timed requests and returns
// the timed ones sorted, with the status they answered.
func answerTimes(t *testing.T, send func(n int) answer, statuses ...int) ([]time.Duration, int) {
	t.Helper()
	times := make([]time.Duration, 0, answerRounds)
	status := 0
	for n := range answerRounds + 3 {
		at := time.Now()
		got := send(n)
		took := time.Since(at)
		if !slices.Contains(statuses, got.status) {
			t.Fatalf("request %d: status %d: %s", n, got.status, got.raw)
		}
		status = got.status
		if n >= 3 {
			times = append(times, took)
		}
	}
	slices.Sort(times)
	return times, status
}
