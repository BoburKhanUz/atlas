// Package i18n holds the languages the server speaks (Uzbek, English and
// Russian, B10: docs/plan/B10.md), the choice of one from a request's
// Accept-Language, and Text: a user-facing text in all three.
//
// Uzbek is the default: a request that accepts none of the three, or says
// nothing, is answered in Uzbek. Every Text has all three languages; T
// refuses an empty one, and a test over the module's source checks that
// every literal text has three non-empty forms with the same format verbs
// (TestEveryTextHasAllThreeLanguages, source_test.go).
package i18n

import (
	"context"
	"fmt"
	"slices"
	"strconv"
	"strings"
)

// Lang is one of the languages the server speaks, by its ISO 639-1 code.
type Lang string

const (
	Uzbek   Lang = "uz"
	English Lang = "en"
	Russian Lang = "ru"
)

// Langs are the languages, Uzbek first.
func Langs() []Lang { return []Lang{Uzbek, English, Russian} }

// Parse reads a stored or requested language: exactly "uz", "en" or "ru".
func Parse(s string) (Lang, bool) {
	if l := Lang(s); slices.Contains(Langs(), l) {
		return l, true
	}
	return "", false
}

// maxRanges is how many language ranges of Accept-Language are read.
const maxRanges = 32

// Negotiate picks the language of an answer from the values of the
// request's Accept-Language header lines (read as one list, RFC 9110
// 12.5.4): the language of the range with the highest weight, the first
// one on a tie. A range is matched by its primary subtag in any case
// ("ru-RU" is Russian); q=0 excludes it, and one with a malformed weight
// is ignored. "*" and other languages give nothing. Without a match the
// answer is Uzbek. At most the first maxRanges ranges are read.
func Negotiate(values ...string) Lang {
	best, bestQ, seen := Uzbek, 0, 0
	for _, value := range values {
		for _, member := range strings.Split(value, ",") {
			member = strings.TrimSpace(member)
			if member == "" {
				continue
			}
			if seen++; seen > maxRanges {
				return best
			}
			tag, params, _ := strings.Cut(member, ";")
			q, ok := weight(params)
			if !ok || q == 0 {
				continue
			}
			primary, _, _ := strings.Cut(strings.TrimSpace(tag), "-")
			lang, known := Parse(strings.ToLower(primary))
			if known && q > bestQ {
				best, bestQ = lang, q
			}
		}
	}
	return best
}

// weight is the q parameter of a range in thousandths (1000 without one),
// or false when it is malformed: "0" to "1" with at most three decimals.
func weight(params string) (int, bool) {
	q := 1000
	for _, p := range strings.Split(params, ";") {
		name, value, _ := strings.Cut(strings.TrimSpace(p), "=")
		if !strings.EqualFold(strings.TrimSpace(name), "q") {
			continue
		}
		parsed, ok := qvalue(strings.TrimSpace(value))
		if !ok {
			return 0, false
		}
		q = parsed
	}
	return q, true
}

// qvalue reads RFC 9110's qvalue: "0" ["." 0*3DIGIT] or "1" ["." 0*3"0"].
func qvalue(s string) (int, bool) {
	whole, frac, dotted := strings.Cut(s, ".")
	if (whole != "0" && whole != "1") || len(frac) > 3 || (dotted && strings.Trim(frac, "0123456789") != "") {
		return 0, false
	}
	n := 0
	if frac != "" {
		digits, err := strconv.Atoi(frac + strings.Repeat("0", 3-len(frac)))
		if err != nil {
			return 0, false
		}
		n = digits
	}
	if whole == "1" {
		if n != 0 {
			return 0, false
		}
		return 1000, true
	}
	return n, true
}

type langKey struct{}

// WithLang returns ctx carrying the language of the request's answer.
func WithLang(ctx context.Context, l Lang) context.Context {
	return context.WithValue(ctx, langKey{}, l)
}

// FromContext is the language WithLang put in ctx; Uzbek when none.
func FromContext(ctx context.Context) Lang {
	if l, ok := ctx.Value(langKey{}).(Lang); ok {
		return l
	}
	return Uzbek
}

// Text is a user-facing text in each language. The zero Text is empty in
// all of them; texts compare equal when their words are.
type Text struct{ uz, en, ru string }

// T is a text in Uzbek, English and Russian. None may be empty: a missing
// translation is a programming error, found when the package loads.
func T(uz, en, ru string) Text {
	if uz == "" || en == "" || ru == "" {
		panic(fmt.Sprintf("i18n: a text without all three languages: %q / %q / %q", uz, en, ru))
	}
	return Text{uz: uz, en: en, ru: ru}
}

// Same is a value shown as it is in every language: a machine value such
// as an id, a field path or a pattern, never words.
func Same(s string) Text { return Text{uz: s, en: s, ru: s} }

// In is the text in the language; Uzbek for one the server does not speak.
func (t Text) In(l Lang) string {
	switch l {
	case English:
		return t.en
	case Russian:
		return t.ru
	}
	return t.uz
}

// String is the Uzbek text (for logs and Go errors).
func (t Text) String() string { return t.uz }

// Format fills the text's verbs in each language with args (fmt's verbs);
// an argument that is a Text is put in the same language.
func (t Text) Format(args ...any) Text {
	in := func(l Lang, format string) string {
		localized := make([]any, len(args))
		for i, a := range args {
			if text, ok := a.(Text); ok {
				localized[i] = text.In(l)
			} else {
				localized[i] = a
			}
		}
		return fmt.Sprintf(format, localized...)
	}
	return Text{uz: in(Uzbek, t.uz), en: in(English, t.en), ru: in(Russian, t.ru)}
}

// Plural is a text with a count, in the forms each language needs: one in
// Uzbek, singular and plural in English, and Russian's three (1, 21: one;
// 2–4, 22–24: few; 0, 5–20, 25: many). Each form holds the count's %d.
type Plural struct{ uz, enOne, enOther, ruOne, ruFew, ruMany string }

// P is a Plural; like T, no form may be empty.
func P(uz, enOne, enOther, ruOne, ruFew, ruMany string) Plural {
	for _, form := range []string{uz, enOne, enOther, ruOne, ruFew, ruMany} {
		if form == "" {
			panic(fmt.Sprintf("i18n: a plural without all its forms: %q", []string{uz, enOne, enOther, ruOne, ruFew, ruMany}))
		}
	}
	return Plural{uz: uz, enOne: enOne, enOther: enOther, ruOne: ruOne, ruFew: ruFew, ruMany: ruMany}
}

// N is the text for the count n.
func (p Plural) N(n int) Text {
	en := p.enOther
	if n == 1 {
		en = p.enOne
	}
	ru := p.ruMany
	abs := n
	if abs < 0 {
		abs = -abs
	}
	switch last, lastTwo := abs%10, abs%100; {
	case last == 1 && lastTwo != 11:
		ru = p.ruOne
	case last >= 2 && last <= 4 && (lastTwo < 12 || lastTwo > 14):
		ru = p.ruFew
	}
	return Text{uz: fmt.Sprintf(p.uz, n), en: fmt.Sprintf(en, n), ru: fmt.Sprintf(ru, n)}
}

// Join lists texts as each language does: "a, b va c", "a, b and c",
// "a, b и c".
func Join(parts []Text) Text {
	join := func(l Lang, and string) string {
		words := make([]string, len(parts))
		for i, p := range parts {
			words[i] = p.In(l)
		}
		if len(words) <= 1 {
			return strings.Join(words, "")
		}
		return strings.Join(words[:len(words)-1], ", ") + and + words[len(words)-1]
	}
	return Text{uz: join(Uzbek, " va "), en: join(English, " and "), ru: join(Russian, " и ")}
}
