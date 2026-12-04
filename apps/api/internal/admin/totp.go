package admin

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha1" //nolint:gosec // RFC 6238's default, which every authenticator app reads
	"crypto/subtle"
	"encoding/base32"
	"encoding/binary"
	"fmt"
	"net/url"
	"strings"
	"time"
)

// TOTP (RFC 6238) as authenticator apps read it: HMAC-SHA-1, 6 digits,
// 30-second steps. One step of clock drift either way is accepted.
const (
	totpDigits    = 6
	totpPeriod    = 30
	totpDrift     = 1
	totpSecretLen = 20 // 160 bits, RFC 4226's recommendation
	totpIssuer    = "Lookly Admin"
)

// totpModulus is 10^totpDigits.
const totpModulus = 1_000_000

var totpEncoding = base32.StdEncoding.WithPadding(base32.NoPadding)

// newTOTPSecret is a fresh random secret.
func newTOTPSecret() []byte {
	secret := make([]byte, totpSecretLen)
	rand.Read(secret) // never fails (crypto/rand aborts the program instead)
	return secret
}

// totpStep is the time step a moment falls in.
func totpStep(at time.Time) int64 { return at.Unix() / totpPeriod }

// totpCode is the code of a step (RFC 4226's HOTP with the step as counter).
func totpCode(secret []byte, step int64) string {
	var counter [8]byte
	binary.BigEndian.PutUint64(counter[:], uint64(step))
	mac := hmac.New(sha1.New, secret)
	mac.Write(counter[:])
	sum := mac.Sum(nil)
	offset := sum[len(sum)-1] & 0x0f
	value := binary.BigEndian.Uint32(sum[offset:offset+4]) & 0x7fffffff
	return fmt.Sprintf("%0*d", totpDigits, value%totpModulus)
}

// checkTOTP finds the step a code belongs to within the accepted drift,
// later than lastStep (a code is used once: replay protection). ok is false
// when the code matches no such step. All candidates are compared, in
// constant time, so the timing tells nothing.
func checkTOTP(secret []byte, code string, at time.Time, lastStep *int64) (step int64, ok bool) {
	if len(code) != totpDigits {
		return 0, false
	}
	now := totpStep(at)
	for s := now - totpDrift; s <= now+totpDrift; s++ {
		match := subtle.ConstantTimeCompare([]byte(totpCode(secret, s)), []byte(code)) == 1
		if match && (lastStep == nil || s > *lastStep) && !ok {
			step, ok = s, true
		}
	}
	return step, ok
}

// totpKey is the secret as the text key an authenticator app accepts.
func totpKey(secret []byte) string { return totpEncoding.EncodeToString(secret) }

// totpURI is the otpauth URI the enrolment's QR code holds.
func totpURI(secret []byte, email string) string {
	label := url.PathEscape(totpIssuer + ":" + email)
	q := url.Values{}
	q.Set("secret", totpKey(secret))
	q.Set("issuer", totpIssuer)
	q.Set("algorithm", "SHA1")
	q.Set("digits", fmt.Sprint(totpDigits))
	q.Set("period", fmt.Sprint(totpPeriod))
	// The Key URI format writes a space as %20; some apps show a "+" as is.
	return "otpauth://totp/" + label + "?" + strings.ReplaceAll(q.Encode(), "+", "%20")
}
