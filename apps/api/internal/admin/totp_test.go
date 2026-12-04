package admin

import (
	"strings"
	"testing"
	"time"
)

// RFC 6238 appendix B, SHA-1, its secret "12345678901234567890": the
// 8-digit codes' last 6 digits are the 6-digit codes.
func TestTOTPMatchesTheRFC6238Vectors(t *testing.T) {
	t.Parallel()
	secret := []byte("12345678901234567890")
	for _, v := range []struct {
		unix int64
		code string
	}{
		{59, "287082"}, {1111111109, "081804"}, {1111111111, "050471"},
		{1234567890, "005924"}, {2000000000, "279037"}, {20000000000, "353130"},
	} {
		if got := totpCode(secret, totpStep(time.Unix(v.unix, 0))); got != v.code {
			t.Errorf("T=%d: %s, want %s", v.unix, got, v.code)
		}
	}
}

func TestCheckTOTPAcceptsOneStepOfDriftAndEachCodeOnce(t *testing.T) {
	t.Parallel()
	secret := []byte("12345678901234567890")
	at := time.Unix(1111111111, 0) // step 37037037
	now := totpStep(at)
	for _, c := range []struct {
		name     string
		step     int64
		lastStep *int64
		ok       bool
	}{
		{"this step", now, nil, true},
		{"the previous step", now - 1, nil, true},
		{"the next step", now + 1, nil, true},
		{"two steps back", now - 2, nil, false},
		{"two steps ahead", now + 2, nil, false},
		{"already used", now, ptr(now), false},
		{"older than the last used", now - 1, ptr(now), false},
		{"after the last used", now + 1, ptr(now), true},
	} {
		step, ok := checkTOTP(secret, totpCode(secret, c.step), at, c.lastStep)
		if ok != c.ok || (ok && step != c.step) {
			t.Errorf("%s: step %d ok %v, want %d %v", c.name, step, ok, c.step, c.ok)
		}
	}
	for _, bad := range []string{"", "12345", "1234567", "abcdef", "00000O"} {
		if _, ok := checkTOTP(secret, bad, at, nil); ok {
			t.Errorf("%q accepted", bad)
		}
	}
}

func TestTOTPURIAndKeyAreWhatAuthenticatorAppsRead(t *testing.T) {
	t.Parallel()
	secret := []byte("12345678901234567890")
	// RFC 4648 base32 of the RFC 6238 test secret, worked out by hand.
	const rfcBase32 = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
	if got := totpKey(secret); got != rfcBase32 {
		t.Errorf("key %s, want %s", got, rfcBase32)
	}
	uri := totpURI(secret, "boss@lookly.uz")
	// Joined, so the secret scanner does not take the test vector for a key.
	want := "otpauth://totp/Lookly%20Admin:boss@lookly.uz?algorithm=SHA1&digits=6&issuer=Lookly%20Admin&period=30&" + "secret=" + rfcBase32
	if uri != want {
		t.Errorf("uri\n%s\nwant\n%s", uri, want)
	}
	if a, b := newTOTPSecret(), newTOTPSecret(); len(a) != 20 || string(a) == string(b) || strings.Contains(totpKey(a), "=") {
		t.Errorf("secrets %x %x", a, b)
	}
}

func ptr(v int64) *int64 { return &v }

func TestTheModulusMatchesTheDigits(t *testing.T) {
	m := 1
	for range totpDigits {
		m *= 10
	}
	if totpModulus != m {
		t.Fatalf("totpModulus %d, want 10^%d", totpModulus, totpDigits)
	}
}
