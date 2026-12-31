package httpapi

import (
	"bytes"
	"context"
	"errors"
	"io"
	"net/http"
	"net/url"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"lookly/internal/accounts"
	"lookly/internal/admin"
	"lookly/internal/apierr"
	"lookly/internal/apppolicy"
	"lookly/internal/appsettings"
	"lookly/internal/appversion"
	"lookly/internal/auth"
	"lookly/internal/legal"
	"lookly/internal/session"
)

// Identity is the authenticated caller of a request.
type Identity struct {
	UserID    string
	Email     string
	SessionID string
}

// Gate is what every request passes before its handler runs, in this order:
//
//  1. the cross-site request guard (CrossSiteWrite): 403 FORBIDDEN;
//  2. unless the route is exempt: a mobile app older than the minimum
//     enforced for its platform (Policy), or for a request that names no
//     platform the oldest version served (MinAppVersion), gets 426
//     APP_UPDATE_REQUIRED;
//     2b. unless the route is exempt: a mobile request while the maintenance
//     mode is active (Policy) gets 503 MAINTENANCE;
//  3. for a route that is not public: the access token (Credential) must be
//     ours and unexpired, and its session must still stand: 401 UNAUTHORIZED
//     (on the account deletion, 404 NOT_FOUND when the session is gone with
//     its account: goneIsNotFound);
//  4. unless the route is exempt: the user's consent to the legal texts must
//     be current, and the account an adult's: 403 CONSENT_REQUIRED;
//     4b. for a route that sends the user's data to the AI service: both AI
//     consents must be in force: 403 AI_CONSENT_REQUIRED;
//  5. for a route with a body rule: the body is judged, and the generated
//     decoder then reads its canonical form.
//
// A route that is not in the table is closed: it needs a session and a
// current consent. A test compares the table with the contract.
type Gate struct {
	Tokens interface {
		Verify(token string, now time.Time) (auth.Claims, bool)
	}
	Sessions interface {
		Alive(ctx context.Context, sessionID, userID string) (bool, error)
	}
	Consent interface {
		// Standing: whether the account is held at the consent step, and
		// whether the user's data may go to the AI service now.
		Standing(ctx context.Context, userID string) (legal.Standing, error)
	}
	// Users says whether an account still exists (see goneIsNotFound) and
	// whether it is blocked.
	Users interface {
		Exists(ctx context.Context, userID string) (bool, error)
		Blocked(ctx context.Context, userID string) (bool, error)
		// Demo: a store reviewers' demo account (RV).
		Demo(ctx context.Context, userID string) (bool, error)
	}
	// Admins finds the signed-in admin of an admin session token (the
	// admin panel's routes, B8).
	Admins interface {
		Authenticate(ctx context.Context, token string) (admin.Identity, bool, error)
	}
	// TrustProxy: the server is behind the reverse proxy that sets the
	// forwarding headers (TRUST_PROXY=1).
	TrustProxy bool
	// HTTPSOnly: the site is served over https only (its cookies are
	// Secure), so a write from an http page of our own host name is refused
	// as another site's.
	HTTPSOnly bool
	// MinAppVersion is the oldest mobile app version served
	// (LOOKLY_MIN_APP_VERSION); nil serves every version. Only a request
	// that says it comes from the mobile app and names its version
	// (AppVersionHeader) is checked: a courtesy that sends an old app to its
	// update screen, not a security control (any caller can claim any
	// version).
	MinAppVersion *appversion.Version
	// Policy is the mobile app's version policy per platform and its
	// maintenance mode (docs/plan/P0-app-policy.md); nil: none. A request
	// that names a platform (PlatformHeader) is held to that platform's
	// enforced minimum only, never to MinAppVersion; one that names none,
	// to MinAppVersion only. Like the version itself, the platform is a
	// courtesy, not a security control.
	Policy AppPolicy
	// Now is the clock tokens are checked against (time.Now when nil).
	Now func() time.Time
}

// AppPolicy is the policy in force (apppolicy.Cache).
type AppPolicy interface {
	Current(ctx context.Context) apppolicy.Snapshot
}

// The wait a maintenance refusal asks for (Retry-After): until the end when
// there is one, within these bounds; otherwise the default.
const (
	maintenanceDefaultWait = 5 * time.Minute
	maintenanceMinWait     = time.Minute
	maintenanceMaxWait     = time.Hour
)

type access int

const (
	// sessionRequired is the zero value on purpose: what is not listed is closed.
	sessionRequired access = iota
	// public routes take no credentials.
	public
	// sessionOptional routes use a valid session when there is one and work
	// without (sign-out is idempotent).
	sessionOptional
	// The admin panel's routes (B8) take the admin cookie, never a user's
	// credentials, and skip the user's consent check.
	//
	// adminSignIn: the second step of an admin sign-in; the service checks
	// the sign-in the cookie names.
	adminSignIn
	// adminSession: a signed-in admin of either role.
	adminSession
	// superAdminSession: a signed-in Super Admin; an Admin gets 403.
	superAdminSession
)

// isAdmin: a route of the admin panel's API.
func (a access) isAdmin() bool {
	return a == adminSignIn || a == adminSession || a == superAdminSession
}

type routeRule struct {
	access access
	// consentExempt: served although the user's consent is out of date (the
	// routes that let the user see who they are, review and accept the
	// texts, or delete the account).
	consentExempt bool
	// ai: the route's work sends the user's data to the AI service, so it
	// needs both AI consents (A1), asked before anything of the request is
	// read. The outfit generation is not one: without them it answers with
	// the engine's outfits and asks for no choice of the stylist.
	ai bool
	// notDemo: refused to the store reviewers' demo accounts (RV): what
	// costs money or gives Premium, and what changes how the account is
	// signed in to.
	notDemo bool
	// bodyLimit and timeout replace DefaultBodyLimit and RequestTimeout for
	// the route (zero: the defaults).
	bodyLimit int64
	timeout   time.Duration
	// request judges the request's headers before anything of it is read.
	request func(*http.Request) *apierr.Error
	// itemID: the path holds an id ({id} in the route's pattern), judged
	// (ItemID) before the query and the body, as the Next.js routes do.
	itemID bool
	// day: the path holds a calendar day ({date} in the route's pattern),
	// judged (CalendarDate) as the id is.
	day bool
	// query judges the query string and rewrites it in canonical form
	// before the generated decoder reads it.
	query QueryRule
	// body judges the request body before the generated decoder reads it.
	body BodyRule
	// mobileBodyOnly: the body belongs to mobile mode; in web mode the
	// cookies carry everything and a body is not read at all.
	mobileBodyOnly bool
	// goneIsNotFound: a token of ours whose session is gone because its
	// account was deleted is answered NOT_FOUND, not UNAUTHORIZED. The
	// account deletion only: the app asks again after a lost answer, and
	// "the account is gone" is what lets it clear the user's data (the
	// Next.js API, which did not check sessions, answered so for as long as
	// the token lived).
	goneIsNotFound bool
	// versionExempt: served to an app older than MinAppVersion. The
	// session's refresh and sign-out (an old app keeps its session while
	// it is updated), the version check (the update screen shows the
	// version needed), the health check, the contract, signed images and
	// error reports.
	versionExempt bool
	// maintenanceExempt: served to the app during maintenance
	// (docs/plan/P0-app-policy.md): the version check (the maintenance
	// screen reads its message there), the support contacts (shown on that
	// screen), the website's store links, the health check, the contract,
	// signed images, error reports, and the session's refresh and sign-out
	// (maintenance never signs a user out). Every admin route is exempt too.
	maintenanceExempt bool
}

// routes are the rules of the routes served, keyed by the router's pattern.
var routes = map[string]routeRule{
	"GET /api/health":                       {access: public, versionExempt: true, maintenanceExempt: true},
	"POST /api/v1/auth/register":            {access: public, body: RegisterBody},
	"POST /api/v1/auth/login":               {access: public, body: LoginBody},
	"POST /api/v1/auth/demo/login":          {access: public, body: LoginBody},
	"POST /api/v1/auth/refresh":             {access: public, body: RefreshBody, mobileBodyOnly: true, versionExempt: true, maintenanceExempt: true},
	"POST /api/v1/auth/logout":              {access: sessionOptional, body: LogoutBody, mobileBodyOnly: true, versionExempt: true, maintenanceExempt: true},
	"GET /api/v1/auth/me":                   {consentExempt: true},
	"POST /api/v1/auth/password/forgot":     {access: public, body: PasswordForgotBody},
	"POST /api/v1/auth/password/reset":      {access: public, body: PasswordResetBody},
	"POST /api/v1/auth/phone/code":          {access: public, body: PhoneCodeBody},
	"POST /api/v1/auth/phone/verify":        {access: public, body: PhoneVerifyBody},
	"POST /api/v1/auth/telegram/start":      {access: public, body: TelegramStartBody},
	"POST /api/v1/auth/telegram/verify":     {access: public, body: TelegramVerifyBody},
	"POST /api/v1/auth/telegram/sms-code":   {access: public, body: TelegramAttemptBody},
	"POST /api/v1/auth/telegram/sms-verify": {access: public, body: TelegramVerifyBody},
	"POST /api/v1/auth/email/code":          {access: public, body: EmailCodeBody},
	"POST /api/v1/auth/email/verify":        {access: public, body: EmailVerifyBody},
	"POST /api/v1/auth/register/code":       {access: public, body: RegisterCodeBody},
	"POST /api/v1/auth/password/code":       {access: public, body: PasswordCodeBody},
	"POST /api/v1/auth/password/reset-code": {access: public, body: PasswordResetCodeBody},
	"GET /api/v1/legal":                     {access: public},
	"POST /api/v1/legal/consent":            {consentExempt: true, body: LegalConsentBody},
	"GET /api/v1/consents":                  {consentExempt: true},
	"PUT /api/v1/consents/{kind}":           {consentExempt: true, body: ConsentChangeBody},
	"DELETE /api/v1/account":                {consentExempt: true, goneIsNotFound: true},
	"GET /api/v1/profile":                   {},
	"PATCH /api/v1/profile":                 {body: ProfilePatchBody},
	"POST /api/v1/profile/phone/code":       {notDemo: true, body: PhoneCodeBody},
	"POST /api/v1/profile/phone/verify":     {notDemo: true, body: PhoneLinkVerifyBody},
	"POST /api/v1/profile/email/code":       {notDemo: true, body: EmailCodeBody},
	"POST /api/v1/profile/email/verify":     {notDemo: true, body: EmailLinkVerifyBody},
	"POST /api/v1/profile/password":         {notDemo: true, body: PasswordChangeBody},

	"POST /api/v1/profile/sign-out-others":     {},
	"GET /api/v1/profile/method-proof":         {},
	"POST /api/v1/profile/method-proof/code":   {notDemo: true, body: MethodProofCodeBody},
	"POST /api/v1/profile/method-proof/verify": {notDemo: true, body: MethodProofVerifyBody},

	"GET /api/v1/profile/telegram":               {},
	"DELETE /api/v1/profile/telegram":            {},
	"POST /api/v1/profile/telegram/link":         {notDemo: true},
	"POST /api/v1/profile/telegram/link/verify":  {notDemo: true, body: TelegramLinkVerifyBody},
	"PUT /api/v1/profile/telegram/notifications": {body: TelegramNotificationsBody},

	mediaRoute: {access: public, versionExempt: true, maintenanceExempt: true}, // the signed link is the credential

	"GET /api/v1/wardrobe/items":               {query: WardrobeListQuery},
	"POST /api/v1/wardrobe/items":              {ai: true, request: UploadHeaders, bodyLimit: UploadBodyLimit, timeout: UploadTimeout},
	"GET /api/v1/wardrobe/items/{id}":          {itemID: true},
	"GET /api/v1/wardrobe/stats":               {},
	"PATCH /api/v1/wardrobe/items/{id}":        {itemID: true, body: WardrobePatchBody},
	"DELETE /api/v1/wardrobe/items/{id}":       {itemID: true},
	"GET /api/v1/wardrobe/uploads":             {},
	"POST /api/v1/wardrobe/uploads/{id}/retry": {ai: true, itemID: true},

	"POST /api/v1/purchase-checks":               {ai: true, request: UploadHeaders, bodyLimit: UploadBodyLimit, timeout: UploadTimeout},
	"GET /api/v1/purchase-checks":                {},
	"GET /api/v1/purchase-checks/{id}":           {itemID: true},
	"DELETE /api/v1/purchase-checks/{id}":        {itemID: true},
	"PATCH /api/v1/purchase-checks/{id}":         {itemID: true, body: PurchaseCheckPatchBody},
	"POST /api/v1/purchase-checks/{id}/retry":    {ai: true, itemID: true},
	"POST /api/v1/purchase-checks/{id}/wardrobe": {itemID: true},

	"GET /api/v1/weather/current":               {query: WeatherQuery},
	"POST /api/v1/outfits/generate":             {body: OutfitGenerateBody},
	"GET /api/v1/outfits":                       {query: OutfitListQuery},
	"POST /api/v1/outfits":                      {body: OutfitSaveBody},
	"POST /api/v1/ai-reports":                   {body: AiReportBody},
	"GET /api/v1/outfits/picks/{id}":            {itemID: true},
	"GET /api/v1/outfits/{id}":                  {itemID: true},
	"PATCH /api/v1/outfits/{id}":                {itemID: true, body: OutfitPatchBody},
	"DELETE /api/v1/outfits/{id}":               {itemID: true},
	"POST /api/v1/outfits/{id}/feedback":        {itemID: true, body: OutfitFeedbackBody},
	"POST /api/v1/stylist/chat":                 {ai: true, body: StylistChatBody},
	"GET /api/v1/calendar":                      {query: CalendarQuery},
	"PUT /api/v1/calendar/{date}":               {day: true, body: CalendarDayBody},
	"DELETE /api/v1/calendar/{date}":            {day: true},
	"GET /api/v1/stylist/conversations":         {},
	"GET /api/v1/stylist/conversations/{id}":    {itemID: true},
	"POST /api/v1/stylist/messages/{id}/outfit": {itemID: true},
	"POST /api/v1/stylist/messages/{id}/retry":  {ai: true, itemID: true},
	"POST /api/v1/color-profile/analyze":        {request: FormHeaders, bodyLimit: UploadBodyLimit, timeout: SelfieTimeout},
	"GET /api/v1/color-profile":                 {},
	"DELETE /api/v1/color-profile":              {},
	"POST /api/v1/client-errors":                {access: public, body: ClientErrorsBody, versionExempt: true, maintenanceExempt: true},
	"GET /api/v1/openapi.json":                  {access: public, versionExempt: true, maintenanceExempt: true},
	"GET /api/v1/app/version":                   {access: public, versionExempt: true, maintenanceExempt: true}, // tells an old app what it needs
	"GET /api/v1/app/support":                   {access: public, maintenanceExempt: true},                      // the "About and help" contacts: the same for everyone
	"GET /api/v1/app/landing":                   {access: public, versionExempt: true, maintenanceExempt: true}, // the website's store links
	"GET /api/v1/app/language":                  {access: public, versionExempt: true, maintenanceExempt: true}, // the first screen's language, before anything else

	// Premium (B11). The app's subscription routes are the app's; the
	// billing routes are the website's (the handlers refuse the app) and
	// the payment callbacks the providers', which no app version concerns.
	// Maintenance stops the app's requests only; the checkout is not
	// exempt, so a request that says it is the app's is stopped there like
	// any other app request (and refused by the handler otherwise). The
	// providers' callbacks and the store notifications stay exempt whatever
	// headers they carry, so that a payment made before maintenance is
	// recorded during it, and so do the plans and the order read, so that a
	// buyer who has paid sees the order. Each callback checks its
	// provider's signature or key itself.
	"GET /api/v1/subscription":          {},
	"POST /api/v1/subscription/trial":   {notDemo: true},
	"POST /api/v1/subscription/google":  {notDemo: true, body: GooglePurchaseBody},
	"POST /api/v1/subscription/apple":   {notDemo: true, body: ApplePurchaseBody},
	"POST /api/v1/subscription/restore": {notDemo: true, body: RestorePurchasesBody, bodyLimit: RestoreBodyLimit},
	"GET /api/v1/billing/plans":         {access: sessionOptional, versionExempt: true, maintenanceExempt: true},
	"POST /api/v1/billing/checkout":     {notDemo: true, body: CheckoutBody, versionExempt: true},
	"GET /api/v1/billing/orders/{id}":   {itemID: true, versionExempt: true, maintenanceExempt: true},
	clickPrepareRoute:                   {access: public, versionExempt: true, maintenanceExempt: true},
	clickCompleteRoute:                  {access: public, versionExempt: true, maintenanceExempt: true},
	paymeRoute:                          {access: public, versionExempt: true, maintenanceExempt: true},
	payxRoute:                           {access: public, versionExempt: true, maintenanceExempt: true},
	googleRTDNRoute:                     {access: public, versionExempt: true, maintenanceExempt: true},
	appleNotifyRoute:                    {access: public, versionExempt: true, maintenanceExempt: true},

	// The Telegram bot's updates (TG1): Telegram's secret is checked in the
	// handler, before the body is read.
	telegramWebhookRoute: {access: public, versionExempt: true, maintenanceExempt: true, bodyLimit: TelegramBodyLimit},

	// The admin panel (B8): its sign-in is public, the rest needs the admin
	// cookie of a signed-in admin. The panel is a web page, not the mobile
	// app: no route of it is refused to an old app version.
	"POST /api/admin/v1/auth/login":                  {access: public, body: AdminLoginBody, versionExempt: true},
	"POST /api/admin/v1/auth/code":                   {access: adminSignIn, body: AdminCodeBody, versionExempt: true},
	"POST /api/admin/v1/auth/invite":                 {access: public, body: AdminInviteBody, versionExempt: true},
	"POST /api/admin/v1/auth/logout":                 {access: public, versionExempt: true},
	"GET /api/admin/v1/me":                           {access: adminSession, versionExempt: true},
	"POST /api/admin/v1/me/password":                 {access: adminSession, body: AdminPasswordBody, versionExempt: true},
	"GET /api/admin/v1/users":                        {access: adminSession, query: AdminUsersQuery, versionExempt: true},
	"GET /api/admin/v1/audit":                        {access: adminSession, query: AdminAuditQuery, versionExempt: true},
	"GET /api/admin/v1/dashboard":                    {access: adminSession, query: AdminPeriodQuery, versionExempt: true},
	"GET /api/admin/v1/status":                       {access: adminSession, versionExempt: true},
	"GET /api/admin/v1/ai":                           {access: adminSession, query: AdminPeriodQuery, versionExempt: true},
	"GET /api/admin/v1/wardrobe":                     {access: adminSession, query: AdminPeriodQuery, versionExempt: true},
	"GET /api/admin/v1/outfits":                      {access: adminSession, query: AdminPeriodQuery, versionExempt: true},
	"GET /api/admin/v1/analytics":                    {access: adminSession, versionExempt: true},
	"GET /api/admin/v1/client-errors":                {access: adminSession, query: AdminPeriodQuery, versionExempt: true},
	"GET /api/admin/v1/settings":                     {access: adminSession, versionExempt: true},
	"PUT /api/admin/v1/settings/support":             {access: superAdminSession, body: AdminSupportSettingsBody, versionExempt: true},
	"PUT /api/admin/v1/settings/stores":              {access: superAdminSession, body: AdminStoreSettingsBody, versionExempt: true},
	"PUT /api/admin/v1/settings/ai-budget":           {access: superAdminSession, body: AdminAIBudgetSettingsBody, versionExempt: true},
	"GET /api/admin/v1/sms":                          {access: adminSession, versionExempt: true},
	"PUT /api/admin/v1/sms":                          {access: superAdminSession, body: AdminSmsBody, versionExempt: true},
	"POST /api/admin/v1/sms/disconnect":              {access: superAdminSession, body: AdminCodeBody, versionExempt: true},
	"POST /api/admin/v1/sms/test-message":            {access: superAdminSession, body: AdminSmsTestBody, versionExempt: true},
	"GET /api/admin/v1/telegram":                     {access: adminSession, versionExempt: true},
	"PUT /api/admin/v1/telegram":                     {access: superAdminSession, body: AdminTelegramBody, versionExempt: true},
	"POST /api/admin/v1/telegram/disconnect":         {access: superAdminSession, body: AdminCodeBody, versionExempt: true},
	"PUT /api/admin/v1/telegram/sign-in":             {access: superAdminSession, body: AdminTelegramSignInBody, versionExempt: true},
	"PUT /api/admin/v1/telegram/notifications":       {access: superAdminSession, body: AdminTelegramNotificationsBody, versionExempt: true},
	"GET /api/admin/v1/telegram/webhook":             {access: adminSession, versionExempt: true},
	"POST /api/admin/v1/telegram/test-link":          {access: superAdminSession, versionExempt: true},
	"POST /api/admin/v1/telegram/test-message":       {access: superAdminSession, versionExempt: true},
	"PUT /api/admin/v1/settings/mobile-app":          {access: superAdminSession, body: AdminMobileAppSettingsBody, versionExempt: true},
	"PUT /api/admin/v1/settings/mobile-app/android":  {access: superAdminSession, body: AdminPlatformPolicyBody, versionExempt: true},
	"PUT /api/admin/v1/settings/mobile-app/ios":      {access: superAdminSession, body: AdminPlatformPolicyBody, versionExempt: true},
	"PUT /api/admin/v1/settings/features":            {access: superAdminSession, body: AdminFeatureSettingsBody, versionExempt: true},
	"PUT /api/admin/v1/settings/maintenance":         {access: superAdminSession, body: AdminMaintenanceSettingsBody, versionExempt: true},
	"GET /api/admin/v1/users/{id}":                   {access: adminSession, itemID: true, versionExempt: true},
	"GET /api/admin/v1/ai-reports":                   {access: adminSession, query: AdminAiReportsQuery, versionExempt: true},
	"GET /api/admin/v1/ai-reports/{id}":              {access: adminSession, itemID: true, versionExempt: true},
	"POST /api/admin/v1/ai-reports/{id}/review":      {access: adminSession, itemID: true, versionExempt: true},
	"POST /api/admin/v1/users/{id}/block":            {access: adminSession, itemID: true, body: AdminBlockBody, versionExempt: true},
	"POST /api/admin/v1/users/{id}/unblock":          {access: adminSession, itemID: true, versionExempt: true},
	"POST /api/admin/v1/users/{id}/delete":           {access: superAdminSession, itemID: true, body: AdminDeleteUserBody, versionExempt: true},
	"GET /api/admin/v1/admins":                       {access: superAdminSession, versionExempt: true},
	"POST /api/admin/v1/admins":                      {access: superAdminSession, body: AdminAddBody, versionExempt: true},
	"POST /api/admin/v1/admins/{id}/role":            {access: superAdminSession, itemID: true, body: AdminRoleBody, versionExempt: true},
	"POST /api/admin/v1/admins/{id}/disable":         {access: superAdminSession, itemID: true, versionExempt: true},
	"POST /api/admin/v1/admins/{id}/enable":          {access: superAdminSession, itemID: true, versionExempt: true},
	"POST /api/admin/v1/admins/{id}/2fa-reset":       {access: superAdminSession, itemID: true, versionExempt: true},
	"POST /api/admin/v1/admins/{id}/invite":          {access: superAdminSession, itemID: true, versionExempt: true},
	"GET /api/admin/v1/payments":                     {access: adminSession, versionExempt: true},
	"PUT /api/admin/v1/payments/audience":            {access: superAdminSession, body: AdminPaymentsAudienceBody, versionExempt: true},
	"PUT /api/admin/v1/payments/test-accounts":       {access: superAdminSession, body: AdminPaymentsTestAccountsBody, versionExempt: true},
	"PUT /api/admin/v1/payments/prices":              {access: superAdminSession, body: AdminPaymentsPricesBody, versionExempt: true},
	"PUT /api/admin/v1/payments/keys/click":          {access: superAdminSession, body: AdminClickKeysBody, versionExempt: true},
	"PUT /api/admin/v1/payments/keys/payme":          {access: superAdminSession, body: AdminPaymeKeysBody, versionExempt: true},
	"PUT /api/admin/v1/payments/keys/payx":           {access: superAdminSession, body: AdminPayXKeysBody, versionExempt: true},
	"POST /api/admin/v1/payments/keys/disconnect":    {access: superAdminSession, body: AdminPaymentDisconnectBody, versionExempt: true},
	"PUT /api/admin/v1/payments/limits":              {access: superAdminSession, body: AdminPaymentsLimitsBody, versionExempt: true},
	"PUT /api/admin/v1/payments/features":            {access: superAdminSession, body: AdminPaymentsFeaturesBody, versionExempt: true},
	"GET /api/admin/v1/subscriptions":                {access: adminSession, query: AdminSubscriptionsQuery, versionExempt: true},
	"GET /api/admin/v1/users/{id}/subscription":      {access: adminSession, itemID: true, versionExempt: true},
	"POST /api/admin/v1/users/{id}/subscription/end": {access: superAdminSession, itemID: true, body: AdminEndPremiumBody, versionExempt: true},
}

type adminKey struct{}

// adminFrom is the signed-in admin, when the gate found one.
func adminFrom(ctx context.Context) (admin.Identity, bool) {
	id, ok := ctx.Value(adminKey{}).(admin.Identity)
	return id, ok
}

type identityKey struct{}
type requestKey struct{}

// identityFrom is the authenticated caller, when the gate found one.
func identityFrom(ctx context.Context) (Identity, bool) {
	id, ok := ctx.Value(identityKey{}).(Identity)
	return id, ok
}

// requestFrom is the HTTP request behind a handler's context: handlers read
// the client mode, cookies and client details from it.
func requestFrom(ctx context.Context) *http.Request {
	r, _ := ctx.Value(requestKey{}).(*http.Request)
	return r
}

func (g *Gate) middleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		info := infoFrom(r.Context())
		rule := routes[info.route]
		if strings.HasPrefix(r.URL.Path, "/api/admin/") {
			// Nothing the admin API answers, refusals included, is kept by
			// a browser or a proxy.
			w.Header().Set("Cache-Control", "no-store")
		}

		if CrossSiteWrite(r, g.TrustProxy, g.HTTPSOnly) {
			info.log.Warn("cross-site write rejected", "requestId", info.id, "method", r.Method, "route", info.route)
			WriteError(w, r, apierr.New(apierr.Forbidden))
			return
		}

		// 426 without the Upgrade header RFC 9110 asks for: there is no
		// protocol to switch to (the app itself must be updated), and
		// Upgrade is a hop-by-hop header the reverse proxy drops anyway.
		if ClientType(r) == session.Mobile {
			// The policy is read only for the app's requests, and once.
			var snap *apppolicy.Snapshot
			policy := func() apppolicy.Snapshot {
				if snap == nil {
					s := g.policy(r.Context())
					snap = &s
				}
				return *snap
			}
			if !rule.versionExempt && g.olderApp(r, policy) {
				WriteError(w, r, apierr.New(apierr.AppUpdateRequired))
				return
			}
			if !rule.maintenanceExempt && !strings.Contains(info.route, " /api/admin/") {
				if refusal := g.maintenanceRefusal(policy()); refusal != nil {
					WriteError(w, r, refusal)
					return
				}
			}
		}

		ctx := r.Context()
		if rule.access == adminSession || rule.access == superAdminSession {
			token, _ := cookie(r, AdminCookie)
			who, ok, err := g.Admins.Authenticate(ctx, token)
			switch {
			case err != nil:
				WriteError(w, r, err)
				return
			case !ok:
				WriteError(w, r, apierr.New(apierr.Unauthorized))
				return
			}
			// The audit log records the address of this request.
			who.IP = ""
			if addr, known := ClientAddr(r, g.TrustProxy); known {
				who.IP = addr.String()
			}
			info.userID = "admin:" + who.AdminID // for the request log
			if rule.access == superAdminSession && who.Role != admin.SuperAdmin {
				info.log.Warn("super admin route refused to an admin", "requestId", info.id, "route", info.route, "adminId", who.AdminID)
				WriteError(w, r, apierr.New(apierr.Forbidden))
				return
			}
			ctx = context.WithValue(ctx, adminKey{}, who)
		}
		if rule.access != public && !rule.access.isAdmin() {
			id, ok, orphan, err := g.authenticate(r)
			if err == nil && !ok && orphan != "" && rule.access != sessionOptional {
				// A valid token whose session is gone: a block (B8) says so.
				blocked, berr := g.Users.Blocked(ctx, orphan)
				switch {
				case berr != nil:
					err = berr
				case blocked:
					WriteError(w, r, apierr.New(apierr.AccountBlocked))
					return
				}
			}
			switch {
			case err != nil:
				WriteError(w, r, err)
				return
			case !ok && rule.goneIsNotFound && orphan != "":
				// The token is ours and unexpired; only its session is gone.
				refusal := apierr.New(apierr.Unauthorized)
				exists, err := g.Users.Exists(ctx, orphan)
				switch {
				case err != nil:
					WriteError(w, r, err)
					return
				case !exists:
					refusal = apierr.With(apierr.NotFound, accounts.MsgUserNotFound)
				}
				WriteError(w, r, refusal)
				return
			case !ok && rule.access != sessionOptional:
				WriteError(w, r, apierr.New(apierr.Unauthorized))
				return
			case ok && rule.access == sessionRequired && !rule.consentExempt:
				standing, err := g.Consent.Standing(ctx, id.UserID)
				switch {
				case err != nil:
					WriteError(w, r, err)
					return
				case standing.ConsentRequired:
					WriteError(w, r, apierr.New(apierr.ConsentRequired))
					return
				case rule.ai && !standing.AIAllowed:
					WriteError(w, r, apierr.New(apierr.AiConsentRequired))
					return
				}
			}
			if ok && rule.notDemo {
				demo, err := g.Users.Demo(ctx, id.UserID)
				if err == nil && demo {
					err = apierr.With(apierr.Forbidden, session.MsgDemoAccount)
				}
				if err != nil {
					WriteError(w, r, err)
					return
				}
			}
			if ok {
				ctx = context.WithValue(ctx, identityKey{}, id)
				info.userID = id.UserID // for the request log
			}
		}

		if rule.request != nil {
			if refusal := rule.request(r); refusal != nil {
				WriteError(w, r, refusal)
				return
			}
		}
		if rule.itemID {
			raw, err := url.PathUnescape(idSegment(info.route, r.URL.EscapedPath()))
			// PostgreSQL holds neither a NUL nor bytes that are not UTF-8 in
			// text: such an id is malformed, not a database error.
			if err != nil || !utf8.ValidString(raw) || strings.ContainsRune(raw, 0) {
				WriteError(w, r, apierr.New(apierr.BadRequest))
				return
			}
			if _, refusal := ItemID(raw); refusal != nil {
				WriteError(w, r, refusal)
				return
			}
		}
		if rule.day {
			if _, refusal := CalendarDate(pathSegment(info.route, r.URL.EscapedPath(), "{date}")); refusal != nil {
				WriteError(w, r, refusal)
				return
			}
		}
		if rule.query != nil {
			canonical, refusal := rule.query(r.URL.Query())
			if refusal != nil {
				WriteError(w, r, refusal)
				return
			}
			r.URL.RawQuery = canonical.Encode()
		}

		if rule.body != nil {
			if rule.mobileBodyOnly && ClientType(r) != session.Mobile {
				r.Body = http.NoBody
				r.ContentLength = 0
			} else {
				raw, err := io.ReadAll(r.Body) // bounded by the body limit (Wrap)
				if err != nil {
					var tooLarge *http.MaxBytesError
					if !errors.As(err, &tooLarge) {
						err = apierr.New(apierr.BadRequest) // the body did not arrive whole
					}
					WriteError(w, r, err)
					return
				}
				canonical, refusal := rule.body(raw)
				if refusal != nil {
					WriteError(w, r, refusal)
					return
				}
				r.Body = io.NopCloser(bytes.NewReader(canonical))
				r.ContentLength = int64(len(canonical))
			}
		}

		r = r.WithContext(ctx)
		next.ServeHTTP(w, r.WithContext(context.WithValue(ctx, requestKey{}, r)))
	})
}

// policy is the policy in force; none when the gate has no Policy.
func (g *Gate) policy(ctx context.Context) apppolicy.Snapshot {
	if g.Policy == nil {
		return apppolicy.Snapshot{State: apppolicy.Unavailable}
	}
	return g.Policy.Current(ctx)
}

// olderApp: a request of the mobile app names a version older than the
// minimum enforced for it: its platform's (from the policy), or for a
// request that names no platform, MinAppVersion. A request that names no
// version, or something that is not one, is served as before.
func (g *Gate) olderApp(r *http.Request, policy func() apppolicy.Snapshot) bool {
	value, ok := header(r, AppVersionHeader)
	if !ok {
		return false
	}
	v, ok := appversion.ParseClient(value)
	if !ok {
		return false
	}
	minimum := g.MinAppVersion
	if platform, named := RequestPlatform(r); named {
		minimum = policy().Policy.EnforcedMinimum(platform)
	}
	return minimum != nil && v.OlderThan(*minimum)
}

// maintenanceRefusal is 503 MAINTENANCE while the maintenance mode is
// active, with the wait until its end (or the default); nil otherwise.
func (g *Gate) maintenanceRefusal(snap apppolicy.Snapshot) *apierr.Error {
	m := snap.Policy.Maintenance
	now := g.now()
	if m.State(now) != appsettings.MaintenanceActive {
		return nil
	}
	wait := maintenanceDefaultWait
	if m.EndsAt != nil {
		wait = min(max(m.EndsAt.Sub(now), maintenanceMinWait), maintenanceMaxWait)
	}
	refusal := apierr.New(apierr.Maintenance)
	refusal.RetryAfter = wait
	return refusal
}

func (g *Gate) now() time.Time {
	if g.Now != nil {
		return g.Now()
	}
	return time.Now()
}

// idSegment is the segment of the escaped path that the route's pattern
// names {id}. The router has matched the path to the pattern segment by
// segment, so the escaped path holds the id whole.
func idSegment(route, escapedPath string) string { return pathSegment(route, escapedPath, "{id}") }

// pathSegment is the escaped path's segment where the route's pattern has
// the placeholder; "" when there is none (refused as an empty value).
func pathSegment(route, escapedPath, placeholder string) string {
	pattern := strings.Split(route[strings.IndexByte(route, ' ')+1:], "/")
	path := strings.Split(escapedPath, "/")
	at := slices.Index(pattern, placeholder)
	if at < 0 || len(path) != len(pattern) {
		return ""
	}
	return path[at]
}

// authenticate finds the caller: the token must verify, name a session, and
// that session must still stand. ok is false for "nobody"; err is a failure
// to find out. orphan is the user id of a token that verifies but whose
// session is gone (goneIsNotFound needs it); such a token is never an
// identity.
func (g *Gate) authenticate(r *http.Request) (id Identity, ok bool, orphan string, err error) {
	token, via := Credential(r)
	if via == ViaNone {
		return Identity{}, false, "", nil
	}
	now := time.Now
	if g.Now != nil {
		now = g.Now
	}
	claims, verified := g.Tokens.Verify(token, now())
	if !verified {
		return Identity{}, false, "", nil
	}
	// A token without a session id names no session: Alive answers no.
	alive, err := g.Sessions.Alive(r.Context(), claims.SID, claims.Sub)
	switch {
	case err != nil:
		return Identity{}, false, "", err
	case !alive:
		return Identity{}, false, claims.Sub, nil
	}
	return Identity{UserID: claims.Sub, Email: claims.Email, SessionID: claims.SID}, true, "", nil
}
