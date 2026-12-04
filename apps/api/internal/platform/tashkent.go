package platform

import "time"

// TashkentOffset is Uzbekistan's time: UTC+5, no daylight saving time. A
// "day" in Lookly (the daily upload limit, "today" for a birth date; the AI
// quota's day, in its SQL) is the calendar day there.
const TashkentOffset = 5 * time.Hour

// TashkentWall returns t as Tashkent's wall clock shows it, as a UTC time
// value: its date is the Tashkent date, and Truncate(24 * time.Hour) on it is
// Tashkent's midnight.
func TashkentWall(t time.Time) time.Time { return t.UTC().Add(TashkentOffset) }
