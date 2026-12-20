package httpapi

import (
	"math"
	"strings"

	"lookly/internal/apierr"
)

// The size passport's request rules (docs/plan/BA1.md).
const (
	sizeNameMax      = 40
	msgSizeFootTenth = "Oyoq uzunligi ko‘pi bilan bir xona kasr bilan yoziladi (masalan, 24.5)"
	msgSizeNameNUL   = "Ismda yozib bo‘lmaydigan belgi bor"
)

var (
	sizeRelations = []string{"self", "spouse", "child", "parent", "other"}
	sizeBodies    = []string{"woman", "man", "girl", "boy"}
	// sizeMeasures are the whole-centimetre measurements and their ranges.
	sizeMeasures = []struct {
		name     string
		min, max int64
	}{
		{"heightCm", 45, 230}, {"chestCm", 40, 180}, {"waistCm", 35, 180},
		{"hipsCm", 40, 190}, {"insideLegCm", 20, 110},
	}
)

// SizePersonCreateBody is the body of POST /api/v1/sizes: a name, a
// relation and a body are required; each measurement is optional.
func SizePersonCreateBody(raw []byte) ([]byte, *apierr.Error) { return judgeSizePerson(raw, true) }

// SizePersonPatchBody is the body of PATCH /api/v1/sizes/{id}: any of the
// create body's members; a null measurement clears it.
func SizePersonPatchBody(raw []byte) ([]byte, *apierr.Error) { return judgeSizePerson(raw, false) }

func judgeSizePerson(raw []byte, create bool) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	if name, present := v.text("name", textRule{optional: !create, trim: true, checks: []check{minLength(1, ""), maxLength(sizeNameMax, ""), noNUL}}); present {
		out["name"] = name
	}
	for _, c := range []struct {
		name    string
		allowed []string
	}{{"relation", sizeRelations}, {"body", sizeBodies}} {
		if _, has := v.members[c.name]; !has && create {
			v.report(c.name, msgNotOneOf(c.allowed))
			continue
		}
		v.choice(out, c.name, c.allowed, false)
	}
	for _, m := range sizeMeasures {
		v.number(out, m.name, m.min, m.max, true)
	}
	v.number(out, "footCm", 8, 35, false)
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

// noNUL refuses the NUL character, which PostgreSQL does not hold in text:
// a name is refused rather than stored differently from what was sent.
func noNUL(s string) string {
	if strings.ContainsRune(s, 0) {
		return msgSizeNameNUL
	}
	return ""
}
