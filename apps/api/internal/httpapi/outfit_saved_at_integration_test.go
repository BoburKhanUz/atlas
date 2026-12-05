//go:build integration

package httpapi_test

import (
	"net/http"
	"testing"
	"time"

	"lookly/internal/dbtest"
)

// An outfit keeps when it was saved (B8.5: the dashboard counts the
// outfits saved in a period): stored saved, saved later by a change or by
// feedback; saving it again keeps the first time; unsaving forgets it.
func TestAnOutfitKeepsWhenItWasSaved(t *testing.T) {
	t.Parallel()
	a, m, _ := wearer(t, apiOptions{})
	savedAt := func(id string) *time.Time {
		return query[*time.Time](a, `SELECT "savedAt" FROM "Outfit" WHERE id = $1`, id)
	}
	at := func(minute int) time.Time {
		at := outfitT0.Add(time.Duration(minute) * time.Minute)
		dbtest.SetClock(t, a.pool, at)
		return at
	}
	is := func(step, id string, want *time.Time) {
		t.Helper()
		got := savedAt(id)
		if (got == nil) != (want == nil) || got != nil && !got.Equal(*want) {
			t.Errorf("%s: savedAt %v, want %v", step, got, want)
		}
	}

	stored := at(1)
	saved := a.save(m, map[string]any{"items": casualPieces, "isSaved": true})
	is("stored saved", saved, &stored)
	at(2)
	unsaved := a.save(m, map[string]any{"items": casualPieces})
	is("stored unsaved", unsaved, nil)

	later := at(3)
	a.is(a.do(outfitCall(m, http.MethodPatch, unsaved, map[string]any{"isSaved": true})), http.StatusOK, "")
	is("saved by a change", unsaved, &later)
	at(4)
	a.is(a.do(outfitCall(m, http.MethodPatch, unsaved, map[string]any{"isSaved": true})), http.StatusOK, "")
	a.is(a.do(outfitCall(m, http.MethodPatch, unsaved, map[string]any{"name": "Ish uchun"})), http.StatusOK, "")
	is("saved again, renamed", unsaved, &later)
	at(5)
	a.is(a.do(outfitCall(m, http.MethodPatch, unsaved, map[string]any{"isSaved": false})), http.StatusOK, "")
	is("unsaved by a change", unsaved, nil)

	byFeedback := at(6)
	a.is(a.do(feedbackCall(m, unsaved, map[string]any{"feedback": "saved"})), http.StatusCreated, "")
	is("saved by feedback", unsaved, &byFeedback)
	at(7)
	a.is(a.do(feedbackCall(m, unsaved, map[string]any{"feedback": "saved"})), http.StatusCreated, "")
	a.is(a.do(feedbackCall(m, unsaved, map[string]any{"feedback": "liked"})), http.StatusCreated, "")
	is("saved again by feedback, liked", unsaved, &byFeedback)
	at(8)
	a.is(a.do(feedbackCall(m, unsaved, map[string]any{"feedback": "rejected"})), http.StatusCreated, "")
	is("rejected", unsaved, nil)
	is("the other outfit", saved, &stored)

	// The database refuses a saved outfit without a time, and a time on an
	// outfit that is not saved.
	for _, bad := range []string{
		`UPDATE "Outfit" SET "savedAt" = NULL WHERE id = $1`,
		`UPDATE "Outfit" SET "isSaved" = false WHERE id = $1`,
	} {
		if _, err := a.pool.Exec(t.Context(), bad, saved); err == nil {
			t.Errorf("%s: accepted", bad)
		}
	}
}

// Each sign-in or refresh records the Tashkent day the user used the app,
// with the day's first time; a deleted account's days go with it.
func TestEachSessionRecordsTheDayTheUserWasActive(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	// 23:30 in Tashkent on 26 November: the day is the 26th.
	first := time.Date(2026, 11, 26, 18, 30, 0, 0, time.UTC)
	dbtest.SetClock(t, a.pool, first)
	a.gate.Now = func() time.Time { return first }
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	days := func() string {
		return query[string](a, `SELECT COALESCE(string_agg(day::text || ' ' || to_char("firstAt" AT TIME ZONE 'UTC', 'HH24:MI'), ', ' ORDER BY day), '')
			FROM "UserActiveDay" WHERE "userId" = $1`, user)
	}
	if got := days(); got != "2026-11-26 18:30" {
		t.Fatalf("after registering: %q", got)
	}
	// A refresh the same Tashkent day keeps its first time; one after
	// midnight (19:00 UTC) starts the 27th.
	for _, at := range []time.Time{first.Add(20 * time.Minute), first.Add(40 * time.Minute)} {
		dbtest.SetClock(t, a.pool, at)
		a.gate.Now = func() time.Time { return at }
		got := a.refreshMobile(m.refreshToken)
		a.is(got, http.StatusOK, "")
		m.refreshToken = got.text("refreshToken")
	}
	if got := days(); got != "2026-11-26 18:30, 2026-11-27 19:10" {
		t.Fatalf("after two refreshes: %q", got)
	}
	a.exec(`DELETE FROM "User" WHERE id = $1`, user)
	if n := query[int](a, `SELECT count(*) FROM "UserActiveDay" WHERE "userId" = $1`, user); n != 0 {
		t.Errorf("%d days left after the account was deleted", n)
	}
}
