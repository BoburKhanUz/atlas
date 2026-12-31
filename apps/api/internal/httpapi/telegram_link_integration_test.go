//go:build integration

package httpapi_test

import (
	"context"
	"fmt"
	"net/http"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/apierr"
	"lookly/internal/dbtest"
	"lookly/internal/i18n"
	"lookly/internal/telegram"
)

// The Telegram account in the profile (docs/plan/TG-telegram-bot.md, TG3
// design), against the stand-in for Telegram.

const (
	tgProfile     = "/api/v1/profile/telegram"
	tgAskLink     = tgProfile + "/link"
	tgVerifyLink  = tgProfile + "/link/verify"
	tgSettings    = tgProfile + "/notifications"
	tgOldLink     = "Bu ulash havolasi endi amal qilmaydi. Lookly ilovasida Telegramni qaytadan ulang."
	allKinds      = `{"garmentAnalysis":true,"morningOutfit":true,"newSignIn":true,"premium":true}`
	defaultChoice = `{"garmentAnalysis":false,"morningCity":null,"morningOutfit":false,"morningTime":"08:00","newSignIn":true,"premium":true}`
)

// notifies switches the bot's notifications, all kinds at once.
func (w *tgWorld) notifies(on bool) {
	w.t.Helper()
	w.is(w.bot(http.MethodPut, "/notifications", map[string]any{"enabled": on, "kinds": map[string]any{
		"newSignIn": on, "premium": on, "morningOutfit": on, "garmentAnalysis": on}}), http.StatusOK, "")
}

func newLinkWorld(t *testing.T, o apiOptions) *tgWorld {
	t.Helper()
	w := newTGWorld(t, o)
	w.notifies(true)
	return w
}

// person is a signed-in user of the app.
type person struct{ id, bearer string }

// withPhone makes the account of a number by SMS, consent given.
func (w *tgWorld) withPhone(phone string) person {
	w.t.Helper()
	got := w.phoneSignIn(w.sms, phone)
	p := person{idOf(got), got.text("accessToken")}
	if got.status == http.StatusCreated {
		w.consented(mobileSession{accessToken: p.bearer})
	}
	return p
}

// withEmail registers an account whose address is not confirmed.
func (w *tgWorld) withEmail() (person, mobileSession) {
	w.t.Helper()
	m := w.mobileRegister(nil)
	return person{w.userID(m.email), m.accessToken}, m
}

func (w *tgWorld) as(p person, method, path string, body any) answer {
	w.t.Helper()
	return w.do(call{method: method, path: path, mobile: true, bearer: p.bearer, body: body})
}

func (w *tgWorld) profileOf(p person) answer {
	w.t.Helper()
	got := w.as(p, http.MethodGet, tgProfile, nil)
	w.is(got, http.StatusOK, "")
	return got
}

// link is the start parameter of a new link for p.
func (w *tgWorld) link(p person) string {
	w.t.Helper()
	got := w.as(p, http.MethodPost, tgAskLink, nil)
	w.is(got, http.StatusOK, "")
	start, ok := strings.CutPrefix(got.text("url"), "https://t.me/Lookly_Test_bot?start=")
	if !ok || !strings.HasPrefix(start, "ln_") || len(start) != 46 || got.body["expiresInSeconds"] != float64(900) {
		w.t.Fatalf("the link: %s", got.raw)
	}
	return start
}

func (w *tgWorld) opensLink(tg int, start string) answer {
	w.t.Helper()
	return w.says(tg, map[string]any{"text": "/start " + start})
}

func (w *tgWorld) verifyLink(p person, code string) answer {
	w.t.Helper()
	return w.as(p, http.MethodPost, tgVerifyLink, map[string]any{"code": code})
}

// links ties a Telegram account to p in the profile.
func (w *tgWorld) links(p person, tg int) {
	w.t.Helper()
	w.silent(w.opensLink(tg, w.link(p)))
	w.is(w.verifyLink(p, w.code(tg)), http.StatusOK, "")
}

func TestAUserLinksATelegramAccountInTheProfile(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	p := w.withPhone(testPhone)
	if got := w.profileOf(p); strings.TrimSpace(string(got.raw)) !=
		`{"blocked":false,"botUrl":"https://t.me/Lookly_Test_bot","canUnlink":false,"linked":false,"linkedAt":null,"notifications":null,"offered":`+allKinds+`}` {
		t.Fatalf("before: %s", got.raw)
	}
	start := w.link(p)
	// Without the bot nothing works yet, and it uses up nothing.
	w.is(w.verifyLink(p, "123456"), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	w.silent(w.opensLink(800, start))
	// An older worker, which still runs while a release goes out, does not
	// know this message and would lose it: it is on a queue it does not work.
	if q := query[string](w.api, `SELECT string_agg(queue, ' ') FROM river.river_job WHERE args->>'step' = 'link'`); q != "telegram_link" {
		t.Errorf("the code is on the queue %q", q)
	}
	m := w.messages(800)
	code := sixDigits.FindString(m[0]["text"].(string))
	want := "Bu kodni hech kimga aytmang. U shu Telegramni Lookly hisobiga ulaydi, keyin bu Telegram o‘sha hisobga kira oladi. Kodni faqat o‘zingizning Lookly ilovangizga yozing.\n\nUlash kodi: " +
		code + "\n\nKod 5 daqiqa amal qiladi. Ulashni o‘zingiz boshlamagan bo‘lsangiz, bu xabarga e’tibor bermang."
	if len(m) != 1 || m[0]["text"] != want {
		t.Fatalf("the code's message: %v", m)
	}
	if got := jsonOf(t, m[0]["reply_markup"]); got != fmt.Sprintf(tgCopy, code, "Kodni nusxalash") {
		t.Errorf("the button under the code: %s", got)
	}
	// The link alone linked nobody.
	if w.linkedTo(800) != "" || w.profileOf(p).body["linked"] != false {
		t.Fatal("linked without the code")
	}
	got := w.verifyLink(p, code)
	w.is(got, http.StatusOK, "")
	if got.body["linked"] != true || got.body["linkedAt"] == nil || got.body["canUnlink"] != true || got.body["blocked"] != false ||
		jsonOf(t, got.body["notifications"]) != defaultChoice || w.linkedTo(800) != p.id {
		t.Errorf("linked: %s, to %q", got.raw, w.linkedTo(800))
	}
	if n := query[string](w.api, `SELECT string_agg(kind || ' ' || state, ',') FROM "TelegramNotice" WHERE "userId" = $1`, p.id); n != "linked waiting" {
		t.Errorf("the word to the Telegram account: %s", n)
	}
	// Used up: the code and the link work once.
	w.is(w.verifyLink(p, code), http.StatusBadRequest, apierr.TelegramLinkExpired)
	w.refused(w.opensLink(800, start), tgOldLink, tgNoButtons)
	w.is(w.as(p, http.MethodPost, tgAskLink, nil), http.StatusConflict, apierr.TelegramAlreadyLinked)

	// The linked Telegram account now signs in to the account, no SMS.
	at, next := w.codeFor(800, "")
	in := w.post(tgVerify, at.with(next))
	w.is(in, http.StatusOK, "")
	if idOf(in) != p.id {
		t.Errorf("signed in as %s", idOf(in))
	}
	for _, secret := range []string{start, code, next} {
		if strings.Contains(w.logs(), secret) {
			t.Error("a link or a code is in the logs")
		}
	}
	w.noSecrets()
}

// Neither half alone links: a link sent to another person ties their
// Telegram account to nobody without the code, a code typed in another
// session or account does nothing, and the first to open a link keeps it.
func TestAStolenLinkOrCodeLinksNobody(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	victim, thief := w.withPhone(testPhone), w.withPhone(secondTestNumber)
	// The thief's link, opened by the victim: the thief has no code. Tries
	// at it end it.
	start := w.link(thief)
	w.silent(w.opensLink(810, start))
	code := w.code(810)
	w.is(w.verifyLink(victim, code), http.StatusBadRequest, apierr.TelegramLinkExpired)
	for i := range 5 {
		got := w.verifyLink(thief, wrongCode(code))
		if i < 4 {
			w.is(got, http.StatusBadRequest, apierr.PhoneCodeInvalid)
			if want := fmt.Sprintf("%d", 4-i); !strings.Contains(got.text("error"), want) {
				t.Errorf("try %d: %s", i+1, got.raw)
			}
		} else {
			w.is(got, http.StatusBadRequest, apierr.TelegramLinkExpired)
		}
	}
	w.is(w.verifyLink(thief, code), http.StatusBadRequest, apierr.TelegramLinkExpired)
	w.refused(w.opensLink(810, start), tgOldLink, tgNoButtons)

	// The victim's link, opened by the thief first: the victim's own
	// Telegram account is refused, and gets no code of the thief's.
	start = w.link(victim)
	w.silent(w.opensLink(811, start))
	stolen := w.code(811)
	w.refused(w.opensLink(812, start), tgOldLink, tgNoButtons)
	if len(w.messages(812)) != 0 {
		t.Error("the second got a code")
	}
	// The same person again: a word, no second code.
	if got := w.opensLink(811, start); !strings.HasPrefix(got.text("text"), "Kod yuborilgan") || len(w.messages(811)) != 1 {
		t.Errorf("opened again: %s", got.raw)
	}
	// Another session of the victim's account has no part in it.
	w.afterResend()
	other := w.withPhone(testPhone)
	w.is(w.verifyLink(other, stolen), http.StatusBadRequest, apierr.TelegramLinkExpired)
	// A new link ends the old one and its code.
	w.link(victim)
	w.is(w.verifyLink(victim, stolen), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	for _, tg := range []int{810, 811, 812} {
		if w.linkedTo(tg) != "" {
			t.Errorf("%d is linked", tg)
		}
	}
	// A code of a sign-in is no code of a link.
	w.silent(w.opensLink(813, w.link(victim)))
	code = w.code(813)
	id := query[string](w.api, `SELECT id FROM "TelegramLink" WHERE "userId" = $1`, victim.id)
	if telegram.NewSignInKey([]byte("http-test-secret-http-test-secret-http")).Code(id) == code {
		t.Error("a sign-in and a link of one id have one code")
	}
}

// A Telegram account linked to another Lookly account stays there; the
// answer says no more than that.
func TestATelegramAccountHasOneLooklyAccount(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	first, second := w.withPhone(testPhone), w.withPhone(secondTestNumber)
	w.links(first, 820)
	w.silent(w.opensLink(820, w.link(second)))
	code := w.code(820)
	w.is(w.verifyLink(second, wrongCode(code)), http.StatusBadRequest, apierr.PhoneCodeInvalid) // nothing is told before the code
	got := w.verifyLink(second, code)
	w.is(got, http.StatusConflict, apierr.TelegramInUse)
	for _, s := range []string{testPhone, testPhone[len(testPhone)-4:], first.id} {
		if strings.Contains(string(got.raw), s) {
			t.Errorf("the refusal tells whose it is: %s", got.raw)
		}
	}
	if w.linkedTo(820) != first.id || w.profileOf(second).body["linked"] != false {
		t.Error("the link moved")
	}
	// Unlinked there, it can be linked here; the first account's sessions
	// stay.
	w.is(w.as(first, http.MethodDelete, tgProfile, nil), http.StatusOK, "")
	w.links(second, 820)
	if w.linkedTo(820) != second.id || w.profileOf(first).body["linked"] != false {
		t.Error("not linked to the second")
	}

	// Two accounts at once: one of them has it.
	w.is(w.as(second, http.MethodDelete, tgProfile, nil), http.StatusOK, "")
	codes := map[person]string{}
	for _, p := range []person{first, second} {
		w.silent(w.opensLink(821, w.link(p)))
		codes[p] = w.code(821)
	}
	var wg sync.WaitGroup
	answers := make(chan answer, 2)
	for p, code := range codes {
		wg.Go(func() { answers <- w.verifyLink(p, code) })
	}
	wg.Wait()
	close(answers)
	ok, inUse := 0, 0
	for got := range answers {
		switch {
		case got.status == http.StatusOK:
			ok++
		case got.body["code"] == string(apierr.TelegramInUse):
			inUse++
		default:
			t.Errorf("%d %s", got.status, got.raw)
		}
	}
	if ok != 1 || inUse != 1 {
		t.Errorf("%d linked, %d refused", ok, inUse)
	}
}

// Unlinking never takes the last way in away: a number an SMS proved while
// SMS sign-in works, or a confirmed address while the server sends mail.
func TestUnlinkingLeavesAWayIn(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	refused := func(what string, p person) {
		t.Helper()
		if w.profileOf(p).body["canUnlink"] != false {
			t.Errorf("%s: it can be unlinked", what)
		}
		w.is(w.as(p, http.MethodDelete, tgProfile, nil), http.StatusConflict, apierr.TelegramLastSignIn)
		if w.profileOf(p).body["linked"] != true {
			t.Errorf("%s: unlinked", what)
		}
	}
	unlinked := func(what string, p person) {
		t.Helper()
		if w.profileOf(p).body["canUnlink"] != true {
			t.Errorf("%s: it cannot be unlinked", what)
		}
		for range 2 { // the second finds nothing to do
			got := w.as(p, http.MethodDelete, tgProfile, nil)
			w.is(got, http.StatusOK, "")
			if got.body["linked"] != false || got.body["notifications"] != nil || got.body["canUnlink"] != false {
				t.Errorf("%s: %s", what, got.raw)
			}
		}
	}
	// Made through the bot: the number is Telegram's word, no SMS proved it.
	at, code := w.codeFor(830, testPhone)
	in := w.post(tgVerify, at.with(code))
	w.is(in, http.StatusCreated, "")
	p := person{idOf(in), in.text("accessToken")}
	w.consented(mobileSession{accessToken: p.bearer})
	refused("a number of the bot's", p)
	email := w.newEmail()
	w.is(w.confirmEmail(p.bearer, email, w.emailLinkCode(p.bearer, email)), http.StatusOK, "")
	unlinked("a confirmed address", p)

	// An address nobody confirmed is no way in.
	q, m := w.withEmail()
	w.links(q, 831)
	refused("an unconfirmed address", q)
	w.proves(q.id)
	w.is(w.confirmEmail(q.bearer, m.email, w.emailLinkCode(q.bearer, m.email)), http.StatusOK, "")
	// Confirming it for the first time ended a link made before.
	if w.linkedTo(831) != "" {
		t.Error("the first confirmation kept the link made before it")
	}

	// A proven number counts while SMS sign-in works.
	r := w.withPhone(secondTestNumber)
	w.links(r, 832)
	w.switchSMS(false)
	refused("SMS is off", r)
	w.switchSMS(true)
	unlinked("a proven number", r)

	// And while everything is switched off, unlinking works still.
	w.links(r, 832)
	w.notifies(false)
	if got := w.profileOf(r); jsonOf(t, got.body["offered"]) != strings.ReplaceAll(allKinds, "true", "false") {
		t.Errorf("offered while off: %s", got.raw)
	}
	unlinked("notifications off", r)

	// It ends an attempt to link that waits.
	w.notifies(true)
	w.silent(w.opensLink(833, w.link(r)))
	code = w.code(833)
	w.is(w.as(r, http.MethodDelete, tgProfile, nil), http.StatusOK, "")
	w.is(w.verifyLink(r, code), http.StatusBadRequest, apierr.TelegramLinkExpired)
}

func TestAServerWithoutMailDoesNotCountTheAddress(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{mailDisabled: true})
	p, _ := w.withEmail()
	w.exec(`UPDATE "User" SET "emailVerifiedAt" = now() WHERE id = $1`, p.id)
	w.proves(p.id)
	w.links(p, 835)
	w.is(w.as(p, http.MethodDelete, tgProfile, nil), http.StatusConflict, apierr.TelegramLastSignIn)
}

// The link follows the account's rules of TG2: it goes when the number
// changes, with the sessions of a stranger, and with the account.
func TestALinkFromTheProfileGoesWithTheNumberAndTheAccount(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	p := w.withPhone(testPhone)
	w.links(p, 840)
	w.silent(w.opensLink(841, w.link(w.withPhone(secondTestNumber))))
	const third = "+998901112233"
	w.is(w.as(p, http.MethodPost, linkCodePath, map[string]any{"phone": third}), http.StatusOK, "")
	w.is(w.as(p, http.MethodPost, linkVerifyPath, map[string]any{"phone": third, "code": w.sms.lastCode(t, third)}), http.StatusOK, "")
	if w.linkedTo(840) != "" {
		t.Error("the link outlived the number")
	}

	// Deleting the account takes the link, the attempt and the notices.
	w.links(p, 840)
	w.is(w.as(p, http.MethodDelete, "/api/v1/account", nil), http.StatusOK, "")
	if n := query[int](w.api, `SELECT (SELECT count(*) FROM "TelegramAccount")::int + (SELECT count(*) FROM "TelegramNotice")::int`); n != 0 {
		t.Errorf("%d rows left of a deleted account", n)
	}
}

// A stranger registered with the owner's address, gave a number and linked
// their Telegram: the owner's first confirmation keeps the number they
// proved themself and removes a Telegram linked in the profile.
func TestTheFirstConfirmationRemovesATelegramOfTheProfile(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	p, m := w.withEmail()
	w.links(p, 845)
	other := w.mobileLoginAs(m.email)
	w.silent(w.opensLink(846, w.linkOver(person{p.id, other.accessToken})))
	w.afterResend()
	w.proves(p.id)
	email := w.newEmail()
	w.is(w.confirmEmail(p.bearer, email, w.emailLinkCode(p.bearer, email)), http.StatusOK, "")
	if w.linkedTo(845) != "" {
		t.Error("the Telegram account is still linked")
	}
	if n := query[int](w.api, `SELECT count(*)::int FROM "TelegramLink"`); n != 0 {
		t.Error("an attempt outlived the confirmation")
	}
}

// linkOver begins an attempt although one is linked, as one begun before.
func (w *tgWorld) linkOver(p person) string {
	w.t.Helper()
	tg := query[int](w.api, `DELETE FROM "TelegramAccount" WHERE "userId" = $1 RETURNING "telegramId"::int`, p.id)
	w.proves(p.id)
	start := w.link(p)
	w.exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId", "byNumber") VALUES ($1, $2, false)`, tg, p.id)
	return start
}

func TestTheAttemptToLinkRunsOutAndIsLimited(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	p, _ := w.withEmail()
	now := time.Now().UTC().Truncate(time.Millisecond)
	at := func(d time.Duration) { t.Helper(); dbtest.SetClock(t, w.pool, now.Add(d)) }
	at(0)
	late := w.link(p)
	at(10 * time.Minute)
	w.refused(w.opensLink(850, late), tgOldLink, tgNoButtons)
	w.is(w.verifyLink(p, "123456"), http.StatusBadRequest, apierr.TelegramLinkExpired)
	start := w.link(p)
	at(20*time.Minute - time.Millisecond)
	w.silent(w.opensLink(850, start))
	code := w.code(850)
	at(25*time.Minute - time.Millisecond)
	w.is(w.verifyLink(p, code), http.StatusBadRequest, apierr.TelegramLinkExpired)
	if w.linkedTo(850) != "" {
		t.Error("linked by an old code")
	}
	// A message whose attempt is over is not sent.
	w.silent(w.opensLink(851, w.link(p)))
	at(40 * time.Minute)
	if m := w.messages(851); len(m) != 0 {
		t.Errorf("a late code was sent: %v", m)
	}

	// Ten links an hour (three were asked for), thirty wrong codes.
	for range 7 {
		w.link(p)
	}
	w.is(w.as(p, http.MethodPost, tgAskLink, nil), http.StatusTooManyRequests, apierr.RateLimited)
	q, _ := w.withEmail()
	for range 6 {
		w.link(q)
		w.exec(`UPDATE "TelegramLink" SET "telegramId" = 9, "codeExpiresAt" = atlas_now() + interval '5 minutes' WHERE "userId" = $1`, q.id)
		for range 5 {
			if got := w.verifyLink(q, "000000"); got.status != http.StatusBadRequest {
				t.Fatalf("%d %s", got.status, got.raw)
			}
		}
	}
	w.is(w.verifyLink(q, "000000"), http.StatusTooManyRequests, apierr.RateLimited)

	// The codes of one Telegram account have the sign-in's daily limit.
	var said answer
	for range 11 {
		r, _ := w.withEmail()
		said = w.opensLink(852, w.link(r))
	}
	if said.text("text") != "Bugun juda ko‘p kod so‘raldi. Ertaga qayta urinib ko‘ring." || len(w.messages(852)) != 10 {
		t.Errorf("after %d codes: %s", len(w.messages(852)), said.raw)
	}
}

func TestLinkingNeedsTheSwitchAndAWorkingBot(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	w.switchTelegram(false, false)
	p, _ := w.withEmail()
	offered := func(what string, want bool) {
		t.Helper()
		for _, platform := range []string{"android", "ios"} {
			if got := section(t, w.appAsks(platform, "1.2.0", "/api/v1/app/version"), "features"); !strings.Contains(got, fmt.Sprintf(`"telegramNotifications":%t`, want)) {
				t.Errorf("%s: %s on %s", what, got, platform)
			}
		}
		status, code := http.StatusOK, apierr.Code("")
		if !want {
			status, code = http.StatusServiceUnavailable, apierr.FeatureDisabled
			w.is(w.verifyLink(p, "123456"), status, code)
		}
		w.is(w.as(p, http.MethodPost, tgAskLink, nil), status, code)
	}
	offered("at first", false)
	w.notifies(true)
	offered("on, the sign-in off", true) // each has its own switch
	start := w.link(p)
	w.notifies(false)
	offered("off", false)
	w.refused(w.opensLink(860, start), "Telegramni ulash hozircha ishlamayapti. Keyinroq urinib ko‘ring.", tgNoButtons)
	w.notifies(true)
	w.silent(w.opensLink(860, start))
	w.is(w.verifyLink(p, w.code(860)), http.StatusOK, "")
	// Linked with the sign-in off, it signs in once that is on.
	w.switchTelegram(true, false)
	at, code := w.codeFor(860, "")
	if got := w.post(tgVerify, at.with(code)); idOf(got) != p.id {
		t.Errorf("signed in: %s", got.raw)
	}
	w.fake.set(func() { w.fake.webhooks["111111111"]["url"] = "https://other.example/x" })
	if err := w.messenger.CheckWebhook(context.Background()); err != nil {
		t.Fatal(err)
	}
	q, _ := w.withEmail()
	p = q
	offered("the bot does not work", false)
}

func TestTheNotificationsAreChosen(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	p, _ := w.withEmail()
	choice := func(change map[string]any) map[string]any {
		body := map[string]any{"newSignIn": false, "premium": true, "garmentAnalysis": true, "morningOutfit": true, "morningTime": "07:30", "morningCity": "samarkand"}
		for k, v := range change {
			if v == "-" {
				delete(body, k)
			} else {
				body[k] = v
			}
		}
		return body
	}
	put := func(body any) answer { t.Helper(); return w.as(p, http.MethodPut, tgSettings, body) }
	w.is(put(choice(nil)), http.StatusConflict, apierr.Conflict)
	w.links(p, 870)
	got := put(choice(nil))
	w.is(got, http.StatusOK, "")
	if s := jsonOf(t, got.body["notifications"]); s != `{"garmentAnalysis":true,"morningCity":"samarkand","morningOutfit":true,"morningTime":"07:30","newSignIn":false,"premium":true}` {
		t.Errorf("saved: %s", s)
	}
	// The city is kept only for the morning outfit.
	got = put(choice(map[string]any{"morningOutfit": false, "morningTime": "12:00"}))
	w.is(got, http.StatusOK, "")
	if n := query[int](w.api, `SELECT count(*)::int FROM "TelegramAccount" WHERE "morningCity" IS NULL AND "morningMinute" = 720`); n != 1 {
		t.Errorf("the city was kept: %s", got.raw)
	}
	w.is(put(choice(map[string]any{"morningOutfit": false, "morningCity": "-"})), http.StatusOK, "")
	for name, change := range map[string]map[string]any{
		"newSignIn": {"newSignIn": "yes"}, "premium": {"premium": "-"}, "garmentAnalysis": {"garmentAnalysis": nil}, "morningOutfit": {"morningOutfit": 1},
	} {
		if got := put(choice(change)); got.status != http.StatusBadRequest || !strings.Contains(string(got.raw), `"path":"`+name+`"`) {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
		}
	}
	for _, at := range []any{"04:30", "12:30", "07:15", "7:30", "24:00", "", nil, "-", 730, "07:30:00"} {
		refusedOnly(t, put(choice(map[string]any{"morningTime": at})), "morningTime", "Vaqt 05:00 dan 12:00 gacha, yarim soatlik qadam bilan bo‘lsin")
	}
	for _, city := range []any{"moscow", "", nil, "-", 1, "Samarkand"} {
		refusedOnly(t, put(choice(map[string]any{"morningCity": city})), "morningCity", "Shaharni tanlang")
	}
	// Another user's are their own.
	q, _ := w.withEmail()
	w.links(q, 871)
	if s := jsonOf(t, w.profileOf(q).body["notifications"]); s != defaultChoice {
		t.Errorf("another user's: %s", s)
	}
	for range 60 {
		if got = put(choice(nil)); got.status != http.StatusOK {
			break
		}
	}
	w.is(got, http.StatusTooManyRequests, apierr.RateLimited)
}

// Blocking the bot marks the link; unblocking it, or writing to the bot,
// clears the mark.
func TestABlockedBotIsMarked(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	p, _ := w.withEmail()
	w.links(p, 880)
	member := func(status string) {
		t.Helper()
		w.update++
		w.is(w.telegramPanel.update(w.fake.secret("111111111"), map[string]any{"update_id": w.update, "my_chat_member": map[string]any{
			"chat": map[string]any{"id": 880, "type": "private"}, "new_chat_member": map[string]any{"status": status}}}), http.StatusOK, "")
	}
	blocked := func(what string, want bool) {
		t.Helper()
		if got := w.profileOf(p); got.body["blocked"] != want || got.body["linked"] != true {
			t.Errorf("%s: %s", what, got.raw)
		}
		count := map[bool]string{true: "1", false: "0"}[want]
		if got := section(t, w.bot(http.MethodGet, "", nil), "notifications"); got != `{"blockedAccounts":`+count+`,"enabled":true,"kinds":`+allKinds+`}` {
			t.Errorf("%s: the panel: %s", what, got)
		}
	}
	blocked("linked", false)
	member("kicked")
	blocked("blocked", true)
	member("member")
	blocked("unblocked", false)
	member("kicked")
	w.says(881, map[string]any{"text": "/start"}) // somebody else's message
	blocked("another person writes", true)
	w.says(880, map[string]any{"text": "/start"})
	blocked("/start", false)
	// Also when the bot answers no more this hour.
	member("kicked")
	w.exec(`UPDATE "RateLimitBucket" SET count = 100000`)
	w.says(880, map[string]any{"text": "salom"})
	blocked("a message over the answers' limit", false)
}

// The link belongs to a signed-in person who accepted the terms.
func TestTheProfilesTelegramIsBehindTheGate(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	got := w.phoneSignIn(w.sms, testPhone)
	fresh := person{idOf(got), got.text("accessToken")}
	for _, c := range []call{{method: http.MethodGet, path: tgProfile}, {method: http.MethodDelete, path: tgProfile}, {method: http.MethodPost, path: tgAskLink},
		{method: http.MethodPost, path: tgVerifyLink, body: map[string]any{"code": "123456"}}, {method: http.MethodPut, path: tgSettings, body: map[string]any{}}} {
		w.is(w.as(fresh, c.method, c.path, c.body), http.StatusForbidden, apierr.ConsentRequired)
		c.mobile = true
		w.is(w.do(c), http.StatusUnauthorized, apierr.Unauthorized)
	}
}

func TestTheOwnerSwitchesTheNotifications(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	set := func(enabled bool, kinds ...string) answer {
		t.Helper()
		on := map[string]any{"newSignIn": false, "premium": false, "morningOutfit": false, "garmentAnalysis": false}
		for _, k := range kinds {
			on[k] = true
		}
		return p.bot(http.MethodPut, "/notifications", map[string]any{"enabled": enabled, "kinds": on})
	}
	wantError(t, set(true), http.StatusConflict, "CONFLICT", admin.MsgTelegramNotConnected.String())
	wantError(t, set(false, "premium"), http.StatusConflict, "CONFLICT", admin.MsgTelegramNotConnected.String())
	p.is(set(false), http.StatusOK, "")
	p.connected()
	saved := set(true, "newSignIn", "morningOutfit")
	p.is(saved, http.StatusOK, "")
	if got := section(t, saved, "notifications"); got != `{"blockedAccounts":0,"enabled":true,"kinds":{"garmentAnalysis":false,"morningOutfit":true,"newSignIn":true,"premium":false}}` {
		t.Errorf("saved: %s", got)
	}
	for name, body := range map[string]any{"nothing": map[string]any{}, "no kinds": map[string]any{"enabled": true},
		"one kind": map[string]any{"enabled": true, "kinds": map[string]any{"premium": true}}, "kinds of another type": map[string]any{"enabled": true, "kinds": true}} {
		if got := p.bot(http.MethodPut, "/notifications", body); got.status != http.StatusBadRequest || got.body["code"] != string(apierr.ValidationError) {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
		}
	}
	var on []string
	for _, r := range p.settingAudits() {
		if r[2] == "true" {
			on = append(on, r[0].(string))
		}
	}
	if len(on) != 3 {
		t.Errorf("audited: %v", on)
	}
}

// The code comes in the account's language, not Telegram's.
func TestTheLinkingCodeIsInTheAccountsLanguage(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	for lang, first := range map[i18n.Lang]string{i18n.Russian: "Никому не сообщайте этот код.", i18n.English: "Never tell anyone this code."} {
		p, _ := w.withEmail()
		w.exec(`UPDATE "UserPreferences" SET language = $2 WHERE "userId" = $1`, p.id, string(lang))
		tg := 890 + len(lang) + int(lang[0])
		w.silent(w.opensLink(tg, w.link(p)))
		if m := w.messages(tg); len(m) != 1 || !strings.HasPrefix(m[0]["text"].(string), first) {
			t.Errorf("%s: %v", lang, m)
		}
	}
}
