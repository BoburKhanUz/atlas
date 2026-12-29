//go:build integration

package httpapi_test

import (
	"net/http"
	"testing"
)

// The feature switches (P1.4, docs/plan/P1-admin-insights.md): a Super
// Admin turns a section off; the app reads it at its next start, new
// actions in it are refused with FEATURE_DISABLED and reads keep working.

// featureSwitches is the body of a save: the four sections and SMS sign-in
// (B9), which stays off unless a test turns it on (smsSwitches).
func featureSwitches(stylist, colorProfile, visionAi, outfitAi bool) map[string]any {
	return map[string]any{"stylist": stylist, "colorProfile": colorProfile, "visionAi": visionAi, "outfitAi": outfitAi, "smsSignIn": false}
}

func TestASuperAdminTurnsASectionOffAndTheAppIsToldAtOnce(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	m := a.mobileRegister(nil)

	// All on until turned off.
	got := a.adminSettings(token)
	a.is(got, http.StatusOK, "")
	if want := `{"buyingAdvisor":false,"colorProfile":true,"emailVerification":false,"outfitAi":true,"serverAi":{"outfitAi":false,"stylist":false,"visionAi":false},"serverMail":true,"serverSms":false,"smsSignIn":false,"stylist":true,"visionAi":true}`; section(t, got, "features") != want {
		t.Errorf("features before %s, want %s", section(t, got, "features"), want)
	}
	if v := a.appAsks("android", "1.2.0", "/api/v1/app/version"); section(t, v, "features") != `{"buyingAdvisor":false,"colorProfile":true,"emailSignIn":true,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramSignIn":false}` {
		t.Errorf("the app before: %s", v.raw)
	}

	saved := a.putSettings(token, "features", featureSwitches(false, false, false, true))
	a.is(saved, http.StatusOK, "")
	if f := saved.body["features"].(map[string]any); f["stylist"] != false || f["colorProfile"] != false || f["visionAi"] != false || f["outfitAi"] != true {
		t.Errorf("features after the save: %v", f)
	}
	// The cache was refreshed by the save: the app is told at once.
	if v := a.appAsks("android", "1.2.0", "/api/v1/app/version"); section(t, v, "features") != `{"buyingAdvisor":false,"colorProfile":false,"emailSignIn":true,"emailVerification":false,"smsSignIn":false,"stylist":false,"telegramSignIn":false}` {
		t.Errorf("the app after: %s", v.raw)
	}

	// New actions are refused before anything is stored; reads work.
	chat := a.do(call{path: chatPath, mobile: true, bearer: m.accessToken, body: map[string]any{"message": "Bugun nima kiyay?"}, headers: map[string]string{"Idempotency-Key": "k-features-1"}})
	if chat.status != http.StatusServiceUnavailable || chat.body["code"] != "FEATURE_DISABLED" || chat.body["error"] != "Bu bo‘lim vaqtincha ishlamayapti." {
		t.Errorf("chat while off: %d %s", chat.status, chat.raw)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "AiMessage"`); n != 0 {
		t.Errorf("%d messages stored while off", n)
	}
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/stylist/conversations", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
	analyze := a.do(call{path: analyzePath, mobile: true, bearer: m.accessToken, body: "x", headers: map[string]string{"Content-Type": "multipart/form-data; boundary=x"}})
	if analyze.status != http.StatusServiceUnavailable || analyze.body["code"] != "FEATURE_DISABLED" {
		t.Errorf("colour analysis while off: %d %s", analyze.status, analyze.raw)
	}
	// The saved profile stays readable and can be deleted.
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/color-profile", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
	a.is(a.do(call{method: http.MethodDelete, path: "/api/v1/color-profile", mobile: true, bearer: m.accessToken}), http.StatusOK, "")

	// On again: the chat is no longer refused for the switch, even with the
	// key of the refused message (the refusal claimed nothing).
	if n := query[int](a, `SELECT count(*)::int FROM "IdempotencyKey"`); n != 0 {
		t.Errorf("%d idempotency keys claimed while off", n)
	}
	a.is(a.putSettings(token, "features", featureSwitches(true, true, true, true)), http.StatusOK, "")
	if again := a.do(call{path: chatPath, mobile: true, bearer: m.accessToken, body: map[string]any{"message": "Bugun nima kiyay?"}, headers: map[string]string{"Idempotency-Key": "k-features-1"}}); again.body["code"] == "FEATURE_DISABLED" {
		t.Errorf("chat after turning it on: %d %s", again.status, again.raw)
	}

	sameAudits(t, a.settingAudits(), [][3]any{
		{"features.colorProfile", nil, "false"},
		{"features.outfitAi", nil, "true"},
		{"features.smsSignIn", nil, "false"},
		{"features.stylist", nil, "false"},
		{"features.visionAi", nil, "false"},
		{"features.colorProfile", "false", "true"},
		{"features.stylist", "false", "true"},
		{"features.visionAi", "false", "true"},
	})
}

func TestOnlyASuperAdminChangesTheSwitchesAndEachIsRequired(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	if got := a.putSettings(helper, "features", featureSwitches(false, true, true, true)); got.status != http.StatusForbidden {
		t.Errorf("an Admin: %d %s", got.status, got.raw)
	}
	if got := a.putSettings("", "features", featureSwitches(false, true, true, true)); got.status != http.StatusUnauthorized {
		t.Errorf("no session: %d", got.status)
	}
	a.refused(a.putSettings(token, "features", map[string]any{"stylist": "false", "colorProfile": true, "visionAi": true, "outfitAi": true, "smsSignIn": false}), "stylist", "Yoqilgan yoki o‘chirilgan bo‘lsin")
	a.refused(a.putSettings(token, "features", map[string]any{"stylist": true, "colorProfile": true, "visionAi": true, "smsSignIn": false}), "outfitAi", "Yoqilgan yoki o‘chirilgan bo‘lsin")
	// The fifth switch (B9) is required too: a panel that does not know it
	// cannot leave it as it happens to be.
	a.refused(a.putSettings(token, "features", map[string]any{"stylist": true, "colorProfile": true, "visionAi": true, "outfitAi": true}), "smsSignIn", "Yoqilgan yoki o‘chirilgan bo‘lsin")
	a.refused(a.putSettings(token, "features", map[string]any{"stylist": true, "colorProfile": true, "visionAi": true, "outfitAi": true, "smsSignIn": "true"}), "smsSignIn", "Yoqilgan yoki o‘chirilgan bo‘lsin")
	if n := len(a.settingAudits()); n != 0 {
		t.Errorf("%d changes audited", n)
	}
}

// The app is told the buying advisor is on only while its switch is on and
// the vision AI is not switched off: without the vision AI every new check
// is refused (AI_UNAVAILABLE), so the entry points stay hidden.
func TestTheAppIsToldTheBuyingAdvisorIsOnOnlyWithTheVisionAI(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	told := func(visionAI bool) any {
		t.Helper()
		switches := featureSwitches(true, true, visionAI, true)
		switches["buyingAdvisor"] = true
		a.is(a.putSettings(token, "features", switches), http.StatusOK, "")
		v := a.appAsks("android", "1.2.0", "/api/v1/app/version")
		return v.body["features"].(map[string]any)["buyingAdvisor"]
	}
	if got := told(false); got != false {
		t.Errorf("with the vision AI off the app is told %v", got)
	}
	if got := told(true); got != true {
		t.Errorf("with the vision AI on the app is told %v", got)
	}
}
