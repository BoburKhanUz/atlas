package geoip

import (
	"net/netip"
	"strings"
	"testing"

	"github.com/oschwald/maxminddb-golang/v2"
)

// A reader error that names the address is logged without it.
func TestAReadErrorDoesNotNameTheAddress(t *testing.T) {
	t.Parallel()
	db, err := maxminddb.Open("testdata/MaxMind-DB-test-ipv4-24.mmdb")
	if err != nil {
		t.Fatal(err)
	}
	l := &Locator{db: db}
	t.Cleanup(func() { _ = l.Close() })
	const addr = "2a02:d0c0::1"
	_, found, err := l.Country(netip.MustParseAddr(addr))
	if err == nil || found || strings.Contains(err.Error(), addr) || !strings.Contains(err.Error(), "[address]") {
		t.Errorf("%v %v", found, err)
	}
}
