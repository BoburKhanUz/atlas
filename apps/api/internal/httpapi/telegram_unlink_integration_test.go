//go:build integration

package httpapi_test

import (
	"net/http"
	"testing"
)

// A new password ends the sessions of whoever got into the account, and the
// Telegram account they may have linked while signed in, or are linking: it
// would sign them in again. One that stands on the number's proof stays.
func TestANewPasswordRemovesATelegramOfTheProfile(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	for i, c := range []struct {
		name string
		do   func(m mobileSession) int
	}{
		{"a reset by link", func(m mobileSession) int { return w.do(resetWith(w.resetToken(m.email), newPassword)).status }},
		{"a reset by code", func(m mobileSession) int {
			return w.resetByCode(m.email, w.resetCode(m.email), newPassword).status
		}},
		{"a change", func(m mobileSession) int {
			return w.do(call{path: passwordPath, mobile: true, bearer: m.accessToken, body: map[string]any{"currentPassword": password, "newPassword": newPassword}}).status
		}},
	} {
		p, m := w.withEmail()
		stranger := w.mobileLoginAs(m.email)
		w.links(person{p.id, stranger.accessToken}, 850+i)
		w.linkOver(person{p.id, stranger.accessToken})
		q, n := w.withEmail()
		w.exec(`UPDATE "User" SET phone = $2, "phoneProven" = true WHERE id = $1`, q.id, "+99890555000"+string(rune('0'+i)))
		w.exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES ($1, $2)`, 860+i, q.id)
		for _, s := range []mobileSession{m, n} {
			if got := c.do(s); got != http.StatusOK {
				t.Fatalf("%s: %d", c.name, got)
			}
		}
		if w.linkedTo(850+i) != "" {
			t.Errorf("%s: the Telegram account linked in the profile stays", c.name)
		}
		if n := query[int](w.api, `SELECT count(*)::int FROM "TelegramLink" WHERE "userId" = $1`, p.id); n != 0 {
			t.Errorf("%s: the attempt to link goes on", c.name)
		}
		if w.linkedTo(860+i) != q.id {
			t.Errorf("%s: the Telegram account of the number is gone", c.name)
		}
	}
}
