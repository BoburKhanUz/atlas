//go:build integration

package httpapi_test

import (
	"encoding/json"
	"net/http"
	"strings"
	"testing"
	"time"

	"lookly/internal/stores/storestest"
)

const thanksUz = "Lookly Premium uchun to‘lov qabul qilindi."

// thanks runs and checks how many payments a Telegram account has been
// thanked for, and that nothing else came.
func (w *noticeWorld) thanks(what string, tg, n int) {
	w.t.Helper()
	w.want(what, tg, n)
	for _, text := range w.got(tg) {
		if !strings.HasPrefix(text, thanksUz) {
			w.t.Errorf("%s: %q", what, text)
		}
	}
}

// Only a payment that arrived is thanked for. The stores also move the end
// of a period while the charge fails (the grace period) or without one.
func TestAFailedChargeIsNotThankedFor(t *testing.T) {
	t.Parallel()
	const day = 24 * time.Hour

	t.Run("Google Play", func(t *testing.T) {
		t.Parallel()
		google := storestest.NewGoogle(t)
		w := newNoticeWorldWith(t, apiOptions{google: google})
		w.paymentsOn(w.token)
		w.at(0)
		p, late := w.linked(950), w.linked(951)
		accounts := map[string]string{}
		for token, u := range map[string]person{"gp-1": p, "gp-2": late} {
			accounts[token] = w.entitlement(mobileSession{accessToken: u.bearer})["storeAccountToken"].(string)
		}
		says := func(token, state string, ends time.Duration, order string) {
			t.Helper()
			sub := storestest.Subscription(state, "monthly", accounts[token], w.ten, w.ten.Add(ends), true)
			if order != "" {
				sub["lineItems"].([]map[string]any)[0]["latestSuccessfulOrderId"] = order
			}
			google.SetSubscription(testBundleID, token, sub)
			bearer := map[string]string{"Authorization": "Bearer " + google.PushToken(t, testRTDNAudience, testRTDNPusher, nil), "Content-Type": "application/json"}
			if got := w.rawPost(rtdnPath, storestest.Push(t, rtdn(token, 2)), bearer); got.Code != http.StatusOK {
				t.Fatalf("%s: %d %s", state, got.Code, got.Body)
			}
		}
		w.at(time.Minute)
		says("gp-1", "SUBSCRIPTION_STATE_ACTIVE", 30*day, "GPA.1")
		w.thanks("bought", 950, 1)
		w.at(30*day - time.Minute)
		says("gp-1", "SUBSCRIPTION_STATE_ACTIVE", 31*day, "GPA.1")
		w.thanks("the end moved, nothing charged", 950, 1)
		w.at(30 * day)
		says("gp-1", "SUBSCRIPTION_STATE_IN_GRACE_PERIOD", 33*day, "GPA.1")
		w.thanks("in grace: neither thanked nor told that it does not renew itself", 950, 1)
		w.at(32 * day)
		says("gp-1", "SUBSCRIPTION_STATE_ACTIVE", 60*day, "GPA.1..0")
		w.thanks("charged after the grace", 950, 2)
		says("gp-1", "SUBSCRIPTION_STATE_ACTIVE", 60*day, "GPA.1..0")
		w.thanks("said again", 950, 2)
		w.at(60 * day)
		says("gp-1", "SUBSCRIPTION_STATE_ACTIVE", 90*day, "")
		w.thanks("Google does not say what was charged", 950, 2)
		w.at(90 * day)
		says("gp-1", "SUBSCRIPTION_STATE_ACTIVE", 120*day, "GPA.1..2")
		w.thanks("renewed", 950, 3)

		w.at(29 * day)
		says("gp-2", "SUBSCRIPTION_STATE_IN_GRACE_PERIOD", 33*day, "GPA.2")
		w.thanks("first heard of in its grace", 951, 0)
		w.at(31 * day)
		says("gp-2", "SUBSCRIPTION_STATE_ACTIVE", 60*day, "GPA.2..0")
		w.thanks("then charged", 951, 1)
	})

	t.Run("App Store", func(t *testing.T) {
		t.Parallel()
		chain := storestest.NewAppleChain(t, storestest.Options{})
		w := newNoticeWorldWith(t, apiOptions{apple: chain})
		w.paymentsOn(w.token)
		w.at(0)
		p := w.linked(960)
		account := w.entitlement(mobileSession{accessToken: p.bearer})["storeAccountToken"].(string)
		signed := time.Now()
		says := func(kind string, bought, ends, grace time.Duration, change map[string]any) {
			t.Helper()
			signed = signed.Add(time.Second)
			tx := storestest.Transaction(testBundleID, "Production", "uz.lookly.premium.monthly", "2000000900", account, w.ten.Add(bought), w.ten.Add(ends))
			tx["originalPurchaseDate"], tx["signedDate"] = w.ten.UnixMilli(), signed.UnixMilli()
			for k, v := range change {
				tx[k] = v
			}
			renewal := map[string]any{
				"originalTransactionId": "2000000900", "autoRenewStatus": 1, "environment": "Production", "signedDate": signed.UnixMilli(),
			}
			if grace > 0 {
				renewal["gracePeriodExpiresDate"], renewal["isInBillingRetryPeriod"] = w.ten.Add(grace).UnixMilli(), true
			}
			body, err := json.Marshal(map[string]any{"signedPayload": chain.Sign(t, map[string]any{
				"notificationType": kind, "notificationUUID": "0f3b1f0e-1111-4c4c-9e9e-0a0a0a0a0a0a", "signedDate": signed.UnixMilli(),
				"data": map[string]any{
					"bundleId": testBundleID, "environment": "Production", "signedTransactionInfo": chain.Sign(t, tx), "signedRenewalInfo": chain.Sign(t, renewal),
				},
			})})
			if err != nil {
				t.Fatal(err)
			}
			if got := w.rawPost(applePath, body, map[string]string{"Content-Type": "application/json"}); got.Code != http.StatusOK {
				t.Fatalf("%s: %d %s", kind, got.Code, got.Body)
			}
		}
		w.at(time.Minute)
		says("SUBSCRIBED", 0, 30*day, 0, nil)
		w.thanks("bought", 960, 1)
		w.at(30 * day)
		says("DID_FAIL_TO_RENEW", 0, 30*day, 33*day, nil)
		w.thanks("in grace", 960, 1)
		w.at(32 * day)
		says("DID_RENEW", 32*day, 62*day, 0, nil)
		w.thanks("charged after the grace", 960, 2)
		says("DID_RENEW", 32*day, 62*day, 0, nil)
		w.thanks("said again", 960, 2)
		w.at(40 * day)
		says("RENEWAL_EXTENDED", 32*day, 70*day, 0, nil)
		w.thanks("extended for nothing", 960, 2)
		w.at(70 * day)
		says("DID_RENEW", 70*day, 100*day, 0, nil)
		says("REFUND", 70*day, 100*day, 0, map[string]any{"revocationDate": w.ten.Add(70 * day).UnixMilli()})
		w.thanks("refunded before it was said", 960, 2)
		says("REFUND_REVERSED", 70*day, 100*day, 0, nil)
		w.at(70*day + 7*time.Hour)
		w.thanks("the refund taken back, hours later", 960, 2)
	})
}
