// Package appversion reads and compares the versions of the mobile app: the
// oldest one the server still serves (LOOKLY_MIN_APP_VERSION) and the one an
// app names in its requests (X-Lookly-App-Version, docs/plan/M7.md).
package appversion

import (
	"errors"
	"fmt"
	"regexp"
)

// Version is a store version, major.minor.patch. A build number is not part
// of it: the minimum is a store version, and two builds of one version are
// the same version here.
type Version struct {
	Major, Minor, Patch int
}

func (v Version) String() string { return fmt.Sprintf("%d.%d.%d", v.Major, v.Minor, v.Patch) }

// OlderThan: v comes before other.
func (v Version) OlderThan(other Version) bool {
	if v.Major != other.Major {
		return v.Major < other.Major
	}
	if v.Minor != other.Minor {
		return v.Minor < other.Minor
	}
	return v.Patch < other.Patch
}

// A part is 0 or a number without leading zeros, at most four digits;
// the build number, when an app sends one, at most nine digits.
const part = `(0|[1-9][0-9]{0,3})`

var (
	minimumPattern = regexp.MustCompile(`^` + part + `\.` + part + `\.` + part + `$`)
	clientPattern  = regexp.MustCompile(`^` + part + `\.` + part + `\.` + part + `(?:\+[0-9]{1,9})?$`)
)

// ErrNotAVersion: the value is not x.y.z with each part from 0 to 9999.
var ErrNotAVersion = errors.New("must be a version x.y.z, such as 1.2.0 (each part 0 to 9999, no build number)")

// ParseMinimum reads the minimum version of the configuration: exactly
// x.y.z.
func ParseMinimum(s string) (Version, error) {
	m := minimumPattern.FindStringSubmatch(s)
	if m == nil {
		return Version{}, ErrNotAVersion
	}
	return fromParts(m[1:4]), nil
}

// ParseClient reads the version an app names: x.y.z with an optional build
// number (0.1.0+1, as pubspec.yaml writes it). ok is false for anything else.
func ParseClient(s string) (v Version, ok bool) {
	m := clientPattern.FindStringSubmatch(s)
	if m == nil {
		return Version{}, false
	}
	return fromParts(m[1:4]), true
}

// fromParts reads the three parts the pattern matched: up to four ASCII
// digits each, so the arithmetic cannot overflow.
func fromParts(parts []string) Version {
	n := func(s string) int {
		v := 0
		for _, d := range s {
			v = v*10 + int(d-'0')
		}
		return v
	}
	return Version{Major: n(parts[0]), Minor: n(parts[1]), Patch: n(parts[2])}
}
