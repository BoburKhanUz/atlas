package clienterrors

import (
	"strings"
	"testing"
)

// A phone number quoted by an error text is neither logged nor stored,
// however it is written; numbers that are not phone numbers stay readable.
func TestPhoneNumbersAreRemoved(t *testing.T) {
	t.Parallel()
	const gone = "[REDACTED_PHONE]"
	for _, number := range []string{
		"+998901234567", "998901234567", "901234567",
		"+998 90 123 45 67", "+998 (90) 123-45-67", "+998-90-123-45-67", "998(90)1234567", "+998\u00a090\u00a0123\u00a045\u00a067",
		"(90) 123-45-67", "90 123 45 67", "90-123-45-67", "90 1234567", "%2B998901234567", "+998.90.123.45.67",
	} {
		for _, around := range [][2]string{{"", ""}, {"no user ", " found"}, {`{"phone":"`, `"}`}, {"(", ")"}, {"phone=", ", code 409"}, {"at 12:30, ", "."}} {
			in, want := around[0]+number+around[1], around[0]+gone+around[1]
			if got := Scrub(in); got != want {
				t.Errorf("Scrub(%q) = %q, want %q", in, got, want)
			}
			if got := redact(in); got != want {
				t.Errorf("redact(%q) = %q, want %q", in, got, want)
			}
		}
	}
	two := "+998901234567 -> 93 555 00 11, +998 97 777 77 77"
	if got := Scrub(two); got != gone+" -> "+gone+", "+gone {
		t.Errorf("several numbers: %q", got)
	}
	if got := Scrub("+998901234567ga yuborilmadi"); got != gone+"ga yuborilmadi" {
		t.Errorf("a number with a suffix: %q", got)
	}
}

func TestOrdinaryNumbersStay(t *testing.T) {
	t.Parallel()
	for _, s := range []string{
		"HTTP 503 after 1500 ms", "main.dart:901:23", "package:lookly/x.dart 90:123", "line 90 column 123",
		"at 1798601536", "at 1798601536008", "at 2026-12-30T07:00:00.901234567Z", "2026-12-30 07:00:00.123", "2026-12-30 12-34-56",
		"id 1234567890123", "Instance of 'Foo'#901234567", "hash a901234567", "901234567f3", "order_901234567", "0x901234567",
		"host 90.123.45.67:8080", "size 90 123 px", "1901234567", "9012345678", "9989012345678", "1.0.0+901234567", "offset -901234567", "0.998901234567",
		"RangeError (index): 90 is not in 0..12", "123456789 bytes",
	} {
		if got := redact(Scrub(s)); got != s {
			t.Errorf("%q became %q", s, got)
		}
	}
}

// The rule reaches the log line and the stored copy, the stack included.
func TestAReportsTextsLoseTheirPhoneNumbers(t *testing.T) {
	t.Parallel()
	stack, route := "#0 send (+998 90 123-45-67)", "/profile/901234567"
	got := clean(Report{ErrorType: "Conflict 998901234567", Message: "(90) 123 45 67 is taken", Stack: &stack, Route: &route})
	all := strings.Join([]string{got.ErrorType, got.Message, *got.Stack, *got.Route}, "|")
	if want := "Conflict [REDACTED_PHONE]|[REDACTED_PHONE] is taken|#0 send ([REDACTED_PHONE])|/profile/[REDACTED_PHONE]"; all != want {
		t.Errorf("%q, want %q", all, want)
	}
}
