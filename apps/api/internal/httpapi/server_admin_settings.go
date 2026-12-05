package httpapi

import (
	"context"
	"net/http"

	"lookly/internal/appsettings"
	"lookly/internal/httpapi/contract"
)

// GetAdminSettings is Tizim sozlamalari: the values the owner edits, as
// served (story 18).
func (s *Server) GetAdminSettings(ctx context.Context, _ contract.GetAdminSettingsRequestObject) (contract.GetAdminSettingsResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	settings, err := s.adminSettings(ctx)
	if err != nil {
		return nil, err
	}
	return contract.GetAdminSettings200JSONResponse(settings), nil
}

// PutAdminSupportSettings sets the three support contacts (a Super
// Admin's, which the gate checks; the body rule has trimmed and checked
// them).
func (s *Server) PutAdminSupportSettings(ctx context.Context, request contract.PutAdminSupportSettingsRequestObject) (contract.PutAdminSupportSettingsResponseObject, error) {
	b := request.Body
	settings, err := s.saveSettings(ctx, map[string]*string{
		appsettings.KeySupportEmail:    given(b.Email),
		appsettings.KeySupportTelegram: given(b.Telegram),
		appsettings.KeySupportFAQURL:   given(b.FaqUrl),
	})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminSupportSettings200JSONResponse(settings), nil
}

// PutAdminStoreSettings sets the two store links (as above).
func (s *Server) PutAdminStoreSettings(ctx context.Context, request contract.PutAdminStoreSettingsRequestObject) (contract.PutAdminStoreSettingsResponseObject, error) {
	b := request.Body
	settings, err := s.saveSettings(ctx, map[string]*string{
		appsettings.KeyGooglePlayURL: given(b.GooglePlay),
		appsettings.KeyAppStoreURL:   given(b.AppStore),
	})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminStoreSettings200JSONResponse(settings), nil
}

// PutAdminAiBudgetSettings sets the monthly AI budget (as above).
func (s *Server) PutAdminAiBudgetSettings(ctx context.Context, request contract.PutAdminAiBudgetSettingsRequestObject) (contract.PutAdminAiBudgetSettingsResponseObject, error) {
	var value *string
	if b := request.Body.MonthlyBudgetUsd; b.IsSpecified() && !b.IsNull() {
		v := appsettings.MonthlyAIBudgetValue(b.MustGet())
		value = &v
	}
	settings, err := s.saveSettings(ctx, map[string]*string{appsettings.KeyAIMonthlyBudget: value})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminAiBudgetSettings200JSONResponse(settings), nil
}

// saveSettings stores the values (nil clears one) and answers the settings
// as they now are.
func (s *Server) saveSettings(ctx context.Context, values map[string]*string) (contract.AdminSettings, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return contract.AdminSettings{}, err
	}
	all, err := s.s.AdminSettings.Save(ctx, who, values)
	if err != nil {
		return contract.AdminSettings{}, err
	}
	return adminSettingsOf(all), nil
}

func (s *Server) adminSettings(ctx context.Context) (contract.AdminSettings, error) {
	all, err := s.s.Settings.All(ctx)
	if err != nil {
		return contract.AdminSettings{}, err
	}
	return adminSettingsOf(all), nil
}

func adminSettingsOf(all appsettings.Settings) contract.AdminSettings {
	return contract.AdminSettings{
		Support:  supportOf(all.Support),
		Stores:   storesOf(all.Stores),
		AiBudget: contract.AdminAiBudgetSetting{MonthlyBudgetUsd: optionalInt(all.MonthlyAIBudget)},
	}
}

// given is a nullable member as a value to store: nil for null.
func given(v interface {
	IsSpecified() bool
	IsNull() bool
	MustGet() string
}) *string {
	if !v.IsSpecified() || v.IsNull() {
		return nil
	}
	s := v.MustGet()
	return &s
}

func storesOf(stores appsettings.Stores) contract.AppLandingResponse {
	return contract.AppLandingResponse{GooglePlay: optionalText(stores.GooglePlay), AppStore: optionalText(stores.AppStore)}
}

// GetAppLanding: the website's store links, public, never cached (a link
// the owner saves shows at once); each null when not set or not valid.
func (s *Server) GetAppLanding(ctx context.Context, _ contract.GetAppLandingRequestObject) (contract.GetAppLandingResponseObject, error) {
	stores, err := s.s.Settings.Stores(ctx)
	if err != nil {
		return nil, err
	}
	return appLandingResponse{body: storesOf(stores)}, nil
}

type appLandingResponse struct{ body contract.AppLandingResponse }

func (r appLandingResponse) VisitGetAppLandingResponse(w http.ResponseWriter) error {
	w.Header().Set("Cache-Control", "no-store")
	return writeJSON(w, http.StatusOK, r.body)
}
