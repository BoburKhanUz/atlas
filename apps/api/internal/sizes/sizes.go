// Package sizes works out clothing and shoe sizes from a person's body
// measurements, for the size passport (docs/plan/BA1.md, "Size rules").
// The rules follow GOST 23060-78, EN 13402-3 and the published tables named
// in the spec; shops differ by up to one size, so the app calls the result
// approximate. Pure: no I/O, no clock.
package sizes

// Body picks the size system: adult women's or men's sizes, or children's
// height sizes.
type Body string

const (
	Woman Body = "woman"
	Man   Body = "man"
	Girl  Body = "girl"
	Boy   Body = "boy"
)

// Measurements in whole centimetres, except the foot in millimetres. A nil
// measurement is unknown.
type Measurements struct {
	HeightCm, ChestCm, WaistCm, HipsCm, InsideLegCm *int
	FootMm                                          *int
}

// Top is the size of tops and dresses. Letter is empty when the RU size has
// no letter.
type Top struct {
	Letter  string
	RU, EU  int
	Between bool
}

// Bottom is the RU size of trousers and skirts.
type Bottom struct {
	RU      int
	Between bool
}

// Jeans are the waist and inside-leg sizes in inches; L is nil without an
// inside-leg measurement.
type Jeans struct {
	W int
	L *int
}

// Shoes are the EU size in half sizes and the foot length in centimetres.
type Shoes struct {
	EU      float64
	FootCm  float64
	Between bool
}

// Kids is a child's clothing size by height (RU and EU shops alike).
type Kids struct {
	Height  int
	Between bool
}

// Sizes holds every size the measurements give; a size whose measurement
// is missing, or that the body does not use, is nil. Between means the
// measurement is within reach of the next size: buy the larger one.
type Sizes struct {
	Tops    *Top
	Bottoms *Bottom
	Jeans   *Jeans
	Shoes   *Shoes
	Kids    *Kids
}

// Within this much of the next size a measurement counts as between two:
// 1 cm for girths and height, 2 mm for the foot (1 cm of foot is a size and
// a half).
const (
	nearCm = 1
	nearMm = 2
)

var womanLetters = map[int]string{
	40: "XS", 42: "XS", 44: "S", 46: "M", 48: "L", 50: "L",
	52: "XL", 54: "XL", 56: "XXL", 58: "XXL", 60: "3XL", 62: "3XL",
}

var manLetters = map[int]string{
	44: "XS", 46: "S", 48: "M", 50: "L", 52: "XL", 54: "XXL", 56: "3XL",
}

// Of returns the sizes of a person with this body and these measurements.
func Of(body Body, m Measurements) Sizes {
	var s Sizes
	switch body {
	case Woman, Man:
		if m.ChestCm != nil {
			s.Tops = top(body, *m.ChestCm)
		}
		s.Bottoms = bottom(body, m)
		if m.WaistCm != nil {
			j := Jeans{W: inches(*m.WaistCm)}
			if m.InsideLegCm != nil {
				l := inches(*m.InsideLegCm)
				j.L = &l
			}
			s.Jeans = &j
		}
	case Girl, Boy:
		if m.HeightCm != nil {
			h := kidsSize(*m.HeightCm)
			s.Kids = &Kids{Height: h, Between: kidsSize(*m.HeightCm+nearCm) > h}
		}
	default:
		return Sizes{}
	}
	if m.FootMm != nil {
		half := shoeHalves(*m.FootMm)
		s.Shoes = &Shoes{
			EU:      float64(half) / 2,
			FootCm:  float64(*m.FootMm) / 10,
			Between: shoeHalves(*m.FootMm+nearMm) > half,
		}
	}
	return s
}

// ruByChest is the even number nearest half the chest girth (GOST 23060-78:
// 44 is 86 to under 90 cm).
func ruByChest(chest int) int { return 2 * floorDiv(chest+2, 4) }

func top(body Body, chest int) *Top {
	ru := ruByChest(chest)
	t := Top{RU: ru, EU: ru, Between: ruByChest(chest+nearCm) > ru}
	if body == Woman {
		t.EU = ru - 6
		t.Letter = womanLetters[ru]
	} else {
		t.Letter = manLetters[ru]
	}
	return &t
}

// Women's trousers go by the hips (44 is 92 to under 96 cm), men's by the
// waist (48 is 84 to under 88 cm).
func bottom(body Body, m Measurements) *Bottom {
	rule, girth := func(h int) int { return 2 * floorDiv(h-4, 4) }, m.HipsCm
	if body == Man {
		rule, girth = func(w int) int { return 2 * floorDiv(w+12, 4) }, m.WaistCm
	}
	if girth == nil {
		return nil
	}
	ru := rule(*girth)
	return &Bottom{RU: ru, Between: rule(*girth+nearCm) > ru}
}

// inches rounds centimetres to whole inches, a half up: cm / 2.54.
func inches(cm int) int { return (cm*200 + 254) / 508 }

// shoeHalves is the EU shoe size in half sizes: (foot + 1.5 cm) × 1.5,
// rounded to the nearest half, a quarter up. In halves that is
// 3 × (foot mm + 15) / 10.
func shoeHalves(footMm int) int { return (3*(footMm+15) + 5) / 10 }

// kidsSize is the smallest of 50, 56, 62, ... not below the height.
func kidsSize(height int) int {
	if height <= 50 {
		return 50
	}
	return 50 + 6*((height-50+5)/6)
}

func floorDiv(a, b int) int {
	q := a / b
	if (a%b != 0) && ((a < 0) != (b < 0)) {
		q--
	}
	return q
}
