package sizes_test

import (
	"reflect"
	"testing"

	"lookly/internal/sizes"
)

func cm(v int) *int { return &v }

// The expected sizes below are worked out by hand from the rules in
// docs/plan/BA1.md ("Size rules"), not from the code.
func TestTops(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name  string
		body  sizes.Body
		chest int
		want  sizes.Top
	}{
		{"woman 85 is RU 42, near 44", sizes.Woman, 85, sizes.Top{Letter: "XS", RU: 42, EU: 36, Between: true}},
		{"woman 86 opens RU 44", sizes.Woman, 86, sizes.Top{Letter: "S", RU: 44, EU: 38}},
		{"woman 88 is RU 44", sizes.Woman, 88, sizes.Top{Letter: "S", RU: 44, EU: 38}},
		{"woman 89 is RU 44, near 46", sizes.Woman, 89, sizes.Top{Letter: "S", RU: 44, EU: 38, Between: true}},
		{"woman 92 is M", sizes.Woman, 92, sizes.Top{Letter: "M", RU: 46, EU: 40}},
		{"woman 96 is L", sizes.Woman, 96, sizes.Top{Letter: "L", RU: 48, EU: 42}},
		{"woman 100 is L", sizes.Woman, 100, sizes.Top{Letter: "L", RU: 50, EU: 44}},
		{"woman 104 is XL", sizes.Woman, 104, sizes.Top{Letter: "XL", RU: 52, EU: 46}},
		{"woman 112 is XXL", sizes.Woman, 112, sizes.Top{Letter: "XXL", RU: 56, EU: 50}},
		{"woman 120 is 3XL", sizes.Woman, 120, sizes.Top{Letter: "3XL", RU: 60, EU: 54}},
		{"woman 128 has no letter", sizes.Woman, 128, sizes.Top{RU: 64, EU: 58}},
		{"woman 76 has no letter", sizes.Woman, 76, sizes.Top{RU: 38, EU: 32}},
		{"woman 80 is RU 40, XS", sizes.Woman, 80, sizes.Top{Letter: "XS", RU: 40, EU: 34}},
		{"woman 108 is RU 54, XL", sizes.Woman, 108, sizes.Top{Letter: "XL", RU: 54, EU: 48}},
		{"woman 116 is RU 58, XXL", sizes.Woman, 116, sizes.Top{Letter: "XXL", RU: 58, EU: 52}},
		{"woman 124 is RU 62, 3XL", sizes.Woman, 124, sizes.Top{Letter: "3XL", RU: 62, EU: 56}},
		{"man 86 is XS", sizes.Man, 86, sizes.Top{Letter: "XS", RU: 44, EU: 44}},
		{"man 92 is S", sizes.Man, 92, sizes.Top{Letter: "S", RU: 46, EU: 46}},
		{"man 96 is M", sizes.Man, 96, sizes.Top{Letter: "M", RU: 48, EU: 48}},
		{"man 100 is L", sizes.Man, 100, sizes.Top{Letter: "L", RU: 50, EU: 50}},
		{"man 104 is XL", sizes.Man, 104, sizes.Top{Letter: "XL", RU: 52, EU: 52}},
		{"man 108 is XXL", sizes.Man, 108, sizes.Top{Letter: "XXL", RU: 54, EU: 54}},
		{"man 112 is 3XL", sizes.Man, 112, sizes.Top{Letter: "3XL", RU: 56, EU: 56}},
		{"man 117 has no letter, near 60", sizes.Man, 117, sizes.Top{RU: 58, EU: 58, Between: true}},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			got := sizes.Of(c.body, sizes.Measurements{ChestCm: cm(c.chest)})
			if got.Tops == nil || *got.Tops != c.want {
				t.Fatalf("tops = %+v, want %+v", got.Tops, c.want)
			}
		})
	}
}

func TestBottoms(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name string
		body sizes.Body
		m    sizes.Measurements
		want sizes.Bottom
	}{
		{"woman hips 92 opens 44", sizes.Woman, sizes.Measurements{HipsCm: cm(92)}, sizes.Bottom{RU: 44}},
		{"woman hips 91 is 42, near 44", sizes.Woman, sizes.Measurements{HipsCm: cm(91)}, sizes.Bottom{RU: 42, Between: true}},
		{"woman hips 94 is 44", sizes.Woman, sizes.Measurements{HipsCm: cm(94)}, sizes.Bottom{RU: 44}},
		{"woman hips 95 is 44, near 46", sizes.Woman, sizes.Measurements{HipsCm: cm(95)}, sizes.Bottom{RU: 44, Between: true}},
		{"woman hips 100 is 48", sizes.Woman, sizes.Measurements{HipsCm: cm(100)}, sizes.Bottom{RU: 48}},
		{"woman's waist alone gives no trousers size", sizes.Woman, sizes.Measurements{WaistCm: cm(70)}, sizes.Bottom{}},
		{"man waist 80 is 46", sizes.Man, sizes.Measurements{WaistCm: cm(80)}, sizes.Bottom{RU: 46}},
		{"man waist 84 opens 48", sizes.Man, sizes.Measurements{WaistCm: cm(84)}, sizes.Bottom{RU: 48}},
		{"man waist 83 is 46, near 48", sizes.Man, sizes.Measurements{WaistCm: cm(83)}, sizes.Bottom{RU: 46, Between: true}},
		{"man waist 86 is 48", sizes.Man, sizes.Measurements{WaistCm: cm(86)}, sizes.Bottom{RU: 48}},
		{"man waist 87 is 48, near 50", sizes.Man, sizes.Measurements{WaistCm: cm(87)}, sizes.Bottom{RU: 48, Between: true}},
		{"man's hips alone give no trousers size", sizes.Man, sizes.Measurements{HipsCm: cm(100)}, sizes.Bottom{}},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			got := sizes.Of(c.body, c.m).Bottoms
			if c.want == (sizes.Bottom{}) {
				if got != nil {
					t.Fatalf("bottoms = %+v, want none", got)
				}
				return
			}
			if got == nil || *got != c.want {
				t.Fatalf("bottoms = %+v, want %+v", got, c.want)
			}
		})
	}
}

func TestJeans(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name  string
		m     sizes.Measurements
		wantW int
		wantL *int
	}{
		{"waist 71 is W28", sizes.Measurements{WaistCm: cm(71)}, 28, nil},
		{"waist 72 (28.35 in) is W28", sizes.Measurements{WaistCm: cm(72)}, 28, nil},
		{"waist 73 (28.74 in) is W29", sizes.Measurements{WaistCm: cm(73)}, 29, nil},
		{"waist 76 is W30", sizes.Measurements{WaistCm: cm(76)}, 30, nil},
		{"waist 80 is W31", sizes.Measurements{WaistCm: cm(80)}, 31, nil},
		{"inside leg 81 is L32", sizes.Measurements{WaistCm: cm(76), InsideLegCm: cm(81)}, 30, cm(32)},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			for _, body := range []sizes.Body{sizes.Woman, sizes.Man} {
				got := sizes.Of(body, c.m).Jeans
				if got == nil || got.W != c.wantW || !reflect.DeepEqual(got.L, c.wantL) {
					t.Fatalf("%s jeans = %+v, want W%d L%v", body, got, c.wantW, c.wantL)
				}
			}
		})
	}
	if got := sizes.Of(sizes.Woman, sizes.Measurements{InsideLegCm: cm(81)}).Jeans; got != nil {
		t.Fatalf("jeans without a waist = %+v, want none", got)
	}
}

func TestShoes(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name   string
		footMm int
		want   sizes.Shoes
	}{
		{"23.0 cm is EU 37", 230, sizes.Shoes{EU: 37, FootCm: 23.0}},
		{"24.5 cm is EU 39, near 39.5", 245, sizes.Shoes{EU: 39, FootCm: 24.5, Between: true}},
		{"24.7 cm is EU 39.5", 247, sizes.Shoes{EU: 39.5, FootCm: 24.7}},
		{"25.0 cm is EU 40", 250, sizes.Shoes{EU: 40, FootCm: 25.0}},
		{"19.0 cm gives 30.75, a quarter up to EU 31", 190, sizes.Shoes{EU: 31, FootCm: 19.0}},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			for _, body := range []sizes.Body{sizes.Woman, sizes.Man, sizes.Girl, sizes.Boy} {
				got := sizes.Of(body, sizes.Measurements{FootMm: cm(c.footMm)}).Shoes
				if got == nil || *got != c.want {
					t.Fatalf("%s shoes = %+v, want %+v", body, got, c.want)
				}
			}
		})
	}
}

func TestKids(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name   string
		height int
		want   sizes.Kids
	}{
		{"45 cm is 50", 45, sizes.Kids{Height: 50}},
		{"50 cm is 50, near 56", 50, sizes.Kids{Height: 50, Between: true}},
		{"110 cm is 110, near 116", 110, sizes.Kids{Height: 110, Between: true}},
		{"111 cm opens 116", 111, sizes.Kids{Height: 116}},
		{"112 cm is 116", 112, sizes.Kids{Height: 116}},
		{"128 cm is 128, near 134", 128, sizes.Kids{Height: 128, Between: true}},
		{"150 cm is 152", 150, sizes.Kids{Height: 152}},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			for _, body := range []sizes.Body{sizes.Girl, sizes.Boy} {
				got := sizes.Of(body, sizes.Measurements{HeightCm: cm(c.height)}).Kids
				if got == nil || *got != c.want {
					t.Fatalf("%s kids = %+v, want %+v", body, got, c.want)
				}
			}
		})
	}
}

// Children get only the height size and shoes; adults never the height size.
func TestWhichSizesEachBodyGets(t *testing.T) {
	t.Parallel()
	all := sizes.Measurements{HeightCm: cm(120), ChestCm: cm(62), WaistCm: cm(56), HipsCm: cm(64), InsideLegCm: cm(50), FootMm: cm(190)}
	for _, body := range []sizes.Body{sizes.Girl, sizes.Boy} {
		got := sizes.Of(body, all)
		if got.Kids == nil || got.Shoes == nil || got.Tops != nil || got.Bottoms != nil || got.Jeans != nil {
			t.Fatalf("%s got %+v, want only kids and shoes", body, got)
		}
	}
	for _, body := range []sizes.Body{sizes.Woman, sizes.Man} {
		got := sizes.Of(body, all)
		if got.Kids != nil || got.Tops == nil || got.Bottoms == nil || got.Jeans == nil || got.Shoes == nil {
			t.Fatalf("%s got %+v, want every adult size and no kids", body, got)
		}
	}
	if got := sizes.Of(sizes.Woman, sizes.Measurements{}); got != (sizes.Sizes{}) {
		t.Fatalf("no measurements gave %+v, want nothing", got)
	}
	if got := sizes.Of(sizes.Body("robot"), all); got != (sizes.Sizes{}) {
		t.Fatalf("an unknown body gave %+v, want nothing", got)
	}
}
