//go:build integration

package httpapi_test

import (
	"encoding/json"
	"net/http"
	"reflect"
	"testing"
	"time"

	"lookly/internal/golden"
)

const statsPath = "/api/v1/wardrobe/stats"

func statsCall(m mobileSession) call {
	return call{method: http.MethodGet, path: statsPath, mobile: true, bearer: m.accessToken}
}

// statsRow is an item row with a category, colours and seasons as stored text.
func statsRow(id, category, colors, season string) golden.WardrobeRow {
	return golden.WardrobeRow{ID: id, Category: category, Colors: colors, Season: season}
}

func (a *api) saveOutfit(id, userID string, saved bool) {
	a.t.Helper()
	at := time.Date(2026, 12, 1, 9, 0, 0, 0, time.UTC)
	var savedAt *time.Time
	if saved {
		savedAt = &at
	}
	a.exec(`INSERT INTO "Outfit" (id, "userId", "isSaved", "savedAt", "createdAt", "updatedAt") VALUES ($1, $2, $3, $4, $5, $5)`,
		id, userID, saved, savedAt, at)
}

// The statistics count only the caller's items and saved outfits, and
// apply the owner's rules (docs/plan/G1.md); the expected answer is worked
// out by hand there.
func TestWardrobeStats(t *testing.T) {
	t.Parallel()
	// 15 January in Tashkent: winter.
	a := newAPI(t, apiOptions{now: func() time.Time { return time.Date(2027, 1, 15, 7, 0, 0, 0, time.UTC) }})
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	other := a.mobileRegister(nil)
	otherID := a.userID(other.email)

	// Nothing yet: zeros, no score.
	got := a.do(statsCall(m))
	a.is(got, http.StatusOK, "")
	var empty struct {
		Stats map[string]any `json:"stats"`
	}
	if err := json.Unmarshal(got.raw, &empty); err != nil {
		t.Fatal(err)
	}
	if empty.Stats["itemCount"] != 0.0 || empty.Stats["balance"] != nil || empty.Stats["balanceMinItems"] != 5.0 {
		t.Errorf("empty wardrobe: %s", got.raw)
	}

	for _, row := range []golden.WardrobeRow{
		statsRow("st1", "shirt", `["white"]`, `[]`),
		statsRow("st2", "pants", `["navy"]`, `[]`),
		statsRow("st3", "shoes", `["black"]`, `["summer"]`),
		statsRow("st4", "outerwear", `["beige"]`, `["winter","autumn"]`),
		statsRow("st5", "dress", `["red"]`, `[]`),
		statsRow("st6", "bag", `not json`, `[]`), // a bad list counts as no colour
	} {
		a.insertItem(user, row)
	}
	// Another user's things are not counted.
	a.insertItem(otherID, statsRow("so1", "shoes", `["white"]`, `[]`))
	a.saveOutfit("o1", user, true)
	a.saveOutfit("o2", user, true)
	a.saveOutfit("o3", user, false)
	a.saveOutfit("o4", otherID, true)

	got = a.do(statsCall(m))
	a.is(got, http.StatusOK, "")
	var body map[string]any
	if err := json.Unmarshal(got.raw, &body); err != nil {
		t.Fatal(err)
	}
	var want map[string]any
	if err := json.Unmarshal([]byte(`{"stats": {
		"itemCount": 6, "savedOutfitCount": 2, "balanceMinItems": 5, "balanceLocked": false,
		"categories": [
			{"category": "outerwear", "items": 1}, {"category": "shirt", "items": 1}, {"category": "pants", "items": 1},
			{"category": "dress", "items": 1}, {"category": "shoes", "items": 1}, {"category": "bag", "items": 1},
			{"category": "accessory", "items": 0}],
		"colors": [
			{"color": "white", "items": 1}, {"color": "black", "items": 1}, {"color": "beige", "items": 1},
			{"color": "navy", "items": 1}, {"color": "red", "items": 1}],
		"season": {"current": "winter", "fittingItems": 5, "missing": ["shoes"]},
		"balance": {"score": 85, "level": "excellent",
			"parts": {"keyKinds": 40, "seasons": 5, "baseColors": 20, "topsAndBottoms": 20},
			"tips": [{"code": "season_gap", "kinds": ["shoes"]}]}
	}}`), &want); err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(body, want) {
		t.Errorf("stats:\n got %s", got.raw)
	}

	// The other user sees only their own.
	got = a.do(statsCall(other))
	a.is(got, http.StatusOK, "")
	if err := json.Unmarshal(got.raw, &body); err != nil {
		t.Fatal(err)
	}
	stats := body["stats"].(map[string]any)
	if stats["itemCount"] != 1.0 || stats["savedOutfitCount"] != 1.0 {
		t.Errorf("the other user: %s", got.raw)
	}
}

func TestWardrobeStatsNeedsASessionAndConsent(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.is(a.do(call{method: http.MethodGet, path: statsPath, mobile: true}), http.StatusUnauthorized, "UNAUTHORIZED")
	m := a.mobileRegister(nil)
	a.exec(`UPDATE "LegalConsent" SET "version" = $2 WHERE "userId" = $1`, a.userID(m.email), outdatedVersion)
	a.is(a.do(statsCall(m)), http.StatusForbidden, "CONSENT_REQUIRED")
}
