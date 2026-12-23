package engine

import (
	"slices"
	"unicode"
	"unicode/utf8"

	"lookly/internal/catalog"
	"lookly/internal/i18n"
)

// lowerFirst and upperFirst change the case of the first letter only.
func lowerFirst(s string) string { return mapFirst(s, unicode.ToLower) }
func upperFirst(s string) string { return mapFirst(s, unicode.ToUpper) }

func mapFirst(s string, to func(rune) rune) string {
	r, size := utf8.DecodeRuneInString(s)
	if size == 0 {
		return s
	}
	return string(to(r)) + s[size:]
}

func label(entries []catalog.Entry, id string) (string, bool) {
	for _, e := range entries {
		if e.ID == id {
			return e.Label, true
		}
	}
	return "", false
}

// DisplayName is the natural Uzbek name of an item ("oq futbolka",
// "to‘q ko‘k chinos"): its colour and what it is, in the owner-approved
// words where those replace the catalog's labels.
func DisplayName(item Item) string {
	noun, ok := "", false
	if sub := str(item.Subcategory); sub != "" {
		if noun, ok = tables.ApprovedSubcategories[sub]; !ok {
			noun, ok = label(catalog.Subcategories(item.Category), sub)
		}
	}
	if !ok {
		if noun, ok = tables.ApprovedCategoryNames[item.Category]; !ok {
			if noun, ok = label(catalog.CategoryEntries, item.Category); !ok {
				noun = "kiyim"
			}
		}
	}
	if id := first(item.Colors); id != "" {
		color, known := tables.ApprovedColorNames[id]
		if !known {
			for _, c := range catalog.ColorEntries {
				if c.ID == id {
					color, known = c.Label, true
					break
				}
			}
		}
		if known && color != "" {
			return lowerFirst(color + " " + lowerFirst(noun))
		}
	}
	return lowerFirst(noun)
}

// DisplayNameIn is an item's name in lang: DisplayName's in Uzbek.
func DisplayNameIn(item Item, lang i18n.Lang) string {
	switch lang {
	case i18n.English:
		return englishName(item)
	case i18n.Russian:
		return russianName(item)
	}
	return DisplayName(item)
}

// Explanation is the plain explanation of an outfit in lang, made only from
// its own items and what is known of the context (the weather as the engine
// derived it, the occasion asked for).
func Explanation(c Candidate, occasion string, wx *WeatherContext, lang i18n.Lang) string {
	names := make([]i18n.Text, len(c.Items))
	for i, p := range c.Items {
		names[i] = i18n.Same(DisplayNameIn(p.Item, lang))
	}
	has := func(code string) bool { return slices.Contains(c.Reasons, code) }
	var why []i18n.Text
	if wx.band() != "" && has("weather") {
		why = append(why, weatherWhy.Format(bandTexts[wx.Band]))
	}
	if has("rain_ready") {
		why = append(why, rainWhy)
	}
	if has("snow_ready") {
		why = append(why, snowWhy)
	}
	if has("wind_ready") {
		why = append(why, windWhy)
	}
	if occasion != "" && has("occasion") {
		if phrase, ok := occasionTexts[occasion]; ok {
			why = append(why, phrase)
		}
	}
	if has("color_profile") {
		why = append(why, colorProfileWhy)
	}
	tail := noWhy
	if len(why) > 0 {
		tail = whyFrame.Format(i18n.Join(why))
	}
	text := upperFirst(i18n.Join(names).In(lang)) + "." + tail.In(lang)
	if has("color_harmony") {
		text += harmonyNote.In(lang)
	}
	return text
}

// ApprovedColorName, ApprovedSubcategoryName and ApprovedCategoryName are
// the owner-approved names that replace a catalog label (ok is false where
// the label stands).
func ApprovedColorName(id string) (name string, ok bool) {
	name, ok = tables.ApprovedColorNames[id]
	return name, ok
}

func ApprovedSubcategoryName(id string) (name string, ok bool) {
	name, ok = tables.ApprovedSubcategories[id]
	return name, ok
}

func ApprovedCategoryName(id string) (name string, ok bool) {
	name, ok = tables.ApprovedCategoryNames[id]
	return name, ok
}
