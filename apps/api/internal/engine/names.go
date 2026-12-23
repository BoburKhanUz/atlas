package engine

// The English and Russian names of what the engine writes an item as (B10):
// its colour and what it is. The Uzbek names are the catalog's labels and
// the owner-approved words of tables.json. TestEveryCatalogEntryHasItsNames
// fails when a catalog category, subcategory or colour has none here.

// gender is a Russian noun's gender or number, which its colour agrees with.
type gender int

const (
	masculine gender = iota
	feminine
	neuter
	plural
)

// noun is what an item is: the English noun and the Russian one with its
// gender.
type noun struct {
	en, ru string
	g      gender
}

// colorName is a colour: the English adjective and the Russian forms by
// gender (masculine, feminine, neuter, plural); ruAfter, when set, is a
// Russian name that follows its noun in every gender ("цвета хаки").
type colorName struct {
	en      string
	ru      [4]string
	ruAfter string
}

// categoryNouns name an item by its category when its subcategory is
// unknown.
var categoryNouns = map[string]noun{
	"outerwear": {"outerwear", "верхняя одежда", feminine},
	"shirt":     {"shirt", "рубашка", feminine},
	"pants":     {"trousers", "брюки", plural},
	"dress":     {"dress", "платье", neuter},
	"shoes":     {"shoes", "обувь", feminine},
	"bag":       {"bag", "сумка", feminine},
	"accessory": {"accessory", "аксессуар", masculine},
}

var subcategoryNouns = map[string]noun{
	"jacket":        {"jacket", "куртка", feminine},
	"blazer":        {"blazer", "блейзер", masculine},
	"coat":          {"coat", "пальто", neuter},
	"windbreaker":   {"windbreaker", "ветровка", feminine},
	"tshirt":        {"T-shirt", "футболка", feminine},
	"oxford_shirt":  {"oxford shirt", "оксфордская рубашка", feminine},
	"polo":          {"polo shirt", "рубашка-поло", feminine},
	"blouse":        {"blouse", "блузка", feminine},
	"knit":          {"sweater", "свитер", masculine},
	"jeans":         {"jeans", "джинсы", plural},
	"chinos":        {"chinos", "чиносы", plural},
	"trousers":      {"trousers", "брюки", plural},
	"shorts":        {"shorts", "шорты", plural},
	"casual_dress":  {"casual dress", "повседневное платье", neuter},
	"evening_dress": {"evening dress", "вечернее платье", neuter},
	"midi_dress":    {"midi dress", "платье миди", neuter},
	"sneakers":      {"sneakers", "кроссовки", plural},
	"loafers":       {"loafers", "лоферы", plural},
	"oxford_shoes":  {"oxford shoes", "оксфорды", plural},
	"boots":         {"boots", "ботинки", plural},
	"sandals":       {"sandals", "сандалии", plural},
	"tote":          {"tote bag", "сумка-тоут", feminine},
	"backpack":      {"backpack", "рюкзак", masculine},
	"crossbody":     {"crossbody bag", "сумка через плечо", feminine},
	"clutch":        {"clutch", "клатч", masculine},
	"belt":          {"belt", "ремень", masculine},
	"scarf":         {"scarf", "шарф", masculine},
	"hat":           {"hat", "шляпа", feminine},
	"watch":         {"watch", "часы", plural},
	"sunglasses":    {"sunglasses", "солнцезащитные очки", plural},
}

// garment is the noun of an item of an unknown category.
var garment = noun{"item", "вещь", feminine}

var colorNames = map[string]colorName{
	"white":      {en: "white", ru: [4]string{"белый", "белая", "белое", "белые"}},
	"black":      {en: "black", ru: [4]string{"чёрный", "чёрная", "чёрное", "чёрные"}},
	"beige":      {en: "beige", ru: [4]string{"бежевый", "бежевая", "бежевое", "бежевые"}},
	"gray":       {en: "grey", ru: [4]string{"серый", "серая", "серое", "серые"}},
	"navy":       {en: "navy", ru: [4]string{"тёмно-синий", "тёмно-синяя", "тёмно-синее", "тёмно-синие"}},
	"blue":       {en: "blue", ru: [4]string{"синий", "синяя", "синее", "синие"}},
	"light_blue": {en: "light blue", ru: [4]string{"голубой", "голубая", "голубое", "голубые"}},
	"green":      {en: "green", ru: [4]string{"зелёный", "зелёная", "зелёное", "зелёные"}},
	"olive":      {en: "olive", ru: [4]string{"оливковый", "оливковая", "оливковое", "оливковые"}},
	"khaki":      {en: "khaki", ruAfter: "цвета хаки"},
	"brown":      {en: "brown", ru: [4]string{"коричневый", "коричневая", "коричневое", "коричневые"}},
	"tan":        {en: "tan", ru: [4]string{"светло-коричневый", "светло-коричневая", "светло-коричневое", "светло-коричневые"}},
	"red":        {en: "red", ru: [4]string{"красный", "красная", "красное", "красные"}},
	"burgundy":   {en: "burgundy", ru: [4]string{"бордовый", "бордовая", "бордовое", "бордовые"}},
	"pink":       {en: "pink", ru: [4]string{"розовый", "розовая", "розовое", "розовые"}},
	"orange":     {en: "orange", ru: [4]string{"оранжевый", "оранжевая", "оранжевое", "оранжевые"}},
	"yellow":     {en: "yellow", ru: [4]string{"жёлтый", "жёлтая", "жёлтое", "жёлтые"}},
	"purple":     {en: "purple", ru: [4]string{"фиолетовый", "фиолетовая", "фиолетовое", "фиолетовые"}},
	"teal":       {en: "teal", ru: [4]string{"сине-зелёный", "сине-зелёная", "сине-зелёное", "сине-зелёные"}},
	"cream":      {en: "cream", ru: [4]string{"кремовый", "кремовая", "кремовое", "кремовые"}},
	"ivory":      {en: "ivory", ru: [4]string{"молочный", "молочная", "молочное", "молочные"}},
	"rust":       {en: "rust", ru: [4]string{"терракотовый", "терракотовая", "терракотовое", "терракотовые"}},
	"mustard":    {en: "mustard", ru: [4]string{"горчичный", "горчичная", "горчичное", "горчичные"}},
}

// nounOf is what the item is, by its subcategory, else its category.
func nounOf(item Item) noun {
	if n, ok := subcategoryNouns[str(item.Subcategory)]; ok {
		return n
	}
	if n, ok := categoryNouns[item.Category]; ok {
		return n
	}
	return garment
}

// englishName is an item's name in English ("navy chinos").
func englishName(item Item) string {
	n := nounOf(item)
	if c, ok := colorNames[first(item.Colors)]; ok {
		return c.en + " " + n.en
	}
	return n.en
}

// russianName is an item's name in Russian, its colour agreeing with the
// noun ("тёмно-синие чиносы", "футболка цвета хаки").
func russianName(item Item) string {
	n := nounOf(item)
	c, ok := colorNames[first(item.Colors)]
	switch {
	case !ok:
		return n.ru
	case c.ruAfter != "":
		return n.ru + " " + c.ruAfter
	}
	return c.ru[n.g] + " " + n.ru
}
