package subscriptions_test

import (
	"testing"
	"time"

	"lookly/internal/subscriptions"
)

func at(s string) time.Time {
	t, err := time.Parse(time.RFC3339, s)
	if err != nil {
		panic(err)
	}
	return t
}

func ptr[T any](v T) *T { return &v }

func grant(source subscriptions.Source, plan subscriptions.Plan, start, end string) subscriptions.Grant {
	return subscriptions.Grant{ID: string(source) + start, Source: source, Plan: plan, StartsAt: at(start), EndsAt: at(end)}
}

func TestTheStateOfTheGrants(t *testing.T) {
	t.Parallel()
	now := at("2027-03-10T12:00:00Z")
	trial := grant(subscriptions.Trial, subscriptions.PlanTrial, "2027-03-08T00:00:00Z", "2027-03-15T00:00:00Z")
	monthly := grant(subscriptions.Click, subscriptions.PlanMonthly, "2027-03-01T00:00:00Z", "2027-04-01T00:00:00Z")
	queued := grant(subscriptions.Payme, subscriptions.PlanMonthly, "2027-04-01T00:00:00Z", "2027-05-01T00:00:00Z")
	oldPaid := grant(subscriptions.Click, subscriptions.PlanMonthly, "2027-01-01T00:00:00Z", "2027-02-01T00:00:00Z")
	refunded := grant(subscriptions.Payme, subscriptions.PlanYearly, "2027-02-01T00:00:00Z", "2028-02-01T00:00:00Z")
	refunded.RevokedAt = ptr(at("2027-02-20T00:00:00Z"))
	store := grant(subscriptions.GooglePlay, subscriptions.PlanMonthly, "2027-03-05T00:00:00Z", "2027-04-05T00:00:00Z")
	store.AutoRenew = true

	cases := []struct {
		name      string
		grants    []subscriptions.Grant
		premium   bool
		state     subscriptions.State
		source    subscriptions.Source
		endsAt    string
		autoRenew bool
		trialUsed bool
	}{
		{name: "no grant", state: subscriptions.StateNone},
		{name: "a running trial", grants: []subscriptions.Grant{trial}, premium: true, state: subscriptions.StateTrial, source: subscriptions.Trial, endsAt: "2027-03-15T00:00:00Z", trialUsed: true},
		{name: "a paid grant decides over a running trial", grants: []subscriptions.Grant{trial, monthly}, premium: true, state: subscriptions.StateActive, source: subscriptions.Click, endsAt: "2027-04-01T00:00:00Z", trialUsed: true},
		{name: "a queued payment extends the end", grants: []subscriptions.Grant{queued, monthly}, premium: true, state: subscriptions.StateActive, source: subscriptions.Click, endsAt: "2027-05-01T00:00:00Z"},
		{name: "a trial chained to a payment", grants: []subscriptions.Grant{trial, grant(subscriptions.Click, subscriptions.PlanMonthly, "2027-03-15T00:00:00Z", "2027-04-15T00:00:00Z")}, premium: true, state: subscriptions.StateTrial, source: subscriptions.Trial, endsAt: "2027-04-15T00:00:00Z", trialUsed: true},
		{name: "a store subscription that renews", grants: []subscriptions.Grant{store}, premium: true, state: subscriptions.StateActive, source: subscriptions.GooglePlay, endsAt: "2027-04-05T00:00:00Z", autoRenew: true},
		{name: "ended by time", grants: []subscriptions.Grant{oldPaid}, state: subscriptions.StateExpired, source: subscriptions.Click, endsAt: "2027-02-01T00:00:00Z"},
		{name: "taken back last", grants: []subscriptions.Grant{oldPaid, refunded}, state: subscriptions.StateRefunded, source: subscriptions.Payme, endsAt: "2027-02-20T00:00:00Z"},
		{name: "a refund does not end a running grant", grants: []subscriptions.Grant{refunded, monthly}, premium: true, state: subscriptions.StateActive, source: subscriptions.Click, endsAt: "2027-04-01T00:00:00Z"},
		{name: "a gap: the queued grant does not hold now", grants: []subscriptions.Grant{oldPaid, queued}, state: subscriptions.StateExpired, source: subscriptions.Click, endsAt: "2027-02-01T00:00:00Z"},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			st := subscriptions.StatusOf(c.grants, now)
			if st.Premium != c.premium || st.State != c.state || st.AutoRenew != c.autoRenew || st.TrialUsed != c.trialUsed {
				t.Fatalf("got premium %t state %s autoRenew %t trialUsed %t, want %t %s %t %t", st.Premium, st.State, st.AutoRenew, st.TrialUsed, c.premium, c.state, c.autoRenew, c.trialUsed)
			}
			if c.endsAt == "" {
				if st.EndsAt != nil || st.Source != nil {
					t.Fatalf("got an end %v or a source %v, want none", st.EndsAt, st.Source)
				}
				return
			}
			if st.EndsAt == nil || !st.EndsAt.Equal(at(c.endsAt)) || st.Source == nil || *st.Source != c.source {
				t.Fatalf("got end %v source %v, want %s %s", st.EndsAt, st.Source, c.endsAt, c.source)
			}
		})
	}
}

func TestTheStateAtTheEdgesOfAPeriod(t *testing.T) {
	t.Parallel()
	g := grant(subscriptions.Click, subscriptions.PlanMonthly, "2027-03-01T00:00:00Z", "2027-04-01T00:00:00Z")
	for _, c := range []struct {
		now     string
		premium bool
	}{
		{"2027-02-28T23:59:59Z", false}, // not started: queued, decides nothing yet
		{"2027-03-01T00:00:00Z", true},  // the start belongs to the period
		{"2027-03-31T23:59:59Z", true},
		{"2027-04-01T00:00:00Z", false}, // the end does not
	} {
		if got := subscriptions.StatusOf([]subscriptions.Grant{g}, at(c.now)).Premium; got != c.premium {
			t.Errorf("at %s: premium %t, want %t", c.now, got, c.premium)
		}
	}
}

func TestAMonthIsACalendarMonth(t *testing.T) {
	t.Parallel()
	for _, c := range []struct{ from, plan, want string }{
		{"2027-01-15T10:30:00Z", "monthly", "2027-02-15T10:30:00Z"},
		{"2027-01-31T10:30:00Z", "monthly", "2027-02-28T10:30:00Z"}, // no 31 February: its last day
		{"2028-01-31T10:30:00Z", "monthly", "2028-02-29T10:30:00Z"}, // a leap year
		{"2027-12-31T23:00:00Z", "monthly", "2028-01-31T23:00:00Z"}, // over the year's end
		{"2027-03-31T00:00:00Z", "monthly", "2027-04-30T00:00:00Z"},
		{"2027-05-10T08:00:00Z", "yearly", "2028-05-10T08:00:00Z"},
		{"2028-02-29T08:00:00Z", "yearly", "2029-02-28T08:00:00Z"},
	} {
		if got := subscriptions.PeriodEnd(subscriptions.Plan(c.plan), at(c.from)); !got.Equal(at(c.want)) {
			t.Errorf("%s + %s = %s, want %s", c.from, c.plan, got.Format(time.RFC3339), c.want)
		}
	}
}
