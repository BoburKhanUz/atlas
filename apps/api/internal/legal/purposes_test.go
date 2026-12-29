package legal_test

import (
	"encoding/json"
	"os"
	"regexp"
	"slices"
	"strings"
	"testing"

	"lookly/internal/legal"
)

// A consent kind is named in three places: legal.Kinds, the database's CHECK
// and the contract. Adding one means changing all three; this holds them
// together.
func TestTheConsentKindsAreTheSameEverywhere(t *testing.T) {
	t.Parallel()
	want := make([]string, len(legal.Kinds))
	for i, k := range legal.Kinds {
		want[i] = string(k)
		if got, ok := legal.ParseKind(want[i]); !ok || got != k {
			t.Errorf("ParseKind(%q) = %q, %v", want[i], got, ok)
		}
	}
	for _, unknown := range []string{"", "AI_PROCESSING", "ai_processing ", "marketing"} {
		if _, ok := legal.ParseKind(unknown); ok {
			t.Errorf("ParseKind(%q) is known", unknown)
		}
	}

	raw, err := os.ReadFile("../httpapi/contract/openapi.json")
	if err != nil {
		t.Fatal(err)
	}
	var contract struct {
		Components struct {
			Schemas map[string]struct {
				Enum []string `json:"enum"`
			} `json:"schemas"`
		} `json:"components"`
	}
	if err := json.Unmarshal(raw, &contract); err != nil {
		t.Fatal(err)
	}
	if got := contract.Components.Schemas["ConsentKind"].Enum; !slices.Equal(got, want) {
		t.Errorf("the contract's ConsentKind: %v, want %v", got, want)
	}

	// The last migration that says what the constraint allows.
	files, err := os.ReadDir("../../migrations")
	if err != nil {
		t.Fatal(err)
	}
	check := regexp.MustCompile(`"UserConsent_kind_check" CHECK \(kind IN \(([^)]*)\)`)
	var stored []string
	for _, f := range files {
		if !strings.HasSuffix(f.Name(), ".sql") {
			continue
		}
		sql, err := os.ReadFile("../../migrations/" + f.Name())
		if err != nil {
			t.Fatal(err)
		}
		up, _, _ := strings.Cut(string(sql), "-- +goose Down")
		for _, m := range check.FindAllStringSubmatch(up, -1) {
			stored = strings.Split(strings.ReplaceAll(strings.ReplaceAll(m[1], "'", ""), " ", ""), ",")
		}
	}
	if !slices.Equal(stored, want) {
		t.Errorf("the database's kinds: %v, want %v", stored, want)
	}
}
