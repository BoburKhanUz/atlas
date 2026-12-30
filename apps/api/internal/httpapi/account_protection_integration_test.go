//go:build integration

package httpapi_test

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"slices"
	"strings"
	"testing"
	"time"

	"lookly/internal/accounts"
	"lookly/internal/apierr"
	"lookly/internal/httpapi"
	"lookly/internal/i18n"
	"lookly/internal/sms"
)

// Proof before the ways to sign in change, signing out of the other devices,
// and the mails about a change (docs/plan/AP-account-protection.md).

const (
	proofPath       = "/api/v1/profile/method-proof"
	proofCodePath   = proofPath + "/code"
	proofVerifyPath = proofPath + "/verify"
	signOutOthers   = "/api/v1/profile/sign-out-others"

	proofSubject   = "Lookly: tasdiqlash kodi"
	changedSubject = "Lookly: kirish usuli o‘zgardi"
	thirdNumber    = "+998901112233"
)

// proves makes every session family of the user one that proved a way to sign
// in a moment ago, for the tests of what comes after that.
func (a *api) proves(userID string) {
	a.t.Helper()
	a.exec(`UPDATE "SessionFamily" SET "provenAt" = atlas_now() WHERE "userId" = $1`, userID)
}

func (a *api) askProof(bearer, channel string) answer {
	a.t.Helper()
	return a.do(call{path: proofCodePath, mobile: true, bearer: bearer, body: map[string]any{"channel": channel}})
}

func (a *api) verifyProof(bearer, channel, code string) answer {
	a.t.Helper()
	return a.do(call{path: proofVerifyPath, mobile: true, bearer: bearer, body: map[string]any{"channel": channel, "code": code}})
}

// proofMail runs the newest job of a proof's code; the code mailed to email.
func (a *api) proofMail(email string) string {
	a.t.Helper()
	box := &outbox{}
	if err := a.codeMailer(box).SendProofCode(context.Background(), a.lastJob("proof_code_mail")["proofId"], i18n.Uzbek, time.Now()); err != nil {
		a.t.Fatal(err)
	}
	return codeOf(a.t, box, email, proofSubject)
}

// proof is what the app asks before a change.
func (a *api) proof(bearer string) map[string]any {
	a.t.Helper()
	got := a.do(call{method: http.MethodGet, path: proofPath, mobile: true, bearer: bearer})
	a.is(got, http.StatusOK, "")
	return got.body
}

// accountMails sends the mails about changes that wait, and returns each as
// "address: the line that says what changed".
func (a *api) accountMails() []string {
	a.t.Helper()
	box := &outbox{}
	out := []string{}
	for _, args := range a.queued("account_mail") {
		var job map[string]string
		if err := json.Unmarshal([]byte(args), &job); err != nil || len(job) != 1 {
			a.t.Fatalf("job arguments %s: %v", args, err)
		}
		if err := a.codeMailer(box).SendAccountMail(context.Background(), job["mailId"]); err != nil {
			a.t.Fatal(err)
		}
	}
	for _, m := range box.messages {
		if m.Subject != changedSubject || !strings.Contains(m.Text, "Agar bu siz bo‘lmasangiz") {
			a.t.Errorf("the mail %+v", m)
		}
		out = append(out, m.To+": "+strings.Split(m.Text, "\n\n")[1])
	}
	if n := query[int](a, `SELECT count(*)::int FROM "AccountMail"`); n != 0 {
		a.t.Errorf("%d mails left after sending", n)
	}
	return out
}

func (a *api) mailsAre(what string, want ...string) {
	a.t.Helper()
	if got := a.accountMails(); !slices.Equal(got, append([]string{}, want...)) {
		a.t.Errorf("%s: mails %q, want %q", what, got, want)
	}
}

// protected is a world with an account that has a confirmed address, a
// confirmed number and a linked Telegram account, and a session of it made
// with the password: whoever holds that has proven nothing.
func protected(t *testing.T) (w *tgWorld, p person, email string) {
	t.Helper()
	w = newLinkWorld(t, apiOptions{})
	p, m := w.withEmail()
	w.exec(`UPDATE "User" SET "emailVerifiedAt" = atlas_now(), phone = $2, "phoneProven" = true WHERE id = $1`, p.id, testPhone)
	w.exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId", "byNumber") VALUES (700, $1, false)`, p.id)
	return w, p, m.email
}

// Every request that changes a way to sign in, of an account that has a
// confirmed one, is refused to a session that proved none: nothing is sent,
// nothing changes and the refusal is one an older app can show.
func TestAChangeOfTheWaysToSignInNeedsAProof(t *testing.T) {
	t.Parallel()
	w, p, email := protected(t)
	jobs, sent := len(w.queued(signInCodeJob)), w.sms.count()
	before := query[string](w.api, `SELECT u::text FROM "User" u WHERE id = $1`, p.id)
	refused := func(when string) {
		t.Helper()
		for _, c := range []struct {
			method, path string
			body         any
		}{
			{http.MethodPost, linkCodePath, map[string]any{"phone": secondTestNumber}},
			{http.MethodPost, linkVerifyPath, map[string]any{"phone": secondTestNumber, "code": "123456"}},
			{http.MethodPost, emailLinkCodePath, map[string]any{"email": "yangi@test.local"}},
			{http.MethodPost, emailLinkVerifyPath, map[string]any{"email": "yangi@test.local", "code": "123456"}},
			{http.MethodDelete, tgProfile, nil},
			{http.MethodPost, passwordPath, map[string]any{"currentPassword": password, "newPassword": newPassword}},
		} {
			got := w.as(p, c.method, c.path, c.body)
			if got.status != http.StatusForbidden || got.body["code"] != string(apierr.MethodProofRequired) || !strings.Contains(got.text("error"), "yangilang") || strings.Contains(got.text("error"), "chiqib") {
				t.Errorf("%s: %s %s: %d %s", when, c.method, c.path, got.status, got.raw)
			}
		}
	}
	refused("a password sign-in")
	// A proof lasts ten minutes, and is of this session's family alone.
	w.exec(`UPDATE "SessionFamily" SET "provenAt" = atlas_now() - interval '10 minutes' WHERE "userId" = $1`, p.id)
	refused("an old proof")
	other := w.mobileLoginAs(email)
	w.exec(`UPDATE "SessionFamily" SET "provenAt" = NULL WHERE "userId" = $1`, p.id)
	w.exec(`UPDATE "SessionFamily" SET "provenAt" = atlas_now() WHERE id = $1`, w.familyOf(other.refreshToken))
	refused("another session's proof")

	// Telegram's two, with nothing linked.
	w.exec(`DELETE FROM "TelegramAccount"`)
	w.is(w.as(p, http.MethodPost, tgAskLink, nil), http.StatusForbidden, apierr.MethodProofRequired)
	w.is(w.verifyLink(p, "123456"), http.StatusForbidden, apierr.MethodProofRequired)

	if len(w.queued(signInCodeJob)) != jobs || w.sms.count() != sent {
		t.Error("a code was sent for a change that is refused")
	}
	if after := query[string](w.api, `SELECT u::text FROM "User" u WHERE id = $1`, p.id); after != before {
		t.Errorf("the account changed: %s", after)
	}
	w.mailsAre("nothing changed")

	// The other session's own changes go through.
	w.is(w.do(call{path: linkCodePath, mobile: true, bearer: other.accessToken, body: map[string]any{"phone": secondTestNumber}}), http.StatusOK, "")
}

// An account without a confirmed way to sign in changes them as before.
func TestAnAccountWithNothingConfirmedNeedsNoProof(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	if p := a.proof(m.accessToken); p["required"] != false || p["phone"] != nil || p["email"] != nil || p["telegram"] != false {
		t.Errorf("the state: %v", p)
	}
	for _, channel := range []string{"phone", "email"} {
		a.is(a.askProof(m.accessToken, channel), http.StatusConflict, apierr.Conflict)
		if got := a.verifyProof(m.accessToken, channel, "123456"); got.status != http.StatusBadRequest || !strings.HasSuffix(got.text("code"), "_CODE_EXPIRED") {
			t.Errorf("%s: %d %s", channel, got.status, got.raw)
		}
	}
	a.is(a.confirmLink(m.accessToken, testPhone, a.askLinkCode(box, m.accessToken, testPhone)), http.StatusOK, "")
	a.mailsAre("a first number")
	// The first one made it an account that has one; linking proved nothing.
	if p := a.proof(m.accessToken); p["required"] != true || p["phone"] != testPhone || p["email"] != nil {
		t.Errorf("the state after the number: %v", p)
	}
	a.is(a.askEmailLink(m.accessToken, a.newEmail()), http.StatusForbidden, apierr.MethodProofRequired)
}

// A sign-in with a code or through Telegram is a proof for ten minutes, which
// a refresh keeps and does not renew; a sign-in with the password is none.
func TestASignInWithACodeIsAProof(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	clock := startClock(t, w.api, time.Now().Add(time.Hour))
	byPhone := w.withPhone(testPhone)
	byEmail := w.consented(w.emailSignIn(w.newEmail()))
	at, code := w.codeFor(710, secondTestNumber)
	byTelegram := w.post(tgVerify, at.with(code))
	w.is(byTelegram, http.StatusCreated, "")
	w.consented(mobileSession{accessToken: byTelegram.text("accessToken")})
	bearers := map[string]string{"SMS": byPhone.bearer, "e-mail": byEmail.accessToken, "Telegram": byTelegram.text("accessToken")}
	for name, bearer := range bearers {
		if w.proof(bearer)["required"] != false {
			t.Errorf("%s: a proof is asked for right after the sign-in", name)
		}
	}

	clock.add(9 * time.Minute)
	refreshed := w.do(call{path: "/api/v1/auth/refresh", mobile: true, body: map[string]any{"refreshToken": byEmail.refreshToken}})
	w.is(refreshed, http.StatusOK, "")
	bearers["a refresh"] = refreshed.text("accessToken")
	if w.proof(bearers["a refresh"])["required"] != false {
		t.Error("a refresh lost the proof")
	}
	clock.add(time.Minute)
	for name, bearer := range bearers {
		if w.proof(bearer)["required"] != true {
			t.Errorf("%s: a proof after ten minutes", name)
		}
	}
}

// A code to a confirmed number or address, entered in the session that asked
// for it, lets that session change the ways to sign in.
func TestACodeToAConfirmedMethodIsAProof(t *testing.T) {
	t.Parallel()
	w, p, email := protected(t)
	other := w.mobileLoginAs(email)
	want := map[string]any{"required": true, "phone": testPhone, "email": email, "telegram": true}
	for k, v := range want {
		if got := w.proof(p.bearer)[k]; got != v {
			t.Errorf("%s: %v, want %v", k, got, v)
		}
	}

	// By e-mail.
	got := w.askProof(p.bearer, "email")
	w.is(got, http.StatusOK, "")
	if got.body["sentTo"] != email || got.body["channel"] != "email" || got.body["expiresInSeconds"] != float64(600) || got.body["resendAfterSeconds"] != float64(60) {
		t.Errorf("the answer: %s", got.raw)
	}
	if args := w.queued("proof_code_mail")[0]; strings.Contains(args, email) {
		t.Errorf("the job carries the address: %s", args)
	}
	code := w.proofMail(email)
	w.is(w.verifyProof(other.accessToken, "email", code), http.StatusBadRequest, apierr.EmailCodeExpired) // it asked for none
	w.is(w.verifyProof(p.bearer, "phone", code), http.StatusBadRequest, apierr.PhoneCodeExpired)
	w.is(w.verifyProof(p.bearer, "email", wrongCode(code)), http.StatusBadRequest, apierr.EmailCodeInvalid)
	w.is(w.verifyProof(p.bearer, "email", code), http.StatusOK, "")
	if w.proof(p.bearer)["required"] != false || w.proof(other.accessToken)["required"] != true {
		t.Error("the proof is not of the one session")
	}
	w.is(w.verifyProof(p.bearer, "email", code), http.StatusBadRequest, apierr.EmailCodeExpired) // once

	// By SMS, in the place of an e-mailed one.
	w.afterResend()
	w.is(w.askProof(other.accessToken, "email"), http.StatusOK, "")
	mailed := w.proofMail(email)
	got = w.askProof(other.accessToken, "phone")
	w.is(got, http.StatusOK, "")
	if got.body["sentTo"] != testPhone || got.body["expiresInSeconds"] != float64(300) {
		t.Errorf("the answer: %s", got.raw)
	}
	w.is(w.verifyProof(other.accessToken, "email", mailed), http.StatusBadRequest, apierr.EmailCodeExpired)
	w.is(w.verifyProof(other.accessToken, "phone", w.sms.lastCode(t, testPhone)), http.StatusOK, "")
	w.is(w.do(call{path: linkCodePath, mobile: true, bearer: other.accessToken, body: map[string]any{"phone": secondTestNumber}}), http.StatusOK, "")

	for _, secret := range []string{email, testPhone, code, mailed} {
		if strings.Contains(w.logs(), secret) {
			t.Errorf("the logs hold %q", secret)
		}
	}
}

// The codes of a proof are the SMS and the mails of the sign-in codes: one
// a minute to a number whichever asks, five tries to a code, and none where
// the channel is off.
func TestAProofsCodeIsLimited(t *testing.T) {
	t.Parallel()
	w, p, email := protected(t)
	w.is(w.askProof(p.bearer, "phone"), http.StatusOK, "")
	w.is(w.askProof(p.bearer, "phone"), http.StatusTooManyRequests, apierr.RateLimited)
	w.is(w.askCode(testPhone), http.StatusTooManyRequests, apierr.RateLimited)
	code := w.sms.lastCode(t, testPhone)
	for range 4 {
		w.is(w.verifyProof(p.bearer, "phone", wrongCode(code)), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	}
	w.is(w.verifyProof(p.bearer, "phone", wrongCode(code)), http.StatusBadRequest, apierr.PhoneCodeExpired)
	w.is(w.verifyProof(p.bearer, "phone", code), http.StatusBadRequest, apierr.PhoneCodeExpired)

	// Neither the code of a sign-in nor one to a link is a proof's.
	w.afterResend()
	w.is(w.askProof(p.bearer, "phone"), http.StatusOK, "")
	mine := w.sms.lastCode(t, testPhone)
	w.afterResend()
	w.is(w.askCode(testPhone), http.StatusOK, "")
	if signIn := w.sms.lastCode(t, testPhone); signIn != mine {
		w.is(w.verifyProof(p.bearer, "phone", signIn), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	}
	// The number is no longer the account's.
	w.exec(`UPDATE "User" SET phone = $2 WHERE id = $1`, p.id, secondTestNumber)
	w.is(w.verifyProof(p.bearer, "phone", mine), http.StatusBadRequest, apierr.PhoneCodeExpired)

	// An SMS that was not sent leaves no code, and counts no request.
	w.sms.failing(sms.ErrNotSent)
	w.is(w.askProof(p.bearer, "phone"), http.StatusServiceUnavailable, apierr.SmsUnavailable)
	w.sms.failing(nil)
	if n := query[int](w.api, `SELECT count(*)::int FROM "MethodProof" WHERE "codeHash" IS NOT NULL`); n != 0 {
		t.Error("the code of an SMS that was not sent works")
	}
	w.is(w.askProof(p.bearer, "phone"), http.StatusOK, "")

	w.switchSMS(false)
	if got := w.proof(p.bearer); got["phone"] != nil || got["email"] != email || got["required"] != true {
		t.Errorf("without SMS: %v", got)
	}
	w.is(w.askProof(p.bearer, "phone"), http.StatusServiceUnavailable, apierr.FeatureDisabled)
	refusedOnly(t, w.askProof(p.bearer, "telegram"), "channel", "Kod qayerga yuborilishini tanlang")
}

// The proof is asked for again when the change is made: a code to a new
// number that was asked for in time links nothing once the proof ran out, and
// is not used up by that.
func TestAProofThatRanOutChangesNothing(t *testing.T) {
	t.Parallel()
	w, p, email := protected(t)
	clock := startClock(t, w.api, time.Now().Add(time.Hour))
	w.exec(`UPDATE "SessionFamily" SET "provenAt" = atlas_now() - interval '9 minutes' WHERE "userId" = $1`, p.id)
	code := w.askLinkCode(w.sms, p.bearer, secondTestNumber)
	clock.add(time.Minute)
	w.is(w.confirmLink(p.bearer, secondTestNumber, code), http.StatusForbidden, apierr.MethodProofRequired)
	w.is(w.askProof(p.bearer, "email"), http.StatusOK, "")
	w.is(w.verifyProof(p.bearer, "email", w.proofMail(email)), http.StatusOK, "")
	w.is(w.confirmLink(p.bearer, secondTestNumber, code), http.StatusOK, "")
}

// Two requests with the one right code: one of them proves.
func TestAProofsCodeWorksOnceAtTheSameTime(t *testing.T) {
	t.Parallel()
	w, p, _ := protected(t)
	w.is(w.askProof(p.bearer, "phone"), http.StatusOK, "")
	code := w.sms.lastCode(t, testPhone)
	first := inBackground(func() answer { return w.verifyProof(p.bearer, "phone", code) })
	second := inBackground(func() answer { return w.verifyProof(p.bearer, "phone", code) })
	got := []int{w.finished(first).status, w.finished(second).status}
	slices.Sort(got)
	if !slices.Equal(got, []int{http.StatusOK, http.StatusBadRequest}) {
		t.Errorf("the answers: %v", got)
	}
}

// Signing out of the other devices ends every other session, on phones and in
// browsers, and nothing else, asked for by a phone or by a browser.
func TestSigningOutOfTheOtherDevices(t *testing.T) {
	t.Parallel()
	w, p, email := protected(t)
	browser := w.webLoginAs(email)
	phone := w.mobileLoginAs(email)
	stranger := w.mobileRegister(nil)
	before := query[string](w.api, `SELECT u::text FROM "User" u WHERE id = $1`, p.id)

	w.is(w.as(p, http.MethodPost, signOutOthers, nil), http.StatusOK, "")
	w.is(w.me(call{bearer: p.bearer, mobile: true}), http.StatusOK, "")
	w.is(w.me(call{bearer: phone.accessToken, mobile: true}), http.StatusUnauthorized, apierr.Unauthorized)
	w.is(w.do(call{path: "/api/v1/auth/refresh", mobile: true, body: map[string]any{"refreshToken": phone.refreshToken}}), http.StatusUnauthorized, apierr.SessionRevoked)
	w.is(w.me(call{bearer: stranger.accessToken, mobile: true}), http.StatusOK, "")
	if w.revokeReason(w.familyOf(browser.rt)) != "signed_out_elsewhere" || w.liveFamilies(p.id) != 1 {
		t.Error("the browser is still signed in")
	}
	if after := query[string](w.api, `SELECT u::text FROM "User" u WHERE id = $1`, p.id); after != before || w.linkedTo(700) != p.id {
		t.Errorf("something else changed: %s", after)
	}
	w.is(w.as(p, http.MethodPost, signOutOthers, nil), http.StatusOK, "") // nobody else: still a success

	again := w.webLoginAs(email)
	w.is(w.do(call{path: signOutOthers, cookies: map[string]string{"atlas_at": again.at}}), http.StatusOK, "")
	w.is(w.me(call{bearer: p.bearer, mobile: true}), http.StatusUnauthorized, apierr.Unauthorized)
	w.is(w.do(call{path: signOutOthers}), http.StatusUnauthorized, apierr.Unauthorized)

	last := w.mobileLoginAs(email)
	for range 7 {
		w.is(w.do(call{path: signOutOthers, mobile: true, bearer: last.accessToken}), http.StatusOK, "")
	}
	w.is(w.do(call{path: signOutOthers, mobile: true, bearer: last.accessToken}), http.StatusTooManyRequests, apierr.RateLimited)
}

// The owner hears of a change where they can still be reached: the address
// replaced, or else the one the account has; nothing of an address nobody
// had confirmed.
func TestAChangedWayToSignInIsToldByMail(t *testing.T) {
	t.Parallel()
	w, p, email := protected(t)
	w.proves(p.id)
	w.is(w.confirmLink(p.bearer, secondTestNumber, w.askLinkCode(w.sms, p.bearer, secondTestNumber)), http.StatusOK, "")
	w.mailsAre("a new number", email+": Lookly hisobingizning telefon raqami o‘zgartirildi. Yangi raqam: +99893*****11. Shu bilan birga hisobingizdan Telegram uzildi.")

	next := "yangi@test.local"
	w.is(w.confirmEmail(p.bearer, next, w.emailLinkCode(p.bearer, next)), http.StatusOK, "")
	w.mailsAre("a new address", email+": Lookly hisobingizning emaili o‘zgartirildi. Yangi email: y***@test.local. Endi hisobingizga bu manzil bilan kirib bo‘lmaydi.")

	// The new number took the Telegram account away; another is linked.
	w.links(p, 701)
	w.mailsAre("Telegram linked", next+": Lookly hisobingizga Telegram ulandi.")
	w.is(w.as(p, http.MethodDelete, tgProfile, nil), http.StatusOK, "")
	w.mailsAre("Telegram unlinked", next+": Lookly hisobingizdan Telegram uzildi.")
	w.is(w.as(p, http.MethodDelete, tgProfile, nil), http.StatusOK, "")
	w.mailsAre("nothing was linked")
	w.links(p, 703)
	w.mailsAre("Telegram linked again", next+": Lookly hisobingizga Telegram ulandi.")

	// A password reset takes it away again; the language is the account's.
	w.exec(`UPDATE "UserPreferences" SET language = 'en' WHERE "userId" = $1`, p.id)
	w.is(w.do(resetWith(w.resetToken(next), newPassword)), http.StatusOK, "")
	box := &outbox{}
	if err := w.codeMailer(box).SendAccountMail(context.Background(), w.lastJob("account_mail")["mailId"]); err != nil || len(box.messages) != 1 ||
		!strings.Contains(box.messages[0].Text, "was unlinked from your Lookly account") {
		t.Errorf("after the reset: %v, %+v", err, box.messages)
	}
	for _, secret := range []string{email, next, secondTestNumber} {
		if strings.Contains(w.logs(), secret) || strings.Contains(strings.Join(w.queued("account_mail"), ""), secret) {
			t.Errorf("the logs or the jobs hold %q", secret)
		}
	}
}

// A mail that is not sent yet is kept for the next try, and one whose
// account is gone is not sent.
func TestAMailAboutAChangeIsKeptUntilItIsSent(t *testing.T) {
	t.Parallel()
	w, p, email := protected(t)
	w.proves(p.id)
	w.is(w.as(p, http.MethodDelete, tgProfile, nil), http.StatusOK, "")
	id := w.lastJob("account_mail")["mailId"]
	down := &outbox{fail: errors.New("no route to " + email)}
	if err := w.codeMailer(down).SendAccountMail(context.Background(), id); err == nil || strings.Contains(err.Error(), email) {
		t.Errorf("the error: %v", err)
	}
	w.mailsAre("the next try", email+": Lookly hisobingizdan Telegram uzildi.")

	w.links(p, 702)
	w.is(w.as(p, http.MethodDelete, "/api/v1/account", nil), http.StatusOK, "")
	w.mailsAre("a deleted account")
}

// Without a mail server a change is made all the same, and nothing is kept.
func TestAChangeWithoutAMailServerIsMade(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{mailDisabled: true})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	a.exec(`UPDATE "User" SET "emailVerifiedAt" = atlas_now(), phone = $2, "phoneProven" = true WHERE id = $1`, id, testPhone)
	if got := a.proof(m.accessToken); got["email"] != nil || got["phone"] != testPhone {
		t.Errorf("the state: %v", got)
	}
	a.is(a.askProof(m.accessToken, "email"), http.StatusServiceUnavailable, apierr.FeatureDisabled)
	a.is(a.askProof(m.accessToken, "phone"), http.StatusOK, "")
	a.is(a.verifyProof(m.accessToken, "phone", box.lastCode(t, testPhone)), http.StatusOK, "")
	a.is(a.confirmLink(m.accessToken, secondTestNumber, a.askLinkCode(box, m.accessToken, secondTestNumber)), http.StatusOK, "")
	if n := query[int](a, `SELECT count(*)::int FROM "AccountMail"`) + len(a.queued("account_mail")); n != 0 {
		t.Errorf("%d mails kept", n)
	}
}

// The linked Telegram account hears that the address was replaced, though it
// is unlinked before it could be told.
func TestAReplacedAddressIsToldInTelegram(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	p := w.linked(720)
	w.exec(`UPDATE "User" SET "emailVerifiedAt" = atlas_now() WHERE id = $1`, p.id)
	w.proves(p.id)
	email := w.newEmail()
	w.is(w.confirmEmail(p.bearer, email, w.emailLinkCode(p.bearer, email)), http.StatusOK, "")
	w.is(w.as(p, http.MethodDelete, tgProfile, nil), http.StatusOK, "")
	w.run()
	got := w.got(720)
	slices.Sort(got) // sent side by side
	if len(got) != 2 || got[0] != unlinkedUz || !strings.HasPrefix(got[1], "Lookly hisobingizning emaili o‘zgartirildi.") || strings.Contains(got[1], "@") {
		t.Errorf("told: %q", got)
	}
}

// A password reset by mail on an account whose address nobody had confirmed is
// the first confirmation: what whoever registered it linked goes, as at a
// sign-in with an e-mailed code. On a confirmed account the number stays.
func TestAResetConfirmsTheAddress(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	for i, reset := range map[string]func(email string) answer{
		"by link": func(email string) answer { return w.do(resetWith(w.resetToken(email), newPassword)) },
		"by code": func(email string) answer { return w.resetByCode(email, w.resetCode(email), newPassword) },
	} {
		number := map[string]string{"by link": testPhone, "by code": thirdNumber}[i]
		p, m := w.withEmail()
		w.links(p, 730+len(i)+int(i[3]))
		w.exec(`UPDATE "User" SET phone = $2, "phoneProven" = true WHERE id = $1`, p.id, number)
		w.is(reset(m.email), http.StatusOK, "")
		left := query[string](w.api, `SELECT coalesce(phone, '') || (SELECT count(*) FROM "TelegramAccount" t WHERE t."userId" = u.id) FROM "User" u WHERE id = $1`, p.id)
		if left != "0" || !w.emailConfirmed(p.id) || w.liveFamilies(p.id) != 0 {
			t.Errorf("%s: left %q, confirmed %v, %d sessions", i, left, w.emailConfirmed(p.id), w.liveFamilies(p.id))
		}
		owner := w.mobileLoginWith(m.email, newPassword)
		w.is(w.do(call{method: http.MethodGet, path: "/api/v1/profile", mobile: true, bearer: owner}), http.StatusForbidden, apierr.ConsentRequired)

		w.exec(`UPDATE "User" SET phone = $2, "phoneProven" = true WHERE id = $1`, p.id, number)
		w.afterResend()
		w.is(reset(m.email), http.StatusOK, "")
		if query[string](w.api, `SELECT coalesce(phone, '') FROM "User" WHERE id = $1`, p.id) != number {
			t.Errorf("%s: a reset of a confirmed account took the number", i)
		}
	}
}

// Whether a mail is queued decides nothing about its content: the kinds are
// complete in every language.
func TestTheMailsAboutAChangeInEveryLanguage(t *testing.T) {
	t.Parallel()
	for _, lang := range []i18n.Lang{i18n.Uzbek, i18n.English, i18n.Russian} {
		seen := map[string]bool{}
		for _, kind := range []string{"phone_added", "phone_changed", "email_changed", "telegram_linked", "telegram_unlinked"} {
			detail := ""
			if strings.HasPrefix(kind, "phone_") || kind == "email_changed" {
				detail = "y***@test.local"
			}
			m := accounts.AccountMail("kimdir@test.local", kind, detail, false, lang)
			if and := accounts.AccountMail("kimdir@test.local", kind, detail, true, lang); len(and.Text) <= len(m.Text) || !strings.Contains(and.Text, "Telegram") {
				t.Errorf("%s in %s, Telegram unlinked too: %+v", kind, lang, and)
			}
			if m.Subject == "" || strings.Contains(m.Text, "%") || !strings.Contains(m.Text, detail) || seen[m.Text] {
				t.Errorf("%s in %s: %+v", kind, lang, m)
			}
			seen[m.Text] = true
		}
	}
}

// A reset on an account an admin blocked gives it the new password and
// nothing else: its number and its Telegram account stay with it, so that
// neither can make another account. The answer is the one of any reset; the
// block is told, as at any sign-in, to who has the password.
func TestAResetOfABlockedAccountKeepsItsWaysIn(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	for i, c := range []struct {
		name      string
		confirmed bool
		reset     func(email string) answer
	}{
		{"by link", false, func(email string) answer { return w.do(resetWith(w.resetToken(email), newPassword)) }},
		{"by code", false, func(email string) answer { return w.resetByCode(email, w.resetCode(email), newPassword) }},
		{"by link, a confirmed address", true, func(email string) answer { return w.do(resetWith(w.resetToken(email), newPassword)) }},
		{"by code, a confirmed address", true, func(email string) answer { return w.resetByCode(email, w.resetCode(email), newPassword) }},
	} {
		p, m := w.withEmail()
		w.exec(`UPDATE "User" SET phone = $2, "phoneProven" = true, "blockedAt" = atlas_now(), "blockedReason" = 'spam',
			"emailVerifiedAt" = CASE WHEN $3 THEN atlas_now() END WHERE id = $1`, p.id, "+99890123450"+string(rune('0'+i)), c.confirmed)
		w.exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId", "byNumber") VALUES ($2, $1, false)`, p.id, 750+i)
		state := func() string {
			return query[string](w.api, `SELECT concat_ws(' ', phone, "phoneProven", email, "emailVerifiedAt", "birthDate",
				(SELECT "telegramId" FROM "TelegramAccount" t WHERE t."userId" = u.id), (SELECT count(*) FROM "LegalConsent" l WHERE l."userId" = u.id AND l."endedAt" IS NULL))
				FROM "User" u WHERE id = $1`, p.id)
		}
		before := state()
		w.is(c.reset(m.email), http.StatusOK, "")
		if after := state(); after != before {
			t.Errorf("%s: %s, want %s", c.name, after, before)
		}
		w.is(w.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": m.email, "password": newPassword}}), http.StatusForbidden, apierr.AccountBlocked)
		w.mailsAre(c.name)
	}
}

// Telegram is named as a way to prove oneself only while this client could
// sign in through it; else whoever signed out would not come back.
func TestTelegramIsAProofOnlyWhileItSignsIn(t *testing.T) {
	t.Parallel()
	w, p, _ := protected(t)
	on := func(platform string) any {
		t.Helper()
		got := w.do(call{method: http.MethodGet, path: proofPath, mobile: true, bearer: p.bearer, headers: map[string]string{httpapi.PlatformHeader: platform}})
		w.is(got, http.StatusOK, "")
		if got.body["required"] != true {
			t.Errorf("%s: %s", platform, got.raw)
		}
		return got.body["telegram"]
	}
	for _, c := range []struct{ android, ios, wantAndroid, wantIOS bool }{
		{true, true, true, true}, {true, false, true, false}, {false, true, false, false},
	} {
		w.switchTelegram(c.android, c.ios)
		if a, i := on("android"), on("ios"); a != c.wantAndroid || i != c.wantIOS {
			t.Errorf("switches %+v: Android %v, iPhone %v", c, a, i)
		}
	}
}

// A proof that runs out while the password is compared changes no password.
func TestAPasswordChangeNeedsTheProofWhenItIsMade(t *testing.T) {
	t.Parallel()
	h := &queryHook{}
	a := newAPI(t, apiOptions{tracer: h})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	a.exec(`UPDATE "User" SET "emailVerifiedAt" = atlas_now() WHERE id = $1`, id)
	a.proves(id)
	before := a.passwordHash(id)
	h.once("LockSessionFamiliesOfUser", func() { a.exec(`UPDATE "SessionFamily" SET "provenAt" = NULL WHERE "userId" = $1`, id) })
	got := a.do(call{path: passwordPath, mobile: true, bearer: m.accessToken, body: map[string]any{"currentPassword": password, "newPassword": newPassword}})
	h.ran(t)
	a.is(got, http.StatusForbidden, apierr.MethodProofRequired)
	if a.passwordHash(id) != before {
		t.Error("the password changed")
	}
}

// Without a proof a password change is refused before the password is looked
// at: it tells nothing of a guess, and counts against neither limit.
func TestAPasswordChangeWithoutAProofComparesNothing(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	a.exec(`UPDATE "User" SET "emailVerifiedAt" = atlas_now() WHERE id = $1`, id)
	change := func(current string) answer {
		return a.do(call{path: passwordPath, mobile: true, bearer: m.accessToken, body: map[string]any{"currentPassword": current, "newPassword": newPassword}})
	}
	for range 11 { // one more than either limit
		a.is(change("notogri-parol-1"), http.StatusForbidden, apierr.MethodProofRequired)
	}
	a.proves(id)
	a.is(change(password), http.StatusOK, "")
}

// A registration that had to enter a mailed code proved the address with it;
// one without a code proved nothing.
func TestARegistrationWithACodeIsAProof(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{})
	email := a.newEmail()
	m := a.mobileRegister(map[string]any{"email": email, "emailCode": a.registerCode(email)})
	if got := a.proof(m.accessToken); got["required"] != false || got["email"] != email {
		t.Errorf("after the registration: %v", got)
	}
	again := a.mobileLoginAs(email)
	if got := a.proof(again.accessToken); got["required"] != true {
		t.Errorf("after a sign-in with the password: %v", got)
	}
}

// A Telegram account that signs in to an account there was before is linked
// to it, and the owner is told by mail.
func TestATelegramSignInThatLinksIsToldByMail(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	p, m := w.withEmail()
	w.exec(`UPDATE "User" SET "emailVerifiedAt" = atlas_now(), phone = $2, "phoneProven" = true WHERE id = $1`, p.id, testPhone)
	at, proof := w.provenFor(760, testPhone)
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusOK, "")
	if w.linkedTo(760) != p.id {
		t.Fatal("not linked")
	}
	w.mailsAre("linked at a sign-in", m.email+": Lookly hisobingizga Telegram ulandi.")
}

// A first number is told to the confirmed address as a replaced one is, and
// that the Telegram account went with the change, when it did.
func TestAnAddedNumberIsToldByMail(t *testing.T) {
	t.Parallel()
	w := newLinkWorld(t, apiOptions{})
	const added = ": Lookly hisobingizga telefon raqami qo‘shildi: "
	const gone = " Shu bilan birga hisobingizdan Telegram uzildi."
	for i, c := range []struct {
		name, number, masked string
		linked               bool
	}{
		{"alone", testPhone, "+99890*****67.", false},
		{"with Telegram", secondTestNumber, "+99893*****11.", true},
	} {
		p, m := w.withEmail()
		w.exec(`UPDATE "User" SET "emailVerifiedAt" = atlas_now() WHERE id = $1`, p.id)
		w.proves(p.id)
		end := ""
		if c.linked {
			w.exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId", "byNumber") VALUES ($2, $1, false)`, p.id, 770+i)
			end = gone
		}
		w.is(w.confirmLink(p.bearer, c.number, w.askLinkCode(w.sms, p.bearer, c.number)), http.StatusOK, "")
		w.mailsAre(c.name, m.email+added+c.masked+end)
	}
}

// A first address is told to the linked Telegram account: there is no other
// address to write to.
func TestAnAddedAddressIsToldInTelegram(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	p := w.withPhone(testPhone)
	w.links(p, 780)
	w.want("linked", 780, len(w.got(780))+1)
	told := len(w.got(780))
	w.proves(p.id)
	email := w.newEmail()
	w.is(w.confirmEmail(p.bearer, email, w.emailLinkCode(p.bearer, email)), http.StatusOK, "")
	if got := w.want("an address", 780, told+1); !strings.HasPrefix(got, "Lookly hisobingizga email qo‘shildi.") || strings.Contains(got, "@") {
		t.Errorf("told: %q", got)
	}
}

// The codes of a proof by SMS are of the whole server's day like any other:
// they use it up, and past it none is sent, while e-mail goes on.
func TestAProofsSMSIsOfTheServersDay(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{smsPerDay: 1})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	a.exec(`UPDATE "User" SET "emailVerifiedAt" = atlas_now(), phone = $2, "phoneProven" = true WHERE id = $1`, id, testPhone)
	a.is(a.askProof(m.accessToken, "phone"), http.StatusOK, "")
	a.is(a.askCode(secondTestNumber), http.StatusTooManyRequests, apierr.RateLimited)
	a.afterResend()
	got := a.askProof(m.accessToken, "phone")
	a.is(got, http.StatusTooManyRequests, apierr.RateLimited)
	if got.body["error"] != "Bugun SMS orqali kod yuborib bo‘lmaydi. Ertaga qayta urinib ko‘ring." || box.count() != 1 {
		t.Errorf("past the ceiling: %s, %d messages", got.raw, box.count())
	}
	a.is(a.askProof(m.accessToken, "email"), http.StatusOK, "")
}
