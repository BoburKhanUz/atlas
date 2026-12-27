package platform

import (
	"strings"
	"unicode/utf8"
)

// Uzbek phone numbers (B9, docs/plan/B9.md; owner decision of 2026-12-07:
// +998 numbers only). A number is stored and answered as "+998" and 9
// digits; the operator code is not checked (the list changes).

// PhonePrefix is Uzbekistan's country code with its plus.
const PhonePrefix = "+998"

// NormalizeUzPhone reads a phone number as people type it: spaces, dashes
// and parentheses are ignored, a "+" may only come first, and what is left
// must be 998 and 9 digits, or (without the "+") the 9 digits alone. Only
// ASCII digits count. It returns the number as "+998XXXXXXXXX".
func NormalizeUzPhone(input string) (string, bool) {
	var digits strings.Builder
	plus := false
	for i, r := range input {
		switch {
		case r >= '0' && r <= '9':
			digits.WriteRune(r)
		case r == ' ' || r == '-' || r == '(' || r == ')':
		case r == '+' && digits.Len() == 0 && !plus && strings.TrimLeft(input[:i], " ") == "":
			plus = true
		default:
			return "", false
		}
	}
	d := digits.String()
	switch {
	case len(d) == 12 && strings.HasPrefix(d, "998"):
		return "+" + d, true
	case len(d) == 9 && !plus:
		return PhonePrefix + d, true
	}
	return "", false
}

// ValidUzPhone reports whether s is a number as NormalizeUzPhone returns it.
func ValidUzPhone(s string) bool {
	n, ok := NormalizeUzPhone(s)
	return ok && n == s
}

// MaskEmail is an address as the admin panel shows it where the whole one is
// not needed: its first character and its domain ("a***@mail.uz"). Anything
// that is not an address is masked whole.
func MaskEmail(email string) string {
	at := strings.LastIndexByte(email, '@')
	if at < 1 || at == len(email)-1 {
		return "[email]"
	}
	_, size := utf8.DecodeRuneInString(email)
	return email[:size] + "***" + email[at:]
}

// MaskPhone is a number as logs and error reports may carry it: the country
// and operator codes and the last two digits ("+99890*****67"). Anything
// that is not a normalised number is masked whole.
func MaskPhone(phone string) string {
	if !ValidUzPhone(phone) {
		return "[phone]"
	}
	return phone[:6] + "*****" + phone[11:]
}
