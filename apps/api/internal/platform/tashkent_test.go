package platform_test

import (
	"testing"
	"time"

	"lookly/internal/platform"
)

// The day changes at 19:00 UTC (midnight in Tashkent), whatever zone the
// time is given in.
func TestTashkentWall(t *testing.T) {
	t.Parallel()
	newYork := time.FixedZone("EST", -5*60*60)
	for _, tc := range []struct {
		at   time.Time
		want string
	}{
		{time.Date(2026, 12, 3, 18, 59, 59, 0, time.UTC), "2026-12-03 23:59:59"},
		{time.Date(2026, 12, 3, 19, 0, 0, 0, time.UTC), "2026-12-04 00:00:00"},
		{time.Date(2026, 12, 31, 19, 30, 0, 0, time.UTC), "2027-01-01 00:30:00"},
		{time.Date(2026, 12, 3, 14, 0, 0, 0, newYork), "2026-12-04 00:00:00"},
	} {
		if got := platform.TashkentWall(tc.at).Format(time.DateTime); got != tc.want {
			t.Errorf("TashkentWall(%v) = %s, want %s", tc.at, got, tc.want)
		}
	}
}
