package appsettings_test

import (
	"slices"
	"strings"
	"testing"

	"lookly/internal/appsettings"
)

// value is what a field of Support says: "" for null.
func value(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}

// check reads one stored setting and says whether it is served as is (true)
// or as null and named as invalid (false).
func check(t *testing.T, key, stored string, served bool) {
	t.Helper()
	s, invalid := appsettings.SupportFrom(map[string]string{key: stored})
	got := map[string]string{
		appsettings.KeySupportEmail:    value(s.Email),
		appsettings.KeySupportTelegram: value(s.Telegram),
		appsettings.KeySupportFAQURL:   value(s.FAQURL),
	}
	for k, v := range got {
		switch {
		case k == key && served && v != stored:
			t.Errorf("%s = %q: served %q, want it as is", key, stored, v)
		case k == key && !served && v != "":
			t.Errorf("%s = %q: served %q, want null", key, stored, v)
		case k != key && v != "":
			t.Errorf("%s = %q: %s is %q, want null", key, stored, k, v)
		}
	}
	if wantInvalid := !served; slices.Equal(invalid, []string{key}) != wantInvalid || (!wantInvalid && len(invalid) != 0) {
		t.Errorf("%s = %q: invalid %v", key, stored, invalid)
	}
}

func TestTheEmailMustBeAnAddress(t *testing.T) {
	t.Parallel()
	// address is an address of n characters (n ≥ 196).
	address := func(n int) string {
		a := strings.Repeat("a", 64) + "@" + strings.Repeat("b", 63) + "." + strings.Repeat("c", 63) + "."
		a += strings.Repeat("d", n-len(a)-len(".uz")) + ".uz"
		if len(a) != n {
			t.Fatalf("address of %d characters has %d", n, len(a))
		}
		return a
	}
	for _, c := range []struct {
		stored string
		served bool
	}{
		{"support@lookly.uz", true},
		{"yordam.lookly+app@mail.lookly.uz", true},
		{address(254), true}, // the longest
		{address(255), false},
		{"o'g'il_1@example.com", true},
		{"", false},
		{" ", false},
		{"support", false},
		{"support@", false},
		{"@lookly.uz", false},
		{"support@lookly", false},
		{"support@@lookly.uz", false},
		{"support@lookly.u", false},
		{" support@lookly.uz", false},
		{"support@lookly.uz ", false},
		{"Lookly <support@lookly.uz>", false},
		{"mailto:support@lookly.uz", false},
		{".support@lookly.uz", false},
		{"sup..port@lookly.uz", false},
		{"support.@lookly.uz", false},
		{"yordam@lookly.oʻz", false},
		{"support@lookly.uz\nBcc: x@y.uz", false},
	} {
		check(t, appsettings.KeySupportEmail, c.stored, c.served)
	}
}

func TestTheTelegramUsernameIsServedWithoutTheAt(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		stored string
		served bool
	}{
		{"lookly", true},
		{"Lookly_UZ_2026", true},
		{"abcde", true},                  // 5: the shortest
		{strings.Repeat("a", 32), true},  // 32: the longest
		{"abcd", false},                  // 4
		{strings.Repeat("a", 33), false}, // 33
		{"", false},
		{"@lookly", false},
		{"lookly bot", false},
		{"look-ly", false},
		{"look.ly", false},
		{"https://t.me/lookly", false},
		{"t.me/lookly", false},
		{"lookly\n", false},
		{"lookly/../x", false},
		{"lookly?start=1", false},
		{"lookʻly", false},
		{"лукли_бот", false},
	} {
		check(t, appsettings.KeySupportTelegram, c.stored, c.served)
	}
}

func TestTheFAQLinkMustBeAnAbsoluteHTTPSURL(t *testing.T) {
	t.Parallel()
	long := "https://lookly.uz/" + strings.Repeat("a", 2048-len("https://lookly.uz/"))
	for _, c := range []struct {
		stored string
		served bool
	}{
		{"https://lookly.uz/#savollar", true},
		{"https://lookly.uz", true},
		{"https://help.lookly.uz:8443/savollar?til=uz&b=1#top", true},
		{"https://lookly.uz/yordam/%D2%B3", true},
		{long, true},        // 2048: the longest
		{long + "a", false}, // 2049
		{"", false},
		{"http://lookly.uz/#savollar", false},
		{"HTTPS://lookly.uz/", false},
		{"lookly.uz/#savollar", false},
		{"//lookly.uz/#savollar", false},
		{"/#savollar", false},
		{"#savollar", false},
		{"https://", false},
		{"https:///savollar", false},
		{"https://:443/", false},
		{"https:lookly.uz", false},
		{"https://user:pass@lookly.uz/", false},
		{"https://lookly.uz/ yordam", false},
		{" https://lookly.uz/", false},
		{"https://lookly.uz/\n", false},
		{"https://lookly.uz/savolʻlar", false},
		{"https://look ly.uz/", false},
		{"javascript:alert(1)", false},
		{"ftp://lookly.uz/", false},
		{"mailto:support@lookly.uz", false},
	} {
		check(t, appsettings.KeySupportFAQURL, c.stored, c.served)
	}
}

func TestMissingSettingsAreNullAndAllThreeAreRead(t *testing.T) {
	t.Parallel()
	if s, invalid := appsettings.SupportFrom(nil); s.Email != nil || s.Telegram != nil || s.FAQURL != nil || len(invalid) != 0 {
		t.Errorf("nothing stored: %+v %v", s, invalid)
	}
	s, invalid := appsettings.SupportFrom(map[string]string{
		"support.email":    "support@lookly.uz",
		"support.telegram": "lookly_uz",
		"support.faqUrl":   "https://lookly.uz/#savollar",
		"support.other":    "ignored",
	})
	if value(s.Email) != "support@lookly.uz" || value(s.Telegram) != "lookly_uz" || value(s.FAQURL) != "https://lookly.uz/#savollar" || len(invalid) != 0 {
		t.Errorf("all three: %+v %v", s, invalid)
	}
	s, invalid = appsettings.SupportFrom(map[string]string{
		"support.email":    "nope",
		"support.telegram": "@lookly_uz",
		"support.faqUrl":   "http://lookly.uz",
	})
	if s.Email != nil || s.Telegram != nil || s.FAQURL != nil {
		t.Errorf("all invalid: %+v", s)
	}
	if !slices.Equal(invalid, []string{"support.email", "support.faqUrl", "support.telegram"}) {
		t.Errorf("invalid %v, want every key, sorted", invalid)
	}
	if got := appsettings.SupportKeys(); !slices.Equal(got, []string{"support.email", "support.faqUrl", "support.telegram"}) {
		t.Errorf("SupportKeys %v", got)
	}
}

func TestAMonthlyAIBudgetIsAWholeNumberOfOneTo100000Dollars(t *testing.T) {
	t.Parallel()
	for stored, want := range map[string]int{"1": 1, "10": 10, "99999": 99999, "100000": 100000} {
		if got, ok := appsettings.MonthlyAIBudgetFrom(stored); !ok || got != want {
			t.Errorf("%q: %d %t, want %d", stored, got, ok, want)
		}
	}
	for _, stored := range []string{"", "0", "-5", "+5", "007", "100001", "999999", "12.5", "1e3", " 10", "10 ", "ten", "١٠"} {
		if got, ok := appsettings.MonthlyAIBudgetFrom(stored); ok {
			t.Errorf("%q: served as %d, want not valid", stored, got)
		}
	}
}
