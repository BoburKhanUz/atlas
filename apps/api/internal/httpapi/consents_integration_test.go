//go:build integration

// The consents for each purpose (docs/plan/A1-adults-and-consents.md,
// ADR 0024): read, given and withdrawn one at a time, and what the server
// does without them: nothing of the user's reaches the AI service, neither
// from a request nor from work that was waiting when a consent ended.
// Through the real router, gate, services and jobs on a real PostgreSQL.

package httpapi_test

import (
	"encoding/json"
	"maps"
	"net/http"
	"slices"
	"strings"
	"testing"
	"time"

	"lookly/internal/ai"
	"lookly/internal/apierr"
	"lookly/internal/httpapi"
	"lookly/internal/legal"
)

const consentsPath = "/api/v1/consents"

func readConsents(m mobileSession) call {
	return call{method: http.MethodGet, path: consentsPath, mobile: true, bearer: m.accessToken}
}

// changeConsent gives (to the current texts) or withdraws the kind.
func changeConsent(m mobileSession, kind string, granted bool) call {
	body := map[string]any{"granted": granted}
	if granted {
		body["acceptedLegalVersion"] = legal.Version
	}
	return call{method: http.MethodPut, path: consentsPath + "/" + kind, contract: consentsPath + "/{kind}", mobile: true, bearer: m.accessToken, body: body}
}

// consentList is the answer's consents by kind; each kind must be listed
// once, in the server's order.
func (a *api) consentList(got answer) map[string]map[string]any {
	a.t.Helper()
	a.is(got, http.StatusOK, "")
	list, _ := got.body["consents"].([]any)
	out := map[string]map[string]any{}
	var order []legal.Kind
	for _, c := range list {
		c := c.(map[string]any)
		if !slices.Equal(slices.Sorted(maps.Keys(c)), []string{"granted", "grantedAt", "kind", "version", "withdrawnAt"}) {
			a.t.Fatalf("a consent has %v", c)
		}
		out[c["kind"].(string)] = c
		order = append(order, legal.Kind(c["kind"].(string)))
	}
	if !slices.Equal(order, legal.Kinds) {
		a.t.Fatalf("listed %v, want %v", order, legal.Kinds)
	}
	return out
}

// withdraw ends both or one of the user's AI consents.
func (a *api) withdraw(m mobileSession, kinds ...legal.Kind) {
	a.t.Helper()
	for _, kind := range kinds {
		if c := a.consentList(a.do(changeConsent(m, string(kind), false))); c[string(kind)]["granted"] != false {
			a.t.Fatalf("%s is still in force", kind)
		}
	}
}

func TestTheConsentsAreGivenAndWithdrawnOneAtATime(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	got := a.do(call{path: "/api/v1/auth/register", mobile: true, body: newConsent(a.newEmail())})
	a.is(got, http.StatusCreated, "")
	m := mobileSession{accessToken: got.text("accessToken"), refreshToken: got.text("refreshToken")}
	other := a.mobileRegister(nil)

	for kind, c := range a.consentList(a.do(readConsents(m))) {
		if c["granted"] != false || c["version"] != nil || c["grantedAt"] != nil || c["withdrawnAt"] != nil {
			t.Errorf("%s after a registration that gave none: %v", kind, c)
		}
	}

	// Given: that one, not the other.
	list := a.consentList(a.do(changeConsent(m, "ai_processing", true)))
	if c := list["ai_processing"]; c["granted"] != true || c["version"] != legal.Version || !isoMillis.MatchString(c["grantedAt"].(string)) || c["withdrawnAt"] != nil {
		t.Errorf("given: %v", c)
	}
	if list["cross_border"]["granted"] != false {
		t.Errorf("one consent gave the other: %v", list["cross_border"])
	}
	list = a.consentList(a.do(changeConsent(m, "cross_border", true)))
	if list["ai_processing"]["granted"] != true || list["cross_border"]["granted"] != true {
		t.Errorf("both given: %v", list)
	}

	// Withdrawn: that one; what was given stays on record.
	list = a.consentList(a.do(changeConsent(m, "ai_processing", false)))
	if c := list["ai_processing"]; c["granted"] != false || c["version"] != legal.Version || c["grantedAt"] == nil || !isoMillis.MatchString(c["withdrawnAt"].(string)) {
		t.Errorf("withdrawn: %v", c)
	}
	if list["cross_border"]["granted"] != true {
		t.Errorf("withdrawing one withdrew the other: %v", list["cross_border"])
	}
	if read := a.consentList(a.do(readConsents(m))); !jsonEqual(read, list) {
		t.Errorf("read %v, want %v", read, list)
	}
	// The other account's are untouched.
	for kind, c := range a.consentList(a.do(readConsents(other))) {
		if c["granted"] != true {
			t.Errorf("another account's %s: %v", kind, c)
		}
	}

	// Refusals change nothing.
	a.is(a.do(changeConsent(m, "marketing", true)), http.StatusNotFound, "NOT_FOUND")
	a.is(a.do(changeConsent(m, "marketing", false)), http.StatusNotFound, "NOT_FOUND")
	old := changeConsent(m, "ai_processing", true)
	old.body = map[string]any{"granted": true, "acceptedLegalVersion": outdatedVersion}
	a.is(a.do(old), http.StatusBadRequest, "VALIDATION_ERROR")
	anonymous := changeConsent(m, "ai_processing", true)
	anonymous.bearer = ""
	a.is(a.do(anonymous), http.StatusUnauthorized, "UNAUTHORIZED")
	a.is(a.do(call{method: http.MethodGet, path: consentsPath, mobile: true}), http.StatusUnauthorized, "UNAUTHORIZED")
	if read := a.consentList(a.do(readConsents(m))); !jsonEqual(read, list) {
		t.Errorf("after refusals %v, want %v", read, list)
	}

	// The account's records go with it.
	id := a.userID(other.email)
	a.is(a.do(call{method: http.MethodDelete, path: "/api/v1/account", mobile: true, bearer: other.accessToken}), http.StatusOK, "")
	if n := query[int](a, `SELECT count(*) FROM "UserConsent" WHERE "userId" = $1`, id); n != 0 {
		t.Errorf("%d consents of a deleted account", n)
	}
}

// Each record says through which channel, and version of the app, a consent
// was given and withdrawn.
func TestAConsentRecordsItsChannels(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(map[string]any{"aiProcessingConsent": false, "crossBorderConsent": false})
	user := a.userID(m.email)
	web := a.webLoginAs(m.email)
	last := func() string {
		return query[string](a, `SELECT concat_ws('|', "grantedVia", coalesce("grantedAppVersion", '-'), coalesce("withdrawnVia", '-'), coalesce("withdrawnAppVersion", '-'))
			FROM "UserConsent" WHERE "userId" = $1 AND kind = 'cross_border' ORDER BY "grantedAt" DESC, "withdrawnAt" DESC NULLS FIRST LIMIT 1`, user)
	}
	from := func(granted bool, headers map[string]string) {
		c := changeConsent(m, "cross_border", granted)
		c.headers = headers
		a.is(a.do(c), http.StatusOK, "")
	}
	android := map[string]string{httpapi.PlatformHeader: "android", httpapi.AppVersionHeader: "1.4.0+12"}
	ios := map[string]string{httpapi.PlatformHeader: "ios", httpapi.AppVersionHeader: "1.5.2"}

	from(true, android)
	if got := last(); got != "android|1.4.0|-|-" {
		t.Errorf("given on Android: %s", got)
	}
	from(false, ios)
	if got := last(); got != "android|1.4.0|ios|1.5.2" {
		t.Errorf("withdrawn on an iPhone: %s", got)
	}
	from(true, nil)
	if got := last(); got != "mobile|-|-|-" {
		t.Errorf("given in an app that names no platform: %s", got)
	}
	// On the website, with the cookie and this site's origin; another
	// site cannot withdraw in the user's name.
	onWeb := call{method: http.MethodPut, path: consentsPath + "/cross_border", contract: consentsPath + "/{kind}", cookies: map[string]string{httpapi.AccessCookie: web.at},
		body: map[string]any{"granted": false}, headers: map[string]string{"Origin": "https://evil.example"}}
	a.is(a.do(onWeb), http.StatusForbidden, "FORBIDDEN")
	onWeb.headers = map[string]string{"Origin": "http://app.example.uz"}
	a.is(a.do(onWeb), http.StatusOK, "")
	if got := last(); got != "mobile|-|web|-" {
		t.Errorf("withdrawn on the website: %s", got)
	}
	if n := query[int](a, `SELECT count(*) FROM "UserConsent" WHERE "userId" = $1`, user); n != 2 {
		t.Errorf("%d records, want the 2 given", n)
	}

	// A registration and the consent step record theirs the same way.
	c := call{path: "/api/v1/auth/register", mobile: true, body: registration(a.newEmail()), headers: ios}
	a.is(a.do(c), http.StatusCreated, "")
	if n := query[int](a, `SELECT count(*) FROM "UserConsent" WHERE "grantedVia" = 'ios' AND "grantedAppVersion" = '1.5.2' AND version = $1`, legal.Version); n != 2 {
		t.Errorf("a registration recorded %d consents, want 2", n)
	}
	step := consent(m, map[string]any{"acceptedLegalVersion": legal.Version, "ageConfirmed": true, "aiProcessingConsent": true, "crossBorderConsent": false})
	step.headers = android
	a.is(a.do(step), http.StatusOK, "")
	if got := query[string](a, `SELECT string_agg(kind || ' ' || "grantedVia", ',') FROM "UserConsent" WHERE "userId" = $1 AND "withdrawnAt" IS NULL AND "replacedAt" IS NULL`, user); got != "ai_processing android" {
		t.Errorf("in force after the consent step: %s", got)
	}
}

// A withdrawal waits for nothing: not for the texts, not for the limit on
// giving. A blocked account can do neither.
func TestAWithdrawalIsNeverHeldUp(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	user := a.userID(m.email)

	// The texts changed and were not accepted yet: nothing can be given,
	// everything can be read and withdrawn.
	a.exec(`UPDATE "LegalConsent" SET "version" = $2 WHERE "userId" = $1`, user, outdatedVersion)
	a.is(a.do(changeConsent(m, "ai_processing", true)), http.StatusForbidden, "CONSENT_REQUIRED")
	a.consentList(a.do(readConsents(m)))
	a.withdraw(m, legal.Kinds...)
	a.is(a.do(consent(m, currentConsent)), http.StatusOK, "")

	for i := range httpapi.GrantsPerUser.Limit { // the one refused above recorded nothing: not counted
		a.is(a.do(changeConsent(m, "ai_processing", true)), http.StatusOK, "")
		if i%2 == 0 {
			a.withdraw(m, legal.AIProcessing)
		}
	}
	limited := a.do(changeConsent(m, "ai_processing", true))
	a.is(limited, http.StatusTooManyRequests, "RATE_LIMITED")
	if limited.header.Get("Retry-After") == "" {
		t.Error("no Retry-After")
	}
	a.withdraw(m, legal.AIProcessing)
	// Another account is not limited by it.
	a.is(a.do(changeConsent(a.mobileRegister(nil), "ai_processing", true)), http.StatusOK, "")

	a.exec(`UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'underage' WHERE id = $1`, user)
	a.is(a.do(readConsents(m)), http.StatusForbidden, "ACCOUNT_BLOCKED")
	a.is(a.do(changeConsent(m, "cross_border", false)), http.StatusForbidden, "ACCOUNT_BLOCKED")
}

// The consent step's own consents count against the same limit, one for each
// given. Over it nothing of the request is recorded; without them the texts
// can still be accepted, and a withdrawal still goes through.
func TestTheConsentStepIsHeldToTheLimitOnGiving(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	both := map[string]any{"acceptedLegalVersion": legal.Version, "ageConfirmed": true, "aiProcessingConsent": true, "crossBorderConsent": true}
	for range httpapi.GrantsPerUser.Limit / 2 {
		a.is(a.do(consent(m, both)), http.StatusOK, "")
	}
	a.exec(`UPDATE "LegalConsent" SET "version" = $2 WHERE "userId" = $1`, user, outdatedVersion)
	a.exec(`DELETE FROM "UserConsent" WHERE "userId" = $1`, user)
	limited := a.do(consent(m, both))
	a.is(limited, http.StatusTooManyRequests, "RATE_LIMITED")
	if limited.header.Get("Retry-After") == "" {
		t.Error("no Retry-After")
	}
	if n := query[int](a, `SELECT (SELECT count(*) FROM "LegalConsent" WHERE "userId" = $1 AND "version" = $2) + (SELECT count(*) FROM "UserConsent" WHERE "userId" = $1)`, user, legal.Version); n != 0 {
		t.Errorf("a limited request left %d records", n)
	}
	a.is(a.do(consent(m, map[string]any{"acceptedLegalVersion": legal.Version, "ageConfirmed": true, "aiProcessingConsent": false})), http.StatusOK, "")
	a.is(a.do(getProfile(m)), http.StatusOK, "")
	a.is(a.do(changeConsent(m, "ai_processing", true)), http.StatusTooManyRequests, "RATE_LIMITED")
	a.withdraw(m, legal.Kinds...)
}

// Without both consents the AI routes are refused before anything is read,
// stored or counted.
func TestTheAIRoutesNeedBothConsents(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, nil, says(jeans()))
	routes := map[string]call{
		"an upload":                uploadCall(t, w.m, "", filePart("my-jeans.png", "image/png", garmentPhoto(t))),
		"an upload again":          retryCall(w.m, "cnosuchupload000000000000"),
		"a purchase check":         checkCall(t, w.m, "", filePart("photo.png", "image/png", garmentPhoto(t))),
		"a check again":            {path: checksPath + "/cnosuchcheck0000000000000/retry", contract: checksPath + "/{id}/retry", mobile: true, bearer: w.m.accessToken},
		"a message to the stylist": {path: chatPath, mobile: true, bearer: w.m.accessToken, body: map[string]any{"message": "Bugun nima kiyay?"}},
		"an answer again":          {path: "/api/v1/stylist/messages/cnosuchmessage00000000000/retry", contract: "/api/v1/stylist/messages/{id}/retry", mobile: true, bearer: w.m.accessToken},
	}
	if len(routes) != len(httpapi.AIRoutes()) {
		t.Fatalf("%d routes tried, the gate names %v", len(routes), httpapi.AIRoutes())
	}
	for _, missing := range legal.Kinds {
		w.withdraw(w.m, missing)
		for name, c := range routes {
			// A form's body is read once: made again for each request.
			switch name {
			case "an upload":
				c = uploadCall(t, w.m, "", filePart("my-jeans.png", "image/png", garmentPhoto(t)))
			case "a purchase check":
				c = checkCall(t, w.m, "", filePart("photo.png", "image/png", garmentPhoto(t)))
			}
			got := w.do(c)
			if got.status != http.StatusForbidden || got.text("code") != "AI_CONSENT_REQUIRED" {
				t.Errorf("%s without %s: %d %s", name, missing, got.status, got.raw)
			}
		}
		w.is(w.do(changeConsent(w.m, string(missing), true)), http.StatusOK, "")
	}
	if n := query[int](w.api, `SELECT ((SELECT count(*) FROM "WardrobeUpload") + (SELECT count(*) FROM "PurchaseCheck") + (SELECT count(*) FROM "AiConversation") + (SELECT count(*) FROM "AiUsage"))::int`); n != 0 {
		t.Errorf("refused requests left %d rows", n)
	}
	if len(p.asked()) != 0 {
		t.Errorf("the provider was asked %d times", len(p.asked()))
	}
	// What needs no AI stays open without them.
	w.withdraw(w.m, legal.Kinds...)
	w.is(w.do(getProfile(w.m)), http.StatusOK, "")
	w.is(w.do(uploadsCall(w.m)), http.StatusOK, "")
}

// The outfits stay, the engine's own, without a choice asked for or a unit
// taken.
func TestOutfitsWithoutTheConsentsAreTheEnginesOwn(t *testing.T) {
	t.Parallel()
	for _, missing := range legal.Kinds {
		w := newPickWorld(t, pickOptions{}, ranks([]string{"O3", "O1", "O2"}, modelExplanation))
		w.withdraw(w.m, missing)
		w.generated(false)
		w.pickAll()
		if len(w.provider.asked()) != 0 || w.choicesToday() != 0 {
			t.Errorf("without %s: asked %d times, %d counted", missing, len(w.provider.asked()), w.choicesToday())
		}
		w.is(w.do(changeConsent(w.m, string(missing), true)), http.StatusOK, "")
		w.generated(true)
	}
}

// Work accepted while the consents were in force and still waiting when one
// is withdrawn, or the account is blocked: nothing is sent, the work ends
// and its unit is given back once.
func TestWorkWaitingWhenAConsentEndsIsNotSent(t *testing.T) {
	t.Parallel()
	ends := map[string]func(a *api, m mobileSession, user string){
		"ai_processing withdrawn": func(a *api, m mobileSession, _ string) { a.withdraw(m, legal.AIProcessing) },
		"cross_border withdrawn":  func(a *api, m mobileSession, _ string) { a.withdraw(m, legal.CrossBorder) },
		"the account blocked": func(a *api, _ mobileSession, user string) {
			a.exec(`UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'underage' WHERE id = $1`, user)
		},
		"found to be a minor's": func(a *api, _ mobileSession, user string) {
			a.exec(`UPDATE "User" SET "birthDate" = $2::date WHERE id = $1`, user, a.yearsAgo(17))
		},
	}
	refundedOnce := func(t *testing.T, quotas []map[string]any) {
		t.Helper()
		if len(quotas) != 2 || quotas[0]["action"] != "charged" || quotas[1]["action"] != "refunded" || quotas[1]["reason"] != ai.ConsentMissing {
			t.Errorf("quota events %v", quotas)
		}
	}
	for name, end := range ends {
		t.Run("a garment photo, "+name, func(t *testing.T) {
			t.Parallel()
			w, p := withProvider(t, nil, says(jeans()))
			id := w.accepted(garmentPhoto(t), "")
			end(w.api, w.m, w.user)
			// Decided at once: the job does not try again.
			if err := w.attempt(id, false); err != nil {
				t.Fatalf("the attempt: %v", err)
			}
			if state := query[string](w.api, `SELECT "state" FROM "WardrobeUpload" WHERE id = $1`, id); state != "failed" {
				t.Errorf("the upload is %s", state)
			}
			if len(p.asked()) != 0 || w.analysesToday() != 0 || w.items() != 0 {
				t.Errorf("asked %d times, %d counted, %d items", len(p.asked()), w.analysesToday(), w.items())
			}
			refundedOnce(t, w.events(ai.EventQuota))
		})
		t.Run("a purchase check, "+name, func(t *testing.T) {
			t.Parallel()
			w, p := checkProviderWorld(t, says(jeans()))
			id := w.accepted(garmentPhoto(t))
			end(w.api, w.m, w.user)
			if err := w.analyseCheck(id, false); err != nil {
				t.Fatalf("the attempt: %v", err)
			}
			if state := query[string](w.api, `SELECT "state" FROM "PurchaseCheck" WHERE id = $1`, id); state != "failed" {
				t.Errorf("the check is %s", state)
			}
			if len(p.asked()) != 0 || w.checksCharged() != 0 {
				t.Errorf("asked %d times, %d counted", len(p.asked()), w.checksCharged())
			}
			refundedOnce(t, w.events(ai.EventQuota))
		})
		t.Run("a message to the stylist, "+name, func(t *testing.T) {
			t.Parallel()
			w := newChatWorld(t, chatOptions{}, saysText("Salom"))
			sent := w.send(map[string]any{"message": "Bugun nima kiyay?"}, "")
			w.is(sent, http.StatusAccepted, "")
			end(w.api, w.m, w.user)
			w.answerAll()
			if state := query[string](w.api, `SELECT "replyState" FROM "AiMessage" WHERE id = $1`, sentMessage(t, sent)["id"]); state != "failed" {
				t.Errorf("the message is %s", state)
			}
			if len(w.provider.asked()) != 0 || w.turnsToday(w.user) != 0 {
				t.Errorf("asked %d times, %d counted", len(w.provider.asked()), w.turnsToday(w.user))
			}
			refundedOnce(t, w.events(ai.EventQuota))
		})
		t.Run("an outfit choice, "+name, func(t *testing.T) {
			t.Parallel()
			w := newPickWorld(t, pickOptions{}, ranks([]string{"O3", "O1", "O2"}, modelExplanation))
			id := w.generated(true)
			end(w.api, w.m, w.user)
			w.pickAll()
			if state := query[string](w.api, `SELECT "pickState" FROM "OutfitGeneration" WHERE "pickId" = $1`, id); state != "none" {
				t.Errorf("the choice is %s", state)
			}
			if len(w.provider.asked()) != 0 || w.choicesToday() != 0 {
				t.Errorf("asked %d times, %d counted", len(w.provider.asked()), w.choicesToday())
			}
			refundedOnce(t, w.events(ai.EventQuota))
		})
	}
}

// When the worker cannot read the consents it sends nothing and tries
// again; the last attempt ends the work like any other failure.
func TestTheWorkerSendsNothingWhenItCannotReadTheConsents(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, nil, says(jeans()))
	id := w.accepted(garmentPhoto(t), "")
	w.exec(`ALTER TABLE "UserConsent" RENAME TO "UserConsentGone"`)
	if err := w.attempt(id, false); err == nil {
		t.Fatal("the attempt succeeded without knowing the consents")
	}
	if len(p.asked()) != 0 {
		t.Fatalf("the provider was asked %d times", len(p.asked()))
	}
	w.exec(`ALTER TABLE "UserConsentGone" RENAME TO "UserConsent"`)
	if err := w.attempt(id, false); err != nil {
		t.Fatal(err)
	}
	if len(p.asked()) != 1 || w.analysesToday() != 1 || w.items() != 1 {
		t.Errorf("afterwards: asked %d times, %d counted, %d items", len(p.asked()), w.analysesToday(), w.items())
	}

	c := newPickWorld(t, pickOptions{}, ranks([]string{"O3", "O1", "O2"}, modelExplanation))
	choice := c.generated(true)
	c.exec(`ALTER TABLE "UserConsent" RENAME TO "UserConsentGone"`)
	c.pickAll() // every attempt, the last included
	if state := query[string](c.api, `SELECT "pickState" FROM "OutfitGeneration" WHERE "pickId" = $1`, choice); state != "none" || len(c.provider.asked()) != 0 || c.choicesToday() != 0 {
		t.Errorf("the choice is %s, asked %d times, %d counted", state, len(c.provider.asked()), c.choicesToday())
	}

	s := newChatWorld(t, chatOptions{}, saysText("Salom"))
	sent := s.send(map[string]any{"message": "Bugun nima kiyay?"}, "")
	s.is(sent, http.StatusAccepted, "")
	s.exec(`ALTER TABLE "UserConsent" RENAME TO "UserConsentGone"`)
	s.answerAll()
	if state := query[string](s.api, `SELECT "replyState" FROM "AiMessage" WHERE id = $1`, sentMessage(t, sent)["id"]); state != "failed" || len(s.provider.asked()) != 0 || s.turnsToday(s.user) != 0 {
		t.Errorf("the message is %s, asked %d times, %d counted", state, len(s.provider.asked()), s.turnsToday(s.user))
	}
}

// A request to the provider can be followed by another in the same attempt:
// the client's own retry after a failure, the correction of an answer that
// broke the rules. A consent that ended meanwhile stops the second one, and
// so does one that cannot be read.
func TestAConsentThatEndsBetweenTwoRequestsStopsTheSecond(t *testing.T) {
	t.Parallel()
	ends := map[string]string{
		"ai_processing withdrawn": `UPDATE "UserConsent" SET "withdrawnAt" = now(), "withdrawnVia" = 'web' WHERE "kind" = 'ai_processing'`,
		"cross_border withdrawn":  `UPDATE "UserConsent" SET "withdrawnAt" = now(), "withdrawnVia" = 'web' WHERE "kind" = 'cross_border'`,
		"the account blocked":     `UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'underage'`,
		"the look-up fails":       `ALTER TABLE "UserConsent" RENAME TO "UserConsentGone"`,
	}
	// then is the answer after sql ran.
	then := func(a **api, sql string, answer func(http.ResponseWriter)) func(http.ResponseWriter) {
		return func(w http.ResponseWriter) {
			(*a).exec(sql)
			answer(w)
		}
	}
	logged := func(a *api, event string) (out []map[string]any) {
		for line := range strings.Lines(a.logs()) {
			var record map[string]any
			if json.Unmarshal([]byte(line), &record) == nil && record["msg"] == event {
				out = append(out, record)
			}
		}
		return out
	}
	down := failsWith(http.StatusServiceUnavailable)
	for name, sql := range ends {
		unread := strings.HasPrefix(sql, "ALTER")
		// ended: asked once, the unit given back once and for the reason,
		// the work ended (or, when the consent was not read, worth another
		// attempt).
		ended := func(t *testing.T, a *api, p *provider, state string, attempt error) {
			t.Helper()
			if n := len(p.asked()); n != 1 {
				t.Errorf("the provider was asked %d times", n)
			}
			if unread && attempt != nil {
				return // the job tries again, the unit still held
			}
			if attempt != nil || (state != "failed" && state != "none") {
				t.Errorf("the attempt: %v, the work is %s", attempt, state)
			}
			quotas := logged(a, ai.EventQuota)
			if len(quotas) != 2 || quotas[1]["action"] != "refunded" || (!unread && quotas[1]["reason"] != ai.ConsentMissing) {
				t.Errorf("quota events %v", quotas)
			}
			if n := query[int](a, `SELECT coalesce(sum("count"), 0)::int FROM "AiUsage" WHERE "feature" <> 'refused_answer'`); n != 0 {
				t.Errorf("%d units still counted", n)
			}
			// The answer refused before the correction was asked for is one
			// of the day's refused answers given back (quota.RefusedRefunds).
			refused := 0
			if strings.Contains(t.Name(), "corrected") {
				refused = 1
			}
			if n := query[int](a, `SELECT coalesce(sum("count"), 0)::int FROM "AiUsage" WHERE "feature" = 'refused_answer'`); n != refused {
				t.Errorf("%d refused answers counted, want %d", n, refused)
			}
		}
		t.Run("a garment photo tried again, "+name, func(t *testing.T) {
			t.Parallel()
			var a *api
			w, p := withProvider(t, nil, then(&a, sql, down), says(jeans()))
			a = w.api
			id := w.accepted(garmentPhoto(t), "")
			err := w.attempt(id, false)
			if unread && err == nil {
				t.Error("an attempt that could not read the consent ended the work")
			}
			ended(t, a, p, query[string](a, `SELECT "state" FROM "WardrobeUpload" WHERE id = $1`, id), err)
		})
		t.Run("a purchase check tried again, "+name, func(t *testing.T) {
			t.Parallel()
			var a *api
			w, p := checkProviderWorld(t, then(&a, sql, down), says(jeans()))
			a = w.api
			id := w.accepted(garmentPhoto(t))
			err := w.analyseCheck(id, false)
			if unread && err == nil {
				t.Error("an attempt that could not read the consent ended the work")
			}
			ended(t, a, p, query[string](a, `SELECT "state" FROM "PurchaseCheck" WHERE id = $1`, id), err)
		})
		for what, first := range map[string]func(http.ResponseWriter){"tried again": down, "corrected": ungrounded()} {
			t.Run("a stylist's answer "+what+", "+name, func(t *testing.T) {
				t.Parallel()
				var a *api
				w := newChatWorld(t, chatOptions{}, then(&a, sql, first), grounded())
				a = w.api
				sent := w.send(map[string]any{"message": "Bugun nima kiyay?"}, "")
				w.is(sent, http.StatusAccepted, "")
				w.answerAll()
				ended(t, a, w.provider, query[string](a, `SELECT "replyState" FROM "AiMessage" WHERE id = $1`, sentMessage(t, sent)["id"]), nil)
			})
		}
		for what, first := range map[string]func(http.ResponseWriter){"tried again": down, "corrected": ranks([]string{"O1", "O1", "O2"}, modelExplanation)} {
			t.Run("an outfit choice "+what+", "+name, func(t *testing.T) {
				t.Parallel()
				var a *api
				w := newPickWorld(t, pickOptions{}, then(&a, sql, first), ranks([]string{"O3", "O1", "O2"}, modelExplanation))
				a = w.api
				id := w.generated(true)
				w.pickAll()
				ended(t, a, w.provider, query[string](a, `SELECT "pickState" FROM "OutfitGeneration" WHERE "pickId" = $1`, id), nil)
			})
		}
	}
}

// The consents name when they were given on the server's clock.
func TestAConsentIsDatedByTheServer(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	for kind, c := range a.consentList(a.do(readConsents(m))) {
		at, err := time.Parse("2006-01-02T15:04:05.000Z", c["grantedAt"].(string))
		if err != nil || time.Since(at).Abs() > time.Minute {
			t.Errorf("%s given at %v (%v)", kind, c["grantedAt"], err)
		}
	}
}

// An account an admin blocks as a minor's is restricted at once. The panel
// never shows a birth date, before or after.
func TestAnAdminBlocksAnAccountAsAMinors(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	blocked := a.adminBlock(token, user, map[string]any{"reason": "underage", "note": ""})
	a.is(blocked, http.StatusOK, "")
	if blocked.text("block", "reason") != "underage" {
		t.Errorf("the block: %s", blocked.raw)
	}
	if strings.Contains(string(blocked.raw), "1990-05-17") || strings.Contains(string(blocked.raw), "birthDate") {
		t.Errorf("the panel shows the birth date: %s", blocked.raw)
	}
	if n := query[int](a, `SELECT count(*) FROM "AdminAuditLog" WHERE position('1990-05-17' in to_jsonb("AdminAuditLog")::text) > 0`); n != 0 {
		t.Errorf("%d audit entries name the birth date", n)
	}
	a.is(a.do(getProfile(m)), http.StatusForbidden, "ACCOUNT_BLOCKED")
}

// A consent that could not be recorded is not counted against the account's
// limit on giving: the app repeats a busy request by itself.
func TestAConsentThatIsNotRecordedIsNotCounted(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 200 * time.Millisecond})
	m := a.mobileRegister(nil)
	both := map[string]any{"acceptedLegalVersion": legal.Version, "ageConfirmed": true, "aiProcessingConsent": true, "crossBorderConsent": true}
	for range httpapi.GrantsPerUser.Limit - 2 {
		a.is(a.do(changeConsent(m, "ai_processing", true)), http.StatusOK, "")
	}
	refresh := begin(t, a)
	execIn(t, refresh, `SELECT 1 FROM "SessionFamily" WHERE id = $1 FOR UPDATE`, a.familyOf(m.refreshToken))
	a.is(a.do(changeConsent(m, "ai_processing", true)), http.StatusServiceUnavailable, apierr.SessionBusy)
	a.is(a.do(consent(m, both)), http.StatusServiceUnavailable, apierr.SessionBusy)
	commit(t, refresh)
	wrongDate := maps.Clone(both)
	wrongDate["birthDate"] = "1970-01-01"
	a.is(a.do(consent(m, wrongDate)), http.StatusBadRequest, apierr.ValidationError)

	a.is(a.do(consent(m, both)), http.StatusOK, "") // the last two
	a.is(a.do(changeConsent(m, "ai_processing", true)), http.StatusTooManyRequests, apierr.RateLimited)
}
