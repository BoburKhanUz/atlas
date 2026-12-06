package clienterrors

import (
	"bytes"
	"context"
	"encoding/json"
	"log/slog"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ratelimit"
)

// allow lets every request through.
type allow struct{}

func (allow) Take(context.Context, ...ratelimit.Hit) (ratelimit.Decision, error) {
	return ratelimit.Decision{Allowed: true}, nil
}

// The stored copy is the log line's texts without the stack: the same
// cleaning, so a rule reaches both.
func TestTheStoredCopyIsTheLogLineWithoutTheStack(t *testing.T) {
	t.Parallel()
	os, stack, route := "Android 14", "#0 at aziza@example.uz", "/item/cm0abcdefghijklmnop12?x=1"
	at := time.Date(2026, 11, 28, 12, 0, 0, 0, time.FixedZone("UTC+5", 5*3600))
	r := Report{Platform: "android", AppVersion: "1.0.0", OSVersion: &os, Kind: "flutter", Fatal: true,
		ErrorType: "Bearer abc.def", Message: "for aziza@example.uz", Stack: &stack, Route: &route, OccurredAt: &at}
	got := stored(r)
	logged := map[string]string{}
	for _, a := range Fields(r) {
		logged[a.Key] = a.Value.String()
	}
	if got.ErrorType != logged["errorType"] || got.Message != logged["message"] || *got.Route != logged["route"] ||
		*got.OsVersion != logged["osVersion"] || got.Platform != logged["platform"] || got.Kind != logged["kind"] || got.AppVersion != logged["appVersion"] {
		t.Errorf("stored %+v, logged %v", got, logged)
	}
	if got.Message != "for [REDACTED_EMAIL]" || *got.Route != "/item/:id" || !got.OccurredAt.Equal(at) || got.OccurredAt.Location() != time.UTC {
		t.Errorf("stored %+v", got)
	}
	if logged["stack"] == "" {
		t.Error("the log line lost the stack")
	}
}

// A database that cannot be reached loses the stored copy only: the report
// is logged, the failure is logged, and the request succeeds.
func TestAFailedWriteIsLoggedAndTheRequestSucceeds(t *testing.T) {
	t.Parallel()
	pool, err := pgxpool.New(context.Background(), "postgres://nobody@127.0.0.1:1/none?connect_timeout=1")
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	var out bytes.Buffer
	log := slog.New(slog.NewJSONHandler(&out, nil))
	s := NewService(allow{}, log, NewRecords(pool, log))
	if err := s.Report(context.Background(), "", []Report{{Platform: "ios", AppVersion: "1", Kind: "dart", ErrorType: "E", Message: "m"}}); err != nil {
		t.Fatalf("the request failed: %v", err)
	}
	var messages []string
	for _, line := range strings.Split(strings.TrimSpace(out.String()), "\n") {
		var l map[string]any
		if err := json.Unmarshal([]byte(line), &l); err != nil {
			t.Fatalf("%q: %v", line, err)
		}
		messages = append(messages, l["msg"].(string))
	}
	if strings.Join(messages, "|") != Message+"|client error reports could not be stored" {
		t.Errorf("log lines %q", messages)
	}
}
