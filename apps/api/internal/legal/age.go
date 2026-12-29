package legal

import (
	"fmt"
	"strconv"
	"time"

	"lookly/internal/platform"
)

// MinimumAge is the youngest age Lookly is for, in whole years by the
// calendar (owner decision, 2026-12-28; ADR 0024). The birth date is the
// one the user typed, checked against no document: an account there is
// reason to believe is a minor's is blocked by an admin (reason underage).
const MinimumAge = 18

// OldEnough reports whether someone born on birth is at least MinimumAge
// on today, both valid YYYY-MM-DD dates: the age goes up on the month and
// day of birth, so someone born on 29 February is a year older on 1 March in
// a year without one. Strings of this form compare as their dates do, and
// "YYYY-02-29" of a year without one sits between the 28th and 1 March.
func OldEnough(birth, today string) bool {
	year, err := strconv.Atoi(today[:4])
	if err != nil {
		return false
	}
	return birth <= fmt.Sprintf("%04d", year-MinimumAge)+today[4:]
}

// AgeStatus is what an account's birth date says about its use.
type AgeStatus string

const (
	// AgeOK: of someone old enough today, in Tashkent.
	AgeOK AgeStatus = "ok"
	// AgeMissing: the account has no birth date; the consent step asks.
	AgeMissing AgeStatus = "missing"
	// AgeUnder: of someone younger; the account cannot be used.
	AgeUnder AgeStatus = "under_age"
)

// AgeOf judges a stored birth date (nil: none) at the moment now.
func AgeOf(birth *time.Time, now time.Time) AgeStatus {
	switch {
	case birth == nil:
		return AgeMissing
	case OldEnough(birth.UTC().Format(time.DateOnly), platform.TashkentWall(now).Format(time.DateOnly)):
		return AgeOK
	}
	return AgeUnder
}
