// Package subscriptions keeps the users' Premium (B11, docs/plan/B11.md):
// the grants a trial, a website payment or a store subscription makes,
// the state they add up to, and what a user may use because of it (the
// limits of their tier, the Premium-only features).
//
// Premium is computed from the grants at the time it is asked: no job
// expires anything. While payments are off for an account (the admin
// panel's audience, ADR 0023), nothing here changes what it may use.
package subscriptions

import (
	"slices"
	"time"
)

// Source is what gave a grant.
type Source string

const (
	Trial      Source = "trial"
	Click      Source = "click"
	Payme      Source = "payme"
	PayX       Source = "payx"
	GooglePlay Source = "google_play"
	AppStore   Source = "app_store"
)

// Environment is where a grant's money came from.
type Environment string

const (
	// Production: real money (or the trial, which takes none).
	Production Environment = "production"
	// Sandbox: a store's test purchase (Apple's Sandbox, Google's test
	// purchase). It counts only for a test account (ADR 0023).
	Sandbox Environment = "sandbox"
)

// Plan is how long a paid grant runs.
type Plan string

const (
	PlanTrial   Plan = "trial"
	PlanMonthly Plan = "monthly"
	PlanYearly  Plan = "yearly"
)

// State is a user's subscription state.
type State string

const (
	StateNone     State = "none"
	StateTrial    State = "trial"
	StateActive   State = "active"
	StateExpired  State = "expired"
	StateRefunded State = "refunded"
)

// TrialDays is the trial's length (owner decision 2026-12-23).
const TrialDays = 7

// Grant is one grant of Premium as the state reads it.
type Grant struct {
	ID        string
	Source    Source
	Plan      Plan
	StartsAt  time.Time
	EndsAt    time.Time
	AutoRenew bool
	// RevokedAt is when the grant was taken back; nil while it stands.
	RevokedAt *time.Time
	// Test: a test purchase's.
	Test bool
}

func (g Grant) active() bool { return g.RevokedAt == nil }

// runs: the grant gives Premium at t.
func (g Grant) runs(t time.Time) bool {
	return g.active() && !t.Before(g.StartsAt) && t.Before(g.EndsAt)
}

// end is when the grant stopped giving Premium: its end, or when it was
// taken back if that was earlier.
func (g Grant) end() time.Time {
	if g.RevokedAt != nil && g.RevokedAt.Before(g.EndsAt) {
		return *g.RevokedAt
	}
	return g.EndsAt
}

// Status is what a user's grants add up to at a time.
type Status struct {
	// Premium: a grant runs now.
	Premium bool
	State   State
	// The grant that decides the state; nil for none.
	Source    *Source
	Plan      *Plan
	EndsAt    *time.Time
	AutoRenew bool
	// Test: that grant is a test purchase's.
	Test bool
	// TrialUsed: the account had its trial.
	TrialUsed bool
}

// StatusOf is the status of the grants at now.
//
//   - While a grant runs: Premium. A running paid grant decides over a
//     running trial (state active); the end is that of the run of grants
//     that follow each other from now (a payment made while Premium runs
//     starts at the end of what ran).
//   - Otherwise the grant that stopped last decides: refunded when it was
//     taken back, expired when it ended by time; none without grants.
func StatusOf(grants []Grant, now time.Time) Status {
	var st Status
	for _, g := range grants {
		if g.Source == Trial {
			st.TrialUsed = true
		}
	}
	var decisive *Grant
	for i := range grants {
		g := &grants[i]
		if !g.runs(now) {
			continue
		}
		switch {
		case decisive == nil,
			decisive.Source == Trial && g.Source != Trial,
			(decisive.Source == Trial) == (g.Source == Trial) && g.EndsAt.After(decisive.EndsAt):
			decisive = g
		}
	}
	if decisive != nil {
		st.Premium = true
		st.State = StateActive
		if decisive.Source == Trial {
			st.State = StateTrial
		}
		end := chainEnd(grants, now)
		st.Source, st.Plan, st.EndsAt, st.AutoRenew = &decisive.Source, &decisive.Plan, &end, decisive.AutoRenew
		st.Test = decisive.Test
		return st
	}
	var last *Grant
	for i := range grants {
		g := &grants[i]
		if g.StartsAt.After(now) && g.active() {
			continue // queued behind a gap: it decides when it starts
		}
		if last == nil || g.end().After(last.end()) {
			last = g
		}
	}
	if last == nil {
		st.State = StateNone
		return st
	}
	st.State = StateExpired
	if !last.active() {
		st.State = StateRefunded
	}
	end := last.end()
	st.Source, st.Plan, st.EndsAt, st.Test = &last.Source, &last.Plan, &end, last.Test
	return st
}

// chainEnd is the end of the run of active grants that holds now: the
// latest end among the running ones, extended by every active grant that
// starts before (or as) the run ends.
func chainEnd(grants []Grant, now time.Time) time.Time {
	active := slices.DeleteFunc(slices.Clone(grants), func(g Grant) bool { return !g.active() })
	slices.SortFunc(active, func(a, b Grant) int { return a.StartsAt.Compare(b.StartsAt) })
	var end time.Time
	for _, g := range active {
		if g.runs(now) && g.EndsAt.After(end) {
			end = g.EndsAt
		}
	}
	for changed := true; changed; {
		changed = false
		for _, g := range active {
			if !g.StartsAt.After(end) && g.EndsAt.After(end) {
				end, changed = g.EndsAt, true
			}
		}
	}
	return end
}

// AddMonths is t plus n calendar months in UTC, on the same day of the
// month, or on the month's last day when it has no such day (31 January
// plus a month is the end of February), at the same time of day.
func AddMonths(t time.Time, n int) time.Time {
	t = t.UTC()
	y, m, d := t.Date()
	first := time.Date(y, m+time.Month(n), 1, t.Hour(), t.Minute(), t.Second(), t.Nanosecond(), time.UTC)
	last := first.AddDate(0, 1, -1).Day()
	return first.AddDate(0, 0, min(d, last)-1)
}

// PeriodEnd is when a paid grant of the plan that starts at start ends.
func PeriodEnd(plan Plan, start time.Time) time.Time {
	if plan == PlanYearly {
		return AddMonths(start, 12)
	}
	return AddMonths(start, 1)
}
