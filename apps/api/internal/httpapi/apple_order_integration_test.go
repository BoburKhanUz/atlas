//go:build integration

// The order of an App Store subscription's transactions: each renewal and
// each change of plan is a transaction of its own under one original id, and
// Apple may sign, send and refund any of them at any time. Only the newest
// one bought says what the grant is.

package httpapi_test

import (
	"encoding/json"
	"maps"
	"net/http"
	"testing"
	"time"

	"lookly/internal/stores/storestest"
)

const (
	appleMonthly = "uz.lookly.premium.monthly"
	appleYearly  = "uz.lookly.premium.yearly"
)

// appleBuyer is a user with one App Store subscription.
type appleBuyer struct {
	*api
	chain    *storestest.AppleChain
	m        mobileSession
	original string
	token    string
	first    time.Time // the subscription's first purchase
	signed   time.Time // the last signature's time
}

func newAppleBuyer(t *testing.T, original string) *appleBuyer {
	t.Helper()
	chain := storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{apple: chain})
	a.paymentsOn(a.premiumAdmin())
	m := a.mobileRegister(nil)
	now := time.Now().Truncate(time.Second)
	return &appleBuyer{api: a, chain: chain, m: m, original: original, token: a.entitlement(m)["storeAccountToken"].(string),
		first: now.AddDate(0, 0, -31), signed: now.Add(-time.Hour)}
}

// bought is the transaction with the id, of the product, from to until.
func (b *appleBuyer) bought(id, product string, from, until time.Time) map[string]any {
	tx := storestest.Transaction(testBundleID, "Production", product, b.original, b.token, from, until)
	tx["transactionId"], tx["originalPurchaseDate"] = id, b.first.UnixMilli()
	return tx
}

// sign signs a copy of the transaction with more members, later than
// everything signed before it.
func (b *appleBuyer) sign(tx, more map[string]any) map[string]any {
	b.signed = b.signed.Add(time.Second)
	out := maps.Clone(tx)
	maps.Copy(out, more)
	out["signedDate"] = b.signed.UnixMilli()
	return out
}

func (b *appleBuyer) submit(tx map[string]any) {
	b.t.Helper()
	b.is(b.appleSubmit(b.m, b.chain.Sign(b.t, tx)), http.StatusOK, "")
}

// notify sends Apple's notification of the transaction, with its renewal
// information when there is some.
func (b *appleBuyer) notify(kind string, tx, renewal map[string]any) {
	b.t.Helper()
	data := map[string]any{"bundleId": testBundleID, "environment": "Production", "signedTransactionInfo": b.chain.Sign(b.t, tx)}
	if renewal != nil {
		data["signedRenewalInfo"] = b.chain.Sign(b.t, b.sign(renewal, map[string]any{"originalTransactionId": b.original, "environment": "Production"}))
	}
	body, err := json.Marshal(map[string]any{"signedPayload": b.chain.Sign(b.t, map[string]any{
		"notificationType": kind, "notificationUUID": platformUUID(kind), "signedDate": b.signed.UnixMilli(), "data": data})})
	if err != nil {
		b.t.Fatal(err)
	}
	if code := b.appleNotify(body); code != http.StatusOK {
		b.t.Fatalf("%s: %d", kind, code)
	}
}

// grants checks the one grant: its state, plan and end.
func (b *appleBuyer) grants(what, state, plan string, ends time.Time) {
	b.t.Helper()
	got := query[string](b.api, `SELECT coalesce(string_agg(state || ' ' || plan || ' ' || to_char("endsAt" AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI:SS'), '; '), 'none') FROM "Subscription" WHERE source = 'app_store'`)
	if want := state + " " + plan + " " + ends.UTC().Format(time.DateTime); got != want {
		b.t.Errorf("%s: the grant is %q, want %q", what, got, want)
	}
}

// An upgrade ends the old plan's transaction at once and marks it: from then
// on it neither gives Premium nor moves the new plan's period.
func TestAnUpgradedAppleTransactionGivesNothing(t *testing.T) {
	t.Parallel()
	b := newAppleBuyer(t, "5000000001")
	now := time.Now().Truncate(time.Second)
	monthly := b.bought("5000000001", appleMonthly, now.AddDate(0, 0, -5), now.AddDate(0, 0, 25))
	yearly := b.bought("5000000002", appleYearly, now.AddDate(0, 0, -1), now.AddDate(1, 0, -1))
	upgraded := map[string]any{"isUpgraded": true}

	b.submit(b.sign(monthly, upgraded))
	if n := query[int](b.api, `SELECT count(*)::int FROM "Subscription"`); n != 0 {
		t.Errorf("the upgraded transaction alone made %d grants", n)
	}
	b.notify("SUBSCRIBED", b.sign(monthly, upgraded), nil)
	if e := b.entitlement(b.m); e["tier"] != "free" {
		t.Errorf("the upgraded transaction gives %v", e)
	}
	restored := b.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: b.m.accessToken, body: map[string]any{
		"platform": "ios", "purchases": []any{map[string]any{"signedTransaction": b.chain.Sign(t, b.sign(monthly, upgraded))}}}})
	b.is(restored, http.StatusOK, "")
	if restored.body["restored"] != 0.0 || restored.body["skipped"] != 1.0 {
		t.Errorf("a restore of the upgraded transaction: %s", restored.raw)
	}

	b.submit(b.sign(monthly, nil)) // signed before the upgrade
	b.grants("the monthly plan", "active", "monthly", now.AddDate(0, 0, 25))
	b.submit(b.sign(monthly, upgraded)) // the new plan's transaction is on its way
	b.grants("the monthly plan, upgraded", "active", "monthly", now.AddDate(0, 0, 25))
	b.submit(b.sign(yearly, nil))
	b.grants("the yearly plan", "active", "yearly", now.AddDate(1, 0, -1))
	b.submit(b.sign(monthly, upgraded))
	b.notify("DID_CHANGE_RENEWAL_STATUS", b.sign(monthly, upgraded), map[string]any{"autoRenewStatus": 1})
	b.grants("after the old plan's transaction", "active", "yearly", now.AddDate(1, 0, -1))
}

// An older transaction, however late it is signed, says nothing of the
// period now: not its end, and not by its refund either. The refund of the
// newest one takes Premium back, and its reversal gives it back.
func TestAnOlderAppleTransactionChangesNothing(t *testing.T) {
	t.Parallel()
	b := newAppleBuyer(t, "5100000001")
	ended := b.first.AddDate(0, 0, 30)
	first := b.bought("5100000001", appleMonthly, b.first, ended)
	second := b.bought("5100000002", appleMonthly, ended, ended.AddDate(0, 0, 30))
	refund := map[string]any{"revocationDate": time.Now().UnixMilli(), "revocationReason": 0}

	b.submit(b.sign(first, nil))
	b.grants("the first month, over", "active", "monthly", ended)
	b.notify("DID_RENEW", b.sign(second, nil), map[string]any{"autoRenewStatus": 1})
	b.grants("the second month", "active", "monthly", ended.AddDate(0, 0, 30))
	b.submit(b.sign(first, nil))
	b.grants("the first month sent again", "active", "monthly", ended.AddDate(0, 0, 30))
	b.notify("REFUND", b.sign(first, refund), nil)
	b.grants("the first month refunded", "active", "monthly", ended.AddDate(0, 0, 30))
	if e := b.entitlement(b.m); e["tier"] != "premium" || e["autoRenew"] != true {
		t.Errorf("after the first month's refund: %v", e)
	}
	b.notify("REFUND", b.sign(second, refund), nil)
	b.grants("the second month refunded", "revoked", "monthly", ended.AddDate(0, 0, 30))
	b.submit(b.sign(first, nil))
	b.notify("REFUND_REVERSED", b.sign(first, nil), nil)
	b.grants("the first month's refund reversed", "revoked", "monthly", ended.AddDate(0, 0, 30))
	b.notify("REFUND_REVERSED", b.sign(second, nil), nil)
	b.grants("the second month's refund reversed", "active", "monthly", ended.AddDate(0, 0, 30))
}

// A newer transaction counts although a word about an older one was signed
// after it and recorded first (a late renewal, a purchase after a refund,
// a change to a plan that ends sooner).
func TestANewerAppleTransactionCountsWhateverWasSignedLater(t *testing.T) {
	t.Parallel()
	b := newAppleBuyer(t, "5200000001")
	ended := b.first.AddDate(0, 0, 30)
	first := b.bought("5200000001", appleMonthly, b.first, ended)
	second := b.bought("5200000002", appleYearly, ended, ended.AddDate(1, 0, 0))
	third := b.bought("5200000003", appleMonthly, ended.Add(time.Hour), ended.Add(time.Hour).AddDate(0, 0, 30))
	renewed, changed := b.sign(second, nil), b.sign(third, nil)

	b.notify("REFUND", b.sign(first, map[string]any{"revocationDate": time.Now().UnixMilli()}), nil)
	b.grants("the first month refunded", "revoked", "monthly", ended)
	b.notify("DID_RENEW", renewed, nil)
	b.grants("the late renewal", "active", "yearly", ended.AddDate(1, 0, 0))
	b.submit(b.sign(second, nil))
	b.submit(changed)
	b.grants("the late change of plan", "active", "monthly", ended.Add(time.Hour).AddDate(0, 0, 30))
}

// In the billing grace period Apple gives access past the transaction's own
// end, which only its renewal information says: the app sending the same
// transaction again does not cut it. Its end, and a recovered payment, do
// move it.
func TestTheAppleGracePeriodOutlivesTheTransactionSentAgain(t *testing.T) {
	t.Parallel()
	b := newAppleBuyer(t, "5300000001")
	ended := b.first.AddDate(0, 0, 30)
	grace := ended.AddDate(0, 0, 16)
	first := b.bought("5300000001", appleMonthly, b.first, ended)
	b.submit(b.sign(first, nil))
	b.notify("DID_FAIL_TO_RENEW", b.sign(first, nil), map[string]any{"autoRenewStatus": 1, "isInBillingRetryPeriod": true, "gracePeriodExpiresDate": grace.UnixMilli()})
	b.grants("in the grace period", "active", "monthly", grace)
	b.submit(b.sign(first, nil))
	b.grants("the transaction sent again", "active", "monthly", grace)
	if e := b.entitlement(b.m); e["tier"] != "premium" || e["autoRenew"] != true {
		t.Errorf("in the grace period: %v", e)
	}
	b.notify("GRACE_PERIOD_EXPIRED", b.sign(first, nil), map[string]any{"autoRenewStatus": 1, "isInBillingRetryPeriod": true})
	b.grants("the grace period over", "active", "monthly", ended)
	recovered := time.Now().Truncate(time.Second).Add(-time.Minute)
	b.notify("DID_RENEW", b.sign(b.bought("5300000002", appleMonthly, recovered, recovered.AddDate(0, 1, 0)), nil), map[string]any{"autoRenewStatus": 1})
	b.grants("the payment recovered", "active", "monthly", recovered.AddDate(0, 1, 0))
}

// earlyRenewal is a month that ends in ten hours and its renewal, which
// Apple charged already: bought, by Apple's word, when the month ends. The
// renewal is recorded with its renewal information.
func (b *appleBuyer) earlyRenewal() (first, renewal map[string]any, until time.Time) {
	b.t.Helper()
	ends := time.Now().Truncate(time.Second).Add(10 * time.Hour)
	first = b.bought(b.original, appleMonthly, b.first, ends)
	renewal = b.bought(b.original+"2", appleMonthly, ends, ends.AddDate(0, 0, 30))
	b.submit(b.sign(first, nil))
	b.notify("DID_RENEW", b.sign(renewal, nil), map[string]any{"autoRenewStatus": 1})
	b.grants("the renewal charged early", "active", "monthly", ends.AddDate(0, 0, 30))
	return first, renewal, ends.AddDate(0, 0, 30)
}

// A renewal charged before the period ends is bought in the future by
// Apple's word. A change of plan bought meanwhile is the newer one all the
// same, and the renewal it replaced says nothing any more, its refund
// included.
func TestAnUpgradeAfterAnEarlyRenewalCounts(t *testing.T) {
	t.Parallel()
	b := newAppleBuyer(t, "5400000001")
	first, renewal, _ := b.earlyRenewal()
	late := b.sign(renewal, nil) // signed before the upgrade, delivered after it
	b.signed = b.signed.Add(10 * time.Minute)
	bought := b.signed
	ends := bought.AddDate(1, 0, 0)
	yearly := b.bought("5400000003", appleYearly, bought, ends)
	b.notify("DID_CHANGE_RENEWAL_PREF", b.sign(yearly, nil), map[string]any{"autoRenewStatus": 1})
	b.grants("the upgrade", "active", "yearly", ends)
	b.submit(late)
	b.grants("the early renewal's earlier word", "active", "yearly", ends)
	upgraded := map[string]any{"isUpgraded": true}
	b.submit(b.sign(renewal, upgraded))
	b.notify("REFUND", b.sign(renewal, map[string]any{"isUpgraded": true, "revocationDate": b.signed.UnixMilli()}), nil)
	b.notify("REFUND", b.sign(first, map[string]any{"revocationDate": b.signed.UnixMilli()}), nil)
	b.grants("the replaced renewal refunded", "active", "yearly", ends)
	b.notify("DID_CHANGE_RENEWAL_STATUS", b.sign(yearly, nil), map[string]any{"autoRenewStatus": 0})
	if e := b.entitlement(b.m); e["tier"] != "premium" || e["autoRenew"] != false {
		t.Errorf("the upgrade's own later word: %v", e)
	}
}

// With no change of plan, the renewal charged early stays the one recorded:
// signed again before it begins it is still the same transaction (the app's
// word leaves the renewal as it is), and its own later words count.
func TestAnEarlyRenewalSignedAgainIsTheSameTransaction(t *testing.T) {
	t.Parallel()
	b := newAppleBuyer(t, "5500000001")
	first, renewal, until := b.earlyRenewal()
	for _, more := range []map[string]any{nil, {"isUpgraded": true}} {
		b.submit(b.sign(renewal, more))
		b.grants("the renewal signed again", "active", "monthly", until)
		if e := b.entitlement(b.m); e["autoRenew"] != true {
			t.Errorf("signed again with %v: %v", more, e)
		}
	}
	b.submit(b.sign(first, nil))
	b.grants("the month before sent again", "active", "monthly", until)
	b.notify("DID_CHANGE_RENEWAL_STATUS", b.sign(renewal, nil), map[string]any{"autoRenewStatus": 0})
	if e := b.entitlement(b.m); e["tier"] != "premium" || e["autoRenew"] != false {
		t.Errorf("the renewal turned off: %v", e)
	}
	b.notify("REFUND", b.sign(renewal, map[string]any{"revocationDate": b.signed.UnixMilli()}), nil)
	b.grants("the renewal refunded", "revoked", "monthly", until)
}

// The old plan upgraded and refunded, while the new plan's word has not
// come: the money is back, so the old plan gives nothing more. The new
// plan's word gives Premium when it does come.
func TestAnUpgradedAppleTransactionRefundedBeforeTheNewPlansWord(t *testing.T) {
	t.Parallel()
	b := newAppleBuyer(t, "5600000001")
	now := time.Now().Truncate(time.Second)
	monthly := b.bought("5600000001", appleMonthly, now.AddDate(0, 0, -5), now.AddDate(0, 0, 25))
	yearly := b.bought("5600000002", appleYearly, now.AddDate(0, 0, -1), now.AddDate(1, 0, -1))
	refunded := map[string]any{"isUpgraded": true, "revocationDate": now.UnixMilli()}
	b.notify("REFUND", b.sign(monthly, refunded), nil)
	if n := query[int](b.api, `SELECT count(*)::int FROM "Subscription"`); n != 0 {
		t.Errorf("a refund of a plan never recorded made %d grants", n)
	}
	b.submit(b.sign(monthly, nil))
	b.notify("REFUND", b.sign(monthly, refunded), nil)
	b.grants("the old plan refunded", "revoked", "monthly", now.AddDate(0, 0, 25))
	if e := b.entitlement(b.m); e["tier"] != "free" {
		t.Errorf("after the refund: %v", e)
	}
	b.submit(b.sign(yearly, nil))
	b.grants("the new plan", "active", "yearly", now.AddDate(1, 0, -1))
}

// forgets makes the grant look as an older server leaves it: without the
// transaction's time, or with the time of another transaction than the one
// that server recorded last.
func (b *appleBuyer) forgets(how string) {
	b.t.Helper()
	switch how {
	case "never recorded":
		b.exec(`UPDATE "Subscription" SET "storePurchasedAt" = NULL, "storeOrderedAt" = NULL, "storePurchasedSignedAt" = NULL`)
	case "left from an older transaction":
		b.exec(`UPDATE "Subscription" SET "storePurchasedAt" = $1, "storeOrderedAt" = $1, "storePurchasedSignedAt" = "storeSignedAt" - interval '20 days'`, b.first)
	case "left from a newer transaction":
		b.exec(`UPDATE "Subscription" SET "storePurchasedAt" = now() + interval '1 day', "storeOrderedAt" = now(), "storePurchasedSignedAt" = "storeSignedAt" - interval '1 day'`)
	}
}

// A grant recorded by an older server has no time of its transaction, or
// one left from another transaction. The refund of an earlier period does
// not take the running one, the earlier transaction does not bring its end
// back, and the recorded one's own refund and a newer one still count.
func TestAGrantWithoutItsAppleTransactionsTime(t *testing.T) {
	t.Parallel()
	for i, how := range []string{"never recorded", "left from an older transaction", "left from a newer transaction"} {
		for _, history := range []bool{true, false} {
			original := "570000000" + string(rune('1'+2*i))
			if history {
				original += "1"
			}
			t.Run(how, func(t *testing.T) {
				t.Parallel()
				b := newAppleBuyer(t, original)
				ended := b.first.AddDate(0, 0, 30)
				until := ended.AddDate(0, 0, 30)
				first := b.bought(original+"1", appleMonthly, b.first, ended)
				second := b.bought(original+"2", appleMonthly, ended, until)
				b.submit(b.sign(first, nil))
				b.notify("DID_RENEW", b.sign(second, nil), map[string]any{"autoRenewStatus": 1})
				if !history { // recorded before the charges were (00029)
					b.exec(`UPDATE "SubscriptionEvent" SET charge = NULL`)
				}
				refund := map[string]any{"revocationDate": time.Now().UnixMilli()}

				b.forgets(how)
				b.notify("REFUND", b.sign(first, refund), nil)
				b.grants("the earlier month refunded", "active", "monthly", until)
				b.submit(b.sign(first, nil))
				b.grants("the earlier month sent again", "active", "monthly", until)
				b.notify("REFUND", b.sign(second, refund), nil)
				b.grants("the running month refunded", "revoked", "monthly", until)

				b.forgets(how)
				bought := b.signed.Add(time.Minute)
				b.signed = bought
				b.submit(b.sign(b.bought(original+"3", appleMonthly, bought, bought.AddDate(0, 0, 30)), nil))
				b.grants("bought again", "active", "monthly", bought.AddDate(0, 0, 30))
				b.notify("REFUND", b.sign(second, refund), nil)
				b.grants("the time known again", "active", "monthly", bought.AddDate(0, 0, 30))
			})
		}
	}
}

// The refund of the recorded transaction itself in its grace period, on a
// grant without its transaction's time: it takes Premium.
func TestARefundInTheGracePeriodWithoutTheTransactionsTime(t *testing.T) {
	t.Parallel()
	b := newAppleBuyer(t, "5800000001")
	ended := b.first.AddDate(0, 0, 30)
	first := b.bought("5800000001", appleMonthly, b.first, ended)
	b.submit(b.sign(first, nil))
	b.notify("DID_FAIL_TO_RENEW", b.sign(first, nil), map[string]any{"autoRenewStatus": 1, "isInBillingRetryPeriod": true, "gracePeriodExpiresDate": ended.AddDate(0, 0, 16).UnixMilli()})
	b.forgets("never recorded")
	b.notify("REFUND", b.sign(first, map[string]any{"revocationDate": time.Now().UnixMilli()}), nil)
	b.grants("the month refunded in its grace period", "revoked", "monthly", ended)
}
