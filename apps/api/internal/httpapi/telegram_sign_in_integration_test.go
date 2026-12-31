//go:build integration

package httpapi_test

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"net/http"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"
	"unicode/utf16"

	"lookly/internal/accounts"
	"lookly/internal/admin"
	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/maintenance"
	"lookly/internal/sms"
	"lookly/internal/telegram"
)

// Sign-in through the Telegram bot (docs/plan/TG-telegram-bot.md, TG2
// design), against the stand-in for Telegram and a recording SMS sender.

const (
	tgStart     = "/api/v1/auth/telegram/start"
	tgVerify    = "/api/v1/auth/telegram/verify"
	tgSMSCode   = "/api/v1/auth/telegram/sms-code"
	tgSMSVerify = "/api/v1/auth/telegram/sms-verify"

	tgOver      = apierr.TelegramSignInExpired
	tgLinkOver  = "Bu kirish havolasi endi amal qilmaydi. Lookly ilovasida kirishni qaytadan boshlang."
	tgPress     = "Raqam faqat pastdagi «Raqamni ulashish» tugmasi orqali qabul qilinadi va faqat o‘zingizniki bo‘lishi kerak."
	tgForeign   = "Bot orqali faqat O‘zbekiston raqami (+998) bilan kirish mumkin. Ilovada boshqa kirish usulini tanlang."
	tgAsk       = "Lookly ilovasiga kirish uchun pastdagi «Raqamni ulashish» tugmasini bosing.\n\nIlovada kirishni o‘zingiz boshlamagan bo‘lsangiz, raqamingizni ulashmang va bu xabarga e’tibor bermang."
	tgTooMany   = "Bugun juda ko‘p kod so‘raldi. Ertaga qayta urinib ko‘ring yoki ilovada boshqa kirish usulini tanlang."
	tgKeyboard  = `{"keyboard":[[{"request_contact":true,"text":"Raqamni ulashish"}]],"one_time_keyboard":true,"resize_keyboard":true}`
	tgNoButtons = `{"remove_keyboard":true}`
	tgCopy      = `{"inline_keyboard":[[{"copy_text":{"text":"%s"},"text":"%s"}]]}`
)

// tgWorld is a server with a connected bot, the sign-in through it switched
// on, and SMS.
type tgWorld struct {
	*telegramPanel
	sms    *smsBox
	update int
	worked map[int64]bool
}

func newTGWorld(t *testing.T, o apiOptions) *tgWorld {
	t.Helper()
	box := &smsBox{}
	o.sms = box
	w := &tgWorld{telegramPanel: newTelegramPanel(t, o), sms: box, worked: map[int64]bool{}}
	w.connected()
	w.switchSMS(true)
	w.switchTelegram(true, true)
	return w
}

func (w *tgWorld) switchTelegram(on, ios bool) {
	w.t.Helper()
	w.is(w.bot(http.MethodPut, "/sign-in", map[string]any{"enabled": on, "ios": ios}), http.StatusOK, "")
}

// tgAttempt is an attempt as the app has it.
type tgAttempt struct{ id, secret string }

func (at tgAttempt) with(code string) map[string]any {
	body := map[string]any{"attemptId": at.id, "secret": at.secret}
	if code != "" {
		body["code"] = code
	}
	return body
}

func (w *tgWorld) post(path string, body map[string]any) answer {
	w.t.Helper()
	return w.do(call{path: path, mobile: true, body: body})
}

func (w *tgWorld) start() tgAttempt { w.t.Helper(); return w.startIn("uz") }

func (w *tgWorld) startIn(lang string) tgAttempt {
	w.t.Helper()
	got := w.post(tgStart, map[string]any{"language": lang})
	w.is(got, http.StatusOK, "")
	return tgAttempt{got.text("attemptId"), got.text("secret")}
}

// says sends a message of a Telegram account to the bot; the bot's answer
// at once.
func (w *tgWorld) says(from int, message map[string]any) answer {
	w.t.Helper()
	w.update++
	u := privateMessage(w.update, from, "", "uz")
	maps.Copy(u["message"].(map[string]any), message)
	got := w.telegramPanel.update(w.fake.secret("111111111"), u)
	w.is(got, http.StatusOK, "")
	return got
}

// silent checks that the bot said nothing at once.
func (w *tgWorld) silent(got answer) {
	w.t.Helper()
	if len(got.body) != 0 {
		w.t.Fatalf("the bot answered at once: %s", got.raw)
	}
}

// refused checks what the bot said at once, and the buttons under it.
func (w *tgWorld) refused(got answer, text, keyboard string) {
	w.t.Helper()
	if got.body["method"] != "sendMessage" || got.body["text"] != text || jsonOf(w.t, got.body["reply_markup"]) != keyboard {
		w.t.Errorf("the bot said %s\nwant %q with %s", got.raw, text, keyboard)
	}
}

func (w *tgWorld) opens(from int, at tgAttempt) answer {
	w.t.Helper()
	return w.says(from, map[string]any{"text": "/start " + at.id})
}

// ownContact is the message of the button "Raqamni ulashish".
func ownContact(from int, phone string) map[string]any {
	return map[string]any{"contact": map[string]any{"phone_number": phone, "first_name": "Bobur", "user_id": from}}
}

func (w *tgWorld) shares(from int, phone string) answer {
	w.t.Helper()
	return w.says(from, ownContact(from, phone))
}

// work runs the bot's jobs queued since the last time, each once; the error
// of the last one.
func (w *tgWorld) work() (err error) {
	w.t.Helper()
	rows, qerr := w.pool.Query(context.Background(), `SELECT id, args::text FROM river.river_job WHERE kind = 'telegram_sign_in_message' ORDER BY id`)
	if qerr != nil {
		w.t.Fatal(qerr)
	}
	defer rows.Close()
	type job struct {
		id   int64
		args string
	}
	var queued []job
	for rows.Next() {
		var j job
		if qerr := rows.Scan(&j.id, &j.args); qerr != nil {
			w.t.Fatal(qerr)
		}
		queued = append(queued, j)
	}
	for _, j := range queued {
		if !w.worked[j.id] {
			w.worked[j.id] = true
			err = w.send(j.args)
		}
	}
	return err
}

// send runs one job.
func (w *tgWorld) send(args string) error {
	w.t.Helper()
	var a struct {
		AttemptID string        `json:"attemptId"`
		Step      telegram.Step `json:"step"`
	}
	if err := json.Unmarshal([]byte(args), &a); err != nil {
		w.t.Fatal(err)
	}
	return w.messenger.SendSignIn(context.Background(), a.AttemptID, a.Step)
}

// messages are the ones the bot sent to a Telegram account by its jobs.
func (w *tgWorld) messages(to int) []map[string]any {
	w.t.Helper()
	if err := w.work(); err != nil {
		w.t.Fatal(err)
	}
	w.fake.mu.Lock()
	defer w.fake.mu.Unlock()
	var out []map[string]any
	for _, m := range w.fake.sent {
		if m["chat_id"] == float64(to) {
			out = append(out, m)
		}
	}
	return out
}

// code is the code of the bot's last message to a Telegram account.
func (w *tgWorld) code(to int) string {
	w.t.Helper()
	all := w.messages(to)
	if len(all) > 0 {
		if code := sixDigits.FindString(all[len(all)-1]["text"].(string)); code != "" {
			return code
		}
	}
	w.t.Fatalf("no code was sent to %d: %v", to, all)
	return ""
}

// codeFor starts an attempt and goes with it up to its code: a Telegram
// account not linked shares phone.
func (w *tgWorld) codeFor(from int, phone string) (tgAttempt, string) {
	w.t.Helper()
	at := w.start()
	w.silent(w.opens(from, at))
	if phone != "" {
		w.silent(w.shares(from, phone))
	}
	return at, w.code(from)
}

// linkedTo is whom a Telegram account signs in, "" for nobody.
func (w *tgWorld) linkedTo(tg int) string {
	w.t.Helper()
	return query[string](w.api, `SELECT coalesce((SELECT "userId" FROM "TelegramAccount" WHERE "telegramId" = $1), '')`, tg)
}

func (w *tgWorld) attempts() int {
	w.t.Helper()
	return query[int](w.api, `SELECT count(*)::int FROM "TelegramSignIn"`)
}

func (w *tgWorld) families() int {
	w.t.Helper()
	return query[int](w.api, `SELECT count(*)::int FROM "SessionFamily"`)
}

func (w *tgWorld) users() int {
	w.t.Helper()
	return query[int](w.api, `SELECT count(*)::int FROM "User"`)
}

// provenFor goes up to the SMS proof of a number that has an account.
func (w *tgWorld) provenFor(from int, phone string) (tgAttempt, string) {
	w.t.Helper()
	at, code := w.codeFor(from, phone)
	w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)
	w.is(w.post(tgSMSCode, at.with("")), http.StatusOK, "")
	return at, w.sms.lastCode(w.t, phone)
}

func idOf(got answer) string { return got.text("user", "id") }

func TestANewNumberSignsInThroughTheBot(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	got := w.post(tgStart, map[string]any{"language": "uz"})
	w.is(got, http.StatusOK, "")
	at := tgAttempt{got.text("attemptId"), got.text("secret")}
	if !regexp.MustCompile(`^in_[A-Za-z0-9_-]{43}$`).MatchString(at.id) || len(at.secret) != 43 || strings.Contains(at.id, at.secret) ||
		got.text("url") != "https://t.me/Lookly_Test_bot?start="+at.id || got.body["expiresInSeconds"] != float64(900) {
		t.Fatalf("the start: %s", got.raw)
	}

	// The bot asks for the number with Telegram's own button.
	w.silent(w.opens(700, at))
	asked := w.messages(700)
	if len(asked) != 1 || asked[0]["text"] != tgAsk || jsonOf(t, asked[0]["reply_markup"]) != tgKeyboard {
		t.Fatalf("the question: %v", asked)
	}
	// Telegram gives a number without its plus.
	w.silent(w.shares(700, "998901234567"))
	sent := w.messages(700)
	if len(sent) != 2 {
		t.Fatalf("%d messages", len(sent))
	}
	code := sixDigits.FindString(sent[1]["text"].(string))
	want := "Bu kodni hech kimga aytmang. Uni faqat Lookly ilovasining o‘ziga yozing: Lookly xodimlari kodni hech qachon so‘ramaydi.\n\nKirish kodingiz: " + code +
		"\n\nKod 5 daqiqa amal qiladi. Uni siz so‘ramagan bo‘lsangiz, bu xabarga e’tibor bermang."
	if sent[1]["text"] != want || jsonOf(t, sent[1]["reply_markup"]) != fmt.Sprintf(tgCopy, code, "Kodni nusxalash") {
		t.Errorf("the code's message: %v", sent[1])
	}

	users := w.users()
	in := w.post(tgVerify, at.with(code))
	w.is(in, http.StatusCreated, "")
	id := idOf(in)
	if userOf(in)["phone"] != testPhone || userOf(in)["email"] != nil || in.text("accessToken") == "" || in.text("refreshToken") == "" || w.users() != users+1 {
		t.Errorf("the new account: %s", in.raw)
	}
	if n := query[int](w.api, `SELECT count(*)::int FROM "User" u JOIN "UserProfile" p ON p."userId" = u.id JOIN "UserPreferences" s ON s."userId" = u.id
		WHERE u.id = $1 AND u."passwordHash" IS NULL AND u.email IS NULL AND s.language = 'uz'`, id); n != 1 {
		t.Error("the account's rows")
	}
	if w.linkedTo(700) != id {
		t.Errorf("the Telegram account is linked to %q", w.linkedTo(700))
	}
	// The consent step with the birth date comes first, as after an SMS.
	bearer := in.text("accessToken")
	if me := w.me(call{bearer: bearer}); me.body["consentRequired"] != true || me.body["ageStatus"] != "missing" {
		t.Errorf("me: %s", me.raw)
	}
	w.is(w.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: bearer}), http.StatusForbidden, apierr.ConsentRequired)
	child := time.Now().AddDate(-17, 0, 0).Format(time.DateOnly)
	w.is(w.do(call{path: "/api/v1/legal/consent", mobile: true, bearer: bearer, body: map[string]any{
		"acceptedLegalVersion": currentConsent["acceptedLegalVersion"], "ageConfirmed": true, "birthDate": child}}), http.StatusBadRequest, apierr.ValidationError)
	w.consented(mobileSession{accessToken: bearer})
	w.is(w.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: bearer}), http.StatusOK, "")

	// It is over: nothing of it is left, and the code works once.
	if w.attempts() != 0 {
		t.Error("the attempt is still there")
	}
	w.is(w.post(tgVerify, at.with(code)), http.StatusBadRequest, tgOver)
	w.refused(w.opens(700, at), tgLinkOver, tgNoButtons)

	// The next time nothing is asked: the code comes at once. In the web's
	// mode the session is in cookies.
	at, next := w.codeFor(700, "")
	if next == code {
		t.Error("two attempts have one code")
	}
	web := w.do(call{path: tgVerify, body: at.with(next)})
	w.is(web, http.StatusOK, "")
	if idOf(web) != id || web.cookies["atlas_at"] == nil || web.body["accessToken"] != nil {
		t.Errorf("signed in again: %s", web.raw)
	}
	if w.sms.count() != 0 {
		t.Error("an SMS was sent")
	}
}

// The code can be copied with a tap: Telegram counts in UTF-16 units.
func TestTheBotWritesInTheLanguageOfTheApp(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	for i, c := range []struct{ lang, ask, button, warning, code, ignore, copy string }{
		{"uz", "Lookly ilovasiga kirish uchun", "Raqamni ulashish", "Bu kodni hech kimga aytmang.", "Kirish kodingiz: ", "Uni siz so‘ramagan bo‘lsangiz, bu xabarga e’tibor bermang.", "Kodni nusxalash"},
		{"en", "To sign in to the Lookly app", "Share my number", "Never tell anyone this code.", "Your sign-in code: ", "If you did not ask for this, ignore this message.", "Copy the code"},
		{"ru", "Чтобы войти в приложение Lookly", "Поделиться номером", "Никому не сообщайте этот код.", "Ваш код для входа: ", "Если вы его не запрашивали, не обращайте внимания на это сообщение.", "Скопировать код"},
	} {
		tg := 710 + i
		at := w.startIn(c.lang)
		w.silent(w.opens(tg, at))
		w.messages(tg)
		w.silent(w.shares(tg, fmt.Sprintf("+99890123450%d", i)))
		m := w.messages(tg)
		text := m[1]["text"].(string)
		code := sixDigits.FindString(text)
		if !strings.HasPrefix(m[0]["text"].(string), c.ask) || !strings.Contains(jsonOf(t, m[0]["reply_markup"]), c.button) ||
			!strings.HasPrefix(text, c.warning) || !strings.Contains(text, c.code+code) || !strings.HasSuffix(text, c.ignore) {
			t.Errorf("%s: %q, %q", c.lang, m[0]["text"], text)
		}
		entity := m[1]["entities"].([]any)[0].(map[string]any)
		units := utf16.Encode([]rune(text))
		from := int(entity["offset"].(float64))
		if entity["type"] != "code" || string(utf16.Decode(units[from:from+int(entity["length"].(float64))])) != code {
			t.Errorf("%s: the part to copy: %v", c.lang, entity)
		}
		if got := jsonOf(t, m[1]["reply_markup"]); got != fmt.Sprintf(tgCopy, code, c.copy) {
			t.Errorf("%s: the button under the code: %s", c.lang, got)
		}
		in := w.post(tgVerify, at.with(code))
		w.is(in, http.StatusCreated, "")
		if got := query[string](w.api, `SELECT language FROM "UserPreferences" WHERE "userId" = $1`, idOf(in)); got != c.lang {
			t.Errorf("the account's language is %s, want %s", got, c.lang)
		}
	}
}

// A number that has an account needs the SMS proof, once; then the Telegram
// account signs in alone, in place of the account's earlier one.
func TestAKnownNumberIsProvenBySMSOnce(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	id := idOf(w.phoneSignIn(w.sms, testPhone))
	w.afterResend()
	at, code := w.codeFor(720, testPhone)
	families := w.families()
	for range 6 { // asked again by an app that lost the answer: no try is used
		w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)
	}
	if w.families() != families || w.linkedTo(720) != "" {
		t.Fatal("the bot's code alone signed in or linked")
	}
	sent := w.post(tgSMSCode, at.with(""))
	w.is(sent, http.StatusOK, "")
	if sent.text("phone") != testPhone || sent.body["expiresInSeconds"] != float64(300) || sent.body["resendAfterSeconds"] != float64(60) {
		t.Errorf("the SMS: %s", sent.raw)
	}
	proof := w.sms.lastCode(t, testPhone)
	// The bot's code is not the SMS's, nor the reverse; and an SMS sign-in
	// does not take it: it counts with the attempt only.
	w.is(w.post(tgSMSVerify, at.with(wrongCode(proof))), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	w.is(w.verifyCode(testPhone, proof, true), http.StatusBadRequest, apierr.PhoneCodeExpired)
	in := w.post(tgSMSVerify, at.with(proof))
	w.is(in, http.StatusOK, "")
	if idOf(in) != id || w.linkedTo(720) != id || w.attempts() != 0 {
		t.Errorf("signed in: %s, linked to %q, %d attempts", in.raw, w.linkedTo(720), w.attempts())
	}
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusBadRequest, tgOver)

	at, code = w.codeFor(720, "")
	if got := w.post(tgVerify, at.with(code)); got.status != http.StatusOK || idOf(got) != id {
		t.Errorf("the next time: %d %s", got.status, got.raw)
	}

	// The owner's new Telegram account takes the earlier one's place, which
	// is a stranger's from then on.
	w.afterResend()
	at, proof = w.provenFor(721, testPhone)
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusOK, "")
	if w.linkedTo(721) != id || w.linkedTo(720) != "" {
		t.Errorf("linked: 720 to %q, 721 to %q", w.linkedTo(720), w.linkedTo(721))
	}
	w.silent(w.opens(720, w.start()))
	if m := w.messages(720); m[len(m)-1]["text"] != tgAsk {
		t.Errorf("the earlier Telegram account is not asked for its number: %v", m[len(m)-1])
	}
}

// While SMS is off a known number is sent to the other ways, never around.
func TestAKnownNumberWithoutSMSIsRefused(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	w.phoneSignIn(w.sms, testPhone)
	at, code := w.codeFor(730, testPhone)
	w.switchSMS(false)
	families := w.families()
	got := w.post(tgVerify, at.with(code))
	w.is(got, http.StatusConflict, apierr.TelegramNotLinked)
	w.is(w.post(tgSMSCode, at.with("")), http.StatusServiceUnavailable, apierr.FeatureDisabled)
	w.is(w.post(tgSMSVerify, at.with("123456")), http.StatusServiceUnavailable, apierr.FeatureDisabled)
	if w.families() != families || w.linkedTo(730) != "" {
		t.Error("a way around the proof")
	}
	// A new number needs no SMS.
	at, code = w.codeFor(731, "+998901112233")
	w.is(w.post(tgVerify, at.with(code)), http.StatusCreated, "")
}

// Whatever is not the sender's own Uzbek number, shared with the button, is
// refused, and the attempt waits on.
func TestOnlyTheSendersOwnContactCounts(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	at := w.start()
	w.silent(w.opens(740, at))
	w.messages(740)
	own := ownContact(740, testPhone)
	with := func(extra map[string]any) map[string]any {
		m := maps.Clone(own)
		maps.Copy(m, extra)
		return m
	}
	for name, c := range map[string]struct {
		message        map[string]any
		text, keyboard string
	}{
		"somebody else's contact":         {ownContact(741, testPhone), tgPress, tgKeyboard},
		"a contact without a user":        {map[string]any{"contact": map[string]any{"phone_number": testPhone, "first_name": "x"}}, tgPress, tgKeyboard},
		"a forwarded contact":             {with(map[string]any{"forward_origin": map[string]any{"type": "user", "date": 1798506000}}), tgPress, tgKeyboard},
		"one forwarded from a hidden one": {with(map[string]any{"forward_date": 1798506000}), tgPress, tgKeyboard},
		"one sent through another bot":    {with(map[string]any{"via_bot": map[string]any{"id": 9, "is_bot": true}}), tgPress, tgKeyboard},
		"a number typed by hand":          {map[string]any{"text": testPhone}, tgPress, tgKeyboard},
		"a Kazakh number":                 {ownContact(740, "+77011234567"), tgForeign, tgNoButtons},
		"nine digits":                     {ownContact(740, "901234567"), tgForeign, tgNoButtons},
		"a longer number":                 {ownContact(740, "9989012345678"), tgForeign, tgNoButtons},
	} {
		w.exec(`DELETE FROM "RateLimitBucket"`)
		got := w.says(740, c.message)
		w.refused(got, c.text, c.keyboard)
		if t.Failed() {
			t.Fatalf("(%s)", name)
		}
	}
	if n := len(w.messages(740)); n != 1 {
		t.Fatalf("%d messages were sent", n)
	}
	w.is(w.post(tgVerify, at.with("123456")), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	// The refusals left the attempt as it was.
	w.silent(w.says(740, own))
	w.is(w.post(tgVerify, at.with(w.code(740))), http.StatusCreated, "")

	// A contact nobody asked for, and a message that is no answer to one.
	w.refused(w.says(742, ownContact(742, testPhone)), tgLinkOver, tgNoButtons)
	if got := w.says(742, map[string]any{"text": testPhone}); !strings.HasPrefix(got.text("text"), "Assalomu alaykum!") {
		t.Errorf("a message out of nowhere: %s", got.raw)
	}
}

// In a group the bot neither opens a link nor takes a contact.
func TestAGroupChatIsNoPlaceToSignIn(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	at := w.start()
	group := map[string]any{"id": -100200, "type": "supergroup"}
	w.silent(w.says(750, map[string]any{"text": "/start " + at.id, "chat": group}))
	if w.messages(750) != nil || query[int](w.api, `SELECT count("telegramId")::int FROM "TelegramSignIn"`) != 0 {
		t.Fatal("the link was opened in a group")
	}
	w.silent(w.opens(750, at))
	contact := ownContact(750, testPhone)
	contact["chat"] = group
	w.silent(w.says(750, contact))
	if n := len(w.messages(750)); n != 1 {
		t.Errorf("%d messages after a contact in a group", n)
	}
}

// A stolen link: the thief who opens it first gets a code, which without the
// app's secret opens nothing; the owner's app is not signed in to the
// thief's account unless its user types the thief's code, and the owner is
// told that the link is over.
func TestAStolenLinkSignsNobodyIn(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{trustProxy: true})
	at := w.start()
	w.silent(w.opens(761, at)) // the thief
	w.silent(w.shares(761, "+998909999999"))
	code := w.code(761)
	w.refused(w.opens(760, at), tgLinkOver, tgNoButtons)
	w.refused(w.shares(760, testPhone), tgLinkOver, tgNoButtons)
	users := w.users()

	// The right code with a wrong secret, however often: the attempt keeps
	// its tries, and the client uses up its own.
	thief := func(body map[string]any, path string) answer {
		return w.do(call{path: path, mobile: true, body: body, headers: map[string]string{"X-Forwarded-For": "203.0.113.7"}})
	}
	other := w.start()
	for i := range accounts.TelegramUnknownPerAddress.Limit {
		secret := []string{strings.Repeat("A", 43), other.secret, at.id, at.secret[:42], at.secret + "A"}[i%5]
		w.is(thief(tgAttempt{at.id, secret}.with(code), []string{tgVerify, tgSMSVerify, tgSMSCode}[i%3]), http.StatusBadRequest, tgOver)
	}
	w.is(thief(tgAttempt{at.id, other.secret}.with(code), tgVerify), http.StatusTooManyRequests, apierr.RateLimited)
	if n := query[int](w.api, `SELECT attempts FROM "TelegramSignIn" WHERE "telegramId" = 761`); n != 0 {
		t.Errorf("a stolen link used %d tries", n)
	}
	// Neither is there an answer that tells an attempt there is from one
	// there is not.
	real := w.post(tgVerify, tgAttempt{at.id, other.secret}.with(code))
	none := w.post(tgVerify, tgAttempt{"in_" + strings.Repeat("B", 43), other.secret}.with(code))
	if unnamed(real) != unnamed(none) {
		t.Errorf("told apart: %s, %s", real.raw, none.raw)
	}
	if w.users() != users {
		t.Error("an account was made")
	}
}

// The code of an earlier attempt opens nothing, and the earlier attempt is
// over once another is opened.
func TestACodeCountsWithItsOwnAttemptOnly(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	first, code := w.codeFor(770, testPhone)
	second := w.start()
	w.silent(w.opens(770, second))
	w.silent(w.shares(770, testPhone))
	next := w.code(770)
	w.is(w.post(tgVerify, first.with(code)), http.StatusBadRequest, tgOver)
	w.is(w.post(tgVerify, second.with(code)), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	w.is(w.post(tgVerify, tgAttempt{second.id, first.secret}.with(next)), http.StatusBadRequest, tgOver)
	w.is(w.post(tgVerify, tgAttempt{first.id, second.secret}.with(next)), http.StatusBadRequest, tgOver)
	w.is(w.post(tgVerify, second.with(next)), http.StatusCreated, "")
}

// The code counts from when the bot sends it: before, not even the right
// digits do.
func TestNoCodeCountsBeforeTheBotSentIt(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	at := w.start()
	code := telegram.NewSignInKey([]byte("http-test-secret-http-test-secret-http")).Code(query[string](w.api, `SELECT id FROM "TelegramSignIn"`))
	w.is(w.post(tgVerify, at.with(code)), http.StatusBadRequest, apierr.PhoneCodeInvalid) // not opened
	w.silent(w.opens(775, at))
	w.is(w.post(tgVerify, at.with(code)), http.StatusBadRequest, apierr.PhoneCodeInvalid) // no number
	w.silent(w.shares(775, testPhone))
	if sent := w.code(775); sent != code {
		t.Fatalf("the bot sent %s, not %s", sent, code)
	}
	w.is(w.post(tgVerify, at.with(code)), http.StatusCreated, "")
}

func TestFiveWrongCodesEndTheAttempt(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	at, code := w.codeFor(780, testPhone)
	for left := 4; left > 0; left-- {
		got := w.post(tgVerify, at.with(wrongCode(code)))
		w.is(got, http.StatusBadRequest, apierr.PhoneCodeInvalid)
		if want := fmt.Sprintf("Kod noto‘g‘ri. Yana %d marta urinib ko‘rishingiz mumkin.", left); got.body["error"] != want {
			t.Errorf("%q, want %q", got.body["error"], want)
		}
	}
	w.is(w.post(tgVerify, at.with(wrongCode(code))), http.StatusBadRequest, tgOver)
	w.is(w.post(tgVerify, at.with(code)), http.StatusBadRequest, tgOver)
	if w.attempts() != 0 || w.linkedTo(780) != "" {
		t.Error("the attempt is still there")
	}

	// The SMS proof has five tries of its own; after them a new SMS goes on.
	w.phoneSignIn(w.sms, secondTestNumber)
	w.afterResend()
	at, proof := w.provenFor(781, secondTestNumber)
	for range 4 {
		w.is(w.post(tgSMSVerify, at.with(wrongCode(proof))), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	}
	got := w.post(tgSMSVerify, at.with(wrongCode(proof)))
	w.is(got, http.StatusBadRequest, apierr.PhoneCodeExpired)
	if got.body["error"] != msgFiveWrong {
		t.Errorf("the fifth: %q", got.body["error"])
	}
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusBadRequest, apierr.PhoneCodeExpired)
	w.afterResend()
	w.is(w.post(tgSMSCode, at.with("")), http.StatusOK, "")
	w.is(w.post(tgSMSVerify, at.with(w.sms.lastCode(t, secondTestNumber))), http.StatusOK, "")
}

// The right code sent twice at once makes one account and one session.
func TestTwoRightCodesAtOnceMakeOneSession(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	race := func(path string, at tgAttempt, code string, success int) {
		t.Helper()
		users, families := w.users(), w.families()
		var wg sync.WaitGroup
		got := make([]answer, 6)
		for i := range got {
			wg.Go(func() { got[i] = w.post(path, at.with(code)) })
		}
		wg.Wait()
		var signedIn int
		for _, g := range got {
			switch {
			case g.status == success:
				signedIn++
			case g.status != http.StatusBadRequest || g.body["code"] != string(tgOver):
				t.Errorf("%s: %d %s", path, g.status, g.raw)
			}
		}
		if signedIn != 1 || w.families() != families+1 || w.users() != users+map[int]int{http.StatusCreated: 1}[success] {
			t.Errorf("%s: %d signed in, %d new families, %d new users", path, signedIn, w.families()-families, w.users()-users)
		}
	}
	at, code := w.codeFor(790, testPhone)
	race(tgVerify, at, code, http.StatusCreated)
	at, code = w.codeFor(790, "")
	race(tgVerify, at, code, http.StatusOK)
	at, proof := w.provenFor(791, testPhone)
	race(tgSMSVerify, at, proof, http.StatusOK)
}

// Two Telegram accounts with one new number, typed at once: one account,
// and the other is asked for the proof.
func TestOneNumberFromTwoTelegramAccountsMakesOneAccount(t *testing.T) {
	t.Parallel()
	h := &queryHook{}
	w := newTGWorld(t, apiOptions{tracer: h})
	first, code := w.codeFor(800, testPhone)
	second, other := w.codeFor(801, testPhone)
	var winner answer
	h.once("CreatePhoneUser", func() { winner = w.post(tgVerify, second.with(other)) })
	got := w.post(tgVerify, first.with(code))
	h.ran(t)
	w.is(winner, http.StatusCreated, "")
	w.is(got, http.StatusConflict, apierr.TelegramProofRequired)
	if w.linkedTo(801) != idOf(winner) || w.linkedTo(800) != "" {
		t.Errorf("linked: %q, %q", w.linkedTo(800), w.linkedTo(801))
	}
}

// What changed between the bot's code and its verification decides.
func TestTheNumberChangesHandsBeforeTheCode(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	owner := w.phoneSignIn(w.sms, testPhone)
	id := idOf(owner)

	// The number's account has another number now: the shared one is new.
	at, code := w.codeFor(810, testPhone)
	w.exec(`UPDATE "User" SET phone = '+998905555555' WHERE id = $1`, id)
	in := w.post(tgVerify, at.with(code))
	w.is(in, http.StatusCreated, "")
	if idOf(in) == id || userOf(in)["phone"] != testPhone {
		t.Errorf("the account: %s", in.raw)
	}

	// A new number got an account of somebody else's: the proof is asked.
	at, code = w.codeFor(811, "+998906666666")
	w.exec(`UPDATE "User" SET phone = '+998906666666' WHERE id = $1`, id)
	families := w.families()
	w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)
	if w.families() != families || w.linkedTo(811) != "" {
		t.Error("signed in to the account that took the number")
	}

	// A linked Telegram account whose link went: it shared no number, so
	// there is nothing to go on with.
	at, code = w.codeFor(810, "")
	w.exec(`DELETE FROM "TelegramAccount" WHERE "telegramId" = 810`)
	w.is(w.post(tgVerify, at.with(code)), http.StatusBadRequest, tgOver)
	if w.families() != families {
		t.Error("signed in without the link")
	}
}

// And between the SMS code and its verification.
func TestTheNumberChangesHandsBeforeTheSMSProof(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	id := idOf(w.phoneSignIn(w.sms, testPhone))
	other := idOf(w.phoneSignIn(w.sms, secondTestNumber))

	// The number is the other account's now: whoever has the SIM card is
	// that account's owner.
	w.afterResend()
	at, proof := w.provenFor(820, testPhone)
	w.exec(`UPDATE "User" SET phone = '+998905555555' WHERE id = $1`, id)
	w.exec(`UPDATE "User" SET phone = $2 WHERE id = $1`, other, testPhone)
	in := w.post(tgSMSVerify, at.with(proof))
	w.is(in, http.StatusOK, "")
	if idOf(in) != other || w.linkedTo(820) != other {
		t.Errorf("signed in to %s, linked to %q, want %s", idOf(in), w.linkedTo(820), other)
	}

	// Nobody's now: a new account.
	w.afterResend()
	at, proof = w.provenFor(821, testPhone)
	w.exec(`UPDATE "User" SET phone = NULL, email = 'x@example.com' WHERE id = $1`, other)
	in = w.post(tgSMSVerify, at.with(proof))
	w.is(in, http.StatusCreated, "")
	if fresh := idOf(in); fresh == id || fresh == other || w.linkedTo(821) != fresh || w.linkedTo(820) != other {
		t.Errorf("the new account: %s", in.raw)
	}

	// The Telegram account is another user's meanwhile: it stays theirs.
	w.afterResend()
	at, proof = w.provenFor(822, testPhone)
	w.exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (822, $1)`, id)
	families := w.families()
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusBadRequest, tgOver)
	if w.linkedTo(822) != id || w.linkedTo(821) == "" || w.families() != families || w.attempts() != 0 {
		t.Errorf("linked: 822 to %q, 821 to %q; %d attempts", w.linkedTo(822), w.linkedTo(821), w.attempts())
	}
	// Before the bot's code, it signs in to that user: whose it is now.
	w.exec(`DELETE FROM "TelegramAccount" WHERE "telegramId" = 822`)
	at, code := w.codeFor(822, testPhone)
	w.exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (822, $1)`, id)
	if got := w.post(tgVerify, at.with(code)); got.status != http.StatusOK || idOf(got) != id {
		t.Errorf("linked meanwhile: %d %s", got.status, got.raw)
	}
}

func TestABlockedOrDeletedUserDoesNotComeInThroughTheBot(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	owner := w.phoneSignIn(w.sms, testPhone)
	id := idOf(owner)
	block := func(on bool) {
		w.exec(`UPDATE "User" SET "blockedAt" = CASE WHEN $2 THEN atlas_now() END, "blockedReason" = CASE WHEN $2 THEN 'spam' END WHERE id = $1`, id, on)
	}
	families := func() int {
		return query[int](w.api, `SELECT count(*)::int FROM "SessionFamily" WHERE "userId" = $1`, id)
	}
	before := families()

	// Blocked: nobody learns it before the last proof.
	w.afterResend()
	at, proof := w.provenFor(830, testPhone)
	block(true)
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusForbidden, apierr.AccountBlocked)
	if w.linkedTo(830) != "" || families() != before || w.attempts() != 0 {
		t.Error("a blocked account was linked or signed in to")
	}
	at, code := w.codeFor(830, testPhone)
	w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)

	// Linked, then blocked: the link stays, and nobody comes in.
	block(false)
	w.afterResend()
	at, proof = w.provenFor(830, testPhone)
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusOK, "")
	before = families()
	at, code = w.codeFor(830, "")
	block(true)
	w.is(w.post(tgVerify, at.with(code)), http.StatusForbidden, apierr.AccountBlocked)
	w.is(w.post(tgVerify, at.with(code)), http.StatusBadRequest, tgOver) // the code is used up
	if w.linkedTo(830) != id || families() != before {
		t.Error("blocked: the link or the sessions changed")
	}

	// Deleted between the code and its verification: the link goes with the
	// account.
	block(false)
	at, code = w.codeFor(830, "")
	w.exec(`DELETE FROM "User" WHERE id = $1`, id)
	w.is(w.post(tgVerify, at.with(code)), http.StatusBadRequest, tgOver)
	if w.linkedTo(830) != "" {
		t.Error("the link outlived the account")
	}
}

// The account changes in the very moment of the sign-in: what was decided
// before is decided again.
func TestAnAccountThatChangesDuringTheSignIn(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		sms    bool   // at the SMS proof
		query  string // right before it
		change string
		status int
		code   apierr.Code
	}{
		"blocked, linked":                         {false, "ShareTelegramUser", `UPDATE "User" SET "blockedAt" = atlas_now(), "blockedReason" = 'spam' WHERE id = $1`, http.StatusForbidden, apierr.AccountBlocked},
		"deleted, linked":                         {false, "ShareTelegramUser", `DELETE FROM "User" WHERE id = $1`, http.StatusBadRequest, tgOver},
		"unlinked":                                {false, "ShareTelegramUser", `DELETE FROM "TelegramAccount" WHERE "userId" = $1`, http.StatusBadRequest, tgOver},
		"blocked, at the SMS proof":               {true, "LockNumberUser", `UPDATE "User" SET "blockedAt" = atlas_now(), "blockedReason" = 'spam' WHERE id = $1`, http.StatusForbidden, apierr.AccountBlocked},
		"deleted, at the SMS proof":               {true, "LockSessionFamiliesOfUser", `DELETE FROM "User" WHERE id = $1`, http.StatusCreated, ""},
		"another number":                          {true, "LockNumberUser", `UPDATE "User" SET phone = '+998905555555' WHERE id = $1`, http.StatusCreated, ""},
		"the Telegram account linked to the user": {true, "UnlinkTelegram", `INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (841, (SELECT id FROM "User" WHERE id <> $1))`, http.StatusBadRequest, tgOver},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			h := &queryHook{}
			w := newTGWorld(t, apiOptions{tracer: h})
			at, code := w.codeFor(840, testPhone)
			in := w.post(tgVerify, at.with(code))
			w.is(in, http.StatusCreated, "")
			id := idOf(in)
			w.is(w.askCode(secondTestNumber), http.StatusOK, "")
			w.is(w.verifyCode(secondTestNumber, w.sms.lastCode(t, secondTestNumber), true), http.StatusCreated, "")
			path := tgVerify
			if c.sms {
				at, code = w.provenFor(841, testPhone)
				path = tgSMSVerify
			} else {
				at, code = w.codeFor(840, "")
			}
			families := w.families()
			h.once(c.query, func() { w.exec(c.change, id) })
			got := w.post(path, at.with(code))
			h.ran(t)
			w.is(got, c.status, c.code)
			if c.status == http.StatusCreated {
				if idOf(got) == id || w.linkedTo(841) != idOf(got) {
					t.Errorf("the account: %s", got.raw)
				}
			} else if n := w.families(); n > families {
				t.Error("a session was made")
			}
		})
	}
}

// The message was sent and Telegram's answer lost: the job runs again and
// says the same.
func TestAMessageSentTwiceHoldsOneCode(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	at := w.start()
	w.silent(w.opens(850, at))
	w.messages(850)
	w.silent(w.shares(850, testPhone))
	w.fake.set(func() { w.fake.lose = "sendMessage" })
	if err := w.work(); !errors.Is(err, telegram.ErrUnavailable) || telegram.Final(err) {
		t.Fatalf("a lost answer: %v", err)
	}
	w.fake.set(func() { w.fake.lose = "" })
	jobs := w.queued("telegram_sign_in_message")
	if err := w.send(jobs[len(jobs)-1]); err != nil {
		t.Fatal(err)
	}
	m := w.messages(850)
	if len(m) != 3 || jsonOf(t, m[1]) != jsonOf(t, m[2]) {
		t.Fatalf("the two messages: %v", m)
	}
	w.is(w.post(tgVerify, at.with(w.code(850))), http.StatusCreated, "")
	// Once more, late: the attempt is over, and nothing is said.
	for _, j := range jobs {
		if err := w.send(j); err != nil {
			t.Fatal(err)
		}
	}
	if n := len(w.messages(850)); n != 3 {
		t.Errorf("%d messages", n)
	}

	// An update sent again by Telegram brings no second code, nor a second
	// question.
	at = w.start()
	w.silent(w.opens(851, at))
	w.update--
	w.silent(w.opens(851, at))
	w.messages(851)
	w.silent(w.shares(851, secondTestNumber))
	w.update--
	w.silent(w.shares(851, secondTestNumber))
	if n := len(w.messages(851)); n != 2 {
		t.Errorf("%d messages after repeats", n)
	}
	// The link pressed again says that the code was sent; before, it asks
	// again.
	if got := w.opens(851, at); !strings.HasPrefix(got.text("text"), "Kod yuborilgan: ") {
		t.Errorf("the link again: %s", got.raw)
	}
	// So does the number shared again, whatever contact it is, while the
	// code is on its way, waits to be typed, or waits for the SMS proof.
	const codeSent = "Kod yuborilgan: yuqoridagi xabarga qarang va uni Lookly ilovasiga yozing. Kod kelmagan yoki eskirgan bo‘lsa, kirishni ilovada qaytadan boshlang."
	w.phoneSignIn(w.sms, "+998901112233")
	at = w.startIn("ru")
	w.silent(w.opens(853, at))
	w.silent(w.shares(853, "+998901112233"))
	w.refused(w.shares(853, "+998901112233"), "Код отправлен: посмотрите сообщение выше и введите его в приложении Lookly. Если код не пришёл или устарел, начните вход в приложении заново.", tgNoButtons)
	at, code := w.codeFor(854, "+998901112233")
	w.refused(w.shares(854, "+998901112233"), codeSent, tgNoButtons)
	w.refused(w.says(854, ownContact(999, "+998901112233")), codeSent, tgNoButtons)
	w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)
	w.refused(w.shares(854, "+998901112233"), codeSent, tgNoButtons)
	w.exec(`UPDATE "TelegramSignIn" SET "provenUntil" = atlas_now() WHERE "telegramId" = 854`)
	w.refused(w.shares(854, "+998901112233"), tgLinkOver, tgNoButtons)
	at = w.start()
	w.silent(w.opens(852, at))
	w.refused(w.opens(852, at), tgAsk, tgKeyboard)
	if n := len(w.messages(851)); n != 2 {
		t.Errorf("%d messages after the link was pressed again", n)
	}
}

// Telegram asks to wait before it takes more messages: the job is told for
// how long, and gives up when the attempt would be over by then.
func TestAMessageWaitsAsLongAsTelegramAsks(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	clock := startClock(t, w.api, time.Now().Add(2*time.Minute))
	wait := func(seconds int) {
		w.fake.set(func() {
			w.fake.fail["sendMessage"] = fmt.Sprintf(`{"ok":false,"error_code":429,"description":"Too Many Requests: retry after %d","parameters":{"retry_after":%d}}`, seconds, seconds)
		})
	}
	tries := func(what, job string, left int) {
		t.Helper()
		wait(left - 1)
		var later *telegram.LaterError
		if err := w.send(job); !errors.As(err, &later) || later.After != time.Duration(left-1)*time.Second || telegram.Final(err) || !errors.Is(err, telegram.ErrUnavailable) {
			t.Errorf("%s, told to wait less than it has: %v", what, err)
		}
		wait(left)
		if err := w.send(job); errors.As(err, &later) || !telegram.Final(err) {
			t.Errorf("%s, told to wait for as long as it has: %v", what, err)
		}
	}
	last := func() string { all := w.queued("telegram_sign_in_message"); return all[len(all)-1] }

	at := w.start()
	clock.add(4 * time.Minute)
	w.silent(w.opens(855, at))
	tries("the question", last(), 6*60)
	w.silent(w.shares(855, testPhone))
	clock.add(time.Minute)
	tries("the code", last(), 4*60)

	// Without a time to wait it is an ordinary failure, tried again.
	w.fake.set(func() { w.fake.fail["sendMessage"] = `{"ok":false,"error_code":429,"description":"Too Many Requests"}` })
	var later *telegram.LaterError
	if err := w.send(last()); errors.As(err, &later) || telegram.Final(err) || !errors.Is(err, telegram.ErrUnavailable) {
		t.Errorf("no time to wait: %v", err)
	}
	w.fake.set(func() { delete(w.fake.fail, "sendMessage") })
	w.is(w.post(tgVerify, at.with(w.code(855))), http.StatusCreated, "")
}

// unnamed is an answer without the request's own number.
func unnamed(got answer) string {
	id, _ := got.body["requestId"].(string)
	if id == "" {
		return strconv.Itoa(got.status) + string(got.raw)
	}
	return strconv.Itoa(got.status) + strings.ReplaceAll(string(got.raw), id, "")
}

// Nothing before the code tells whether a number has an account, or that a
// Telegram account is linked: what the bot says and what the app gets are
// the same.
func TestNothingTellsAKnownNumberFromANewOne(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	w.phoneSignIn(w.sms, testPhone)
	var heard [2][]string
	for i, phone := range []string{testPhone, secondTestNumber} {
		tg := 860 + i
		var said []string
		hear := func(got answer) { said = append(said, unnamed(got)) }
		started := w.post(tgStart, map[string]any{"language": "uz"})
		at := tgAttempt{started.text("attemptId"), started.text("secret")}
		hear(w.opens(tg, at))
		hear(w.post(tgVerify, at.with("000001")))
		hear(w.shares(tg, phone))
		code := w.code(tg)
		hear(w.opens(tg, at))
		hear(w.shares(tg, phone))
		hear(w.post(tgVerify, at.with(wrongCode(code))))
		hear(w.post(tgSMSCode, at.with("")))
		hear(w.post(tgSMSVerify, at.with("123456")))
		hear(w.post(tgVerify, tgAttempt{at.id, strings.Repeat("A", 43)}.with(code)))
		for _, m := range w.messages(tg) {
			delete(m, "chat_id")
			said = append(said, strings.ReplaceAll(jsonOf(t, m), code, "CODE"))
		}
		hear(w.post(tgVerify, at.with(wrongCode(code))))
		hear(w.post(tgVerify, at.with(wrongCode(code))))
		hear(w.post(tgVerify, at.with(wrongCode(code))))
		for j := range said {
			said[j] = strings.ReplaceAll(said[j], strconv.Itoa(tg), "TG")
		}
		heard[i] = said
	}
	if !slices.Equal(heard[0], heard[1]) {
		t.Errorf("a known number: %q\na new one: %q", heard[0], heard[1])
	}
	if last := heard[0][len(heard[0])-1]; !strings.Contains(last, string(tgOver)) {
		t.Errorf("the last: %s", last) // the fifth wrong try: the comparison covers it
	}
}

// The times of an attempt, on the database's clock.
func TestAnAttemptRunsOut(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	w.phoneSignIn(w.sms, testPhone)
	clock := startClock(t, w.api, time.Now().Add(2*time.Minute))

	// Ten minutes to share the number.
	at := w.start()
	clock.add(10*time.Minute - time.Millisecond)
	w.silent(w.opens(870, at))
	clock.add(time.Millisecond)
	w.refused(w.shares(870, secondTestNumber), tgLinkOver, tgNoButtons)
	w.refused(w.opens(870, at), tgLinkOver, tgNoButtons)
	w.is(w.post(tgVerify, at.with("123456")), http.StatusBadRequest, tgOver)
	if m := w.messages(870); m != nil {
		t.Errorf("a late question: %v", m)
	}

	// Five for the code, from when it is made.
	at = w.start()
	clock.add(9 * time.Minute)
	w.silent(w.opens(871, at))
	w.silent(w.shares(871, secondTestNumber))
	code := w.code(871)
	clock.add(5*time.Minute - time.Millisecond)
	w.is(w.post(tgVerify, at.with(wrongCode(code))), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	clock.add(time.Millisecond)
	w.is(w.post(tgVerify, at.with(code)), http.StatusBadRequest, tgOver)
	jobs := w.queued("telegram_sign_in_message")
	sent := len(w.messages(871))
	if err := w.send(jobs[len(jobs)-1]); err != nil || len(w.messages(871)) != sent {
		t.Errorf("a code that ran out was sent: %v", err)
	}

	// Ten for the SMS proof, from the first right code; the SMS code ends
	// with it at the latest.
	at, code = w.codeFor(872, testPhone)
	clock.add(4 * time.Minute)
	w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)
	w.is(w.post(tgSMSCode, at.with("")), http.StatusOK, "")
	clock.add(5 * time.Minute)
	w.is(w.post(tgSMSVerify, at.with(w.sms.lastCode(t, testPhone))), http.StatusBadRequest, apierr.PhoneCodeExpired)
	clock.add(2 * time.Minute)
	w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired) // gives no more time
	last := w.post(tgSMSCode, at.with(""))
	w.is(last, http.StatusOK, "")
	if last.body["expiresInSeconds"] != float64(180) {
		t.Errorf("the last SMS code: %s", last.raw)
	}
	clock.add(3 * time.Minute)
	w.is(w.post(tgSMSVerify, at.with(w.sms.lastCode(t, testPhone))), http.StatusBadRequest, tgOver)
	w.is(w.post(tgSMSCode, at.with("")), http.StatusBadRequest, tgOver)
	w.is(w.post(tgVerify, at.with(code)), http.StatusBadRequest, tgOver)

	// The hourly cleanup removes what ran out, and nothing that waits.
	waiting, code := w.codeFor(873, "+998907777777")
	clock.add(4 * time.Minute)
	opened := w.start()
	report, err := maintenance.New(w.pool).Cleanup(context.Background())
	if err != nil || report.ExpiredTelegramSignIns != 3 || w.attempts() != 2 {
		t.Errorf("the cleanup: %d removed, %d left, %v", report.ExpiredTelegramSignIns, w.attempts(), err)
	}
	w.is(w.post(tgVerify, waiting.with(code)), http.StatusCreated, "")
	w.silent(w.opens(874, opened))
}

func TestTheSignInsThroughTheBotAreLimited(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{trustProxy: true})
	noon := time.Now().UTC().Truncate(24 * time.Hour).Add(31 * time.Hour) // 12:00 in Tashkent tomorrow
	clock := startClock(t, w.api, noon)
	from := func(addr string) answer {
		return w.do(call{path: tgStart, mobile: true, body: map[string]any{}, headers: map[string]string{"X-Forwarded-For": addr}})
	}
	for range 30 {
		w.is(from("203.0.113.1"), http.StatusOK, "")
	}
	got := from("203.0.113.1")
	w.is(got, http.StatusTooManyRequests, apierr.RateLimited)
	if got.header.Get("Retry-After") != "3600" {
		t.Errorf("Retry-After %s", got.header.Get("Retry-After"))
	}
	w.is(from("203.0.113.2"), http.StatusOK, "")

	// Ten codes a day for a Telegram account, whatever number it shares, and
	// for a number, whoever shares it. Each step is out of the chat's ten
	// minutes.
	share := func(tg int, phone string) answer {
		t.Helper()
		clock.add(11 * time.Minute)
		w.silent(w.opens(tg, w.start()))
		return w.shares(tg, phone)
	}
	number := func(i int) string { return fmt.Sprintf("+9989000000%02d", i) }
	for i := range 9 {
		w.silent(share(880, number(i)))
	}
	for i := range 9 {
		w.silent(share(890+i, "+998909090909"))
	}
	// What brought no code did not count.
	w.refused(w.shares(880, number(50)), tgLinkOver, tgNoButtons)
	w.refused(share(880, "+77011234567"), tgForeign, tgNoButtons)
	w.silent(share(880, number(9)))
	w.silent(share(899, "+998909090909"))
	// Both are used up. Refused for the one, the other is not counted.
	w.refused(share(880, number(20)), tgTooMany, tgNoButtons)
	w.refused(share(900, "+998909090909"), tgTooMany, tgNoButtons)
	w.refused(share(880, "+998909090909"), tgTooMany, tgNoButtons)
	for range 10 { // the account refused above has its ten still
		w.silent(share(900, number(20)))
		if t.Failed() {
			t.FailNow()
		}
	}
	// A linked account's codes count too, though it shares nothing.
	w.refused(share(900, number(21)), tgTooMany, tgNoButtons)
	// The day ends at midnight in Tashkent.
	clock.add(24 * time.Hour)
	w.silent(share(880, number(30)))
}

// The limit of a linked Telegram account, which is asked for no number: the
// links it opens count when they bring a code.
func TestTheCodesOfALinkedAccountAreLimited(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	clock := startClock(t, w.api, time.Now().UTC().Truncate(24*time.Hour).Add(31*time.Hour))
	at, code := w.codeFor(910, testPhone)
	w.is(w.post(tgVerify, at.with(code)), http.StatusCreated, "")
	for range 9 {
		clock.add(11 * time.Minute)
		at = w.start()
		w.silent(w.opens(910, at))
		// Opened again, or a link that is over: no code, no count.
		if got := w.opens(910, at); !strings.HasPrefix(got.text("text"), "Kod yuborilgan: ") {
			t.Fatalf("again: %s", got.raw)
		}
		w.refused(w.opens(910, tgAttempt{id: "in_" + strings.Repeat("C", 43)}), tgLinkOver, tgNoButtons)
	}
	clock.add(11 * time.Minute)
	at = w.start()
	w.refused(w.opens(910, at), tgTooMany, tgNoButtons)
	// The attempt was not opened: another day it could be.
	if n := query[int](w.api, `SELECT count(*)::int FROM "TelegramSignIn" WHERE "startHash" = $1 AND "telegramId" IS NULL`, telegram.HashSecret(at.id)); n != 1 {
		t.Error("a refused link was opened")
	}
}

// The wrong codes of a client are counted with those of the SMS sign-in, and
// only the wrong ones.
func TestTheWrongCodesOfAClientAreCountedTogether(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	adds := func(what string, want int, do func()) {
		t.Helper()
		before := w.counted()
		do()
		if n := w.counted() - before; n != want {
			t.Errorf("%s: %d counted, want %d", what, n, want)
		}
	}
	try := func(path string, at tgAttempt, code string, status int, is apierr.Code) func() {
		return func() { t.Helper(); w.is(w.post(path, at.with(code)), status, is) }
	}
	w.phoneSignIn(w.sms, testPhone)
	w.afterResend()
	at, code := w.codeFor(920, testPhone)
	adds("a wrong code", 1, try(tgVerify, at, wrongCode(code), http.StatusBadRequest, apierr.PhoneCodeInvalid))
	adds("a right one", 0, try(tgVerify, at, code, http.StatusConflict, apierr.TelegramProofRequired))
	adds("no SMS code yet", 0, try(tgSMSVerify, at, "123456", http.StatusBadRequest, apierr.PhoneCodeExpired))
	w.is(w.post(tgSMSCode, at.with("")), http.StatusOK, "")
	proof := w.sms.lastCode(t, testPhone)
	adds("a wrong SMS code", 1, try(tgSMSVerify, at, wrongCode(proof), http.StatusBadRequest, apierr.PhoneCodeInvalid))
	adds("the right one", 0, try(tgSMSVerify, at, proof, http.StatusOK, ""))
	// A code out of time is no guess; an attempt there is not is one.
	at, code = w.codeFor(920, "")
	w.exec(`UPDATE "TelegramSignIn" SET "codeExpiresAt" = atlas_now()`)
	adds("one out of time", 0, try(tgVerify, at, code, http.StatusBadRequest, tgOver))
	adds("an attempt there is not", 1, try(tgVerify, tgAttempt{at.secret, at.secret}, code, http.StatusBadRequest, tgOver))
	adds("a wrong secret", 1, try(tgSMSCode, tgAttempt{at.id, at.id}, "", http.StatusBadRequest, tgOver))
	// A wrong SMS code of an attempt is in one bucket with those of the SMS
	// sign-in.
	w.is(w.askCode(secondTestNumber), http.StatusOK, "")
	rows := query[int](w.api, `SELECT count(*)::int FROM "RateLimitBucket"`)
	adds("a wrong code of an SMS sign-in", 1, func() {
		w.is(w.verifyCode(secondTestNumber, wrongCode(w.sms.lastCode(t, secondTestNumber)), true), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	})
	if n := query[int](w.api, `SELECT count(*)::int FROM "RateLimitBucket"`); n != rows {
		t.Errorf("%d buckets, %d before: the SMS sign-in has its own", n, rows)
	}
}

// counted is what all the limits have counted.
func (w *tgWorld) counted() int {
	w.t.Helper()
	return query[int](w.api, `SELECT coalesce(sum(count), 0)::int FROM "RateLimitBucket"`)
}

// madeByTheBot is an account a Telegram account made for a number it keeps,
// past the consent step, with every other way in a person can add to it.
type madeByTheBot struct {
	mobileSession
	id, item, email string
}

func (w *tgWorld) madeByTheBot(tg int, phone string) madeByTheBot {
	w.t.Helper()
	at, code := w.codeFor(tg, phone)
	in := w.post(tgVerify, at.with(code))
	w.is(in, http.StatusCreated, "")
	m := madeByTheBot{id: idOf(in), email: fmt.Sprintf("tg%d@test.local", tg)}
	m.mobileSession = w.consented(mobileSession{accessToken: in.text("accessToken"), refreshToken: in.text("refreshToken")})
	m.item = fmt.Sprintf("item-%d", tg)
	w.exec(`INSERT INTO "WardrobeItem" (id, "userId", category, "updatedAt") VALUES ($1, $2, 'shirt', now())`, m.item, m.id)
	w.is(w.confirmEmail(m.accessToken, m.email, w.emailLinkCode(m.accessToken, m.email)), http.StatusOK, "")
	w.exec(`UPDATE "User" SET "passwordHash" = (SELECT "passwordHash" FROM "User" WHERE "passwordHash" IS NOT NULL LIMIT 1) WHERE id = $1`, m.id)
	return m
}

// theirsAlone checks that the account is the one's whose session bearer is,
// after its number was first proven: nothing the bot's Telegram account or
// anybody signed in with it added opens it, and what it holds is there.
func (w *tgWorld) theirsAlone(m madeByTheBot, in answer, linked int) {
	w.t.Helper()
	w.is(in, http.StatusOK, "")
	if u := userOf(in); u["id"] != m.id || u["email"] != nil || u["phone"] == nil {
		w.t.Errorf("signed in to %s", in.raw)
	}
	bearer := in.text("accessToken")
	if n := w.liveFamilies(m.id); n != 1 {
		w.t.Errorf("%d live sessions, want the prover's only", n)
	}
	if reason := w.revokeReason(w.familyOf(m.refreshToken)); reason != "phone_proven" {
		w.t.Errorf("the earlier session ended for %q", reason)
	}
	w.is(w.me(call{bearer: m.accessToken, mobile: true}), http.StatusUnauthorized, apierr.Unauthorized)
	w.is(w.refreshMobile(m.refreshToken), http.StatusUnauthorized, apierr.SessionRevoked)
	if n := query[int](w.api, `SELECT count(*)::int FROM "User" WHERE id = $1 AND email IS NULL AND "emailVerifiedAt" IS NULL AND "passwordHash" IS NULL AND "phoneProven"`, m.id); n != 1 {
		w.t.Error("the e-mail address or the password is left, or the number still counts as unproven")
	}
	if got := query[int](w.api, `SELECT coalesce((SELECT "telegramId" FROM "TelegramAccount" WHERE "userId" = $1), 0)::int`, m.id); got != linked {
		w.t.Errorf("the linked Telegram account is %d, want %d", got, linked)
	}
	if n := query[int](w.api, `SELECT ((SELECT count(*) FROM "PasswordResetToken" WHERE "userId" = $1) + (SELECT count(*) FROM "EmailCode" WHERE "userId" = $1) + (SELECT count(*) FROM "PhoneCode" WHERE "userId" = $1))::int`, m.id); n != 0 {
		w.t.Errorf("%d reset links and codes are left", n)
	}
	w.atTheConsentStep(m.id, bearer)
	if n := query[int](w.api, `SELECT count(*)::int FROM "WardrobeItem" WHERE "userId" = $1 AND id = $2`, m.id, m.item); n != 1 {
		w.t.Error("the wardrobe went")
	}
}

// Somebody whose old Telegram account keeps a number that is another
// person's by now makes an account for it. The first SMS proof of the
// number, by an SMS sign-in or through the bot, makes the account the
// prover's alone; nothing changes at the next ones.
func TestTheFirstSMSProofTakesTheAccountFromAnOldTelegram(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	w.mobileRegister(nil) // somebody with a password
	stranger := w.madeByTheBot(1000, testPhone)
	w.resetToken(stranger.email)
	resetCode := w.resetCode(stranger.email)
	w.askLinkCode(w.sms, stranger.accessToken, secondTestNumber)
	w.emailLinkCode(stranger.accessToken, "next@test.local")
	if n := query[int](w.api, `SELECT count(*)::int FROM "User" WHERE id = $1 AND NOT "phoneProven"`, stranger.id); n != 1 {
		t.Error("a number only shared with the bot counts as proven")
	}

	owner := w.phoneSignIn(w.sms, testPhone)
	w.theirsAlone(stranger, owner, 0)
	w.is(w.resetByCode(stranger.email, resetCode, newPassword), http.StatusBadRequest, apierr.EmailCodeExpired)
	w.afterResend()
	if fresh := w.verifyEmail(stranger.email, w.emailCode(stranger.email)); fresh.status != http.StatusCreated || idOf(fresh) == stranger.id {
		t.Errorf("the stranger's address: %d %s", fresh.status, fresh.raw)
	}
	at, code := w.codeFor(1000, testPhone)
	w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)

	// Once only.
	m := w.consented(mobileSession{accessToken: owner.text("accessToken")})
	w.is(w.confirmEmail(m.accessToken, "own@test.local", w.emailLinkCode(m.accessToken, "own@test.local")), http.StatusOK, "")
	w.afterResend()
	again := w.phoneSignIn(w.sms, testPhone)
	w.is(again, http.StatusOK, "")
	if userOf(again)["email"] != "own@test.local" || w.liveFamilies(stranger.id) != 2 {
		t.Errorf("the second proof: %s, %d sessions", again.raw, w.liveFamilies(stranger.id))
	}
	w.is(w.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: again.text("accessToken")}), http.StatusOK, "")

	// Through the bot, the prover's own Telegram takes the stranger's place.
	stranger = w.madeByTheBot(1001, "+998901112233")
	at, proof := w.provenFor(1002, "+998901112233")
	w.theirsAlone(stranger, w.post(tgSMSVerify, at.with(proof)), 1002)
	at, code = w.codeFor(1002, "")
	if next := w.post(tgVerify, at.with(code)); next.status != http.StatusOK || w.liveFamilies(stranger.id) != 2 {
		t.Errorf("the prover's next sign-in: %d %s", next.status, next.raw)
	}

	if logs := w.logs(); !strings.Contains(logs, "the account secured for its owner") || strings.Contains(logs, "901112233") {
		t.Errorf("the logs:\n%s", logs)
	}
}

// A number is proven by every SMS code its account came or changed by: then
// no later proof takes anything from the account.
func TestANumberThatCameBySMSIsProven(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	proven := func(what, id string) {
		t.Helper()
		if n := query[int](w.api, `SELECT count(*)::int FROM "User" WHERE id = $1 AND "phoneProven"`, id); n != 1 {
			t.Errorf("%s left the number unproven", what)
		}
	}
	proven("an SMS sign-in", idOf(w.phoneSignIn(w.sms, testPhone)))
	// The account went between the bot's code and the SMS proof.
	w.afterResend()
	at, proof := w.provenFor(1010, testPhone)
	w.exec(`DELETE FROM "User" WHERE phone = $1`, testPhone)
	in := w.post(tgSMSVerify, at.with(proof))
	w.is(in, http.StatusCreated, "")
	proven("the SMS proof of a new account", idOf(in))
	// Another number is linked in the profile, in place of an unproven one.
	at, code := w.codeFor(1011, "+998901112233")
	in = w.post(tgVerify, at.with(code))
	w.is(in, http.StatusCreated, "")
	m := w.consented(mobileSession{accessToken: in.text("accessToken")})
	// A number another account has stays that account's, proven or not: its
	// holder signs in to it by SMS.
	other, code := w.codeFor(1012, "+998904445566")
	w.is(w.post(tgVerify, other.with(code)), http.StatusCreated, "")
	w.is(w.confirmLink(m.accessToken, "+998904445566", w.askLinkCode(w.sms, m.accessToken, "+998904445566")), http.StatusConflict, apierr.PhoneInUse)
	w.afterResend()
	w.is(w.confirmLink(m.accessToken, secondTestNumber, w.askLinkCode(w.sms, m.accessToken, secondTestNumber)), http.StatusOK, "")
	proven("a linked number", idOf(in))
	w.afterResend()
	w.is(w.phoneSignIn(w.sms, secondTestNumber), http.StatusOK, "")
	w.is(w.me(call{bearer: m.accessToken, mobile: true}), http.StatusOK, "")
}

// A Telegram account linked in place of another ends the account's other
// sessions, also when the number was proven long ago; the rest of the account
// stays. The same Telegram account linked again changes nothing.
func TestAnotherTelegramEndsTheOtherSessions(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	owner := w.phoneSignIn(w.sms, testPhone)
	id := idOf(owner)
	m := w.consented(mobileSession{accessToken: owner.text("accessToken")})
	w.is(w.confirmEmail(m.accessToken, "own@test.local", w.emailLinkCode(m.accessToken, "own@test.local")), http.StatusOK, "")
	link := func(tg int) answer {
		t.Helper()
		w.afterResend()
		at, proof := w.provenFor(tg, testPhone)
		in := w.post(tgSMSVerify, at.with(proof))
		w.is(in, http.StatusOK, "")
		return in
	}
	first := link(1020) // none before: nothing ends
	if n := w.liveFamilies(id); n != 2 {
		t.Fatalf("%d live sessions after the first link, want 2", n)
	}
	second := link(1021)
	if n := w.liveFamilies(id); n != 1 || w.linkedTo(1021) != id || w.linkedTo(1020) != "" {
		t.Errorf("%d live sessions; 1020 linked to %q, 1021 to %q", n, w.linkedTo(1020), w.linkedTo(1021))
	}
	for _, in := range []answer{owner, first} {
		w.is(w.refreshMobile(in.text("refreshToken")), http.StatusUnauthorized, apierr.SessionRevoked)
		if reason := w.revokeReason(w.familyOf(in.text("refreshToken"))); reason != "phone_proven" {
			t.Errorf("a session ended for %q", reason)
		}
	}
	if userOf(second)["email"] != "own@test.local" {
		t.Errorf("the account's address went: %s", second.raw)
	}
	w.is(w.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: second.text("accessToken")}), http.StatusOK, "")

	// Linked meanwhile to the very same account.
	w.exec(`DELETE FROM "TelegramAccount"`)
	w.afterResend()
	at, proof := w.provenFor(1021, testPhone)
	w.exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (1021, $1)`, id)
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusOK, "")
	if n := w.liveFamilies(id); n != 2 || w.linkedTo(1021) != id || w.attempts() != 0 {
		t.Errorf("the same Telegram: %d live sessions, linked to %q, %d attempts", n, w.linkedTo(1021), w.attempts())
	}
}

// A blocked account is not secured: nothing of it changes.
func TestABlockedAccountIsNotSecured(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	id := idOf(func() answer { at, code := w.codeFor(1030, testPhone); return w.post(tgVerify, at.with(code)) }())
	w.exec(`UPDATE "User" SET "blockedAt" = atlas_now(), "blockedReason" = 'spam', email = 'b@test.local' WHERE id = $1`, id)
	untouched := func(when string) {
		t.Helper()
		if n := query[int](w.api, `SELECT count(*)::int FROM "User" WHERE id = $1 AND NOT "phoneProven" AND email = 'b@test.local'`, id); n != 1 || w.linkedTo(1030) != id || w.liveFamilies(id) != 1 {
			t.Errorf("%s: the blocked account changed", when)
		}
	}
	w.is(w.askCode(testPhone), http.StatusOK, "")
	w.is(w.verifyCode(testPhone, w.sms.lastCode(t, testPhone), true), http.StatusForbidden, apierr.AccountBlocked)
	untouched("an SMS sign-in")
	w.afterResend()
	at, proof := w.provenFor(1031, testPhone)
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusForbidden, apierr.AccountBlocked)
	untouched("the bot's SMS proof")
}

// The locks of a first proof: the families before the user's row, as every
// transaction that ends a user's sessions takes them; and a session made
// between the two ends with the others.
func TestTheLocksOfAFirstProof(t *testing.T) {
	t.Parallel()
	for name, bot := range map[string]bool{"an SMS sign-in": false, "through the bot": true} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			w := newTGWorld(t, apiOptions{lockTimeout: 10 * time.Second})
			at, code := w.codeFor(1040, testPhone)
			in := w.post(tgVerify, at.with(code))
			w.is(in, http.StatusCreated, "")
			id := idOf(in)
			var prove func() answer
			if bot {
				at, proof := w.provenFor(1041, testPhone)
				prove = func() answer { return w.post(tgSMSVerify, at.with(proof)) }
			} else {
				w.is(w.askCode(testPhone), http.StatusOK, "")
				proof := w.sms.lastCode(t, testPhone)
				prove = func() answer { return w.verifyCode(testPhone, proof, true) }
			}

			// A refresh holds its family, and then wants the user's row.
			refresh := begin(t, w.api)
			execIn(t, refresh, `SELECT 1 FROM "SessionFamily" WHERE "userId" = $1 FOR UPDATE`, id)
			watch := connectTo(t, w.api)
			done := inBackground(prove)
			waitForALockWait(t, watch, "the proof, for the family")
			execIn(t, refresh, `SELECT 1 FROM "User" WHERE id = $1 FOR KEY SHARE`, id)
			// A sign-in through the bot has the row before the proof does.
			signIn := begin(t, w.api)
			execIn(t, signIn, `SELECT 1 FROM "User" WHERE id = $1 FOR SHARE`, id)
			execIn(t, signIn, `INSERT INTO "SessionFamily" (id, "userId", "clientType", "createdAt", "absoluteExpiresAt") VALUES ('late-family', $1, 'mobile', now(), now() + interval '1 day')`, id)
			commit(t, refresh)
			waitForALockWait(t, watch, "the proof, for the row")
			commit(t, signIn)
			got := w.finished(done)
			w.is(got, http.StatusOK, "")
			if n := w.liveFamilies(id); n != 1 || w.revokeReason("late-family") != "phone_proven" {
				t.Errorf("%d live sessions, the late one ended for %q", n, w.revokeReason("late-family"))
			}
		})
	}
}

// The account of the number changes in the very moment of its first proof by
// an SMS sign-in: what was decided before is decided again.
func TestAnAccountThatChangesDuringItsFirstProof(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		query, change string
		status        int
		code          apierr.Code
		same          bool // the same account
	}{
		"deleted":           {"LockSessionFamiliesOfUser", `DELETE FROM "User" WHERE id = $1`, http.StatusCreated, "", false},
		"another number":    {"LockNumberUser", `UPDATE "User" SET phone = '+998905555555' WHERE id = $1`, http.StatusCreated, "", false},
		"blocked":           {"LockNumberUser", `UPDATE "User" SET "blockedAt" = atlas_now(), "blockedReason" = 'spam' WHERE id = $1`, http.StatusForbidden, apierr.AccountBlocked, true},
		"proven by another": {"LockNumberUser", `UPDATE "User" SET "phoneProven" = true, email = 'own@test.local' WHERE id = $1`, http.StatusOK, "", true},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			h := &queryHook{}
			w := newTGWorld(t, apiOptions{tracer: h})
			at, code := w.codeFor(1050, testPhone)
			in := w.post(tgVerify, at.with(code))
			w.is(in, http.StatusCreated, "")
			id := idOf(in)
			w.is(w.askCode(testPhone), http.StatusOK, "")
			proof := w.sms.lastCode(t, testPhone)
			h.once(c.query, func() { w.exec(c.change, id) })
			got := w.verifyCode(testPhone, proof, true)
			h.ran(t)
			w.is(got, c.status, c.code)
			if c.code == "" && (idOf(got) == id) != c.same {
				t.Errorf("the account: %s", got.raw)
			}
			if name == "proven by another" && (userOf(got)["email"] != "own@test.local" || w.liveFamilies(id) != 2) {
				t.Errorf("secured a second time: %s", got.raw)
			}
		})
	}
}

// On an attempt that waits for its SMS proof the bot's code is over: whatever
// is typed, the answer is the same, no try is counted, and nobody is signed
// in, not even when the number has no account any more.
func TestTheBotsCodeIsOverOnceProven(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	id := idOf(w.phoneSignIn(w.sms, testPhone))
	w.afterResend()
	at, proof := w.provenFor(1060, testPhone)
	code := w.code(1060)
	families, users, counted := w.families(), w.users(), w.counted()
	asks := func(when string) {
		t.Helper()
		for range 7 {
			w.is(w.post(tgVerify, at.with(wrongCode(code))), http.StatusConflict, apierr.TelegramProofRequired)
			w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)
		}
		if w.families() != families || w.users() != users || w.linkedTo(1060) != "" {
			t.Errorf("%s: the bot's code signed in", when)
		}
		if n := w.counted(); n != counted {
			t.Errorf("%s: %d tries counted", when, n-counted)
		}
	}
	asks("with its account")
	// Without the attempt's own secret it is unknown, as before.
	w.is(w.post(tgVerify, tgAttempt{at.id, at.id}.with(code)), http.StatusBadRequest, tgOver)
	counted++
	w.switchSMS(false)
	w.is(w.post(tgVerify, at.with(wrongCode(code))), http.StatusConflict, apierr.TelegramNotLinked)
	w.switchSMS(true)
	w.exec(`DELETE FROM "User" WHERE id = $1`, id)
	families, users = w.families(), w.users()
	asks("with its account gone")
	// Linked meanwhile: still the SMS proof decides.
	other := idOf(w.phoneSignIn(w.sms, secondTestNumber))
	w.exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (1060, $1)`, other)
	w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)
	w.exec(`DELETE FROM "TelegramAccount"`)
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusCreated, "")
}

// Anybody can make up attempts and type wrong bot codes. However many come
// from an address, a right SMS code from it still signs in, and so does the
// SMS proof of an attempt. Made-up attempts do not refuse a right bot code
// either.
func TestMadeUpTriesDoNotCloseTheSignIn(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{}) // no trusted address: one limit for all
	w.phoneSignIn(w.sms, testPhone)
	w.afterResend()
	at, proof := w.provenFor(1070, testPhone)
	typed, code := w.codeFor(1071, "+998901112233")
	for range 4 {
		w.is(w.post(tgVerify, typed.with(wrongCode(code))), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	}
	unknown := tgAttempt{"in_" + strings.Repeat("B", 43), at.secret}
	for i := range accounts.TelegramUnknownShared.Limit {
		path := []string{tgVerify, tgSMSVerify, tgSMSCode}[i%3]
		w.is(w.post(path, unknown.with("123456")), http.StatusBadRequest, tgOver)
	}
	for _, path := range []string{tgVerify, tgSMSVerify, tgSMSCode} {
		w.is(w.post(path, unknown.with("123456")), http.StatusTooManyRequests, apierr.RateLimited)
	}
	w.is(w.post(tgVerify, typed.with(code)), http.StatusCreated, "")
	w.is(w.askCode(secondTestNumber), http.StatusOK, "")
	w.is(w.verifyCode(secondTestNumber, w.sms.lastCode(t, secondTestNumber), true), http.StatusCreated, "")
	w.is(w.post(tgSMSVerify, at.with(wrongCode(proof))), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	w.afterResend()
	w.is(w.post(tgSMSCode, at.with("")), http.StatusOK, "")
	w.is(w.post(tgSMSVerify, at.with(w.sms.lastCode(t, testPhone))), http.StatusOK, "")
}

// While another request holds the attempt too long, every step of it is
// "busy, try again" (SESSION_BUSY): no try is counted and no SMS sent.
func TestAStepThatWaitsTooLongIsBusy(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{lockTimeout: 200 * time.Millisecond})
	w.phoneSignIn(w.sms, testPhone)
	w.afterResend()
	at, proof := w.provenFor(925, testPhone)
	w.afterResend()
	counted, sent := w.counted(), w.sms.count()
	ctx := context.Background()
	held, err := connectTo(t, w.api).Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = held.Rollback(ctx) }()
	if _, err := held.Exec(ctx, `SELECT 1 FROM "TelegramSignIn" FOR UPDATE`); err != nil {
		t.Fatal(err)
	}
	for path, code := range map[string]string{tgVerify: "123456", tgSMSCode: "", tgSMSVerify: wrongCode(proof)} {
		busy := w.post(path, at.with(code))
		w.is(busy, http.StatusServiceUnavailable, apierr.SessionBusy)
		if busy.header.Get("Retry-After") != "1" {
			t.Errorf("%s: Retry-After %q", path, busy.header.Get("Retry-After"))
		}
	}
	if err := held.Rollback(ctx); err != nil {
		t.Fatal(err)
	}
	if n := w.counted(); n != counted || w.sms.count() != sent {
		t.Errorf("%d counted, %d before; %d SMS, %d before", n, counted, w.sms.count(), sent)
	}
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusOK, "")
}

// The SMS proof is under the SMS limits, shared with the SMS sign-in; one
// that was not sent is given back.
func TestTheSMSProofIsUnderTheSMSLimits(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	w.phoneSignIn(w.sms, testPhone)
	at, code := w.codeFor(930, testPhone)
	w.is(w.post(tgSMSCode, at.with("")), http.StatusBadRequest, tgOver) // before the bot's code
	w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)
	w.is(w.post(tgSMSCode, at.with("")), http.StatusTooManyRequests, apierr.RateLimited) // 60 seconds
	w.afterResend()
	w.sms.failing(fmt.Errorf("%w: down", sms.ErrNotSent))
	w.is(w.post(tgSMSCode, at.with("")), http.StatusServiceUnavailable, apierr.SmsUnavailable)
	if n := query[int](w.api, `SELECT count("smsCodeHash")::int FROM "TelegramSignIn"`); n != 0 {
		t.Error("the code of an SMS that was not sent is kept")
	}
	w.sms.failing(nil)
	w.sms.answeringLate(errors.New("too late"))
	w.is(w.post(tgSMSCode, at.with("")), http.StatusServiceUnavailable, apierr.SmsUnavailable)
	w.sms.answeringLate(nil)
	w.is(w.askCode(testPhone), http.StatusTooManyRequests, apierr.RateLimited)
	// It may have arrived, so its code works.
	w.is(w.post(tgSMSVerify, at.with(w.sms.lastCode(t, testPhone))), http.StatusOK, "")
}

// The switches: off by default, a Super Admin's, audited; the iPhones apart;
// and nothing without a bot that works.
func TestTheSignInThroughTheBotIsSwitchedOn(t *testing.T) {
	t.Parallel()
	box := &smsBox{}
	p := newTelegramPanel(t, apiOptions{sms: box})
	p.switchSMS(true)
	w := &tgWorld{telegramPanel: p, sms: box, worked: map[int64]bool{}}
	set := func(on, ios bool) answer {
		t.Helper()
		return p.bot(http.MethodPut, "/sign-in", map[string]any{"enabled": on, "ios": ios})
	}
	offered := func(what string, android, ios bool) {
		t.Helper()
		for platform, want := range map[string]bool{"android": android, "ios": ios, "": android} {
			if got := section(t, p.appAsks(platform, "1.2.0", "/api/v1/app/version"), "features"); !strings.Contains(got, fmt.Sprintf(`"telegramSignIn":%t`, want)) {
				t.Errorf("%s, %q: %s", what, platform, got)
			}
			headers := map[string]string{}
			if platform != "" {
				headers["X-Lookly-Platform"] = platform
			}
			for path, body := range map[string]map[string]any{
				tgStart: {}, tgVerify: tgAttempt{"a", "b"}.with("123456"), tgSMSCode: tgAttempt{"a", "b"}.with(""), tgSMSVerify: tgAttempt{"a", "b"}.with("123456"),
			} {
				got := p.do(call{path: path, mobile: true, headers: headers, body: body})
				if off := got.body["code"] == string(apierr.FeatureDisabled); off == want {
					t.Errorf("%s, %q: %s %d %s", what, platform, path, got.status, got.raw)
				}
			}
		}
	}
	offered("by default", false, false)
	for _, c := range [][2]bool{{true, false}, {false, true}, {true, true}} {
		wantError(t, set(c[0], c[1]), http.StatusConflict, "CONFLICT", admin.MsgTelegramNotConnected.String())
	}
	p.is(set(false, false), http.StatusOK, "")
	p.connected()
	offered("connected", false, false)
	saved := set(true, false)
	p.is(saved, http.StatusOK, "")
	if got := section(t, saved, "signIn"); got != `{"enabled":true,"ios":false,"linkedAccounts":0,"working":true}` {
		t.Errorf("the panel: %s", got)
	}
	offered("on", true, false)
	p.is(set(true, true), http.StatusOK, "")
	offered("on, the iPhones too", true, true)
	p.is(set(false, true), http.StatusOK, "")
	offered("the iPhones' switch alone", false, false)
	p.is(set(true, true), http.StatusOK, "")

	// The owner switches it off while an attempt runs: every step says so,
	// nobody is signed in, and what was started goes on when it is on again.
	w.phoneSignIn(box, testPhone)
	p.afterResend()
	at, code := w.codeFor(940, testPhone)
	waiting := w.start()
	w.silent(w.opens(941, waiting))
	families := w.families()
	p.is(set(false, true), http.StatusOK, "")
	off := func(at tgAttempt, code string) {
		t.Helper()
		for path, c := range map[string]string{tgVerify: code, tgSMSCode: "", tgSMSVerify: code} {
			p.is(w.post(path, at.with(c)), http.StatusServiceUnavailable, apierr.FeatureDisabled)
		}
	}
	off(at, code)
	textOff := "Telegram orqali kirish hozircha ishlamayapti. Ilovada boshqa kirish usulini tanlang."
	w.refused(w.shares(941, secondTestNumber), textOff, tgNoButtons)
	w.refused(w.opens(942, w.startedOff()), textOff, tgNoButtons)
	if got := w.says(941, map[string]any{"text": "salom"}); !strings.HasPrefix(got.text("text"), "Assalomu alaykum!") {
		t.Errorf("another message while off: %s", got.raw)
	}
	p.is(set(true, true), http.StatusOK, "")
	p.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)
	p.is(w.post(tgSMSCode, at.with("")), http.StatusOK, "")
	proof := box.lastCode(t, testPhone)
	p.is(set(false, false), http.StatusOK, "")
	off(at, proof)
	if w.families() != families || w.linkedTo(940) != "" {
		t.Error("signed in while off")
	}
	p.is(set(true, true), http.StatusOK, "")
	p.is(w.post(tgSMSVerify, at.with(proof)), http.StatusOK, "")

	// Disconnected: the switches stay and have no effect; off still works.
	p.is(p.bot(http.MethodPost, "/disconnect", map[string]any{"code": p.code()}), http.StatusOK, "")
	state := p.bot(http.MethodGet, "", nil)
	if got := section(t, state, "signIn"); got != `{"enabled":true,"ios":true,"linkedAccounts":1,"working":false}` {
		t.Errorf("disconnected: %s", got)
	}
	offered("disconnected", false, false)
	p.is(set(true, false), http.StatusOK, "")
	wantError(t, set(true, true), http.StatusConflict, "CONFLICT", admin.MsgTelegramNotConnected.String())
	p.connected()
	offered("connected again", true, false)
	p.is(set(false, false), http.StatusOK, "")

	main, ios := appsettings.KeyFeatureTelegramSignIn, appsettings.KeyFeatureTelegramSignInIOS
	var audits [][3]any
	for _, r := range p.settingAudits() {
		if r[0] == main || r[0] == ios {
			audits = append(audits, r)
		}
	}
	sameAudits(t, audits, [][3]any{
		{main, nil, "false"}, {ios, nil, "false"}, {main, "false", "true"}, {ios, "false", "true"}, {main, "true", "false"}, {main, "false", "true"},
		{main, "true", "false"}, {main, "false", "true"}, {main, "true", "false"}, {ios, "true", "false"}, {main, "false", "true"}, {ios, "false", "true"},
		{ios, "true", "false"}, {main, "true", "false"},
	})
	for name, body := range map[string]any{"nothing": map[string]any{}, "one": map[string]any{"enabled": true}, "text": map[string]any{"enabled": "true", "ios": false}} {
		if got := p.bot(http.MethodPut, "/sign-in", body); got.status != http.StatusBadRequest || got.body["code"] != string(apierr.ValidationError) {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
		}
	}
}

// startedOff is an attempt started before the switch went off.
func (w *tgWorld) startedOff() tgAttempt {
	w.t.Helper()
	at := tgAttempt{id: telegram.NewSignInID()}
	w.exec(`INSERT INTO "TelegramSignIn" (id, "startHash", "secretHash", language, "openUntil") VALUES ('off', $1, $1, 'uz', atlas_now() + interval '1 minute')`, telegram.HashSecret(at.id))
	return at
}

// Whether the bot works is what Telegram last said: asked every five
// minutes, by the panel, and noticed when a message is refused.
func TestTheSignInIsOfferedOnlyWhileTheBotWorks(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	offered := func(what string, want bool) {
		t.Helper()
		if got := section(t, w.appAsks("android", "1.2.0", "/api/v1/app/version"), "features"); !strings.Contains(got, fmt.Sprintf(`"telegramSignIn":%t`, want)) {
			t.Errorf("%s: %s", what, got)
		}
	}
	check := func() {
		t.Helper()
		if err := w.messenger.CheckWebhook(context.Background()); err != nil {
			t.Fatal(err)
		}
	}
	hook := func() map[string]any { return w.fake.webhooks["111111111"] }
	offered("connected", true)
	check()
	offered("checked", true)
	w.fake.set(func() { hook()["url"] = "https://other.example/api/v1/telegram/webhook" })
	check()
	offered("connected to another server", false)
	w.is(w.post(tgStart, map[string]any{}), http.StatusServiceUnavailable, apierr.FeatureDisabled)
	// Telegram cannot be reached: what it said last stands.
	w.fake.set(func() {
		hook()["url"] = telegramWebhookAt
		w.fake.fail["getWebhookInfo"] = `{"ok":false,"error_code":500,"description":"Internal"}`
	})
	check()
	offered("Telegram is down after a no", false)
	w.fake.set(func() { delete(w.fake.fail, "getWebhookInfo") })
	w.is(w.bot(http.MethodGet, "/webhook", nil), http.StatusOK, "") // the panel's question
	offered("asked by the panel", true)
	w.fake.set(func() { w.fake.fail["getWebhookInfo"] = `{"ok":false,"error_code":500,"description":"Internal"}` })
	check()
	offered("Telegram is down after a yes", true)
	w.fake.set(func() { delete(w.fake.fail, "getWebhookInfo") })

	// The token is revoked in BotFather: the first message that is refused
	// says so, and is not tried again.
	at := w.start()
	w.silent(w.opens(950, at))
	w.fake.set(func() { delete(w.fake.bots, botToken) })
	if err := w.work(); !errors.Is(err, telegram.ErrToken) || !telegram.Final(err) {
		t.Errorf("the message: %v", err)
	}
	offered("the token is revoked", false)
	check()
	offered("checked with it", false)
	w.is(w.connect("Lookly_Test_bot", botNewToken, w.code2()), http.StatusOK, "")
	offered("a new token", true)
	// A check that began with the token before the new one says nothing of
	// it.
	h := query[time.Time](w.api, `SELECT "connectedAt" FROM "TelegramBot"`)
	w.exec(`UPDATE "TelegramBot" SET "webhookWorks" = false, "connectedAt" = $1`, h.Add(-time.Hour))

	// The person blocked the bot: nothing is wrong with it.
	w.is(w.bot(http.MethodGet, "/webhook", nil), http.StatusOK, "")
	w.silent(w.opens(951, w.start()))
	w.fake.set(func() {
		w.fake.fail["sendMessage"] = `{"ok":false,"error_code":403,"description":"Forbidden: bot was blocked by the user"}`
	})
	if err := w.work(); !errors.Is(err, telegram.ErrChat) || !telegram.Final(err) {
		t.Errorf("a blocked chat: %v", err)
	}
	offered("a person blocked the bot", true)
	w.noSecrets()
}

// code2 is the panel's authenticator code (code is the bot's here).
func (w *tgWorld) code2() string { w.t.Helper(); return w.telegramPanel.code() }

// A check that asked with the bot before says nothing of the one connected
// since.
func TestALateCheckLeavesANewBotAlone(t *testing.T) {
	t.Parallel()
	h := &queryHook{}
	w := newTGWorld(t, apiOptions{tracer: h})
	w.fake.set(func() { w.fake.webhooks["111111111"]["url"] = "https://other.example/" })
	code := w.code2()
	h.once("RecordTelegramWebhook", func() { w.is(w.connect("Lookly_Test_bot", botNewToken, code), http.StatusOK, "") })
	if err := w.messenger.CheckWebhook(context.Background()); err != nil {
		t.Fatal(err)
	}
	h.ran(t)
	if !query[bool](w.api, `SELECT "webhookWorks" FROM "TelegramBot"`) {
		t.Error("the bot connected since was marked as not working")
	}
}

// The link stands on the number: it goes when the number goes or changes.
func TestTheLinkGoesWithTheNumber(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	linked := func(tg int, phone string) (string, mobileSession) {
		t.Helper()
		at, code := w.codeFor(tg, phone)
		in := w.post(tgVerify, at.with(code))
		w.is(in, http.StatusCreated, "")
		return idOf(in), w.consented(mobileSession{accessToken: in.text("accessToken")})
	}
	link := func(m mobileSession, phone string) answer {
		t.Helper()
		w.is(w.do(call{path: linkCodePath, mobile: true, bearer: m.accessToken, body: map[string]any{"phone": phone}}), http.StatusOK, "")
		return w.do(call{path: linkVerifyPath, mobile: true, bearer: m.accessToken, body: map[string]any{"phone": phone, "code": w.sms.lastCode(t, phone)}})
	}

	id, m := linked(960, testPhone)
	// Another number that turns out to be taken changes nothing.
	taken, _ := linked(961, "+998901111111")
	w.is(link(m, "+998901111111"), http.StatusConflict, apierr.PhoneInUse)
	if w.linkedTo(960) != id || w.linkedTo(961) != taken {
		t.Fatal("a refused number removed a link")
	}
	// The account's own number again (it asked before it had it).
	w.exec(`UPDATE "User" SET phone = NULL, email = 'own@example.com' WHERE id = $1`, id)
	w.is(w.do(call{path: linkCodePath, mobile: true, bearer: m.accessToken, body: map[string]any{"phone": testPhone}}), http.StatusOK, "")
	w.exec(`UPDATE "User" SET phone = $2 WHERE id = $1`, id, testPhone)
	w.is(w.do(call{path: linkVerifyPath, mobile: true, bearer: m.accessToken, body: map[string]any{"phone": testPhone, "code": w.sms.lastCode(t, testPhone)}}), http.StatusOK, "")
	if w.linkedTo(960) != id {
		t.Error("the same number confirmed again removed the link")
	}
	w.is(link(m, secondTestNumber), http.StatusOK, "")
	if w.linkedTo(960) != "" || w.linkedTo(961) != taken {
		t.Error("the link outlived the number")
	}

	// The account is deleted in the app.
	_, m = linked(962, "+998902222222")
	w.is(w.do(deleteAccount(m)), http.StatusOK, "")
	if w.linkedTo(962) != "" {
		t.Error("the link outlived the account")
	}
}

// A stranger registered the owner's address and linked their own Telegram:
// the owner's first confirmation removes it with the number. Another address
// confirmed says nothing about whose the number is, and both stay.
func TestTheFirstEmailConfirmationRemovesTheStrangersTelegram(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	stranger := func(tg int, phone string) (mobileSession, string) {
		t.Helper()
		m := w.mobileRegister(nil)
		id := w.userID(m.email)
		w.is(w.do(call{path: linkCodePath, mobile: true, bearer: m.accessToken, body: map[string]any{"phone": phone}}), http.StatusOK, "")
		w.is(w.do(call{path: linkVerifyPath, mobile: true, bearer: m.accessToken, body: map[string]any{"phone": phone, "code": w.sms.lastCode(t, phone)}}), http.StatusOK, "")
		w.afterResend()
		at, proof := w.provenFor(tg, phone)
		w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusOK, "")
		if w.linkedTo(tg) != id {
			t.Fatal("not linked")
		}
		return m, id
	}
	m, id := stranger(970, testPhone)
	w.is(w.verifyEmail(m.email, w.emailCode(m.email)), http.StatusOK, "")
	if w.linkedTo(970) != "" {
		t.Error("the stranger's Telegram still signs in")
	}
	at, code := w.codeFor(970, testPhone)
	if got := w.post(tgVerify, at.with(code)); got.status != http.StatusCreated || idOf(got) == id {
		t.Errorf("the stranger's next sign-in: %d %s", got.status, got.raw)
	}

	m, id = stranger(971, secondTestNumber)
	w.proves(id)
	other := w.newEmail()
	w.is(w.confirmEmail(m.accessToken, other, w.emailLinkCode(m.accessToken, other)), http.StatusOK, "")
	if w.linkedTo(971) != id {
		t.Error("the link went, though the number stayed")
	}
}

// What the server writes down: hashes, ids of rows and user ids; never the
// link, the secret, a code, the number (but where the table needs it, while
// the attempt lasts) or a Telegram id in the logs and the jobs.
func TestTheSignInLeavesNoSecretsBehind(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	w.phoneSignIn(w.sms, testPhone)
	w.afterResend()
	const tg = 987654321
	at, code := w.codeFor(tg, testPhone)
	w.fake.set(func() { w.fake.lose = "sendMessage" })
	jobs := w.queued("telegram_sign_in_message")
	if err := w.send(jobs[len(jobs)-1]); err == nil || strings.Contains(err.Error(), code) || strings.Contains(err.Error(), strconv.Itoa(tg)) {
		t.Errorf("the error: %v", err)
	}
	w.fake.set(func() { w.fake.lose = "" })
	row := query[string](w.api, `SELECT s::text FROM "TelegramSignIn" s`)
	w.is(w.post(tgVerify, at.with(wrongCode(code))), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)
	w.is(w.post(tgSMSCode, at.with("")), http.StatusOK, "")
	proof := w.sms.lastCode(t, testPhone)
	row += query[string](w.api, `SELECT s::text FROM "TelegramSignIn" s`)
	w.is(w.post(tgSMSVerify, at.with(proof)), http.StatusOK, "")

	secrets := map[string]string{"the attempt's name": at.id, "its secret": at.secret, "the bot's code": code, "the SMS code": proof}
	places := map[string]string{"the attempt's row": row, "the logs": w.logs(), "the jobs": query[string](w.api, `SELECT string_agg(j::text, ' ') FROM river.river_job j WHERE queue = 'telegram'`)}
	for place, text := range places {
		for what, secret := range secrets {
			if strings.Contains(text, secret) {
				t.Errorf("%s hold %s", place, what)
			}
		}
		if place == "the attempt's row" {
			continue
		}
		for what, s := range map[string]string{"the number": testPhone[1:], "the Telegram id": strconv.Itoa(tg)} {
			if strings.Contains(text, s) {
				t.Errorf("%s hold %s", place, what)
			}
		}
	}
	if n := query[int](w.api, `SELECT count(*)::int FROM river.river_job WHERE kind = 'telegram_sign_in_message' AND queue = 'telegram' AND max_attempts = 4`); n != len(jobs) {
		t.Errorf("%d of %d jobs in their queue", n, len(jobs))
	}
	w.noSecrets()
}

// Nothing is counted and nothing opened when the message cannot be queued.
func TestASignInMessageThatCannotBeQueuedIsTakenAgain(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	at := w.start()
	w.silent(w.opens(980, at))
	before := w.counted()
	w.exec(`ALTER TABLE river.river_job RENAME TO gone`)
	u := privateMessage(9001, 980, "", "uz")
	maps.Copy(u["message"].(map[string]any), ownContact(980, testPhone))
	secret := w.fake.secret("111111111")
	if got := w.telegramPanel.update(secret, u); got.status != http.StatusServiceUnavailable {
		t.Errorf("without a queue: %d %s", got.status, got.raw)
	}
	w.exec(`ALTER TABLE river.gone RENAME TO river_job`)
	if n := w.counted() - before; n != 1 { // the chat's message alone
		t.Errorf("%d counted", n)
	}
	w.silent(w.telegramPanel.update(secret, u))
	w.is(w.post(tgVerify, at.with(w.code(980))), http.StatusCreated, "")
}

func TestTheBodiesOfTheTelegramSignIn(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{})
	long := strings.Repeat("a", 65)
	for name, c := range map[string]struct {
		path  string
		body  map[string]any
		paths []string
	}{
		"another language":  {tgStart, map[string]any{"language": "de"}, []string{"language"}},
		"nothing":           {tgVerify, map[string]any{}, []string{"attemptId", "secret", "code"}},
		"too long":          {tgSMSCode, map[string]any{"attemptId": long, "secret": long}, []string{"attemptId", "secret"}},
		"empty":             {tgSMSVerify, map[string]any{"attemptId": "", "secret": "", "code": "12345"}, []string{"attemptId", "secret", "code"}},
		"numbers":           {tgVerify, map[string]any{"attemptId": 1, "secret": 2, "code": 123456}, []string{"attemptId", "secret", "code"}},
		"a long devicename": {tgVerify, map[string]any{"attemptId": "a", "secret": "b", "code": "123456", "deviceName": strings.Repeat("a", 101)}, []string{"deviceName"}},
	} {
		got := w.post(c.path, c.body)
		if got.status != http.StatusBadRequest || got.body["code"] != string(apierr.ValidationError) || !slices.Equal(detailPaths(got), c.paths) {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
		}
	}
	in, code := w.codeFor(990, testPhone)
	body := in.with(code)
	body["deviceName"] = "Pixel 9"
	w.is(w.post(tgVerify, body), http.StatusCreated, "")
	if name := query[string](w.api, `SELECT coalesce(max("deviceName"), '') FROM "Session"`); name != "Pixel 9" {
		t.Errorf("the device: %q", name)
	}
}
