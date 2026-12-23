package engine

import "lookly/internal/i18n"

// The engine's texts in the three languages (B10). The Uzbek of each is the
// one tables.json records (that file is shared with the website and stays
// as it is); TestTheTextsMatchTheTables holds the two together.

// problemTexts are the problems told to the user.
var problemTexts = map[Problem]i18n.Text{
	EmptyWardrobe: i18n.T("Garderobingiz bo‘sh. Avval kiyim qo‘shing — keyin sizga mos obrazlarni tavsiya qilamiz.",
		"Your wardrobe is empty. Add some clothes first, and then we will suggest outfits that suit you.",
		"Ваш гардероб пуст. Сначала добавьте одежду, а затем мы подберём подходящие вам образы."),
	NoFootwear: i18n.T("Outfit uchun oyoq kiyim kerak. Garderobingizga kamida bitta oyoq kiyim qo‘shing.",
		"An outfit needs footwear. Add at least one pair of shoes to your wardrobe.",
		"Для образа нужна обувь. Добавьте в гардероб хотя бы одну пару обуви."),
	NoMainPieces: i18n.T("Outfit tuzish uchun yetarli kiyim yo‘q: ustki va pastki kiyim (yoki ko‘ylak-ayol) hamda oyoq kiyim qo‘shing.",
		"There are not enough clothes to make an outfit: add a top and a bottom (or a dress) and footwear.",
		"Недостаточно одежды, чтобы составить образ: добавьте верх и низ (или платье), а также обувь."),
	NothingSuitable: i18n.T("Garderobingizdagi kiyimlar bugungi ob-havo yoki tadbirga mos kelmadi. Boshqa kiyimlar qo‘shib ko‘ring.",
		"The clothes in your wardrobe do not suit today's weather or occasion. Try adding other clothes.",
		"Вещи из вашего гардероба не подходят к сегодняшней погоде или случаю. Попробуйте добавить другие вещи."),
}

// compositionTexts are the composition errors told to the user.
var compositionTexts = map[CompositionError]i18n.Text{
	DuplicateItem: i18n.T("Bitta kiyim outfitda ikki marta bo‘lishi mumkin emas",
		"The same item cannot be in an outfit twice", "Одна и та же вещь не может быть в образе дважды"),
	UnknownCategory: i18n.T("Kiyim turi outfit uchun mos emas",
		"This type of item does not fit an outfit", "Этот тип вещи не подходит для образа"),
	MissingFootwear: i18n.T("Outfitda oyoq kiyim bo‘lishi kerak",
		"An outfit must include footwear", "В образе должна быть обувь"),
	MultipleFootwear: i18n.T("Outfitda bitta oyoq kiyim bo‘lishi kerak",
		"An outfit must have one pair of footwear", "В образе должна быть одна пара обуви"),
	MissingMain: i18n.T("Outfitda ustki va pastki kiyim yoki ko‘ylak (ayol) bo‘lishi kerak",
		"An outfit must have a top and a bottom, or a dress", "В образе должны быть верх и низ или платье"),
	DressWithTopOrBottom: i18n.T("Ko‘ylak (ayol) boshqa ustki yoki pastki kiyim bilan birga saqlanmaydi",
		"A dress cannot be saved together with another top or bottom", "Платье нельзя сохранить вместе с другим верхом или низом"),
	MultiplePrimary: i18n.T("Har bir asosiy qismdan (ustki, pastki, ko‘ylak, ustki kiyim) bittadan bo‘lishi kerak",
		"There must be one of each main item (top, bottom, dress, outerwear)",
		"Каждой основной вещи (верх, низ, платье, верхняя одежда) должно быть по одной"),
	TooManyAccessories: i18n.T("Aksessuarlar juda ko‘p", "Too many accessories", "Слишком много аксессуаров"),
}

// reasonTexts are the reasons' labels, by code.
var reasonTexts = map[string]i18n.Text{
	"weather":         i18n.T("Ob-havoga mos", "Suits the weather", "По погоде"),
	"warm_layers":     i18n.T("Issiq qatlamli", "Warm layers", "Тёплые слои"),
	"rain_ready":      i18n.T("Yomg‘irga tayyor", "Ready for rain", "Готов к дождю"),
	"snow_ready":      i18n.T("Qorga mos poyabzal", "Shoes for snow", "Обувь для снега"),
	"wind_ready":      i18n.T("Shamoldan himoya", "Wind protection", "Защита от ветра"),
	"occasion":        i18n.T("Tadbirga mos", "Suits the occasion", "По случаю"),
	"color_harmony":   i18n.T("Ranglar uyg‘un", "Colours in harmony", "Цвета сочетаются"),
	"neutral_balance": i18n.T("Neytral asos", "Neutral base", "Нейтральная база"),
	"color_profile":   i18n.T("Rang profilingizga mos", "Suits your colour profile", "Подходит вашему цветовому профилю"),
	"style_match":     i18n.T("Uslub bir xil", "One style", "Единый стиль"),
	"preference":      i18n.T("Didingizga mos", "To your taste", "На ваш вкус"),
}

// bandTexts are the temperature bands as the explanation's weather phrase
// says them (Russian: the genitive, "сегодняшней прохладной погоды").
var bandTexts = map[string]i18n.Text{
	"very_cold": i18n.T("juda sovuq", "very cold", "очень холодной"),
	"cold":      i18n.T("sovuq", "cold", "холодной"),
	"mild":      i18n.T("salqin", "cool", "прохладной"),
	"warm":      i18n.T("iliq", "warm", "тёплой"),
	"hot":       i18n.T("issiq", "hot", "жаркой"),
}

// occasionTexts are the occasions as the explanation says what the outfit
// is for (Russian: the genitive after "для"); "other" has none.
var occasionTexts = map[string]i18n.Text{
	"work":    i18n.T("ishga", "work", "работы"),
	"wedding": i18n.T("to‘yga", "a wedding", "свадьбы"),
	"date":    i18n.T("uchrashuvga", "a date", "свидания"),
	"travel":  i18n.T("sayohatga", "travel", "путешествия"),
	"casual":  i18n.T("kundalik kiyinishga", "everyday wear", "повседневной носки"),
}

// The explanation's phrases. "Why" is what the outfit suits, joined into
// whyFrame.
var (
	weatherWhy      = i18n.T("bugungi %s ob-havoga", "today's %s weather", "сегодняшней %s погоды")
	rainWhy         = i18n.T("yomg‘irli kunga", "a rainy day", "дождливого дня")
	snowWhy         = i18n.T("qorli yo‘lga", "snowy roads", "снежной дороги")
	windWhy         = i18n.T("shamolli havoga", "windy weather", "ветреной погоды")
	colorProfileWhy = i18n.T("rang profilingizga", "your colour profile", "вашего цветового профиля")
	whyFrame        = i18n.T(" Bu obraz %s mos keladi.", " This outfit suits %s.", " Этот образ подходит для %s.")
	noWhy           = i18n.T(" Garderobingizdagi eng mos variantlardan biri.",
		" One of the best matches in your wardrobe.", " Один из самых подходящих вариантов в вашем гардеробе.")
	harmonyNote = i18n.T(" Ranglari bir-biriga uyg‘un.", " Its colours go well together.", " Цвета хорошо сочетаются между собой.")
)

// ReasonLabels are the labels of reason codes in lang, in the codes' order
// (a code the engine does not give has none).
func ReasonLabels(codes []string, lang i18n.Lang) []string {
	labels := make([]string, 0, len(codes))
	for _, code := range codes {
		if t, ok := reasonTexts[code]; ok {
			labels = append(labels, t.In(lang))
		}
	}
	return labels
}
