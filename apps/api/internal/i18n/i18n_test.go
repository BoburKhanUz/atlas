package i18n_test

import (
	"context"
	"strings"
	"testing"

	"lookly/internal/i18n"
)

func TestNegotiate(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name   string
		header []string
		want   i18n.Lang
	}{
		{"no header", nil, i18n.Uzbek},
		{"empty", []string{""}, i18n.Uzbek},
		{"uz", []string{"uz"}, i18n.Uzbek},
		{"en", []string{"en"}, i18n.English},
		{"ru", []string{"ru"}, i18n.Russian},
		{"a region", []string{"ru-RU"}, i18n.Russian},
		{"a script and a region", []string{"uz-Latn-UZ"}, i18n.Uzbek},
		{"the Cyrillic script is still Uzbek", []string{"uz-Cyrl"}, i18n.Uzbek},
		{"letter case", []string{"EN-gb"}, i18n.English},
		{"another language only", []string{"de-DE"}, i18n.Uzbek},
		{"another language first", []string{"de, ru;q=0.5"}, i18n.Russian},
		{"the highest weight wins", []string{"en;q=0.4, ru;q=0.8, uz;q=0.6"}, i18n.Russian},
		{"the first wins a tie", []string{"ru;q=0.5, en;q=0.5"}, i18n.Russian},
		{"no weight is 1", []string{"en, ru;q=0.9"}, i18n.English},
		{"q=0 excludes", []string{"ru;q=0, en;q=0.1"}, i18n.English},
		{"only q=0", []string{"ru;q=0"}, i18n.Uzbek},
		{"q=1.000", []string{"en;q=0.9, ru;q=1.000"}, i18n.Russian},
		{"spaces around the parameter", []string{"en ; q=0.2 , ru ;Q=0.3"}, i18n.Russian},
		{"a malformed weight is ignored", []string{"ru;q=1.5, en;q=0.1"}, i18n.English},
		{"a weight with four decimals is malformed", []string{"ru;q=0.0001, en;q=0.1"}, i18n.English},
		{"a negative weight is malformed", []string{"ru;q=-1, en;q=0.1"}, i18n.English},
		{"an empty weight is malformed", []string{"ru;q=, en;q=0.1"}, i18n.English},
		{"other parameters are ignored", []string{"ru;level=1;q=0.7, en;q=0.6"}, i18n.Russian},
		{"the wildcard gives nothing", []string{"*"}, i18n.Uzbek},
		{"the wildcard before en", []string{"*, en;q=0.5"}, i18n.English},
		{"several header lines are one list", []string{"de", "en;q=0.3, ru;q=0.2"}, i18n.English},
		{"empty members", []string{",, ,ru"}, i18n.Russian},
		{"a prefix of a language is not it", []string{"rus, english"}, i18n.Uzbek},
		{"a language tag with junk", []string{"ru_RU"}, i18n.Uzbek},
	}
	for _, c := range cases {
		if got := i18n.Negotiate(c.header...); got != c.want {
			t.Errorf("%s: Negotiate(%q) = %q, want %q", c.name, c.header, got, c.want)
		}
	}
}

// Only the first 32 ranges are read: a header cannot make the server do
// unbounded work for a choice of three.
func TestNegotiateReadsAtMost32Ranges(t *testing.T) {
	t.Parallel()
	ranges := make([]string, 0, 40)
	for range 32 {
		ranges = append(ranges, "de")
	}
	if got := i18n.Negotiate(strings.Join(append(ranges, "ru"), ", ")); got != i18n.Uzbek {
		t.Errorf("the 33rd range counted: %q", got)
	}
	if got := i18n.Negotiate(strings.Join(append(ranges[:31], "ru"), ", ")); got != i18n.Russian {
		t.Errorf("the 32nd range did not count: %q", got)
	}
}

func TestParse(t *testing.T) {
	t.Parallel()
	for _, l := range i18n.Langs() {
		if got, ok := i18n.Parse(string(l)); !ok || got != l {
			t.Errorf("Parse(%q) = %q, %v", l, got, ok)
		}
	}
	for _, bad := range []string{"", "UZ", "uz-UZ", "de", " en"} {
		if _, ok := i18n.Parse(bad); ok {
			t.Errorf("Parse(%q) accepted", bad)
		}
	}
}

func TestTheLanguageTravelsInTheContext(t *testing.T) {
	t.Parallel()
	if got := i18n.FromContext(context.Background()); got != i18n.Uzbek {
		t.Errorf("an empty context: %q", got)
	}
	if got := i18n.FromContext(i18n.WithLang(context.Background(), i18n.Russian)); got != i18n.Russian {
		t.Errorf("a context with ru: %q", got)
	}
}

func TestText(t *testing.T) {
	t.Parallel()
	hello := i18n.T("Salom", "Hello", "Привет")
	for l, want := range map[i18n.Lang]string{i18n.Uzbek: "Salom", i18n.English: "Hello", i18n.Russian: "Привет"} {
		if got := hello.In(l); got != want {
			t.Errorf("In(%q) = %q, want %q", l, got, want)
		}
	}
	if got := hello.In("de"); got != "Salom" {
		t.Errorf("an unknown language: %q", got)
	}
	if hello.String() != "Salom" {
		t.Errorf("String() = %q", hello.String())
	}
	same := i18n.Same("person")
	for _, l := range i18n.Langs() {
		if same.In(l) != "person" {
			t.Errorf("Same in %q: %q", l, same.In(l))
		}
	}
	abc, again, abd := i18n.T("a", "b", "c"), i18n.T("a", "b", "c"), i18n.T("a", "b", "d")
	if abc != again || abc == abd {
		t.Error("texts do not compare by their words")
	}
}

func TestTextRefusesAMissingLanguage(t *testing.T) {
	t.Parallel()
	// Called through a variable: the source check (source_test.go) would
	// rightly refuse these calls written out.
	text := i18n.T
	for _, c := range [][3]string{{"", "b", "c"}, {"a", "", "c"}, {"a", "b", ""}} {
		func() {
			defer func() {
				if recover() == nil {
					t.Errorf("T(%q) did not panic", c)
				}
			}()
			text(c[0], c[1], c[2])
		}()
	}
}

func TestFormat(t *testing.T) {
	t.Parallel()
	kind := i18n.T("raqam", "number", "число")
	got := i18n.T("kutilgan %s, %d", "expected %s, %d", "ожидалось %s, %d").Format(kind, 3)
	want := map[i18n.Lang]string{i18n.Uzbek: "kutilgan raqam, 3", i18n.English: "expected number, 3", i18n.Russian: "ожидалось число, 3"}
	for l, w := range want {
		if got.In(l) != w {
			t.Errorf("%q: %q, want %q", l, got.In(l), w)
		}
	}
}

func TestPlural(t *testing.T) {
	t.Parallel()
	tries := i18n.P("Yana %d ta urinish qoldi.", "%d try left.", "%d tries left.", "Осталась %d попытка.", "Осталось %d попытки.", "Осталось %d попыток.")
	cases := []struct {
		n      int
		en, ru string
	}{
		{0, "0 tries left.", "Осталось 0 попыток."},
		{1, "1 try left.", "Осталась 1 попытка."},
		{2, "2 tries left.", "Осталось 2 попытки."},
		{4, "4 tries left.", "Осталось 4 попытки."},
		{5, "5 tries left.", "Осталось 5 попыток."},
		{11, "11 tries left.", "Осталось 11 попыток."},
		{12, "12 tries left.", "Осталось 12 попыток."},
		{14, "14 tries left.", "Осталось 14 попыток."},
		{21, "21 tries left.", "Осталась 21 попытка."},
		{22, "22 tries left.", "Осталось 22 попытки."},
		{111, "111 tries left.", "Осталось 111 попыток."},
		{-1, "-1 tries left.", "Осталась -1 попытка."},
	}
	for _, c := range cases {
		got := tries.N(c.n)
		if got.In(i18n.English) != c.en || got.In(i18n.Russian) != c.ru {
			t.Errorf("%d: %q / %q, want %q / %q", c.n, got.In(i18n.English), got.In(i18n.Russian), c.en, c.ru)
		}
		if got.In(i18n.Uzbek) != strings.Replace("Yana %d ta urinish qoldi.", "%d", itoa(c.n), 1) {
			t.Errorf("%d: uz %q", c.n, got.In(i18n.Uzbek))
		}
	}
}

func itoa(n int) string {
	if n < 0 {
		return "-" + itoa(-n)
	}
	if n < 10 {
		return string(rune('0' + n))
	}
	return itoa(n/10) + itoa(n%10)
}

func TestJoin(t *testing.T) {
	t.Parallel()
	a, b, c := i18n.T("olma", "apple", "яблоко"), i18n.T("nok", "pear", "груша"), i18n.T("uzum", "grape", "виноград")
	cases := []struct {
		parts []i18n.Text
		want  [3]string
	}{
		{nil, [3]string{"", "", ""}},
		{[]i18n.Text{a}, [3]string{"olma", "apple", "яблоко"}},
		{[]i18n.Text{a, b}, [3]string{"olma va nok", "apple and pear", "яблоко и груша"}},
		{[]i18n.Text{a, b, c}, [3]string{"olma, nok va uzum", "apple, pear and grape", "яблоко, груша и виноград"}},
	}
	for _, c := range cases {
		got := i18n.Join(c.parts)
		for i, l := range i18n.Langs() {
			if got.In(l) != c.want[i] {
				t.Errorf("Join %v in %q: %q, want %q", c.parts, l, got.In(l), c.want[i])
			}
		}
	}
}
