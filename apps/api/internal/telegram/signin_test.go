package telegram_test

import (
	"regexp"
	"testing"

	"lookly/internal/telegram"
)

// The code is the attempt's and the server's: the same each time it is
// asked for, another for another attempt or another secret.
func TestTheCodeOfAnAttempt(t *testing.T) {
	t.Parallel()
	key := telegram.NewSignInKey([]byte("a secret"))
	seen := map[string]bool{}
	for _, id := range []string{"a", "b", "c", "d", "e"} {
		code := key.Code(id)
		if !regexp.MustCompile(`^[0-9]{6}$`).MatchString(code) || code != telegram.NewSignInKey([]byte("a secret")).Code(id) {
			t.Errorf("%s: %q", id, code)
		}
		if code == telegram.NewSignInKey([]byte("another")).Code(id) {
			t.Errorf("%s: the same code with another secret", id)
		}
		seen[code] = true
	}
	if len(seen) != 5 {
		t.Errorf("%d codes of five attempts", len(seen))
	}
}

// The name in a link is one Telegram takes (A-Z, a-z, 0-9, _ and -, at most
// 64) and is not the test link's.
func TestTheLinkOfAnAttempt(t *testing.T) {
	t.Parallel()
	a, b := telegram.NewSignInID(), telegram.NewSignInID()
	if !regexp.MustCompile(`^in_[A-Za-z0-9_-]{43}$`).MatchString(a) || a == b {
		t.Errorf("%q, %q", a, b)
	}
	if got := telegram.SignInLink("lookly_bot", a); got != "https://t.me/lookly_bot?start="+a {
		t.Error(got)
	}
}
