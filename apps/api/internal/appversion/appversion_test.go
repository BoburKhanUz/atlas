package appversion_test

import (
	"testing"

	"lookly/internal/appversion"
)

func TestParseMinimum(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		in   string
		want string // "" = refused
	}{
		{"1.2.0", "1.2.0"},
		{"0.1.0", "0.1.0"},
		{"9999.9999.9999", "9999.9999.9999"},
		{"10.0.3", "10.0.3"},
		{"", ""},
		{"1.2", ""},
		{"1.2.0.4", ""},
		{"1.2.0+5", ""}, // the minimum is a store version, without a build number
		{"v1.2.0", ""},
		{" 1.2.0", ""},
		{"1.2.0 ", ""},
		{"1.-2.0", ""},
		{"1.2.x", ""},
		{"10000.0.0", ""},
		{"01.2.0", ""}, // no leading zeros: "01" and "1" would be the same version written twice
		{"1.2.٣", ""},  // only ASCII digits
	} {
		v, err := appversion.ParseMinimum(c.in)
		switch {
		case c.want == "" && err == nil:
			t.Errorf("ParseMinimum(%q) = %v, want refused", c.in, v)
		case c.want != "" && err != nil:
			t.Errorf("ParseMinimum(%q): %v", c.in, err)
		case c.want != "" && v.String() != c.want:
			t.Errorf("ParseMinimum(%q) = %v, want %s", c.in, v, c.want)
		}
	}
}

func TestParseClient(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		in   string
		want string // "" = not a version
	}{
		{"0.1.0+1", "0.1.0"},
		{"1.2.0", "1.2.0"},
		{"1.2.3+456789012", "1.2.3"},
		{"1.2.3+", ""},
		{"1.2.3+x", ""},
		{"1.2.3+1234567890", ""}, // a build number over 9 digits
		{"1.2", ""},
		{"", ""},
		{"1.2.3-beta", ""},
		{"1.2.3+1 ", ""},
		{"99999.0.0", ""},
	} {
		v, ok := appversion.ParseClient(c.in)
		switch {
		case c.want == "" && ok:
			t.Errorf("ParseClient(%q) = %v, want not a version", c.in, v)
		case c.want != "" && !ok:
			t.Errorf("ParseClient(%q): not a version", c.in)
		case c.want != "" && v.String() != c.want:
			t.Errorf("ParseClient(%q) = %v, want %s", c.in, v, c.want)
		}
	}
}

func TestOlderThan(t *testing.T) {
	t.Parallel()
	minimum, err := appversion.ParseMinimum("1.2.0")
	if err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct {
		client string
		older  bool
	}{
		{"1.1.9+99", true},
		{"0.9.9", true},
		{"1.1.10", true},
		{"1.2.0+1", false}, // at the minimum: the build number does not count
		{"1.2.0", false},
		{"1.2.1", false},
		{"1.10.0", false}, // numbers, not text: 10 > 2
		{"2.0.0", false},
	} {
		v, ok := appversion.ParseClient(c.client)
		if !ok {
			t.Fatalf("%q", c.client)
		}
		if got := v.OlderThan(minimum); got != c.older {
			t.Errorf("%s older than 1.2.0: %v, want %v", c.client, got, c.older)
		}
	}
}
