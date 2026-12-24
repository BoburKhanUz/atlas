package advisor

import (
	"lookly/internal/engine"
	"lookly/internal/i18n"
)

// The fixed texts (BA2.md, "The verdict text"): the result's words in each
// language the server speaks, from the facts alone. They stand wherever no
// AI text is shown.

var levelLabels = map[string]i18n.Text{
	WorthIt: i18n.T("Olsa arziydi", "Worth buying", "Стоит купить"),
	Think:   i18n.T("O‘ylab ko‘ring", "Think it over", "Стоит подумать"),
	Skip:    i18n.T("Shart emas", "Not needed", "Не обязательно"),
}

var reasonLabels = map[string]i18n.Text{
	ReasonNearDuplicate: i18n.T("Deyarli bir xil kiyim bor", "You own an almost identical one", "Есть почти такая же вещь"),
	ReasonManyOutfits:   i18n.T("Ko‘p obraz beradi", "Makes many outfits", "Даёт много образов"),
	ReasonFillsGap:      i18n.T("Garderobdagi bo‘shliqni to‘ldiradi", "Fills a gap in your wardrobe", "Заполняет пробел в гардеробе"),
	ReasonMissingPieces: i18n.T("Yana kiyim kerak bo‘ladi", "Needs more pieces", "Нужны ещё вещи"),
	ReasonNoOutfits:     i18n.T("Mos kiyim yo‘q", "Nothing goes with it", "Не с чем сочетать"),
	ReasonFewOutfits:    i18n.T("Obrazlar kam", "Few outfits", "Мало образов"),
	ReasonColorCaution:  i18n.T("Rang yuzga yaqin mos emas", "The colour is not for near the face", "Цвет не для зоны лица"),
	ReasonDislikedColor: i18n.T("Yoqtirmaydigan rangingiz", "A colour you dislike", "Нелюбимый цвет"),
	ReasonDislikedStyle: i18n.T("Yoqtirmaydigan uslubingiz", "A style you dislike", "Нелюбимый стиль"),
}

var colorFitLabels = map[string]i18n.Text{
	engine.FitRecommended: i18n.T("Rang profilingizga mos", "Suits your colour profile", "Подходит вашему цветотипу"),
	engine.FitNeutral:     i18n.T("Neytral", "Neutral", "Нейтральный"),
	engine.FitCaution:     i18n.T("Yuzga yaqin kiymagan ma’qul", "Better not worn near the face", "Лучше не носить у лица"),
}

var similarityLabels = map[string]i18n.Text{
	NearDuplicate: i18n.T("Deyarli bir xil", "Almost identical", "Почти такая же"),
	Similar:       i18n.T("O‘xshash", "Similar", "Похожая"),
}

// pieceNames are the missing pieces as the sentence names them.
var pieceNames = map[string]i18n.Text{
	engine.MissingTop:    i18n.T("ko‘ylak yoki futbolka", "a top", "верх"),
	engine.MissingBottom: i18n.T("shim yoki yubka", "a bottom", "низ"),
	engine.MissingShoes:  i18n.T("poyabzal", "shoes", "обувь"),
}

var (
	textNearDuplicate = i18n.T("Sizda deyarli bir xil kiyim bor, yana bittasi shart emas.",
		"You already own an almost identical garment, so another one is not needed.",
		"У вас уже есть почти такая же вещь, вторая не нужна.")
	textOutfits = i18n.P("Bu kiyim garderobingiz bilan %d ta obraz beradi.",
		"This garment makes %d outfit with your wardrobe.", "This garment makes %d outfits with your wardrobe.",
		"Эта вещь даёт %d образ с вашим гардеробом.", "Эта вещь даёт %d образа с вашим гардеробом.", "Эта вещь даёт %d образов с вашим гардеробом.")
	textOutfitsCapped = i18n.P("Bu kiyim garderobingiz bilan %d tadan ortiq obraz beradi.",
		"This garment makes more than %d outfit with your wardrobe.", "This garment makes more than %d outfits with your wardrobe.",
		"Эта вещь даёт больше %d образа с вашим гардеробом.", "Эта вещь даёт больше %d образов с вашим гардеробом.", "Эта вещь даёт больше %d образов с вашим гардеробом.")
	textFewOutfits = i18n.P("Bu kiyim garderobingiz bilan atigi %d ta obraz beradi.",
		"This garment makes only %d outfit with your wardrobe.", "This garment makes only %d outfits with your wardrobe.",
		"Эта вещь даёт всего %d образ с вашим гардеробом.", "Эта вещь даёт всего %d образа с вашим гардеробом.", "Эта вещь даёт всего %d образов с вашим гардеробом.")
	textColorSuits = i18n.T("Rangi rang profilingizga mos.", "Its colour suits your colour profile.", "Её цвет подходит вашему цветотипу.")
	textGap        = i18n.T("Garderobingizda bunday kiyim yetishmayapti.", "Your wardrobe is missing a garment like this.", "В вашем гардеробе не хватает такой вещи.")
	textSeasonGap  = i18n.T("Bu mavsum uchun garderobingizda bunday kiyim yetishmayapti.",
		"Your wardrobe is missing a garment like this for this season.", "Для этого сезона в вашем гардеробе не хватает такой вещи.")
	textMissing = i18n.T("Bu kiyim bilan obraz tuzish uchun sizga %s ham kerak bo‘ladi.",
		"To make an outfit with this garment you would also need %s.", "Чтобы составить образ с этой вещью, вам ещё нужно: %s.")
	textNoOutfits     = i18n.T("Garderobingizdagi kiyimlar bilan mos tushmaydi.", "It does not go with the clothes in your wardrobe.", "Она не сочетается с вещами из вашего гардероба.")
	textColorCaution  = i18n.T("Bu rangni yuzga yaqin kiymagan ma’qul.", "This colour is better not worn near the face.", "Этот цвет лучше не носить у лица.")
	textDislikedColor = i18n.T("Bu rang siz yoqtirmaydigan ranglar qatorida.", "This is a colour you said you dislike.", "Этот цвет вы отметили как нелюбимый.")
	textDislikedStyle = i18n.T("Bu uslub siz yoqtirmaydigan uslublar qatorida.", "This is a style you said you dislike.", "Этот стиль вы отметили как нелюбимый.")
	textStyleMatches  = i18n.T("Uslubingizga mos", "Fits your style", "Подходит вашему стилю")
)

// LevelLabel is a level's words.
func LevelLabel(level string) i18n.Text { return levelLabels[level] }

// ReasonLabel is a reason's short label.
func ReasonLabel(reason string) i18n.Text { return reasonLabels[reason] }

// ColorFitLabel is a colour fit's words.
func ColorFitLabel(fit string) i18n.Text { return colorFitLabels[fit] }

// SimilarityLabel is a similar item's words.
func SimilarityLabel(level string) i18n.Text { return similarityLabels[level] }

// StyleMatchesLabel is the note for a garment of the user's style.
func StyleMatchesLabel() i18n.Text { return textStyleMatches }

// outfitsText is the count of good outfits in words.
func outfitsText(r Result) i18n.Text {
	if r.Capped {
		return textOutfitsCapped.N(r.OutfitCap)
	}
	return textOutfits.N(r.Outfits)
}

// Text is the result's fixed text: a sentence for the level's main reason,
// and the outfit count or the colour where they say more.
func Text(r Result) i18n.Text {
	var sentences []i18n.Text
	main := ""
	if len(r.Reasons) > 0 {
		main = r.Reasons[0]
	}
	switch main {
	case ReasonNearDuplicate:
		sentences = append(sentences, textNearDuplicate)
	case ReasonManyOutfits:
		sentences = append(sentences, outfitsText(r))
		if r.Color.Fit == engine.FitRecommended {
			sentences = append(sentences, textColorSuits)
		}
	case ReasonFillsGap:
		gap := textGap
		if r.Gaps[0].Kind == GapSeason {
			gap = textSeasonGap
		}
		sentences = append(sentences, gap, outfitsText(r))
	case ReasonMissingPieces:
		pieces := make([]i18n.Text, 0, len(r.Missing))
		for _, p := range r.Missing {
			pieces = append(pieces, pieceNames[p])
		}
		sentences = append(sentences, textMissing.Format(i18n.Join(pieces)))
	case ReasonNoOutfits:
		sentences = append(sentences, textNoOutfits)
	default: // a warning or few outfits (the table's last row)
		for _, reason := range r.Reasons {
			switch reason {
			case ReasonColorCaution:
				sentences = append(sentences, textColorCaution)
			case ReasonDislikedColor:
				sentences = append(sentences, textDislikedColor)
			case ReasonDislikedStyle:
				sentences = append(sentences, textDislikedStyle)
			}
		}
		if r.Outfits < engine.PairingWorthOutfits() {
			sentences = append(sentences, textFewOutfits.N(r.Outfits))
		} else {
			sentences = append(sentences, outfitsText(r))
		}
	}
	return joinSentences(sentences)
}

// twoSentences is one sentence after another.
var twoSentences = i18n.T("%s %s", "%s %s", "%s %s")

// joinSentences puts sentences one after the other in each language.
func joinSentences(sentences []i18n.Text) i18n.Text {
	text := sentences[0]
	for _, s := range sentences[1:] {
		text = twoSentences.Format(text, s)
	}
	return text
}
