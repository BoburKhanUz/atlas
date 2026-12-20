//go:build integration

package httpapi_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"testing"
)

// The size passport (docs/plan/BA1.md). The sizes themselves are tested in
// internal/sizes; these tests check that the API stores, answers and
// refuses as the contract says.

const sizesPath = "/api/v1/sizes"

func sizesList(m mobileSession) call {
	return call{method: http.MethodGet, path: sizesPath, mobile: true, bearer: m.accessToken}
}

func sizesAdd(m mobileSession, body any) call {
	return call{method: http.MethodPost, path: sizesPath, mobile: true, bearer: m.accessToken, body: body}
}

func sizesPatch(m mobileSession, id string, body any) call {
	return call{method: http.MethodPatch, path: sizesPath + "/" + id, contract: sizesPath + "/{id}", mobile: true, bearer: m.accessToken, body: body}
}

func sizesDelete(m mobileSession, id string) call {
	return call{method: http.MethodDelete, path: sizesPath + "/" + id, contract: sizesPath + "/{id}", mobile: true, bearer: m.accessToken}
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

func (a *api) addPerson(m mobileSession, body map[string]any) map[string]any {
	a.t.Helper()
	got := a.do(sizesAdd(m, body))
	a.is(got, http.StatusCreated, "")
	return got.body["person"].(map[string]any)
}

func (a *api) peopleNames(m mobileSession) string {
	a.t.Helper()
	got := a.do(sizesList(m))
	a.is(got, http.StatusOK, "")
	var names []string
	for _, raw := range got.body["people"].([]any) {
		names = append(names, raw.(map[string]any)["name"].(string))
	}
	return strings.Join(names, ", ")
}

func TestAPersonIsAddedWithTheirSizes(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	person := a.addPerson(m, map[string]any{
		"name": "  Dilnoza  ", "relation": "self", "body": "woman",
		"heightCm": 165, "chestCm": 88, "waistCm": 71, "hipsCm": 95, "insideLegCm": 81, "footCm": 24.5,
	})
	if person["name"] != "Dilnoza" || person["relation"] != "self" || person["body"] != "woman" || person["id"] == "" {
		t.Fatalf("person %v", person)
	}
	if got := sizeJSON(t, []any{person["heightCm"], person["chestCm"], person["waistCm"], person["hipsCm"], person["insideLegCm"], person["footCm"]}); got != `[165,88,71,95,81,24.5]` {
		t.Errorf("measurements %s", got)
	}
	// Worked out by hand from docs/plan/BA1.md: chest 88 is RU 44 (S, EU
	// 38); hips 95 are RU 44, within 1 cm of 46; waist 71 is W28, inside
	// leg 81 is L32; a 24.5 cm foot is EU 39, within 2 mm of 39.5.
	want := `{"bottoms":{"between":true,"ru":44},"jeans":{"l":32,"w":28},"kids":null,"shoes":{"between":true,"eu":39,"footCm":24.5},"tops":{"between":false,"eu":38,"letter":"S","ru":44}}`
	if got := sizeJSON(t, person["sizes"]); got != want {
		t.Errorf("sizes\n got %s\nwant %s", got, want)
	}
}

func TestAChildGetsTheHeightSizeAndUnknownMeasurementsGiveNoSize(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	child := a.addPerson(m, map[string]any{"name": "Aziz", "relation": "child", "body": "boy", "heightCm": 112, "chestCm": 60, "footCm": 19})
	want := `{"bottoms":null,"jeans":null,"kids":{"between":false,"height":116},"shoes":{"between":false,"eu":31,"footCm":19},"tops":null}`
	if got := sizeJSON(t, child["sizes"]); got != want {
		t.Errorf("child sizes\n got %s\nwant %s", got, want)
	}
	bare := a.addPerson(m, map[string]any{"name": "Erim", "relation": "spouse", "body": "man"})
	if got := sizeJSON(t, bare["sizes"]); got != `{"bottoms":null,"jeans":null,"kids":null,"shoes":null,"tops":null}` {
		t.Errorf("no measurements gave %s", got)
	}
	if bare["chestCm"] != nil || bare["footCm"] != nil {
		t.Errorf("unknown measurements %v", bare)
	}
}

func TestThePassportListsSelfFirstThenOldestFirst(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	a.addPerson(m, map[string]any{"name": "Ona", "relation": "parent", "body": "woman"})
	a.addPerson(m, map[string]any{"name": "Aziz", "relation": "child", "body": "boy"})
	a.addPerson(m, map[string]any{"name": "Men", "relation": "self", "body": "woman"})
	if got := a.peopleNames(m); got != "Men, Ona, Aziz" {
		t.Errorf("order %q", got)
	}
	// Another user sees none of them.
	other := a.mobileRegister(nil)
	if got := a.peopleNames(other); got != "" {
		t.Errorf("another user sees %q", got)
	}
}

func TestAChangeUpdatesTheSizesAndANullClearsAMeasurement(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	p := a.addPerson(m, map[string]any{"name": "Erim", "relation": "spouse", "body": "man", "chestCm": 96, "waistCm": 86, "footCm": 27})
	id := p["id"].(string)
	got := a.do(sizesPatch(m, id, map[string]any{"chestCm": 104, "waistCm": nil, "name": "Jasur"}))
	a.is(got, http.StatusOK, "")
	changed := got.body["person"].(map[string]any)
	if changed["name"] != "Jasur" || changed["waistCm"] != nil || changed["chestCm"] != float64(104) || changed["footCm"] != float64(27) {
		t.Fatalf("changed %v", changed)
	}
	// Chest 104 is RU 52, XL; without a waist there is no trousers or jeans
	// size; the foot was not named and stays: (27 + 1.5) × 1.5 = 42.75, a
	// quarter up to EU 43.
	want := `{"bottoms":null,"jeans":null,"kids":null,"shoes":{"between":false,"eu":43,"footCm":27},"tops":{"between":false,"eu":52,"letter":"XL","ru":52}}`
	if s := sizeJSON(t, changed["sizes"]); s != want {
		t.Errorf("sizes\n got %s\nwant %s", s, want)
	}
	// The body can change: as a boy, only the height size and shoes count;
	// 140 cm is size 140, and 141 cm would be 146.
	got = a.do(sizesPatch(m, id, map[string]any{"body": "boy", "heightCm": 140}))
	a.is(got, http.StatusOK, "")
	if s := sizeJSON(t, got.body["person"].(map[string]any)["sizes"]); s != `{"bottoms":null,"jeans":null,"kids":{"between":true,"height":140},"shoes":{"between":false,"eu":43,"footCm":27},"tops":null}` {
		t.Errorf("as a boy %s", s)
	}
	// An empty change keeps everything.
	got = a.do(sizesPatch(m, id, map[string]any{}))
	a.is(got, http.StatusOK, "")
	if got.body["person"].(map[string]any)["chestCm"] != float64(104) {
		t.Errorf("an empty change lost the chest: %s", got.raw)
	}
}

func TestAPersonIsDeletedAndAnotherUsersPersonIsNotFound(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	other := a.mobileRegister(nil)
	theirs := a.addPerson(other, map[string]any{"name": "Begona", "relation": "other", "body": "woman"})["id"].(string)
	mine := a.addPerson(m, map[string]any{"name": "Aziz", "relation": "child", "body": "boy"})["id"].(string)

	a.is(a.do(sizesPatch(m, theirs, map[string]any{"name": "X"})), http.StatusNotFound, "NOT_FOUND")
	a.is(a.do(sizesDelete(m, theirs)), http.StatusNotFound, "NOT_FOUND")
	a.is(a.do(sizesPatch(m, "cnosuchperson00000000000", map[string]any{"name": "X"})), http.StatusNotFound, "NOT_FOUND")
	if got := a.peopleNames(other); got != "Begona" {
		t.Errorf("the other user's passport changed: %q", got)
	}

	got := a.do(sizesDelete(m, mine))
	a.is(got, http.StatusOK, "")
	if got.body["ok"] != true {
		t.Errorf("delete answered %s", got.raw)
	}
	a.is(a.do(sizesDelete(m, mine)), http.StatusNotFound, "NOT_FOUND")
	if got := a.peopleNames(m); got != "" {
		t.Errorf("left after delete: %q", got)
	}
}

func TestThePassportHoldsEightPeopleAndOneSelf(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	self := a.addPerson(m, map[string]any{"name": "Men", "relation": "self", "body": "man"})
	second := a.do(sizesAdd(m, map[string]any{"name": "Yana men", "relation": "self", "body": "man"}))
	a.is(second, http.StatusConflict, "CONFLICT")
	if second.body["error"] != "Pasportda siz allaqachon borsiz" {
		t.Errorf("second self: %s", second.raw)
	}
	var child string
	for i := 2; i <= 8; i++ {
		child = a.addPerson(m, map[string]any{"name": fmt.Sprintf("Farzand %d", i), "relation": "child", "body": "girl"})["id"].(string)
	}
	ninth := a.do(sizesAdd(m, map[string]any{"name": "To‘qqizinchi", "relation": "other", "body": "woman"}))
	a.is(ninth, http.StatusConflict, "CONFLICT")
	if ninth.body["error"] != "O‘lcham pasportiga ko‘pi bilan 8 kishi qo‘shiladi" {
		t.Errorf("ninth: %s", ninth.raw)
	}
	// A change cannot make a second self; the self itself may stay self.
	turned := a.do(sizesPatch(m, child, map[string]any{"relation": "self"}))
	a.is(turned, http.StatusConflict, "CONFLICT")
	a.is(a.do(sizesPatch(m, self["id"].(string), map[string]any{"relation": "self", "name": "Men o‘zim"})), http.StatusOK, "")
	// Once the self is another relation, a child may become the self.
	a.is(a.do(sizesPatch(m, self["id"].(string), map[string]any{"relation": "other"})), http.StatusOK, "")
	a.is(a.do(sizesPatch(m, child, map[string]any{"relation": "self"})), http.StatusOK, "")
	// Room again after a delete.
	a.is(a.do(sizesDelete(m, child)), http.StatusOK, "")
	a.addPerson(m, map[string]any{"name": "Yangi", "relation": "other", "body": "woman"})
}

// Many adds at once never pass the limit: the user's row is locked while
// the passport is counted.
func TestConcurrentAddsStopAtEight(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	statuses := make(chan int, 12)
	for i := range 12 {
		go func() {
			statuses <- a.do(sizesAdd(m, map[string]any{"name": fmt.Sprintf("Kishi %d", i), "relation": "other", "body": "woman"})).status
		}()
	}
	created, refused := 0, 0
	for range 12 {
		switch <-statuses {
		case http.StatusCreated:
			created++
		case http.StatusConflict:
			refused++
		}
	}
	user := a.userID(m.email)
	if n := query[int](a, `SELECT count(*) FROM "SizePerson" WHERE "userId" = $1`, user); created != 8 || refused != 4 || n != 8 {
		t.Errorf("created %d, refused %d, stored %d; want 8, 4, 8", created, refused, n)
	}
}

func TestThePassportGoesWithTheAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	a.addPerson(m, map[string]any{"name": "Men", "relation": "self", "body": "woman"})
	a.addPerson(m, map[string]any{"name": "Aziz", "relation": "child", "body": "boy"})
	a.exec(`DELETE FROM "User" WHERE id = $1`, user)
	if n := query[int](a, `SELECT count(*) FROM "SizePerson" WHERE "userId" = $1`, user); n != 0 {
		t.Errorf("%d people left after the account was deleted", n)
	}
}

func TestThePassportRefusesMalformedRequests(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	id := a.addPerson(m, map[string]any{"name": "Men", "relation": "self", "body": "woman"})["id"].(string)
	valid := func(extra map[string]any) map[string]any {
		body := map[string]any{"name": "Aziz", "relation": "child", "body": "boy"}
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
		{"no name", map[string]any{"relation": "child", "body": "boy"}, "name"},
		{"a blank name", valid(map[string]any{"name": "   "}), "name"},
		{"a name of 41 characters", valid(map[string]any{"name": strings.Repeat("a", 41)}), "name"},
		{"a name of 21 emoji (42 UTF-16 units)", valid(map[string]any{"name": strings.Repeat("😀", 21)}), "name"},
		{"a name with a NUL", valid(map[string]any{"name": "Ali\x00"}), "name"},
		{"no relation", map[string]any{"name": "Aziz", "body": "boy"}, "relation"},
		{"an unknown relation", valid(map[string]any{"relation": "cousin"}), "relation"},
		{"no body", map[string]any{"name": "Aziz", "relation": "child"}, "body"},
		{"an unknown body", valid(map[string]any{"body": "robot"}), "body"},
		{"a height below 45", valid(map[string]any{"heightCm": 44}), "heightCm"},
		{"a height above 230", valid(map[string]any{"heightCm": 231}), "heightCm"},
		{"a chest of 88.5", valid(map[string]any{"chestCm": 88.5}), "chestCm"},
		{"a waist as text", valid(map[string]any{"waistCm": "70"}), "waistCm"},
		{"a chest above 180", valid(map[string]any{"chestCm": 181}), "chestCm"},
		{"a waist below 35", valid(map[string]any{"waistCm": 34}), "waistCm"},
		{"a waist above 180", valid(map[string]any{"waistCm": 181}), "waistCm"},
		{"hips above 190", valid(map[string]any{"hipsCm": 191}), "hipsCm"},
		{"an inside leg below 20", valid(map[string]any{"insideLegCm": 19}), "insideLegCm"},
		{"a foot below 8", valid(map[string]any{"footCm": 7.9}), "footCm"},
		{"a foot above 35", valid(map[string]any{"footCm": 35.1}), "footCm"},
		{"a foot with two decimals", valid(map[string]any{"footCm": 24.55}), "footCm"},
	} {
		got := a.do(sizesAdd(m, c.body))
		a.is(got, http.StatusBadRequest, "VALIDATION_ERROR")
		details, _ := got.body["details"].([]any)
		if len(details) == 0 || details[0].(map[string]any)["path"] != c.path {
			t.Errorf("%s: %s", c.name, got.raw)
		}
	}
	for _, c := range []struct {
		name string
		body any
		path string
	}{
		{"a null name", map[string]any{"name": nil}, "name"},
		{"a null relation", map[string]any{"relation": nil}, "relation"},
		{"a null body", map[string]any{"body": nil}, "body"},
		{"a chest below 40", map[string]any{"chestCm": 39}, "chestCm"},
	} {
		got := a.do(sizesPatch(m, id, c.body))
		a.is(got, http.StatusBadRequest, "VALIDATION_ERROR")
		details, _ := got.body["details"].([]any)
		if len(details) == 0 || details[0].(map[string]any)["path"] != c.path {
			t.Errorf("patch %s: %s", c.name, got.raw)
		}
	}
	a.is(a.do(sizesAdd(m, "{")), http.StatusBadRequest, "BAD_REQUEST")
	a.is(a.do(sizesAdd(m, "[]")), http.StatusBadRequest, "VALIDATION_ERROR")
	if got := a.peopleNames(m); got != "Men" {
		t.Errorf("a refused request stored something: %q", got)
	}
	// Signed out: refused before anything is read.
	for _, c := range []call{
		{method: http.MethodGet, path: sizesPath, mobile: true},
		{method: http.MethodPost, path: sizesPath, mobile: true, body: valid(nil)},
		{method: http.MethodPatch, path: sizesPath + "/" + id, contract: sizesPath + "/{id}", mobile: true, body: map[string]any{"name": "X"}},
		{method: http.MethodDelete, path: sizesPath + "/" + id, contract: sizesPath + "/{id}", mobile: true},
	} {
		a.is(a.do(c), http.StatusUnauthorized, "UNAUTHORIZED")
	}
	if got := a.peopleNames(m); got != "Men" {
		t.Errorf("a signed-out request changed the passport: %q", got)
	}
}

func TestThePassportAcceptsItsEdgesAndIgnoresUnknownMembers(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	low := a.addPerson(m, map[string]any{
		"name": strings.Repeat("😀", 20), "relation": "child", "body": "girl",
		"heightCm": 45, "footCm": 8.0, "nickname": "ignored",
	})
	if low["heightCm"] != float64(45) || low["footCm"] != float64(8) || low["name"] != strings.Repeat("😀", 20) {
		t.Errorf("low edges: %v", low)
	}
	if _, has := low["nickname"]; has {
		t.Errorf("an unknown member came back: %v", low)
	}
	high := a.addPerson(m, map[string]any{
		"name": strings.Repeat("a", 40), "relation": "other", "body": "man",
		"heightCm": 230, "chestCm": 180, "waistCm": 180, "hipsCm": 190, "insideLegCm": 110, "footCm": 35.0,
	})
	for k, want := range map[string]float64{"heightCm": 230, "chestCm": 180, "waistCm": 180, "hipsCm": 190, "insideLegCm": 110, "footCm": 35} {
		if high[k] != want {
			t.Errorf("high edge %s: %v", k, high[k])
		}
	}
}
