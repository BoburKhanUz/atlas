package payments

import "testing"

func TestSomIsReadIntoTiyinWithoutFloats(t *testing.T) {
	t.Parallel()
	for in, want := range map[string]int64{
		"15000": 1_500_000, "15000.0": 1_500_000, "15000.00": 1_500_000, "15000.5": 1_500_050, "15000.05": 1_500_005,
		"0.01": 1, "99999999.99": 9_999_999_999,
		// 0.1 + 0.2 in floats is not 0.3: in tiyin it is exact.
		"0.30": 30,
	} {
		if got, ok := parseSom(in); !ok || got != want {
			t.Errorf("parseSom(%q) = %d, %t; want %d", in, got, ok, want)
		}
	}
	for _, in := range []string{"", "0", "0.00", "-1", "+1", "1.", ".5", "1.005", "1e5", "1,00", " 1", "1 ", "0x10", "1234567890123", "15000.00.00"} {
		if got, ok := parseSom(in); ok {
			t.Errorf("parseSom(%q) = %d, accepted", in, got)
		}
	}
}

func TestTiyinIsWrittenAsSomWithTwoDecimals(t *testing.T) {
	t.Parallel()
	for in, want := range map[int64]string{1_500_000: "15000.00", 1_500_005: "15000.05", 1: "0.01", 100: "1.00"} {
		if got := formatSom(in); got != want {
			t.Errorf("formatSom(%d) = %q, want %q", in, got, want)
		}
	}
}
