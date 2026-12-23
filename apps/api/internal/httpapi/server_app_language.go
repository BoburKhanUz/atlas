package httpapi

import (
	"context"
	"net/http"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/geoip"
	"lookly/internal/httpapi/contract"
)

// GetAppLanguage: the country of the request's address and the language
// it suggests for the app's first screen (B10). The address is the one
// ClientAddr trusts (none without TRUST_PROXY: then both are null); it is
// looked up in the server's GeoIP file and neither stored nor logged.
func (s *Server) GetAppLanguage(ctx context.Context, _ contract.GetAppLanguageRequestObject) (contract.GetAppLanguageResponseObject, error) {
	body := contract.AppLanguageResponse{Country: nullable.NewNullNullable[string](), Language: nullable.NewNullNullable[contract.Language]()}
	if addr, ok := ClientAddr(requestFrom(ctx), s.s.TrustProxy); ok {
		country, found, err := s.s.GeoIP.Country(addr)
		if err != nil {
			return nil, err
		}
		if found {
			body.Country = nullable.NewNullableWithValue(country)
			body.Language = nullable.NewNullableWithValue(contract.Language(geoip.Language(country)))
		}
	}
	return appLanguageResponse{body: body}, nil
}

type appLanguageResponse struct{ body contract.AppLanguageResponse }

// The answer depends on the caller's address: no cache may keep it.
func (r appLanguageResponse) VisitGetAppLanguageResponse(w http.ResponseWriter) error {
	w.Header().Set("Cache-Control", "no-store")
	return writeJSON(w, http.StatusOK, r.body)
}
