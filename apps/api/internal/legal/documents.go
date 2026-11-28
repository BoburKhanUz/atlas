package legal

import (
	"bytes"
	_ "embed"
)

// documents.json is the body of GET /api/v1/legal: the privacy policy and
// the terms of use with their version. The texts are owned by the website
// (apps/web/src/lib/legal, shown at /privacy and /terms); this copy is
// written by apps/web/scripts/legal-bundle.ts, and a test there fails when
// it is stale.
//
//go:embed documents.json
var documents []byte

// Documents is the current legal texts as JSON, as the contract's
// LegalResponse.
func Documents() []byte { return bytes.TrimSpace(documents) }
