package legal_test

import (
	"testing"
	"time"

	"lookly/internal/legal"
)

func TestOldEnough(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		name, birth, today string
		want               bool
	}{
		{"the eighteenth birthday", "2008-12-28", "2026-12-28", true},
		{"the day before it", "2008-12-29", "2026-12-28", false},
		{"seventeen", "2009-06-01", "2026-12-28", false},
		{"thirteen, the age before this rule", "2013-12-28", "2026-12-28", false},
		{"long an adult", "1900-01-01", "2026-12-28", true},
		{"born today", "2026-12-28", "2026-12-28", false},
		{"29 February, on 28 February of a year without one", "2008-02-29", "2026-02-28", false},
		{"29 February, on 1 March of a year without one", "2008-02-29", "2026-03-01", true},
		{"29 February, on 29 February of a leap year", "2010-02-28", "2028-02-29", true},
		{"1 March, on 29 February of a leap year", "2010-03-01", "2028-02-29", false},
		{"a new year's day", "2009-01-01", "2026-12-31", false},
	} {
		if got := legal.OldEnough(c.birth, c.today); got != c.want {
			t.Errorf("%s: OldEnough(%s, %s) = %v, want %v", c.name, c.birth, c.today, got, c.want)
		}
	}
}

// The day is Tashkent's (UTC+5), whatever the server's is.
func TestAgeOf(t *testing.T) {
	t.Parallel()
	birth := time.Date(2008, 12, 28, 0, 0, 0, 0, time.UTC)
	before := time.Date(2026, 12, 27, 18, 59, 59, 0, time.UTC)
	for _, c := range []struct {
		name  string
		birth *time.Time
		now   time.Time
		want  legal.AgeStatus
	}{
		{"no birth date", nil, before, legal.AgeMissing},
		{"a second before midnight in Tashkent", &birth, before, legal.AgeUnder},
		{"midnight in Tashkent", &birth, before.Add(time.Second), legal.AgeOK},
	} {
		if got := legal.AgeOf(c.birth, c.now); got != c.want {
			t.Errorf("%s: %s, want %s", c.name, got, c.want)
		}
	}
}
