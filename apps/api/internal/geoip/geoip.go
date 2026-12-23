// Package geoip finds the country of a client's address in a GeoIP database
// file on the server (a MaxMind DB: GeoLite2-Country, GeoIP2-Country, or a
// City database), and the app language that country suggests (B10, ADR
// 0017). No outside service is asked, and nothing here stores or logs an
// address.
package geoip

import (
	"errors"
	"fmt"
	"net/netip"
	"strings"

	"github.com/oschwald/maxminddb-golang/v2"

	"lookly/internal/i18n"
)

// Locator looks addresses up in one database. It is safe for concurrent
// use. A nil Locator is a server without a database: it knows no country.
type Locator struct {
	db *maxminddb.Reader
}

// Open opens the database at path and checks that its records hold
// countries (its type names Country or City). The caller closes it.
func Open(path string) (*Locator, error) {
	db, err := maxminddb.Open(path)
	if err != nil {
		return nil, fmt.Errorf("open the GeoIP database: %w", err)
	}
	kind := db.Metadata.DatabaseType
	if !strings.Contains(kind, "Country") && !strings.Contains(kind, "City") {
		_ = db.Close()
		return nil, fmt.Errorf("the GeoIP database is of type %q, not a country or city database", kind)
	}
	return &Locator{db: db}, nil
}

// Close releases the database. Closing a nil Locator does nothing.
func (l *Locator) Close() error {
	if l == nil {
		return nil
	}
	return l.db.Close()
}

// Country is the ISO 3166-1 alpha-2 code of the country the database
// places addr in (country.iso_code: where the address is used, not where
// its network is registered). False when there is no database, when addr
// is not a public address (private, loopback, link-local, multicast,
// unspecified: none is looked up), and when the database does not know
// it. An error is a database that cannot be read.
func (l *Locator) Country(addr netip.Addr) (string, bool, error) {
	if l == nil || !public(addr) {
		return "", false, nil
	}
	var code string
	if err := l.db.Lookup(addr.Unmap()).DecodePath(&code, "country", "iso_code"); err != nil {
		return "", false, errors.New("read the GeoIP database: " + scrub(err.Error(), addr))
	}
	if !isCountryCode(code) {
		return "", false, nil
	}
	return code, true, nil
}

// public reports whether addr is worth looking up: a global unicast
// address outside the private ranges.
func public(addr netip.Addr) bool {
	addr = addr.Unmap()
	return addr.IsValid() && addr.IsGlobalUnicast() && !addr.IsPrivate()
}

// russianSpeaking are the countries whose users are offered Russian first.
var russianSpeaking = map[string]bool{"RU": true, "KZ": true, "KG": true, "TJ": true, "BY": true}

// Language is the app language a country suggests: Uzbek for Uzbekistan,
// Russian for Russia, Kazakhstan, Kyrgyzstan, Tajikistan and Belarus,
// English for any other country.
func Language(country string) i18n.Lang {
	switch {
	case country == "UZ":
		return i18n.Uzbek
	case russianSpeaking[country]:
		return i18n.Russian
	default:
		return i18n.English
	}
}

func isCountryCode(s string) bool {
	return len(s) == 2 && s[0] >= 'A' && s[0] <= 'Z' && s[1] >= 'A' && s[1] <= 'Z'
}

// scrub keeps the address out of a reader error, which may name it (an
// IPv6 address asked of an IPv4-only database): the caller logs it.
func scrub(message string, addr netip.Addr) string {
	return strings.ReplaceAll(message, addr.Unmap().String(), "[address]")
}
