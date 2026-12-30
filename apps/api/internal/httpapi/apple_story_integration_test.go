//go:build integration

// Every order of arrival of an App Store subscription's words, each any
// number of times. The words of a story are fixed; from every grant they can
// lead to, every word is delivered again, until nothing new comes out. What
// the grant may be once all words have arrived therefore holds for every
// sequence of them, not for a few examples.

package httpapi_test

import (
	"encoding/json"
	"maps"
	"net/http"
	"slices"
	"strings"
	"testing"
	"time"
)

// storyWord is a word of Apple's, signed once and delivered as it is.
type storyWord struct {
	name string
	// deliver sends it: as a notification, or from the app.
	deliver func()
	// past: about a transaction another one followed; it never gives a
	// refunded user Premium.
	past bool
}

// told is the word signed now, as a notification of the kind.
func (b *appleBuyer) told(name, kind string, tx, more map[string]any, past bool) storyWord {
	b.t.Helper()
	signed := b.sign(tx, more)
	data := map[string]any{"bundleId": testBundleID, "environment": "Production", "signedTransactionInfo": b.chain.Sign(b.t, signed),
		"signedRenewalInfo": b.chain.Sign(b.t, map[string]any{"originalTransactionId": b.original, "environment": "Production", "autoRenewStatus": 1, "signedDate": b.signed.UnixMilli()})}
	body, err := json.Marshal(map[string]any{"signedPayload": b.chain.Sign(b.t, map[string]any{
		"notificationType": kind, "notificationUUID": platformUUID(name), "signedDate": b.signed.UnixMilli(), "data": data})})
	if err != nil {
		b.t.Fatal(err)
	}
	return storyWord{name: name, past: past, deliver: func() {
		if code := b.appleNotify(body); code != http.StatusOK {
			b.t.Fatalf("%s: %d", name, code)
		}
	}}
}

// sent is the word signed now, as the app sends it.
func (b *appleBuyer) sent(name string, tx, more map[string]any, past bool) storyWord {
	b.t.Helper()
	jws := b.chain.Sign(b.t, b.sign(tx, more))
	return storyWord{name: name, past: past, deliver: func() { b.is(b.appleSubmit(b.m, jws), http.StatusOK, "") }}
}

// put makes the grant what row says ("": no grant).
func (b *appleBuyer) put(row string) {
	b.t.Helper()
	b.exec(`DELETE FROM "Subscription"`)
	b.exec(`DELETE FROM "RateLimitBucket"`) // the test sends more than a user may
	if row != "" {
		b.exec(`INSERT INTO "Subscription" SELECT * FROM jsonb_populate_record(NULL::"Subscription", $1::jsonb
			|| '{"id": "story", "createdAt": "2026-01-01T00:00:00Z", "updatedAt": "2026-01-01T00:00:00Z"}'::jsonb)`, row)
	}
}

// everyOrder delivers the words in every order, each any number of times
// (see the file's comment), and checks what the grant is once all have
// arrived.
func (b *appleBuyer) everyOrder(plan string, ends time.Time, words ...storyWord) {
	b.t.Helper()
	type state struct {
		row     string
		arrived int
	}
	const read = `SELECT coalesce((SELECT (to_jsonb(s) - 'id' - 'createdAt' - 'updatedAt')::text FROM "Subscription" s), '')`
	say := func(row string) string {
		var g struct{ State, Plan, EndsAt string }
		if row != "" {
			if err := json.Unmarshal([]byte(row), &g); err != nil {
				b.t.Fatal(err)
			}
		}
		return g.State + " " + g.Plan + " " + strings.Replace(g.EndsAt[:min(19, len(g.EndsAt))], "T", " ", 1)
	}
	want := "active " + plan + " " + ends.UTC().Format(time.DateTime)
	all := 1<<len(words) - 1
	came := map[state][]string{{}: nil} // each state reached, and one way to it
	wrong := 0
	for next := []state{{}}; len(next) > 0; next = next[1:] {
		at := next[0]
		for i, w := range words {
			b.put(at.row)
			w.deliver()
			now := state{row: query[string](b.api, read), arrived: at.arrived | 1<<i}
			way := append(slices.Clone(came[at]), w.name)
			if w.past && strings.HasPrefix(say(at.row), "revoked") && !strings.HasPrefix(say(now.row), "revoked") {
				b.t.Errorf("%q gave the refunded user Premium: %s", way, say(now.row))
				wrong++
			}
			if _, known := came[now]; !known {
				came[now] = way
				next = append(next, now)
				if now.arrived == all && say(now.row) != want {
					b.t.Errorf("after %q the grant is %q, want %q", way, say(now.row), want)
					wrong++
				}
			}
			if wrong > 5 || len(came) > 3000 {
				b.t.Fatalf("stopped after %d states", len(came))
			}
		}
	}
	b.t.Logf("%d states", len(came))
}

// The monthly plan M, its renewal R charged early, and the yearly plan Y
// bought before R begins, which replaces R: Apple marks R upgraded and
// refunds it. Whatever arrives first, the user has the year they paid for.
func TestAnUpgradeCountsInEveryOrder(t *testing.T) {
	t.Parallel()
	for i, name := range []string{"the new plan signed before the refund", "the new plan signed after the refund"} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			b := newAppleBuyer(t, "590000000"+string(rune('1'+i)))
			ends := time.Now().Truncate(time.Second).Add(10 * time.Hour)
			m := b.bought(b.original, appleMonthly, b.first, ends)
			r := b.bought(b.original+"2", appleMonthly, ends, ends.AddDate(0, 0, 30))
			words := []storyWord{b.told("M", "SUBSCRIBED", m, nil, true), b.told("R", "DID_RENEW", r, nil, true), b.sent("R again", r, nil, true)}
			bought := b.signed.Add(10 * time.Minute)
			b.signed = bought
			y := b.bought(b.original+"3", appleYearly, bought, bought.AddDate(1, 0, 0))
			upgraded := map[string]any{"isUpgraded": true}
			refund := maps.Clone(upgraded)
			refund["revocationDate"] = bought.UnixMilli()
			yearly := func() { words = append(words, b.told("Y", "DID_CHANGE_RENEWAL_PREF", y, nil, false)) }
			if i == 0 {
				yearly()
			}
			words = append(words, b.sent("R upgraded", r, upgraded, true), b.told("R refunded", "REFUND", r, refund, true))
			if i == 1 {
				yearly()
			}
			words = append(words, b.sent("M again", m, nil, true)) // signed last of all
			b.everyOrder("yearly", bought.AddDate(1, 0, 0), words...)
		})
	}
}

// A period and the one after it (a plain renewal, a change to a shorter
// plan at the period's end, each charged early), and the refund of the
// older one: the user keeps the newer.
func TestTheRefundOfAnOlderPeriodInEveryOrder(t *testing.T) {
	t.Parallel()
	for i, c := range []struct{ name, plan string }{{"a renewal", appleMonthly}, {"a downgrade", appleYearly}} {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			b := newAppleBuyer(t, "591000000"+string(rune('1'+i)))
			ends := time.Now().Truncate(time.Second).Add(10 * time.Hour)
			until := ends.AddDate(0, 0, 30)
			older := b.bought(b.original, c.plan, b.first, ends)
			newer := b.bought(b.original+"2", appleMonthly, ends, until)
			b.everyOrder("monthly", until,
				b.told("older", "SUBSCRIBED", older, nil, true),
				b.told("newer", "DID_RENEW", newer, nil, false),
				b.sent("older again", older, nil, true),
				b.sent("newer again", newer, nil, false),
				b.told("older refunded", "REFUND", older, map[string]any{"revocationDate": b.signed.UnixMilli()}, true))
		})
	}
}

// The early renewal recorded by an older server, without its transaction's
// time: its refund as a replaced one does not outrank its replacement
// either, and the month before stays older.
func TestAnUpgradeAfterAnOlderServersEarlyRenewal(t *testing.T) {
	t.Parallel()
	b := newAppleBuyer(t, "5920000001")
	first, renewal, until := b.earlyRenewal()
	b.forgets("never recorded")
	bought := b.signed.Add(10 * time.Minute)
	b.signed = bought
	b.notify("REFUND", b.sign(renewal, map[string]any{"isUpgraded": true, "revocationDate": bought.UnixMilli()}), nil)
	b.submit(b.sign(first, nil))
	b.grants("the renewal refunded", "revoked", "monthly", until)
	b.submit(b.sign(b.bought(b.original+"3", appleYearly, bought, bought.AddDate(1, 0, 0)), nil))
	b.grants("the new plan", "active", "yearly", bought.AddDate(1, 0, 0))
}
