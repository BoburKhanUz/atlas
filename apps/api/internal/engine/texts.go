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
		"There must be one of each main piece (top, bottom, dress, outerwear)",
		"Каждой основной вещи (верх, низ, платье, верхняя одежда) должно быть по одной"),
	TooManyAccessories: i18n.T("Aksessuarlar juda ko‘p", "Too many accessories", "Слишком много аксессуаров"),
}
