package httpapi_test

import (
	"testing"

	"lookly/internal/contracttest"
)

// A garment whose category has no place in an outfit (the engine's slot
// "") is answered with slot null; the contract takes it as it takes the
// slots it lists.
func TestACheckResultWithoutASlotIsTheContracts(t *testing.T) {
	t.Parallel()
	for _, slot := range []string{"null", `"top"`, `"accessory"`} {
		body := `{"verdict":{"level":"skip","label":"Shart emas","reasons":[{"code":"no_outfits","label":"x"}]},` +
			`"text":{"state":"none","source":"rules","text":"x"},"slot":` + slot + `,"outfitCount":0,"outfitsCapped":false,"outfitCap":50,` +
			`"outfits":[],"occasions":[],"missing":[],"similar":[],"sameKind":0,` +
			`"colorFit":{"fit":null,"label":null,"locked":false,"hasProfile":false},` +
			`"style":{"dislikedStyle":false,"dislikedColor":false,"matches":false,"label":null},"gaps":[],"balance":null}`
		contracttest.Schema(t, "PurchaseCheckAdvice", []byte(body))
	}
}
