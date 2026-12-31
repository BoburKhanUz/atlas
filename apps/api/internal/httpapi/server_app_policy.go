package httpapi

import (
	"context"
	"net/http"
	"strconv"
	"time"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/apppolicy"
	"lookly/internal/appsettings"
	"lookly/internal/appversion"
	"lookly/internal/httpapi/contract"
)

// The mobile app's version policy and maintenance mode
// (docs/plan/P0-app-policy.md): what the app reads at start, and what the
// admin panel saves and shows.

// appPolicy is the policy in force; none without an AppPolicy.
func (s *Server) appPolicy(ctx context.Context) apppolicy.Snapshot {
	if s.s.AppPolicy == nil {
		return apppolicy.Snapshot{State: apppolicy.Unavailable}
	}
	return s.s.AppPolicy.Current(ctx)
}

func versionText(v *appversion.Version) nullable.Nullable[string] {
	if v == nil {
		return nullable.NewNullNullable[string]()
	}
	return nullable.NewNullableWithValue(v.String())
}

// GetAppVersion: the policy for the platform the request names, and the
// maintenance mode. Every app gets it (the route is exempt from the version
// check and from maintenance), so the update and maintenance screens can
// say what is needed. Never cached: the answer changes with the settings.
func (s *Server) GetAppVersion(ctx context.Context, _ contract.GetAppVersionRequestObject) (contract.GetAppVersionResponseObject, error) {
	snap := s.appPolicy(ctx)
	p := snap.Policy
	body := contract.AppVersionResponse{
		MinimumVersion: versionText(s.s.MinAppVersion),
		LatestVersion:  nullable.NewNullNullable[string](),
		LatestBuild:    nullable.NewNullNullable[int](),
		ReleaseNotes:   nullable.NewNullNullable[string](),
		StoreUrl:       nullable.NewNullNullable[string](),
	}
	// Every field is sent, though only minimumVersion is required (a
	// server without the policy answers it alone, docs/plan/P0-app-policy.md).
	maintenance := appMaintenance(p.Maintenance, s.now())
	body.Maintenance = &maintenance
	// SMS sign-in (B9) is offered only when the switch is on and the
	// server can send.
	smsSignIn := p.Features.SMSSignInOn && s.s.Accounts.SMSAvailable(ctx)
	// E-mail sign-in (AU) has no switch: it is there when the server can
	// send mail.
	emailSignIn := s.s.Accounts.MailEnabled()
	// The e-mail code at registration (B9): the switch and mail.
	emailCode := p.Features.EmailCodeOn && s.s.Accounts.MailEnabled()
	// The buying advisor (BA2): its entry points show while its switch is
	// on and the vision AI is not switched off (without it every new check
	// is refused with AI_UNAVAILABLE).
	buyingAdvisor := p.Features.BuyingAdvisorOn && !p.Features.VisionAIOff
	// Signing in through the Telegram bot (TG2): the switches and a bot that
	// works.
	telegramSignIn := s.telegramSignInOn(ctx)
	telegramNotifications := s.telegramNoticesOn(ctx)
	demoSignIn := p.Features.DemoSignInOn
	body.Features = &contract.AppFeatures{
		Stylist: !p.Features.StylistOff, ColorProfile: p.Features.ColorProfileOn, SmsSignIn: &smsSignIn, EmailSignIn: &emailSignIn,
		EmailVerification: &emailCode, BuyingAdvisor: &buyingAdvisor, TelegramSignIn: &telegramSignIn,
		TelegramNotifications: &telegramNotifications, DemoSignIn: &demoSignIn,
	}
	if r := requestFrom(ctx); r != nil {
		if platform, named := RequestPlatform(r); named {
			body.MinimumVersion = versionText(p.EnforcedMinimum(platform))
			body.StoreUrl = optionalText(p.Platform(platform).StoreURL)
			if offered := p.Offered(platform); offered != nil {
				body.LatestVersion = versionText(offered)
				body.LatestBuild = optionalInt(p.LatestBuild)
				body.ReleaseNotes = optionalText(p.ReleaseNotes)
			}
		}
	}
	return appVersionResponse{body: body}, nil
}

// appMaintenance is the maintenance mode as the app reads it: its message
// and times while it is scheduled or active, nothing otherwise.
func appMaintenance(m appsettings.Maintenance, now time.Time) contract.AppMaintenance {
	state := m.State(now)
	out := contract.AppMaintenance{
		Active:   state == appsettings.MaintenanceActive,
		Message:  nullable.NewNullNullable[string](),
		StartsAt: nullable.NewNullNullable[time.Time](),
		EndsAt:   nullable.NewNullNullable[time.Time](),
	}
	if state == appsettings.MaintenanceActive || state == appsettings.MaintenanceScheduled {
		out.Message = optionalText(m.Message)
		out.StartsAt = optionalTime(m.StartsAt)
		out.EndsAt = optionalTime(m.EndsAt)
	}
	return out
}

type appVersionResponse struct{ body contract.AppVersionResponse }

func (r appVersionResponse) VisitGetAppVersionResponse(w http.ResponseWriter) error {
	w.Header().Set("Cache-Control", "no-store")
	return writeJSON(w, http.StatusOK, r.body)
}

// PutAdminMobileAppSettings saves the released version, its build number
// and release notes (a Super Admin's, which the gate checks; the body rule
// has checked each value, the service checks the rules between them).
func (s *Server) PutAdminMobileAppSettings(ctx context.Context, request contract.PutAdminMobileAppSettingsRequestObject) (contract.PutAdminMobileAppSettingsResponseObject, error) {
	b := request.Body
	var build *string
	if b.LatestBuild.IsSpecified() && !b.LatestBuild.IsNull() {
		v := strconv.Itoa(b.LatestBuild.MustGet())
		build = &v
	}
	settings, err := s.saveSettings(ctx, map[string]*string{
		appsettings.KeyLatestVersion: given(b.LatestVersion),
		appsettings.KeyLatestBuild:   build,
		appsettings.KeyReleaseNotes:  given(b.ReleaseNotes),
	})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminMobileAppSettings200JSONResponse(settings), nil
}

// PutAdminAndroidPolicy saves Android's policy (as above); iOS's keys are
// not part of the save.
func (s *Server) PutAdminAndroidPolicy(ctx context.Context, request contract.PutAdminAndroidPolicyRequestObject) (contract.PutAdminAndroidPolicyResponseObject, error) {
	settings, err := s.saveSettings(ctx, platformPolicyValues(appsettings.Android, *request.Body))
	if err != nil {
		return nil, err
	}
	return contract.PutAdminAndroidPolicy200JSONResponse(settings), nil
}

// PutAdminIosPolicy saves iOS's policy (as above); Android's keys are not
// part of the save.
func (s *Server) PutAdminIosPolicy(ctx context.Context, request contract.PutAdminIosPolicyRequestObject) (contract.PutAdminIosPolicyResponseObject, error) {
	settings, err := s.saveSettings(ctx, platformPolicyValues(appsettings.IOS, *request.Body))
	if err != nil {
		return nil, err
	}
	return contract.PutAdminIosPolicy200JSONResponse(settings), nil
}

func platformPolicyValues(p appsettings.Platform, b contract.AdminPlatformPolicyRequest) map[string]*string {
	force, status := strconv.FormatBool(b.ForceUpdate), string(b.Status)
	return map[string]*string{
		appsettings.KeyMinimumVersion(p): given(b.MinimumVersion),
		appsettings.KeyForceUpdate(p):    &force,
		appsettings.KeyReleaseStatus(p):  &status,
	}
}

// PutAdminMaintenanceSettings saves the maintenance mode (as above).
func (s *Server) PutAdminMaintenanceSettings(ctx context.Context, request contract.PutAdminMaintenanceSettingsRequestObject) (contract.PutAdminMaintenanceSettingsResponseObject, error) {
	b := request.Body
	enabled := strconv.FormatBool(b.Enabled)
	instant := func(v nullable.Nullable[time.Time]) *string {
		if !v.IsSpecified() || v.IsNull() {
			return nil
		}
		t := appsettings.TimeValue(v.MustGet())
		return &t
	}
	settings, err := s.saveSettings(ctx, map[string]*string{
		appsettings.KeyMaintenanceEnabled:  &enabled,
		appsettings.KeyMaintenanceMessage:  given(b.Message),
		appsettings.KeyMaintenanceStartsAt: instant(b.StartsAt),
		appsettings.KeyMaintenanceEndsAt:   instant(b.EndsAt),
	})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminMaintenanceSettings200JSONResponse(settings), nil
}

// PutAdminFeatureSettings saves the feature switches (P1.4,
// docs/plan/P1-admin-insights.md).
func (s *Server) PutAdminFeatureSettings(ctx context.Context, request contract.PutAdminFeatureSettingsRequestObject) (contract.PutAdminFeatureSettingsResponseObject, error) {
	b := request.Body
	// Without the server's flag the colour profile is stored as off, not
	// refused: a panel sends every switch with each save, and one left on
	// from before the flag existed must not stop the others from being saved
	// nor come on by itself when the flag is set.
	colorProfile := b.ColorProfile && s.s.ServerColorProfile
	value := func(on bool) *string {
		v := strconv.FormatBool(on)
		return &v
	}
	values := map[string]*string{
		appsettings.KeyFeatureStylist:      value(b.Stylist),
		appsettings.KeyFeatureColorProfile: value(colorProfile),
		appsettings.KeyFeatureVisionAI:     value(b.VisionAi),
		appsettings.KeyFeatureOutfitAI:     value(b.OutfitAi),
		appsettings.KeyFeatureSMSSignIn:    value(b.SmsSignIn),
	}
	// The e-mail code's switch (B9) is left as it is when an admin page
	// released before it saves the others.
	if b.EmailVerification != nil {
		values[appsettings.KeyFeatureEmailCode] = value(*b.EmailVerification)
	}
	// So are the buying advisor's (BA2) and the store reviewers' sign-in (RV).
	if b.BuyingAdvisor != nil {
		values[appsettings.KeyFeatureBuyingAdvisor] = value(*b.BuyingAdvisor)
	}
	if b.DemoSignIn != nil {
		values[appsettings.KeyFeatureDemoSignIn] = value(*b.DemoSignIn)
	}
	settings, err := s.saveSettings(ctx, values)
	if err != nil {
		return nil, err
	}
	return contract.PutAdminFeatureSettings200JSONResponse(settings), nil
}

// features are the feature switches in force (P1.4): every section on
// (and those that are off by default off) while no policy could be read.
func (s *Server) features(ctx context.Context) appsettings.Features {
	return s.appPolicy(ctx).Policy.Features
}
