//go:build integration

package httpapi_test

import (
	"net/http"
	"strings"
	"testing"
	"time"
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
		// The address is known to be the owner's: a first confirmation takes
		// more (TestAResetConfirmsTheAddress).
		w.exec(`UPDATE "User" SET "emailVerifiedAt" = atlas_now() WHERE id IN ($1, $2)`, p.id, q.id)
		w.proves(p.id)
		w.proves(q.id)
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

const unlinkedUz = "Bu Telegram endi Lookly hisobingizga ulanmagan. Buni o‘zingiz qilgan bo‘lsangiz, hech narsa qilish shart emas. Siz qilmagan bo‘lsangiz, Lookly ilovasida profilingizni tekshiring va qo‘llab-quvvatlash xizmatiga yozing: /help"

// The Telegram account that loses the link hears so, and of the sign-ins it
// was not told of yet: whoever got into the account could else silence it.
func TestTheTelegramThatLosesTheLinkIsTold(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	told := func(what string, tg, signIns, unlinked int) {
		t.Helper()
		w.run()
		var in, un int
		for _, text := range w.got(tg) {
			switch {
			case strings.HasPrefix(text, "Lookly hisobingizga kirildi: "):
				in++
			case text == unlinkedUz:
				un++
			}
		}
		if in != signIns || un != unlinked {
			t.Errorf("%s: %d sign-ins and %d unlinks told, want %d and %d: %q", what, in, un, signIns, unlinked, w.got(tg))
		}
	}
	profile := func(phone string, tg int) person {
		t.Helper()
		p := w.withPhone(phone)
		w.links(p, tg)
		w.run()
		return p
	}
	unlink := func(p person) {
		t.Helper()
		w.is(w.as(p, http.MethodDelete, tgProfile, nil), http.StatusOK, "")
	}

	// Somebody signs in and unlinks it before the minute's run.
	p := profile(testPhone, 870)
	w.at(5 * time.Minute)
	in := w.phoneSignIn(w.sms, testPhone)
	w.is(in, http.StatusOK, "")
	unlink(person{p.id, in.text("accessToken")})
	told("a new session unlinked it", 870, 1, 1)
	told("again", 870, 1, 1)
	if n := query[int](w.api, `SELECT count(*)::int FROM "TelegramNotice" WHERE "telegramId" IS NOT NULL`); n != 0 {
		t.Errorf("%d messages keep whom they went to", n)
	}

	// The same when the warning had been found already, and could not be sent.
	q := profile(secondTestNumber, 871)
	w.at(10 * time.Minute)
	in = w.phoneSignIn(w.sms, secondTestNumber)
	w.exec(`UPDATE "TelegramBot" SET "webhookWorks" = false`)
	w.run()
	unlink(person{q.id, in.text("accessToken")})
	w.exec(`UPDATE "TelegramBot" SET "webhookWorks" = true`)
	told("unlinked while the warning waited", 871, 1, 1)

	// Switched off by the new session; the sign-ins after that are not told.
	const third = "+998901112233"
	r := profile(third, 872)
	w.at(15 * time.Minute)
	in = w.phoneSignIn(w.sms, third)
	off := map[string]any{"newSignIn": false, "premium": true, "garmentAnalysis": false, "morningOutfit": false, "morningTime": "08:00", "morningCity": nil}
	w.is(w.as(person{r.id, in.text("accessToken")}, http.MethodPut, tgProfile+"/notifications", off), http.StatusOK, "")
	w.at(16 * time.Minute)
	w.signsIn(r, "after")
	told("switched off by the new session", 872, 1, 0)

	// Another Telegram account takes its place with the SMS proof.
	at, proof := w.provenFor(873, third)
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusOK, "")
	told("replaced after an SMS proof", 872, 1, 1)
	if w.linkedTo(873) != r.id {
		t.Fatal("not replaced")
	}

	// A new password.
	s, m := w.withEmail()
	w.exec(`UPDATE "User" SET "emailVerifiedAt" = atlas_now() WHERE id = $1`, s.id)
	w.proves(s.id)
	w.links(s, 874)
	w.run()
	w.is(w.do(resetWith(w.resetToken(m.email), newPassword)), http.StatusOK, "")
	told("a new password", 874, 0, 1)

	// Not one that blocked the bot, nor one that is linked again, nor when the
	// account is deleted, blocked or held at the consent step.
	for i, c := range []struct {
		name  string
		first func(p person, tg int)
		then  func(p person, tg int)
	}{
		{"it blocked the bot", func(_ person, tg int) {
			w.exec(`UPDATE "TelegramAccount" SET "blockedAt" = atlas_now() WHERE "telegramId" = $1`, tg)
		}, nil},
		{"linked again", nil, func(p person, tg int) { w.links(p, tg) }},
		{"the account is deleted", nil, func(p person, _ int) { w.is(w.as(p, http.MethodDelete, "/api/v1/account", nil), http.StatusOK, "") }},
		{"the account is blocked", nil, func(p person, _ int) {
			w.exec(`UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'spam' WHERE id = $1`, p.id)
		}},
		{"no adult's birth date", nil, func(p person, _ int) { w.exec(`UPDATE "User" SET "birthDate" = NULL WHERE id = $1`, p.id) }},
	} {
		p := profile("+99890777000"+string(rune('0'+i)), 880+i)
		if c.first != nil {
			c.first(p, 880+i)
		}
		unlink(p)
		if c.then != nil {
			c.then(p, 880+i)
		}
		told(c.name, 880+i, 0, 0)
	}
}

// The collecting waits for no account that is being changed, and the change
// for no collecting: neither could end the other in a deadlock.
func TestCollectingSkipsAnAccountThatIsBeingChanged(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	p, q := w.linked(890), w.linked(891)
	w.at(time.Minute)
	w.signsIn(p, "p1")
	w.signsIn(q, "q1")
	ctx := t.Context()
	tx, err := w.pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if _, err := tx.Exec(ctx, `SELECT id FROM "User" WHERE id = $1 FOR UPDATE`, p.id); err != nil {
		t.Fatal(err)
	}
	w.want("another account's", 891, 1)
	w.want("the account that is held", 890, 0)
	if err := tx.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	w.want("then", 890, 1)
}
