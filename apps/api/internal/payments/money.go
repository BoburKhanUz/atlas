package payments

import (
	"fmt"
	"strconv"
	"strings"
)

// Money is integer tiyin (1 so‘m = 100 tiyin) everywhere: never a float.

// parseSom reads an amount in so‘m as Click writes it ("15000", "15000.0",
// "15000.00") into tiyin. ok is false for anything else: a sign, more than
// two decimals, a value that is not a positive whole number of tiyin, or
// too large.
func parseSom(s string) (tiyin int64, ok bool) {
	whole, frac, hasFrac := strings.Cut(s, ".")
	if whole == "" || len(whole) > 12 || !digits(whole) || (hasFrac && (len(frac) == 0 || len(frac) > 2 || !digits(frac))) {
		return 0, false
	}
	som, err := strconv.ParseInt(whole, 10, 64)
	if err != nil {
		return 0, false
	}
	var t int64
	if hasFrac {
		if len(frac) == 1 {
			frac += "0"
		}
		t, _ = strconv.ParseInt(frac, 10, 64)
	}
	total := som*100 + t
	return total, total > 0
}

func digits(s string) bool {
	for _, r := range s {
		if r < '0' || r > '9' {
			return false
		}
	}
	return true
}

// formatSom writes tiyin as so‘m with two decimals ("15000.00"), as Click's
// payment link takes the amount.
func formatSom(tiyin int64) string {
	return fmt.Sprintf("%d.%02d", tiyin/100, tiyin%100)
}
