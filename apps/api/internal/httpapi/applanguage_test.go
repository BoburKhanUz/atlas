package httpapi_test

import (
	"bytes"
	"io"
	"log/slog"
	"net/http"
	"strings"
	"sync"
	"testing"

	"lookly/internal/contracttest"
	"lookly/internal/geoip"
	"lookly/internal/httpapi"
)

// syncBuffer is a log destination the server may write from its own
// goroutines.
type syncBuffer struct {
	mu  sync.Mutex
	buf bytes.Buffer
}

func (b *syncBuffer) Write(p []byte) (int, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.Write(p)
}

func (b *syncBuffer) String() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.String()
}

// languageServer is a server with MaxMind's test database (nil geo: none)
// whose gate refuses apps below 1.2.0.
func languageServer(t *testing.T, geo *geoip.Locator, trustProxy bool, log io.Writer) http.Handler {
	t.Helper()
	minimum := minimum(t, "1.2.0")
	s := httpapi.NewServer(httpapi.Services{GeoIP: geo, TrustProxy: trustProxy, MinAppVersion: minimum})
	return httpapi.New(s, slog.New(slog.NewJSONHandler(log, nil)), &httpapi.Gate{TrustProxy: trustProxy, MinAppVersion: minimum})
}

func testGeoIP(t *testing.T) *geoip.Locator {
	t.Helper()
	geo, err := geoip.Open("../geoip/testdata/GeoIP2-Country-Test.mmdb")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = geo.Close() })
	return geo
}

// askLanguage asks as an app older than the minimum (it is answered all
// the same) from the address the proxy reports.
func askLanguage(t *testing.T, h http.Handler, from string) string {
	t.Helper()
	header := http.Header{"X-Atlas-Client": {"mobile"}, "X-Lookly-App-Version": {"1.0.0+7"}, "Accept-Language": {"ru"}}
	if from != "" {
		header["X-Forwarded-For"] = []string{"203.0.113.9, " + from} // the proxy vouches for the right-most
	}
	w := do(h, http.MethodGet, "/api/v1/app/language", nil, header)
	if w.Code != http.StatusOK || w.Header().Get("Cache-Control") != "no-store" {
		t.Errorf("from %s: %d, Cache-Control %q: %s", from, w.Code, w.Header().Get("Cache-Control"), w.Body)
	}
	contracttest.Response(t, http.MethodGet, "/api/v1/app/language", w.Code, w.Header(), w.Body.Bytes())
	return strings.TrimSpace(w.Body.String())
}

const unknownCountry = `{"country":null,"language":null}`

func TestTheLanguageOfTheCallersCountry(t *testing.T) {
	t.Parallel()
	log := &syncBuffer{}
	h := languageServer(t, testGeoIP(t), true, log)
	for _, c := range []struct{ from, want string }{
		{"81.2.69.142", `{"country":"GB","language":"en"}`},
		{"2a02:d0c0::1", `{"country":"RU","language":"ru"}`},
		{"2a02:d240::1", `{"country":"BY","language":"ru"}`},
		{"::ffff:2.125.160.216", `{"country":"GB","language":"en"}`},
		{"1.1.1.1", unknownCountry},      // not in the database
		{"2a02:d500::1", unknownCountry}, // the continent only
		{"10.0.0.1", unknownCountry},     // private: not looked up
		{"127.0.0.1", unknownCountry},
		{"not-an-address", unknownCountry},
		{"", unknownCountry}, // no forwarding header
	} {
		if got := askLanguage(t, h, c.from); got != c.want {
			t.Errorf("from %q: %s, want %s", c.from, got, c.want)
		}
	}
	// The address is neither logged nor answered back.
	if logs := log.String(); strings.Contains(logs, "81.2.69.142") || strings.Contains(logs, "2a02:d0c0") || strings.Contains(logs, "203.0.113.9") {
		t.Errorf("the log holds an address: %s", logs)
	}
}

// Without a database, or without a proxy to vouch for the address, the
// country is unknown.
func TestWithoutADatabaseOrAProxyTheLanguageIsUnknown(t *testing.T) {
	t.Parallel()
	for name, h := range map[string]http.Handler{
		"no database": languageServer(t, nil, true, io.Discard),
		"no proxy":    languageServer(t, testGeoIP(t), false, io.Discard),
	} {
		if got := askLanguage(t, h, "81.2.69.142"); got != unknownCountry {
			t.Errorf("%s: %s", name, got)
		}
	}
}
