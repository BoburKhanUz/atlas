package platform_test

import (
	"testing"

	"lookly/internal/platform"
)

func TestNormalizeUzPhoneReadsTheUsualForms(t *testing.T) {
	t.Parallel()
	const want = "+998901234567"
	for _, in := range []string{
		"+998901234567",
		"998901234567",
		"901234567",
		"+998 90 123 45 67",
		"+998 (90) 123-45-67",
		"998-90-123-45-67",
		"90 123 45 67",
		"(90) 123 45 67",
		"  +998901234567  ",
	} {
		got, ok := platform.NormalizeUzPhone(in)
		if !ok || got != want {
			t.Errorf("%q: got %q, %v; want %q", in, got, ok, want)
		}
	}
}

func TestNormalizeUzPhoneRefusesEverythingElse(t *testing.T) {
	t.Parallel()
	for _, in := range []string{
		"",
		"+",
		"+7 916 123 45 67",  // another country
		"+79161234567",      // another country, 11 digits
		"+997901234567",     // not 998
		"+90123456",         // 8 digits
		"90123456",          // 8 digits
		"9012345678",        // 10 digits
		"9989012345678",     // 13 digits
		"+901234567",        // 9 digits after a plus: the country is missing
		"0998901234567",     // a leading 0
		"00998901234567",    // the international prefix
		"998 90 123 45 6x",  // a letter
		"99890+1234567",     // a plus in the middle
		"++998901234567",    // two pluses
		"9٩801234567",       // an Arabic-Indic digit
		"+998 90 1234567",   // a no-break space
		"+998.90.123.45.67", // dots
		"+998901234567\n",   // a new line
	} {
		if got, ok := platform.NormalizeUzPhone(in); ok {
			t.Errorf("%q: accepted as %q", in, got)
		}
	}
}

func TestValidUzPhoneIsOnlyTheStoredForm(t *testing.T) {
	t.Parallel()
	if !platform.ValidUzPhone("+998901234567") {
		t.Error("the stored form is not valid")
	}
	for _, s := range []string{"998901234567", "901234567", "+998 90 123 45 67", ""} {
		if platform.ValidUzPhone(s) {
			t.Errorf("%q is valid", s)
		}
	}
}

func TestMaskPhoneKeepsTheOperatorAndTheLastTwoDigits(t *testing.T) {
	t.Parallel()
	if got := platform.MaskPhone("+998901234567"); got != "+99890*****67" {
		t.Errorf("got %q", got)
	}
	for _, s := range []string{"901234567", "", "secret text"} {
		if got := platform.MaskPhone(s); got != "[phone]" {
			t.Errorf("%q masked as %q", s, got)
		}
	}
}

func TestMaskEmailKeepsTheFirstCharacterAndTheDomain(t *testing.T) {
	t.Parallel()
	for in, want := range map[string]string{
		"ali@mail.uz": "a***@mail.uz", "x@mail.uz": "x***@mail.uz", "шали@mail.uz": "ш***@mail.uz", `"a@b"@mail.uz`: `"***@mail.uz`,
		"": "[email]", "ali": "[email]", "@mail.uz": "[email]", "ali@": "[email]",
	} {
		if got := platform.MaskEmail(in); got != want {
			t.Errorf("%q masked as %q, want %q", in, got, want)
		}
	}
}
