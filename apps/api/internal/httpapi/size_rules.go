package httpapi

import (
	"math"

	"lookly/internal/apierr"
)

// The size passport's request rules (docs/plan/BA1.md).
const msgSizeFootTenth = "Oyoq uzunligi ko‘pi bilan bir xona kasr bilan yoziladi (masalan, 24.5)"

var (
	sizeBodies = []string{"woman", "man"}
	// sizeMeasures are the whole-centimetre measurements and their ranges.
	sizeMeasures = []struct {
		name     string
		min, max int64
	}{
		{"heightCm", 100, 230}, {"chestCm", 60, 180}, {"waistCm", 45, 180},
		{"hipsCm", 60, 190}, {"insideLegCm", 50, 110},
	}
)

// SizePassportPutBody is the body of PUT /api/v1/sizes, the whole passport:
// the body is required; each measurement is optional, and an absent or null
// one is unknown.
func SizePassportPutBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	if _, has := v.members["body"]; has {
		v.choice(out, "body", sizeBodies, false)
	} else {
		v.report("body", msgNotOneOf(sizeBodies))
	}
	for _, m := range sizeMeasures {
		v.number(out, m.name, m.min, m.max, true)
	}
	v.number(out, "footCm", 15, 35, false)
	if foot, ok := out["footCm"].(float64); ok && !tenths(foot) {
		delete(out, "footCm")
		v.report("footCm", msgSizeFootTenth)
	}
	return v.result(out)
}

// tenths: f has at most one decimal as written (24.5, not 24.55).
func tenths(f float64) bool {
	scaled := f * 10
	return math.Abs(scaled-math.Round(scaled)) < 1e-6
}

// footMm reads a judged foot length in centimetres as millimetres.
func footMm(cm float64) int { return int(math.Round(cm * 10)) }
