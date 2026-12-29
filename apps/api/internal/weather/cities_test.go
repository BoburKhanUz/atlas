package weather_test

import (
	"encoding/json"
	"os"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"testing"

	"lookly/internal/i18n"
	"lookly/internal/weather"
)

// The cities are the ones the app offers, in its order, at its coordinates
// and under its names; and the ids are the contract's.
func TestTheCitiesAreTheAppsAndTheContracts(t *testing.T) {
	t.Parallel()
	read := func(path string) []byte {
		t.Helper()
		raw, err := os.ReadFile("../../../../" + path)
		if err != nil {
			t.Fatal(err)
		}
		return raw
	}
	found := regexp.MustCompile(`City\('([a-z]+)', ([0-9.]+), ([0-9.]+)\)`).FindAllStringSubmatch(string(read("apps/mobile/lib/core/weather/data/cities.dart")), -1)
	if len(found) != 13 || len(weather.Cities) != 13 {
		t.Fatalf("%d cities in the app, %d here", len(found), len(weather.Cities))
	}
	names := map[i18n.Lang]map[string]any{}
	for _, lang := range i18n.Langs() {
		var arb map[string]any
		if err := json.Unmarshal(read("apps/mobile/lib/l10n/app_"+string(lang)+".arb"), &arb); err != nil {
			t.Fatal(err)
		}
		names[lang] = arb
	}
	var contract struct {
		Components struct {
			Schemas struct{ TelegramCity struct{ Enum []string } }
		}
	}
	if err := json.Unmarshal(read("docs/api/openapi.json"), &contract); err != nil {
		t.Fatal(err)
	}
	var ids []string
	for i, city := range weather.Cities {
		ids = append(ids, city.ID)
		lat, _ := strconv.ParseFloat(found[i][2], 64)
		lon, _ := strconv.ParseFloat(found[i][3], 64)
		if city.ID != found[i][1] || city.Lat != lat || city.Lon != lon {
			t.Errorf("city %d is %+v, in the app %v", i, city, found[i][1:])
		}
		for lang, arb := range names {
			if want := arb["city"+strings.ToUpper(city.ID[:1])+city.ID[1:]]; city.Name.In(lang) != want {
				t.Errorf("%s in %s: %q, in the app %v", city.ID, lang, city.Name.In(lang), want)
			}
		}
		if got, ok := weather.CityByID(city.ID); !ok || got.Lat != city.Lat {
			t.Errorf("%s is not found by its id", city.ID)
		}
	}
	if !slices.Equal(ids, contract.Components.Schemas.TelegramCity.Enum) {
		t.Errorf("the contract has %v", contract.Components.Schemas.TelegramCity.Enum)
	}
	if _, ok := weather.CityByID("moscow"); ok {
		t.Error("a city there is not was found")
	}
}
