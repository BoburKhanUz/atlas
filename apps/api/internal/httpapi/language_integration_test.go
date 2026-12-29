//go:build integration

// B10 (docs/plan/B10.md): the API answers in Uzbek, English or Russian.
// Through the real router, gate and services on a real PostgreSQL; every
// response is checked against the contract (api.do).

package httpapi_test

import (
	"context"
	"encoding/json"
	"net/http"
	"reflect"
	"testing"
	"time"

	"lookly/internal/accounts"
	"lookly/internal/engine"
	"lookly/internal/golden"
	"lookly/internal/i18n"
)

// msgNotALanguage is the refusal of a language that is not one of the three.
const msgNotALanguage = `Noto‘g‘ri variant: quyidagilardan biri kutilgan "uz"|"en"|"ru"`

// languages are the profile's two languages: the user's and the
// preferences'.
func languages(t *testing.T, got answer) (user, preferences any) {
	t.Helper()
	u := object(t, got.body, "user")
	if p := object(t, u, "preferences"); p != nil {
		preferences = p["language"]
	}
	return u["language"], preferences
}

// TestRefusalsAreInTheRequestsLanguage: Accept-Language picks the language
// of a refusal's message and details; the code and the status stay.
func TestRefusalsAreInTheRequestsLanguage(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	cases := []struct{ accept, missing, invalid string }{
		{"", "Noto‘g‘ri kirish: kutilgan string, qabul qilingan undefined", "Email yoki parol noto‘g‘ri"},
		{"en-GB,en;q=0.9", "Invalid input: expected string, received undefined", "Incorrect email or password"},
		{"ru", "Неверный ввод: ожидался тип «строка», получен тип «undefined»", "Неверный email или пароль"},
		{"fr-FR", "Noto‘g‘ri kirish: kutilgan string, qabul qilingan undefined", "Email yoki parol noto‘g‘ri"},
	}
	for _, c := range cases {
		headers := map[string]string{}
		if c.accept != "" {
			headers["Accept-Language"] = c.accept
		}
		// A body rule's refusal: the member named, the message translated.
		got := a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": "a@lookly.uz"}, headers: headers})
		a.refusedOn(got, "password", c.missing)
		// A service's refusal.
		got = a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": "nobody@lookly.uz", "password": "Parol-2026"}, headers: headers})
		wantError(t, got, http.StatusUnauthorized, "UNAUTHORIZED", c.invalid)
	}
}

// TestTheAdminAPIIsInUzbekWhateverTheBrowserSays: the panel is a Uzbek
// page, and a browser sends its own language with every request.
func TestTheAdminAPIIsInUzbekWhateverTheBrowserSays(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	got := a.do(call{path: "/api/admin/v1/auth/login", body: map[string]any{"email": adminEmail, "password": "Boshqa-parol-2026"},
		headers: map[string]string{"Accept-Language": "ru-RU,ru;q=0.9"}})
	wantError(t, got, http.StatusUnauthorized, "UNAUTHORIZED", "E-mail yoki parol noto‘g‘ri")
}

// TestTheProfileKeepsTheUsersLanguage: the profile shows the language, and
// either of its two members changes it; two that differ are refused with
// nothing saved, as is a value outside the three.
func TestTheProfileKeepsTheUsersLanguage(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	read := func() (any, any) {
		t.Helper()
		got := a.do(getProfile(m))
		a.is(got, http.StatusOK, "")
		return languages(t, got)
	}
	if user, preferences := read(); user != "uz" || preferences != "uz" {
		t.Fatalf("a new account: %v, %v; want uz", user, preferences)
	}
	for _, c := range []struct {
		body any
		want string
	}{
		{map[string]any{"language": "en"}, "en"},
		{map[string]any{"preferences": map[string]any{"language": "ru"}}, "ru"},
		{map[string]any{"language": "uz", "preferences": map[string]any{"language": "uz"}}, "uz"},
		{map[string]any{"language": "ru", "preferences": map[string]any{"favoriteColors": []string{"navy"}}}, "ru"},
	} {
		got := a.do(patchProfile(m, c.body))
		a.is(got, http.StatusOK, "")
		if user, preferences := languages(t, got); user != c.want || preferences != c.want {
			t.Errorf("%v: answered %v, %v; want %s", c.body, user, preferences, c.want)
		}
		if user, preferences := read(); user != c.want || preferences != c.want {
			t.Errorf("%v: read %v, %v; want %s", c.body, user, preferences, c.want)
		}
	}

	// Refused, and nothing of the change saved.
	for _, c := range []struct {
		body    map[string]any
		message string
	}{
		{map[string]any{"name": "Yangi", "language": "en", "preferences": map[string]any{"language": "uz"}}, "language va preferences.language bir xil bo‘lishi kerak"},
		{map[string]any{"name": "Yangi", "language": "de"}, msgNotALanguage},
		{map[string]any{"name": "Yangi", "language": "EN"}, msgNotALanguage},
		{map[string]any{"name": "Yangi", "language": 1}, msgNotALanguage},
		{map[string]any{"name": "Yangi", "language": nil}, msgNotALanguage},
	} {
		a.refusedOn(a.do(patchProfile(m, c.body)), "language", c.message)
	}
	got := a.do(getProfile(m))
	if user, preferences := languages(t, got); user != "ru" || preferences != "ru" || object(t, got.body, "user")["name"] != nil {
		t.Errorf("a refused change saved something: %s", got.raw)
	}
	// In English, the refusal is English.
	got = a.do(call{method: http.MethodPatch, path: "/api/v1/profile", mobile: true, bearer: m.accessToken,
		body: map[string]any{"language": "en", "preferences": map[string]any{"language": "uz"}}, headers: map[string]string{"Accept-Language": "en"}})
	a.refusedOn(got, "language", "language and preferences.language must be the same")

	// An account without preferences (made before registration made them)
	// reads uz; choosing a language makes the row.
	a.exec(`DELETE FROM "UserPreferences" WHERE "userId" = $1`, a.userID(m.email))
	if user, preferences := read(); user != "uz" || preferences != nil {
		t.Fatalf("without preferences: %v, %v; want uz and none", user, preferences)
	}
	got = a.do(patchProfile(m, map[string]any{"language": "en"}))
	a.is(got, http.StatusOK, "")
	if user, preferences := languages(t, got); user != "en" || preferences != "en" {
		t.Errorf("the language without preferences: %v, %v", user, preferences)
	}
}

// TestRegistrationStoresTheChosenLanguage: by e-mail, the language the app
// sends is stored; without one, uz. The request's Accept-Language does not
// choose it.
func TestRegistrationStoresTheChosenLanguage(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	for _, c := range []struct {
		extra map[string]any
		want  string
	}{
		{nil, "uz"},
		{map[string]any{"language": "ru"}, "ru"},
		{map[string]any{"language": "en"}, "en"},
		{map[string]any{"language": "uz"}, "uz"},
	} {
		m := a.mobileRegister(c.extra)
		if user, _ := languages(t, a.do(getProfile(m))); user != c.want {
			t.Errorf("%v: %v, want %s", c.extra, user, c.want)
		}
	}
	body := registration(a.newEmail())
	got := a.do(call{path: "/api/v1/auth/register", body: body, mobile: true, headers: map[string]string{"Accept-Language": "ru"}})
	a.is(got, http.StatusCreated, "")
	if language := query[string](a, `SELECT p.language FROM "UserPreferences" p JOIN "User" u ON u.id = p."userId" WHERE u.email = $1`, body["email"]); language != "uz" {
		t.Errorf("Accept-Language chose the stored language: %s", language)
	}
	for _, language := range []any{"de", "", "RU", 7, nil} {
		body := registration(a.newEmail())
		body["language"] = language
		got := a.do(call{path: "/api/v1/auth/register", body: body, mobile: true})
		a.refusedOn(got, "language", msgNotALanguage)
		if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE email = $1`, body["email"]); n != 0 {
			t.Errorf("a refused registration made an account (%v)", language)
		}
	}
}

// TestPhoneSignInStoresTheLanguageOfANewAccountOnly: the phone sign-in
// that makes an account stores its language; a later one keeps it.
func TestPhoneSignInStoresTheLanguageOfANewAccountOnly(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	const phone = "+998901112233"
	verify := func(language any) answer {
		t.Helper()
		a.afterResend()
		a.is(a.askCode(phone), http.StatusOK, "")
		body := map[string]any{"phone": phone, "code": box.lastCode(t, phone)}
		if language != nil {
			body["language"] = language
		}
		return a.do(call{path: authVerifyPath, mobile: true, body: body})
	}
	stored := func() string {
		t.Helper()
		return query[string](a, `SELECT p.language FROM "UserPreferences" p JOIN "User" u ON u.id = p."userId" WHERE u.phone = $1`, phone)
	}
	a.is(verify("en"), http.StatusCreated, "")
	if got := stored(); got != "en" {
		t.Fatalf("a new account: %s, want en", got)
	}
	a.is(verify("ru"), http.StatusOK, "")
	if got := stored(); got != "en" {
		t.Errorf("an existing account's language changed to %s", got)
	}
	a.afterResend()
	a.is(a.askCode(phone), http.StatusOK, "")
	got := a.do(call{path: authVerifyPath, mobile: true, body: map[string]any{"phone": phone, "code": box.lastCode(t, phone), "language": "kk"}})
	a.refusedOn(got, "language", msgNotALanguage)

	const other = "+998901112244"
	a.is(a.askCode(other), http.StatusOK, "")
	a.is(a.do(call{path: authVerifyPath, mobile: true, body: map[string]any{"phone": other, "code": box.lastCode(t, other)}}), http.StatusCreated, "")
	if language := query[string](a, `SELECT p.language FROM "UserPreferences" p JOIN "User" u ON u.id = p."userId" WHERE u.phone = $1`, other); language != "uz" {
		t.Errorf("a new account without a language: %s, want uz", language)
	}
}

// inLanguage is a call with Accept-Language.
func inLanguage(c call, accept string) call {
	headers := map[string]string{"Accept-Language": accept}
	for k, v := range c.headers {
		headers[k] = v
	}
	c.headers = headers
	return c
}

// TestTheOutfitsAreExplainedInTheRequestsLanguage: the explanation, the
// reason labels and the refusal follow Accept-Language; the outfits and
// the codes do not.
func TestTheOutfitsAreExplainedInTheRequestsLanguage(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	empty := a.do(inLanguage(generateCall(m, map[string]any{}), "en-US,en;q=0.9"))
	if empty.status != http.StatusOK || empty.body["message"] != "Your wardrobe is empty. Add some clothes first, and then we will suggest outfits that suit you." {
		t.Errorf("an empty wardrobe in English: %s", empty.raw)
	}
	rows := closet()
	for _, row := range rows {
		a.insertItem(a.userID(m.email), row)
	}
	in := engine.Input{Wardrobe: itemsOf(t, rows), Occasion: "work", Weather: coldDayForEngine, TopN: ptr(3.0), Profile: &noPreferences, Feedback: &noFeedback}
	result := engine.Generate(in)
	if len(result.Outfits) == 0 {
		t.Fatal("the closet makes no outfit")
	}
	uz := a.do(generateCall(m, map[string]any{"occasion": "work", "weather": coldDay}))
	for _, lang := range []i18n.Lang{i18n.English, i18n.Russian} {
		got := a.do(inLanguage(generateCall(m, map[string]any{"occasion": "work", "weather": coldDay}), string(lang)))
		a.is(got, http.StatusOK, "")
		outfits := got.body["outfits"].([]any)
		if len(outfits) != len(result.Outfits) {
			t.Fatalf("%s: %d outfits, want %d", lang, len(outfits), len(result.Outfits))
		}
		for i, c := range result.Outfits {
			o := outfits[i].(map[string]any)
			labels, _ := json.Marshal(o["reasonLabels"])
			want, _ := json.Marshal(engine.ReasonLabels(c.Reasons, lang))
			if o["tempId"] != c.TempID || o["explanation"] != engine.Explanation(c, "work", result.Weather, lang) || string(labels) != string(want) {
				t.Errorf("%s, outfit %d: %v", lang, i, o)
			}
			// The rest of the outfit is the same in every language.
			same := map[string]any{}
			for k, v := range uz.body["outfits"].([]any)[i].(map[string]any) {
				same[k] = v
			}
			same["explanation"], same["reasonLabels"] = o["explanation"], o["reasonLabels"]
			if !reflect.DeepEqual(same, o) {
				t.Errorf("%s, outfit %d differs beyond its texts:\n%v\n%v", lang, i, same, o)
			}
		}
	}
}

// TestTheWeatherWordIsInTheRequestsLanguage: the cache keeps the Uzbek
// label; each answer translates it.
func TestTheWeatherWordIsInTheRequestsLanguage(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{weather: &forecasts{answer: drizzle}})
	m := a.mobileRegister(nil)
	for _, c := range []struct{ accept, label string }{
		{"ru", "Небольшой дождь"},
		{"en", "Light rain"},
		{"", "Yengin yomg'ir"},
		{"uz-Latn-UZ", "Yengin yomg'ir"},
	} {
		got := a.do(inLanguage(weatherCall(m, "lat=41.31&lon=69.24"), c.accept))
		a.is(got, http.StatusOK, "")
		if label := object(t, got.body, "weather")["conditionLabel"]; label != c.label {
			t.Errorf("%q: %v, want %s", c.accept, label, c.label)
		}
	}
	if stored := query[string](a, `SELECT "dataJson"::json ->> 'conditionLabel' FROM "WeatherCache"`); stored != "Yengin yomg'ir" {
		t.Errorf("the cache keeps %q", stored)
	}
}

// TestTheColourProfilesNotesAreInTheRequestsLanguage: the note of a
// profile not yet made and the disclaimer of one.
func TestTheColourProfilesNotesAreInTheRequestsLanguage(t *testing.T) {
	t.Parallel()
	g := golden.LoadColor(t)
	a := newAPI(t, apiOptions{colorProfile: true})
	m := a.mobileRegister(nil)
	none := a.do(inLanguage(call{method: http.MethodGet, path: profilePath, mobile: true, bearer: m.accessToken}, "en"))
	if none.status != http.StatusOK || none.text("message") != "No colour analysis has been done yet. Upload a selfie." {
		t.Errorf("before, in English: %s", none.raw)
	}
	got := a.do(inLanguage(analyzeCall(t, m, filePart("selfie.png", "image/png", selfiePNG(t, g, "largest"))), "ru"))
	a.is(got, http.StatusOK, "")
	const ru = "Это приблизительная рекомендация по стилю, а не медицинское или научное заключение. Результат зависит от освещения и камеры."
	if got.text("disclaimer") != ru {
		t.Errorf("analysed, in Russian: %s", got.text("disclaimer"))
	}
	shown := a.do(inLanguage(call{method: http.MethodGet, path: profilePath, mobile: true, bearer: m.accessToken}, "en"))
	if shown.text("disclaimer") != "This is an approximate styling suggestion, not a medical or scientific conclusion. The result depends on the light and the camera." {
		t.Errorf("shown, in English: %s", shown.text("disclaimer"))
	}
}

// TestTheEmailsAreInTheUsersLanguage: a registration code is mailed in
// the language of its request (there is no account yet); a reset link or
// code in the account's stored language, whatever the request's.
func TestTheEmailsAreInTheUsersLanguage(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	english := a.mobileRegister(map[string]any{"language": "en"})
	plain := a.mobileRegister(nil)
	a.switchEmailCode(true)
	ctx := context.Background()

	// Registration: the job carries the request's language.
	email := a.newEmail()
	ask := call{path: registerCodePath, mobile: true, body: map[string]any{"email": email}, headers: map[string]string{"Accept-Language": "ru-RU,ru;q=0.9,en;q=0.5"}}
	a.is(a.do(ask), http.StatusOK, "")
	job := a.lastJob("register_code_mail")
	if job["language"] != "ru" {
		t.Fatalf("job %v", job)
	}
	box := &outbox{}
	if err := a.codeMailer(box).SendRegisterCode(ctx, job["codeId"], i18n.Lang(job["language"]), time.Now()); err != nil {
		t.Fatal(err)
	}
	code := codeOf(t, box, email, "Lookly: код подтверждения")
	if box.messages[0] != accounts.RegisterCodeEmail(email, code, i18n.Russian) {
		t.Errorf("the Russian code message: %+v", box.messages[0])
	}
	// A job queued before B10 has no language: Uzbek.
	old := &outbox{}
	if err := a.codeMailer(old).SendRegisterCode(ctx, job["codeId"], "", time.Now()); err != nil {
		t.Fatal(err)
	}
	codeOf(t, old, email, "Lookly: tasdiqlash kodi")

	// The reset link: the stored language, not the request's; the link
	// opens the website's page in it.
	links := &outbox{}
	if err := a.mailer(links).Send(ctx, a.userID(english.email), time.Now()); err != nil {
		t.Fatal(err)
	}
	if len(links.messages) != 1 {
		t.Fatalf("%d messages", len(links.messages))
	}
	link := resetLinkPattern.FindStringSubmatch(links.messages[0].Text)
	if link == nil || link[2] != "en" || links.messages[0] != accounts.ResetEmail(english.email, link[0], i18n.English) {
		t.Errorf("the English reset message: %+v", links.messages[0])
	}

	// The reset code: changed to Russian in the profile, asked in English.
	a.is(a.do(patchProfile(english, map[string]any{"language": "ru"})), http.StatusOK, "")
	resetAsk := call{path: resetCodePath, mobile: true, body: map[string]any{"email": english.email}, headers: map[string]string{"Accept-Language": "en"}}
	a.is(a.do(resetAsk), http.StatusOK, "")
	codes := &outbox{}
	if err := a.codeMailer(codes).SendResetCode(ctx, a.lastJob("password_reset_code_mail")["userId"], time.Now()); err != nil {
		t.Fatal(err)
	}
	codeOf(t, codes, english.email, "Lookly: код для сброса пароля")

	// An account without preferences (made before registration created
	// them) is mailed in Uzbek.
	a.exec(`DELETE FROM "UserPreferences" WHERE "userId" = $1`, a.userID(plain.email))
	uz := &outbox{}
	if err := a.mailer(uz).Send(ctx, a.userID(plain.email), time.Now()); err != nil {
		t.Fatal(err)
	}
	if len(uz.messages) != 1 || uz.messages[0].Subject != "Lookly: parolni tiklash" {
		t.Errorf("without preferences: %+v", uz.messages)
	}
}
