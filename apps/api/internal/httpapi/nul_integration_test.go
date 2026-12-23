//go:build integration

package httpapi_test

import (
	"net/http"
	"net/url"
	"testing"
)

// PostgreSQL text cannot hold U+0000, and a request that took one to a
// query was answered 500. As elsewhere in the API, an id (or a cursor) with
// one is refused, naming the member, and free text is kept without it.
func TestANULIsRefusedInAnIdAndDroppedFromText(t *testing.T) {
	t.Parallel()
	a, m, _ := wearer(t, apiOptions{})
	user := func(method, path, contract string, body any) call {
		return call{method: method, path: path, contract: contract, mobile: true, bearer: m.accessToken, body: body}
	}
	admin := a.signedInAdmin()
	asAdmin := func(path, contract string) call {
		return call{method: http.MethodGet, path: path, contract: contract, cookies: adminCookies(admin), headers: a.adminHeaders()}
	}

	refused := []struct {
		name, path string
		c          call
	}{
		{"an outfit's item", "items.0.itemId", outfitsCall(m, http.MethodPost, "", map[string]any{"items": pieces("c-tee\x00", "top", "c-jeans", "bottom", "c-sneakers", "shoes")})},
		{"the conversation", "conversationId", user(http.MethodPost, "/api/v1/stylist/chat", "", map[string]any{"message": "salom", "conversationId": "c\x00"})},
		{"the calendar's outfit", "outfitId", user(http.MethodPut, "/api/v1/calendar/2026-11-27", "/api/v1/calendar/{date}", map[string]any{"outfitId": "o\x00", "worn": true})},
		{"the wardrobe cursor", "cursor", user(http.MethodGet, "/api/v1/wardrobe/items?"+url.Values{"cursor": {"c\x00"}}.Encode(), "/api/v1/wardrobe/items", nil)},
		{"the audit's admin", "admin", asAdmin("/api/admin/v1/audit?"+url.Values{"admin": {"a\x00"}}.Encode(), "/api/admin/v1/audit")},
	}
	for _, c := range refused {
		got := a.do(c.c)
		details, _ := got.body["details"].([]any)
		if got.status != http.StatusBadRequest || got.text("code") != "VALIDATION_ERROR" || got.text("error") != "Identifikatorda ruxsat etilmagan belgi bor." ||
			len(details) != 1 || details[0].(map[string]any)["path"] != c.path {
			t.Errorf("%s: %d %s", c.name, got.status, got.raw)
		}
	}

	// An outfit's name and explanation are stored without it.
	saved := a.do(outfitsCall(m, http.MethodPost, "", map[string]any{"items": casualPieces, "name": "Kech\x00ki", "explanation": "Yengil\x00 va qulay."}))
	a.is(saved, http.StatusCreated, "")
	id := saved.text("outfit", "id")
	if got := query[string](a, `SELECT "name" || '|' || "explanation" FROM "Outfit" WHERE "id" = $1`, id); got != "Kechki|Yengil va qulay." {
		t.Errorf("stored %q", got)
	}
	renamed := a.do(outfitCall(m, http.MethodPatch, id, map[string]any{"name": "\x00 Bay\x00ram "}))
	a.is(renamed, http.StatusOK, "")
	if renamed.text("outfit", "name") != "Bayram" {
		t.Errorf("renamed %s", renamed.raw)
	}
	a.is(a.do(feedbackCall(m, id, map[string]any{"feedback": "liked", "note": "Zo\x00r"})), http.StatusCreated, "")
	if got := query[string](a, `SELECT "note" FROM "OutfitFeedback" WHERE "outfitId" = $1`, id); got != "Zor" {
		t.Errorf("feedback note stored %q", got)
	}

	// A picture's name, from the form's "filename" or the file's own
	// (filename*, which may also hold bytes that are not UTF-8), is kept
	// without it too.
	shirt := picture(t, whiteShirt)
	for _, parts := range [][]formPart{
		{filePart("shirt.png", "image/png", shirt), textPart("filename", "ko\x00ylak.png")},
		{{name: "file", disposition: `form-data; name="file"; filename*=UTF-8''ko%00ylak%FF.png`, typ: "image/png", data: shirt}},
	} {
		got := a.do(uploadCall(t, m, "", parts...))
		a.is(got, http.StatusAccepted, "")
		if name := query[string](a, `SELECT "hintName" FROM "WardrobeUpload" WHERE "id" = $1`, got.text("upload", "id")); name != "koylak.png" && name != "koylak\uFFFD.png" {
			t.Errorf("hint name stored %q", name)
		}
	}

	// An admin's search runs without it.
	for _, c := range []call{
		asAdmin("/api/admin/v1/users?"+url.Values{"search": {"tes\x00t"}}.Encode(), "/api/admin/v1/users"),
		asAdmin("/api/admin/v1/audit?"+url.Values{"target": {"tes\x00t"}}.Encode(), "/api/admin/v1/audit"),
	} {
		a.is(a.do(c), http.StatusOK, "")
	}
	// Two letters and a NUL are a search too short to run.
	short := a.do(asAdmin("/api/admin/v1/users?"+url.Values{"search": {"ab\x00"}}.Encode(), "/api/admin/v1/users"))
	a.is(short, http.StatusBadRequest, "VALIDATION_ERROR")
}
