//go:build integration && perf

package httpapi_test

import (
	"fmt"
	"net/http"
	"slices"
	"testing"
	"time"
)

// The upload's answer time (docs/plan/B12.md, "Measured"): how long a phone
// waits for POST /wardrobe/items to answer, on the seeded wardrobe of
// TestPerformance, with a provider that takes providerTakes to analyse. Run
// it with
//
//	LOOKLY_TEST_DATABASE_URL=... go test -race=false -count=1 \
//	  -tags integration,nodynamic,perf -run TestUploadAnswerTime -v ./internal/httpapi/
//
// Before B12 the analysis ran inside the request (201), so the answer took
// the provider's time and the image work; since B12 it runs in the worker
// (202), so the answer is the image work and the stored upload alone. The
// provider is a local stand-in (no paid call): its time is a stated
// assumption, not a measurement of a real model.
const (
	providerTakes = 3 * time.Second
	uploadRounds  = 20 // timed uploads, after 3 to warm up
)

func TestUploadAnswerTime(t *testing.T) {
	slow := func(w http.ResponseWriter) {
		time.Sleep(providerTakes)
		says(jeans())(w)
	}
	w, _ := withProvider(t, nil, slow)
	started := time.Now()
	seedPerfUser(w.api, w.user)
	w.exec(`ANALYZE`)
	t.Logf("seeded the user's %d items in %s", perfItems, time.Since(started).Round(time.Millisecond))
	photo := garmentPhoto(t)

	times := make([]time.Duration, 0, uploadRounds)
	status := 0
	for n := range uploadRounds + 3 {
		// Each upload on a fresh day: the day's analyses and the upload
		// rate are limits, not what is measured.
		w.exec(`DELETE FROM "AiUsage"`)
		w.exec(`DELETE FROM "RateLimitBucket"`)
		// Uploads still analysing count against the user's ten at a time;
		// the table is absent before the analysis moved to a job.
		w.exec(`DO $$ BEGIN IF to_regclass('"WardrobeUpload"') IS NOT NULL THEN DELETE FROM "WardrobeUpload"; END IF; END $$`)
		at := time.Now()
		got := w.send(photo, fmt.Sprintf("perf-upload-%02d-0123456789abcdef", n))
		took := time.Since(at)
		if got.status != http.StatusCreated && got.status != http.StatusAccepted {
			t.Fatalf("upload %d: status %d: %s", n, got.status, got.raw)
		}
		status = got.status
		if n >= 3 {
			times = append(times, took)
		}
	}
	slices.Sort(times)
	t.Logf("upload answer (%d, provider %s): p50 %s  p95 %s  max %s",
		status, providerTakes, roundTime(percentile(times, 50)), roundTime(percentile(times, 95)), roundTime(times[len(times)-1]))
}
