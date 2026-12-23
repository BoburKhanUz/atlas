package geoip_test

import (
	"net/netip"
	"testing"

	"lookly/internal/geoip"
	"lookly/internal/i18n"
)

// open opens MaxMind's test database (testdata/SOURCE.md).
func open(t *testing.T) *geoip.Locator {
	t.Helper()
	l, err := geoip.Open("testdata/GeoIP2-Country-Test.mmdb")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = l.Close() })
	return l
}

func TestTheCountryOfAnAddress(t *testing.T) {
	t.Parallel()
	l := open(t)
	for _, c := range []struct {
		addr    string
		country string // "": unknown
	}{
		{"81.2.69.142", "GB"},
		{"::ffff:81.2.69.142", "GB"}, // IPv4-mapped: the same address
		{"2.125.160.216", "GB"},      // registered in FR: where it is used counts
		{"2a02:d0c0::1", "RU"},
		{"2a02:d240::1", "BY"},
		{"2a02:d500::1", ""}, // the continent only
		{"5.83.124.1", ""},   // the registered country only
		{"1.1.1.1", ""},      // not in the database
		{"10.0.0.1", ""},     // private: never looked up
		{"192.168.1.20", ""},
		{"fd00::1", ""},
		{"127.0.0.1", ""}, // loopback
		{"::1", ""},
		{"169.254.1.1", ""}, // link-local
		{"fe80::1", ""},
		{"0.0.0.0", ""},   // unspecified
		{"224.0.0.1", ""}, // multicast
	} {
		country, found, err := l.Country(netip.MustParseAddr(c.addr))
		if err != nil || country != c.country || found != (c.country != "") {
			t.Errorf("%s: %q %v %v, want %q", c.addr, country, found, err, c.country)
		}
	}
	if country, found, err := l.Country(netip.Addr{}); err != nil || found || country != "" {
		t.Errorf("no address: %q %v %v", country, found, err)
	}
}

func TestWithoutADatabaseNoCountryIsKnown(t *testing.T) {
	t.Parallel()
	var none *geoip.Locator
	if country, found, err := none.Country(netip.MustParseAddr("81.2.69.142")); err != nil || found || country != "" {
		t.Errorf("%q %v %v", country, found, err)
	}
	if err := none.Close(); err != nil {
		t.Error(err)
	}
}

func TestADatabaseThatIsNotACountryOneIsRefused(t *testing.T) {
	t.Parallel()
	for _, path := range []string{"testdata/MaxMind-DB-test-ipv4-24.mmdb", "testdata/missing.mmdb", "testdata/SOURCE.md"} {
		if l, err := geoip.Open(path); err == nil {
			_ = l.Close()
			t.Errorf("%s opened", path)
		}
	}
}

func TestTheLanguageOfACountry(t *testing.T) {
	t.Parallel()
	for country, want := range map[string]i18n.Lang{
		"UZ": i18n.Uzbek,
		"RU": i18n.Russian, "KZ": i18n.Russian, "KG": i18n.Russian, "TJ": i18n.Russian, "BY": i18n.Russian,
		"GB": i18n.English, "US": i18n.English, "DE": i18n.English, "TR": i18n.English, "UA": i18n.English, "TM": i18n.English,
	} {
		if got := geoip.Language(country); got != want {
			t.Errorf("%s: %s, want %s", country, got, want)
		}
	}
}
