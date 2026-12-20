//go:build integration

package httpapi_test

import (
	"encoding/json"
	"net/http"
	"testing"
)

// The size passport (docs/plan/BA1.md): the user's own measurements, one
// passport per account. The sizes themselves are tested in internal/sizes;
// these tests check that the API stores, answers and refuses as the
// contract says.

const sizesPath = "/api/v1/sizes"

func sizesGet(m mobileSession) call {
	return call{method: http.MethodGet, path: sizesPath, mobile: true, bearer: m.accessToken}
}

func sizesPut(m mobileSession, body any) call {
	return call{method: http.MethodPut, path: sizesPath, mobile: true, bearer: m.accessToken, body: body}
}

func sizesDelete(m mobileSession) call {
	return call{method: http.MethodDelete, path: sizesPath, mobile: true, bearer: m.accessToken}
}

// sizeJSON is a part of an answer as compact JSON, for exact comparisons.
func sizeJSON(t *testing.T, v any) string {
	t.Helper()
	raw, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	return string(raw)
}

// passportOf reads the user's passport; nil when they have none.
func (a *api) passportOf(m mobileSession) map[string]any {
	a.t.Helper()
	got := a.do(sizesGet(m))
	a.is(got, http.StatusOK, "")
	if _, has := got.body["passport"]; !has {
		a.t.Fatalf("no passport member: %s", got.raw)
	}
	p, _ := got.body["passport"].(map[string]any)
	return p
}

func (a *api) putPassport(m mobileSession, body map[string]any) map[string]any {
	a.t.Helper()
	got := a.do(sizesPut(m, body))
	a.is(got, http.StatusOK, "")
	return got.body["passport"].(map[string]any)
}

func measurements(t *testing.T, p map[string]any) string {
	t.Helper()
	return sizeJSON(t, []any{p["heightCm"], p["chestCm"], p["waistCm"], p["hipsCm"], p["insideLegCm"], p["footCm"]})
}

func TestANewUserHasNoPassportAndSavingOneGivesTheSizes(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	if p := a.passportOf(m); p != nil {
		t.Fatalf("a new user has a passport: %v", p)
	}
	saved := a.putPassport(m, map[string]any{
		"body": "woman", "heightCm": 165, "chestCm": 88, "waistCm": 71, "hipsCm": 95, "insideLegCm": 81, "footCm": 24.5,
	})
	if saved["body"] != "woman" {
		t.Errorf("body %v", saved["body"])
	}
	if got := measurements(t, saved); got != `[165,88,71,95,81,24.5]` {
		t.Errorf("measurements %s", got)
	}
	// Worked out by hand from docs/plan/BA1.md: chest 88 is RU 44 (S, EU
	// 38); hips 95 are RU 44, within 1 cm of 46; waist 71 is W28, inside
	// leg 81 is L32; a 24.5 cm foot is EU 39, within 2 mm of 39.5.
	want := `{"bottoms":{"between":true,"ru":44},"jeans":{"l":32,"w":28},"shoes":{"between":true,"eu":39,"footCm":24.5},"tops":{"between":false,"eu":38,"letter":"S","ru":44}}`
	if got := sizeJSON(t, saved["sizes"]); got != want {
		t.Errorf("sizes\n got %s\nwant %s", got, want)
	}
	if got := sizeJSON(t, a.passportOf(m)); got != sizeJSON(t, saved) {
		t.Errorf("read back\n got %s\nwant %s", got, sizeJSON(t, saved))
	}
	// Another user still has none.
	if p := a.passportOf(a.mobileRegister(nil)); p != nil {
		t.Errorf("another user sees %v", p)
	}
}

func TestSavingReplacesTheWholePassport(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	a.putPassport(m, map[string]any{"body": "woman", "heightCm": 165, "chestCm": 88, "waistCm": 71, "hipsCm": 95, "insideLegCm": 81, "footCm": 24.5})
	// Measurements not sent are unknown afterwards, as are those sent as null.
	replaced := a.putPassport(m, map[string]any{"body": "man", "chestCm": 104, "waistCm": nil, "footCm": 27})
	if replaced["body"] != "man" {
		t.Errorf("body %v", replaced["body"])
	}
	if got := measurements(t, replaced); got != `[null,104,null,null,null,27]` {
		t.Errorf("measurements %s", got)
	}
	// Chest 104 is RU 52, XL (EU 52 for men); without a waist there is no
	// trousers or jeans size; (27 + 1.5) × 1.5 = 42.75, a quarter up to EU 43.
	want := `{"bottoms":null,"jeans":null,"shoes":{"between":false,"eu":43,"footCm":27},"tops":{"between":false,"eu":52,"letter":"XL","ru":52}}`
	if got := sizeJSON(t, replaced["sizes"]); got != want {
		t.Errorf("sizes\n got %s\nwant %s", got, want)
	}
	// Height alone is kept but gives no size.
	tall := a.putPassport(m, map[string]any{"body": "man", "heightCm": 180})
	if got := measurements(t, tall); got != `[180,null,null,null,null,null]` {
		t.Errorf("measurements %s", got)
	}
	if got := sizeJSON(t, tall["sizes"]); got != `{"bottoms":null,"jeans":null,"shoes":null,"tops":null}` {
		t.Errorf("height alone gave %s", got)
	}
	user := a.userID(m.email)
	if n := query[int](a, `SELECT count(*) FROM "SizePassport" WHERE "userId" = $1`, user); n != 1 {
		t.Errorf("%d passports stored, want 1", n)
	}
}

func TestThePassportIsClearedAndClearingNoneIsFine(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	other := a.mobileRegister(nil)
	a.putPassport(m, map[string]any{"body": "woman", "chestCm": 88})
	a.putPassport(other, map[string]any{"body": "man", "chestCm": 96})
	for range 2 {
		got := a.do(sizesDelete(m))
		a.is(got, http.StatusOK, "")
		if got.body["ok"] != true {
			t.Errorf("delete answered %s", got.raw)
		}
		if p := a.passportOf(m); p != nil {
			t.Errorf("left after delete: %v", p)
		}
	}
	if p := a.passportOf(other); p == nil || p["chestCm"] != float64(96) {
		t.Errorf("the other user's passport changed: %v", p)
	}
}

// Saves at once land one after the other: every one succeeds and one
// passport remains.
func TestConcurrentSavesKeepOnePassport(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	statuses := make(chan int, 10)
	for i := range 10 {
		go func() {
			statuses <- a.do(sizesPut(m, map[string]any{"body": "woman", "chestCm": 80 + i})).status
		}()
	}
	for range 10 {
		if s := <-statuses; s != http.StatusOK {
			t.Errorf("a save answered %d", s)
		}
	}
	user := a.userID(m.email)
	if n := query[int](a, `SELECT count(*) FROM "SizePassport" WHERE "userId" = $1`, user); n != 1 {
		t.Errorf("%d passports stored, want 1", n)
	}
}

func TestThePassportGoesWithTheAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	a.putPassport(m, map[string]any{"body": "woman", "chestCm": 88})
	a.exec(`DELETE FROM "User" WHERE id = $1`, user)
	if n := query[int](a, `SELECT count(*) FROM "SizePassport" WHERE "userId" = $1`, user); n != 0 {
		t.Errorf("%d passports left after the account was deleted", n)
	}
}

func TestThePassportRefusesMalformedRequests(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	kept := a.putPassport(m, map[string]any{"body": "woman", "chestCm": 88})
	valid := func(extra map[string]any) map[string]any {
		body := map[string]any{"body": "man"}
		for k, v := range extra {
			body[k] = v
		}
		return body
	}
	for _, c := range []struct {
		name string
		body any
		path string
	}{
		{"no body", map[string]any{"chestCm": 90}, "body"},
		{"a null body", map[string]any{"body": nil}, "body"},
		{"a child's body", map[string]any{"body": "girl"}, "body"},
		{"an unknown body", map[string]any{"body": "robot"}, "body"},
		{"a height below 100", valid(map[string]any{"heightCm": 99}), "heightCm"},
		{"a height above 230", valid(map[string]any{"heightCm": 231}), "heightCm"},
		{"a chest below 60", valid(map[string]any{"chestCm": 59}), "chestCm"},
		{"a chest above 180", valid(map[string]any{"chestCm": 181}), "chestCm"},
		{"a chest of 88.5", valid(map[string]any{"chestCm": 88.5}), "chestCm"},
		{"a waist as text", valid(map[string]any{"waistCm": "70"}), "waistCm"},
		{"a waist below 45", valid(map[string]any{"waistCm": 44}), "waistCm"},
		{"a waist above 180", valid(map[string]any{"waistCm": 181}), "waistCm"},
		{"hips below 60", valid(map[string]any{"hipsCm": 59}), "hipsCm"},
		{"hips above 190", valid(map[string]any{"hipsCm": 191}), "hipsCm"},
		{"an inside leg below 50", valid(map[string]any{"insideLegCm": 49}), "insideLegCm"},
		{"an inside leg above 110", valid(map[string]any{"insideLegCm": 111}), "insideLegCm"},
		{"a foot below 15", valid(map[string]any{"footCm": 14.9}), "footCm"},
		{"a foot above 35", valid(map[string]any{"footCm": 35.1}), "footCm"},
		{"a foot with two decimals", valid(map[string]any{"footCm": 24.55}), "footCm"},
	} {
		got := a.do(sizesPut(m, c.body))
		a.is(got, http.StatusBadRequest, "VALIDATION_ERROR")
		details, _ := got.body["details"].([]any)
		if len(details) == 0 || details[0].(map[string]any)["path"] != c.path {
			t.Errorf("%s: %s", c.name, got.raw)
		}
	}
	a.is(a.do(sizesPut(m, "{")), http.StatusBadRequest, "BAD_REQUEST")
	a.is(a.do(sizesPut(m, "[]")), http.StatusBadRequest, "VALIDATION_ERROR")
	if got := sizeJSON(t, a.passportOf(m)); got != sizeJSON(t, kept) {
		t.Errorf("a refused request changed the passport: %s", got)
	}
	// Signed out: refused before anything is read.
	for _, c := range []call{
		{method: http.MethodGet, path: sizesPath, mobile: true},
		{method: http.MethodPut, path: sizesPath, mobile: true, body: valid(nil)},
		{method: http.MethodDelete, path: sizesPath, mobile: true},
	} {
		a.is(a.do(c), http.StatusUnauthorized, "UNAUTHORIZED")
	}
	if got := sizeJSON(t, a.passportOf(m)); got != sizeJSON(t, kept) {
		t.Errorf("a signed-out request changed the passport: %s", got)
	}
}

func TestThePassportAcceptsItsEdgesAndIgnoresUnknownMembers(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	low := a.putPassport(m, map[string]any{
		"body": "woman", "heightCm": 100, "chestCm": 60, "waistCm": 45, "hipsCm": 60, "insideLegCm": 50, "footCm": 15.0,
		"name": "ignored", "relation": "child",
	})
	if got := measurements(t, low); got != `[100,60,45,60,50,15]` {
		t.Errorf("low edges %s", got)
	}
	for _, k := range []string{"name", "relation"} {
		if _, has := low[k]; has {
			t.Errorf("an unknown member came back: %v", low)
		}
	}
	high := a.putPassport(m, map[string]any{
		"body": "man", "heightCm": 230, "chestCm": 180, "waistCm": 180, "hipsCm": 190, "insideLegCm": 110, "footCm": 35.0,
	})
	if got := measurements(t, high); got != `[230,180,180,190,110,35]` {
		t.Errorf("high edges %s", got)
	}
}
