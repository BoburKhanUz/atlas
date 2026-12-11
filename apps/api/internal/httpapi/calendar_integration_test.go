//go:build integration

package httpapi_test

import (
	"net/http"
	"strings"
	"testing"
	"time"

	"lookly/internal/dbtest"
)

// The outfit calendar (docs/plan/G3.md).

const calendarPath = "/api/v1/calendar"

func calendarRead(m mobileSession, from, to string) call {
	return call{method: http.MethodGet, path: calendarPath + "?from=" + from + "&to=" + to, contract: calendarPath, mobile: true, bearer: m.accessToken}
}

func calendarPut(m mobileSession, date string, body any) call {
	return call{method: http.MethodPut, path: calendarPath + "/" + date, contract: calendarPath + "/{date}", mobile: true, bearer: m.accessToken, body: body}
}

func calendarClear(m mobileSession, date string) call {
	return call{method: http.MethodDelete, path: calendarPath + "/" + date, contract: calendarPath + "/{date}", mobile: true, bearer: m.accessToken}
}

func dayBody(outfitID string, worn bool) map[string]any {
	return map[string]any{"outfitId": outfitID, "worn": worn}
}

// calendarAt is a wearer whose server clock (and the database's) stands at
// now, with one saved outfit.
func calendarAt(t *testing.T, now time.Time) (*api, mobileSession, string, string) {
	t.Helper()
	a := newAPI(t, apiOptions{now: func() time.Time { return now }})
	dbtest.SetClock(t, a.pool, now)
	a.gate.Now = func() time.Time { return now }
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	for _, row := range closet() {
		a.insertItem(user, row)
	}
	outfit := a.save(m, map[string]any{"items": casualPieces, "occasion": "casual", "name": "Dam olish", "isSaved": true})
	return a, m, user, outfit
}

// days is what the calendar reads, "date outfit worn" per day.
func (a *api) days(m mobileSession, from, to string) string {
	a.t.Helper()
	got := a.do(calendarRead(m, from, to))
	a.is(got, http.StatusOK, "")
	var lines []string
	for _, raw := range got.body["days"].([]any) {
		day := raw.(map[string]any)
		outfit := day["outfit"].(map[string]any)
		worn := "planned"
		if day["worn"].(bool) {
			worn = "worn"
		}
		lines = append(lines, day["date"].(string)+" "+outfit["id"].(string)+" "+worn)
	}
	return strings.Join(lines, ", ")
}

// 09:00 UTC on 27 November is 14:00 in Tashkent: today is the 27th.
var calendarNow = time.Date(2026, 11, 27, 9, 0, 0, 0, time.UTC)

func TestAnOutfitIsPlannedOnADayAndReadBackWithItsItems(t *testing.T) {
	t.Parallel()
	a, m, _, outfit := calendarAt(t, calendarNow)
	got := a.do(calendarPut(m, "2026-11-30", dayBody(outfit, false)))
	a.is(got, http.StatusOK, "")
	day := got.body["day"].(map[string]any)
	if day["date"] != "2026-11-30" || day["worn"] != false {
		t.Fatalf("day %s", got.raw)
	}
	summary := day["outfit"].(map[string]any)
	if summary["id"] != outfit || summary["name"] != "Dam olish" || len(summary["items"].([]any)) != 4 {
		t.Fatalf("outfit %v", summary)
	}
	read := a.do(calendarRead(m, "2026-11-01", "2026-12-31"))
	a.is(read, http.StatusOK, "")
	days := read.body["days"].([]any)
	if len(days) != 1 || days[0].(map[string]any)["outfit"].(map[string]any)["items"] == nil {
		t.Fatalf("read %s", read.raw)
	}
	// Days outside the range are not read.
	if got := a.days(m, "2026-12-01", "2026-12-31"); got != "" {
		t.Errorf("December: %q", got)
	}
}

// A plan from today to 60 days ahead; worn from 30 days back to today; a
// past day only as worn.
func TestTheCalendarsWindowsCountFromTheTashkentDate(t *testing.T) {
	t.Parallel()
	a, m, _, outfit := calendarAt(t, calendarNow)
	for _, c := range []struct {
		date    string
		worn    bool
		status  int
		message string
	}{
		{"2026-11-27", false, 200, ""},
		{"2027-01-26", false, 200, ""}, // today + 60
		{"2027-01-27", false, 400, "Obrazni bugundan 60 kungacha bo‘lgan kunga rejalashtirish mumkin"},
		{"2026-11-26", false, 400, "O‘tgan kunga faqat kiyilgan obraz qo‘yiladi"},
		{"2026-11-27", true, 200, ""},
		{"2026-10-28", true, 200, ""}, // today − 30
		{"2026-10-27", true, 400, "«Kiydim» faqat bugun va o‘tgan 30 kun uchun belgilanadi"},
		{"2026-11-28", true, 400, "«Kiydim» faqat bugun va o‘tgan 30 kun uchun belgilanadi"},
	} {
		got := a.do(calendarPut(m, c.date, dayBody(outfit, c.worn)))
		if c.status == 200 {
			a.is(got, http.StatusOK, "")
			continue
		}
		a.is(got, http.StatusBadRequest, "VALIDATION_ERROR")
		if got.text("error") != c.message {
			t.Errorf("%s worn=%v: %q", c.date, c.worn, got.text("error"))
		}
	}
	if got := a.days(m, "2026-10-27", "2026-12-27"); got != "2026-10-28 "+outfit+" worn, 2026-11-27 "+outfit+" worn" {
		t.Errorf("the days: %q", got)
	}
	if got := a.days(m, "2027-01-01", "2027-01-31"); got != "2027-01-26 "+outfit+" planned" {
		t.Errorf("January: %q", got)
	}
}

// At 19:30 UTC it is already the next day in Tashkent.
func TestTodayIsTheTashkentDateNotTheUTCOne(t *testing.T) {
	t.Parallel()
	a, m, _, outfit := calendarAt(t, time.Date(2026, 11, 27, 19, 30, 0, 0, time.UTC))
	a.is(a.do(calendarPut(m, "2026-11-28", dayBody(outfit, true))), http.StatusOK, "")
	got := a.do(calendarPut(m, "2026-11-27", dayBody(outfit, false)))
	a.is(got, http.StatusBadRequest, "VALIDATION_ERROR")
}

// A day has one outfit: another replaces it, worn or not; undoing "worn"
// today keeps the plan; clearing removes it, and clearing an empty day is
// fine.
func TestADayHoldsOneOutfitThatIsReplacedOrCleared(t *testing.T) {
	t.Parallel()
	a, m, _, first := calendarAt(t, calendarNow)
	second := a.save(m, map[string]any{"items": casualPieces, "occasion": "work", "isSaved": true})
	a.is(a.do(calendarPut(m, "2026-11-27", dayBody(first, false))), http.StatusOK, "")
	a.is(a.do(calendarPut(m, "2026-11-27", dayBody(second, true))), http.StatusOK, "")
	if got := a.days(m, "2026-11-27", "2026-11-27"); got != "2026-11-27 "+second+" worn" {
		t.Fatalf("replaced: %q", got)
	}
	a.is(a.do(calendarPut(m, "2026-11-27", dayBody(second, false))), http.StatusOK, "")
	if got := a.days(m, "2026-11-27", "2026-11-27"); got != "2026-11-27 "+second+" planned" {
		t.Fatalf("not worn after all: %q", got)
	}
	got := a.do(calendarClear(m, "2026-11-27"))
	a.is(got, http.StatusOK, "")
	if got.body["ok"] != true {
		t.Errorf("clear: %s", got.raw)
	}
	if got := a.days(m, "2026-11-27", "2026-11-27"); got != "" {
		t.Errorf("after clearing: %q", got)
	}
	a.is(a.do(calendarClear(m, "2026-11-27")), http.StatusOK, "")
	if n := query[int](a, `SELECT count(*) FROM "OutfitDay"`); n != 0 {
		t.Errorf("%d rows", n)
	}
}

func TestOnlyTheUsersOwnSavedOutfitGoesOnTheirCalendar(t *testing.T) {
	t.Parallel()
	a, m, _, outfit := calendarAt(t, calendarNow)
	unsaved := a.save(m, map[string]any{"items": casualPieces, "occasion": "casual"})
	other := a.mobileRegister(nil)

	// Another user's outfit is not found; neither is one that does not exist.
	a.is(a.do(calendarPut(other, "2026-11-27", dayBody(outfit, false))), http.StatusNotFound, "NOT_FOUND")
	a.is(a.do(calendarPut(m, "2026-11-27", dayBody("no-such-outfit", false))), http.StatusNotFound, "NOT_FOUND")
	got := a.do(calendarPut(m, "2026-11-27", dayBody(unsaved, false)))
	a.is(got, http.StatusBadRequest, "VALIDATION_ERROR")
	if got.text("error") != "Avval obrazni saqlang" {
		t.Errorf("unsaved: %q", got.text("error"))
	}
	// One user's days are never another's, read or cleared.
	a.is(a.do(calendarPut(m, "2026-11-27", dayBody(outfit, false))), http.StatusOK, "")
	if got := a.days(other, "2026-11-01", "2026-11-30"); got != "" {
		t.Errorf("the other user reads %q", got)
	}
	a.is(a.do(calendarClear(other, "2026-11-27")), http.StatusOK, "")
	if got := a.days(m, "2026-11-27", "2026-11-27"); got != "2026-11-27 "+outfit+" planned" {
		t.Errorf("after the other user cleared their day: %q", got)
	}
}

// An outfit taken out of the saved ones can still be marked worn, or not, on
// a day it is already on (owner decision, 2026-12-11), but goes on no other
// day.
func TestAnUnsavedOutfitIsStillWornOnItsOwnDays(t *testing.T) {
	t.Parallel()
	a, m, _, outfit := calendarAt(t, calendarNow)
	other := a.save(m, map[string]any{"items": casualPieces, "occasion": "work", "isSaved": true})
	a.is(a.do(calendarPut(m, "2026-11-26", dayBody(outfit, true))), http.StatusOK, "")
	a.is(a.do(calendarPut(m, "2026-11-27", dayBody(outfit, false))), http.StatusOK, "")
	a.is(a.do(calendarPut(m, "2026-11-28", dayBody(other, false))), http.StatusOK, "")
	a.is(a.do(outfitCall(m, http.MethodPatch, outfit, map[string]any{"isSaved": false})), http.StatusOK, "")

	got := a.do(calendarPut(m, "2026-11-27", dayBody(outfit, true)))
	a.is(got, http.StatusOK, "")
	if day := got.body["day"].(map[string]any); day["worn"] != true {
		t.Errorf("worn today: %s", got.raw)
	}
	a.is(a.do(calendarPut(m, "2026-11-27", dayBody(outfit, false))), http.StatusOK, "")
	a.is(a.do(calendarPut(m, "2026-11-26", dayBody(outfit, true))), http.StatusOK, "")
	if got := a.days(m, "2026-11-26", "2026-11-27"); got != "2026-11-26 "+outfit+" worn, 2026-11-27 "+outfit+" planned" {
		t.Fatalf("its own days: %q", got)
	}
	// Not on an empty day, past or ahead, and not over another outfit.
	for _, put := range []struct {
		date string
		worn bool
	}{{"2026-11-25", true}, {"2026-11-29", false}, {"2026-11-28", false}} {
		got := a.do(calendarPut(m, put.date, dayBody(outfit, put.worn)))
		a.is(got, http.StatusBadRequest, "VALIDATION_ERROR")
		if got.text("error") != "Avval obrazni saqlang" {
			t.Errorf("%s: %q", put.date, got.text("error"))
		}
	}
	if got := a.days(m, "2026-11-25", "2026-11-29"); got != "2026-11-26 "+outfit+" worn, 2026-11-27 "+outfit+" planned, 2026-11-28 "+other+" planned" {
		t.Errorf("after the refusals: %q", got)
	}
}

// A day goes with its outfit and with the account; an outfit taken out of
// the saved ones stays on its days.
func TestADayGoesWithItsOutfitAndItsAccount(t *testing.T) {
	t.Parallel()
	a, m, user, outfit := calendarAt(t, calendarNow)
	kept := a.save(m, map[string]any{"items": casualPieces, "occasion": "work", "isSaved": true})
	a.is(a.do(calendarPut(m, "2026-11-27", dayBody(outfit, true))), http.StatusOK, "")
	a.is(a.do(calendarPut(m, "2026-11-28", dayBody(kept, false))), http.StatusOK, "")
	a.is(a.do(outfitCall(m, http.MethodPatch, kept, map[string]any{"isSaved": false})), http.StatusOK, "")
	a.is(a.do(outfitCall(m, http.MethodDelete, outfit, nil)), http.StatusOK, "")
	if got := a.days(m, "2026-11-01", "2026-11-30"); got != "2026-11-28 "+kept+" planned" {
		t.Fatalf("after deleting one outfit and unsaving the other: %q", got)
	}
	a.exec(`DELETE FROM "User" WHERE id = $1`, user)
	if n := query[int](a, `SELECT count(*) FROM "OutfitDay" WHERE "userId" = $1`, user); n != 0 {
		t.Errorf("%d days left after the account was deleted", n)
	}
}

func TestTheCalendarRefusesMalformedRequests(t *testing.T) {
	t.Parallel()
	a, m, _, outfit := calendarAt(t, calendarNow)
	for _, c := range []struct {
		name, from, to, message string
	}{
		{"a day that does not exist", "2026-02-30", "2026-03-01", "Sana YYYY-OO-KK ko‘rinishida bo‘lishi kerak"},
		{"another format", "27.11.2026", "2026-11-30", "Sana YYYY-OO-KK ko‘rinishida bo‘lishi kerak"},
		{"a missing end", "2026-11-01", "", "Sana YYYY-OO-KK ko‘rinishida bo‘lishi kerak"},
		{"from after to", "2026-11-30", "2026-11-01", "Boshlanish sanasi tugash sanasidan keyin bo‘lmasligi kerak"},
		{"63 days", "2026-11-01", "2027-01-02", "Oraliq 62 kundan oshmasligi kerak"},
	} {
		got := a.do(calendarRead(m, c.from, c.to))
		a.is(got, http.StatusBadRequest, "VALIDATION_ERROR")
		if got.text("error") != c.message {
			t.Errorf("%s: %q", c.name, got.text("error"))
		}
	}
	// 62 days is the most.
	a.is(a.do(calendarRead(m, "2026-11-01", "2027-01-01")), http.StatusOK, "")

	for _, date := range []string{"2026-13-01", "2026-11-27x", "x"} {
		a.is(a.do(calendarPut(m, date, dayBody(outfit, false))), http.StatusBadRequest, "VALIDATION_ERROR")
		a.is(a.do(calendarClear(m, date)), http.StatusBadRequest, "VALIDATION_ERROR")
	}
	for name, body := range map[string]any{
		"no outfit":       map[string]any{"worn": false},
		"an empty outfit": map[string]any{"outfitId": "  ", "worn": false},
		"no worn":         map[string]any{"outfitId": outfit},
		"worn as text":    map[string]any{"outfitId": outfit, "worn": "true"},
	} {
		if got := a.do(calendarPut(m, "2026-11-27", body)); got.status != http.StatusBadRequest || got.text("code") != "VALIDATION_ERROR" {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
		}
	}
	if n := query[int](a, `SELECT count(*) FROM "OutfitDay"`); n != 0 {
		t.Errorf("%d rows stored by refused requests", n)
	}
}

func TestTheCalendarNeedsASignedInUser(t *testing.T) {
	t.Parallel()
	a, _, _, outfit := calendarAt(t, calendarNow)
	nobody := mobileSession{}
	a.is(a.do(calendarRead(nobody, "2026-11-01", "2026-11-30")), http.StatusUnauthorized, "UNAUTHORIZED")
	a.is(a.do(calendarPut(nobody, "2026-11-27", dayBody(outfit, false))), http.StatusUnauthorized, "UNAUTHORIZED")
	a.is(a.do(calendarClear(nobody, "2026-11-27")), http.StatusUnauthorized, "UNAUTHORIZED")
}
