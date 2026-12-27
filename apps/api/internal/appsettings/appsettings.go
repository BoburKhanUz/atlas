// Package appsettings reads the app's settings that the owner edits in the
// admin panel (B8): the support contacts the app's "About and help" screen
// shows (GET /api/v1/app/support), the store links of the landing page (GET
// /api/v1/app/landing), the monthly AI budget, and the mobile app's version
// policy and maintenance mode (docs/plan/P0-app-policy.md). Every value is checked
// when it is read: one that is not valid is served as not set, and logged,
// never passed on as stored. A save checks it with the same rule (Valid).
package appsettings

import (
	"context"
	"fmt"
	"log/slog"
	"net/url"
	"regexp"
	"slices"
	"strconv"
	"strings"

	"lookly/internal/config"
	"lookly/internal/platform"
	"lookly/internal/store"
)

// The keys of the support contacts in "AppSetting".
const (
	KeySupportEmail    = "support.email"
	KeySupportTelegram = "support.telegram"
	KeySupportFAQURL   = "support.faqUrl"
)

// KeyAIMonthlyBudget is the monthly AI budget in whole dollars (B8.4; set
// by a Super Admin in B8.6): absent means not set.
const KeyAIMonthlyBudget = "ai.monthlyBudgetUsd"

// The keys of the landing page's store links (B8.6).
const (
	KeyGooglePlayURL = "store.googlePlayUrl"
	KeyAppStoreURL   = "store.appStoreUrl"
)

// The hosts a store link must be on: the store's own address.
const (
	GooglePlayHost = "play.google.com"
	AppStoreHost   = "apps.apple.com"
)

// Valid reports whether value may be stored under key: the rule the read
// side applies to it. An unknown key is never valid.
func Valid(key, value string) bool {
	switch key {
	case KeySupportEmail:
		return validEmail(value)
	case KeySupportTelegram:
		return telegramUsername.MatchString(value)
	case KeySupportFAQURL:
		return validHTTPSURL(value)
	case KeyGooglePlayURL:
		return validStoreURL(value, GooglePlayHost)
	case KeyAppStoreURL:
		return validStoreURL(value, AppStoreHost)
	case KeyAIMonthlyBudget:
		_, ok := MonthlyAIBudgetFrom(value)
		return ok
	}
	valid, _ := validPolicyValue(key, value)
	return valid
}

// The monthly AI budget's range in dollars (docs/plan/B8.md: AI byudjeti).
const (
	MinAIMonthlyBudget = 1
	MaxAIMonthlyBudget = 100000
)

// monthlyBudget is a budget as stored: digits only, no sign or leading zero.
var monthlyBudget = regexp.MustCompile(`^[1-9][0-9]{0,5}$`)

// Known says whether key is one of the settings the owner edits.
func Known(key string) bool {
	_, policy := validPolicyValue(key, "")
	return slices.Contains(SupportKeys(), key) || slices.Contains(StoreKeys(), key) || key == KeyAIMonthlyBudget || policy
}

// MonthlyAIBudgetValue is a budget in dollars as stored (MonthlyAIBudgetFrom
// reads it back).
func MonthlyAIBudgetValue(dollars int) string { return strconv.Itoa(dollars) }

// MonthlyAIBudgetFrom is a stored budget's value; ok is false when it is not
// a whole number of 1 to 100 000 dollars.
func MonthlyAIBudgetFrom(value string) (dollars int, ok bool) {
	if !monthlyBudget.MatchString(value) {
		return 0, false
	}
	n, err := strconv.Atoi(value)
	if err != nil || n < MinAIMonthlyBudget || n > MaxAIMonthlyBudget {
		return 0, false
	}
	return n, true
}

// Limits of the values (the contract's AppSupportResponse says the same).
const (
	maxEmailLength = 254  // the longest address SMTP carries
	maxURLLength   = 2048 // what browsers and the app's link opener take
)

// telegramUsername is a Telegram username without "@": the app opens
// https://t.me/<username>.
var telegramUsername = regexp.MustCompile(`^[A-Za-z0-9_]{5,32}$`)

// Support are the support contacts; nil when not set (or not valid).
type Support struct {
	Email    *string
	Telegram *string // a username without "@"
	FAQURL   *string // an absolute https URL
}

// SupportKeys are the keys Support is read from, sorted.
func SupportKeys() []string {
	return []string{KeySupportEmail, KeySupportFAQURL, KeySupportTelegram}
}

// SupportFrom reads the support contacts from stored values (key → value).
// A key without a value is not set; a value that is not valid is not set
// either and its key is named in invalid (sorted).
func SupportFrom(values map[string]string) (s Support, invalid []string) {
	s = Support{
		Email:    validOf(values, KeySupportEmail, &invalid),
		Telegram: validOf(values, KeySupportTelegram, &invalid),
		FAQURL:   validOf(values, KeySupportFAQURL, &invalid),
	}
	return s, sorted(invalid)
}

func validEmail(s string) bool {
	return len(s) <= maxEmailLength && platform.ValidEmail(s)
}

// validHTTPSURL: an absolute https URL with a host and no user or password,
// written in printable ASCII (no spaces; other characters percent-encoded),
// at most maxURLLength long.
func validHTTPSURL(s string) bool {
	if len(s) > maxURLLength || len(s) < len("https://") || s[:len("https://")] != "https://" {
		return false
	}
	for i := range len(s) {
		if s[i] < '!' || s[i] > '~' {
			return false
		}
	}
	u, err := url.Parse(s)
	return err == nil && u.Scheme == "https" && u.Hostname() != "" && u.User == nil && u.Opaque == ""
}

// validStoreURL: an https URL as validHTTPSURL takes it, on exactly the
// store's host, without a port, its path starting right after the host
// (the contract's pattern; the landing page checks the host again).
func validStoreURL(s, host string) bool {
	if !validHTTPSURL(s) || !strings.HasPrefix(s, "https://"+host+"/") {
		return false
	}
	u, err := url.Parse(s)
	return err == nil && u.Host == host
}

// Stores are the landing page's store links; nil when not set (or not
// valid).
type Stores struct {
	GooglePlay *string
	AppStore   *string
}

// StoreKeys are the keys Stores is read from, sorted.
func StoreKeys() []string { return []string{KeyAppStoreURL, KeyGooglePlayURL} }

// StoresFrom reads the store links from stored values (key → value), as
// SupportFrom reads the contacts.
func StoresFrom(values map[string]string) (s Stores, invalid []string) {
	return Stores{GooglePlay: validOf(values, KeyGooglePlayURL, &invalid), AppStore: validOf(values, KeyAppStoreURL, &invalid)}, sorted(invalid)
}

// validOf is the value of key when it is set and valid; nil otherwise, and
// the key is added to invalid when it is set but not valid.
func validOf(values map[string]string, key string, invalid *[]string) *string {
	v, ok := values[key]
	switch {
	case !ok:
		return nil
	case Valid(key, v):
		return &v
	default:
		*invalid = append(*invalid, key)
		return nil
	}
}

func sorted(keys []string) []string {
	slices.Sort(keys)
	return keys
}

// Settings are all the settings the admin panel shows.
type Settings struct {
	Support         Support
	Stores          Stores
	MonthlyAIBudget *int
	// Policy is the mobile app's version policy and maintenance mode.
	Policy Policy
}

// Service reads the settings from the database.
type Service struct {
	q           *store.Queries
	log         *slog.Logger
	publicSales bool
}

// New returns a Service over the database for a server in env: staging
// never has payments on for everyone.
func New(db store.DBTX, log *slog.Logger, env config.Env) *Service {
	return &Service{q: store.New(db), log: log, publicSales: env != config.Staging}
}

// PublicSales says whether payments may be on for everyone here.
func (s *Service) PublicSales() bool { return s.publicSales }

// policyFrom is PolicyFrom on this server: an audience of everyone stored
// where it cannot hold counts as off.
func (s *Service) policyFrom(values map[string]string) Policy {
	p := PolicyFrom(values)
	if !s.publicSales && p.Billing.OnForEveryone() {
		p.Billing.Audience = AudienceOff
	}
	return p
}

// values reads the stored values of keys (key → value).
func (s *Service) values(ctx context.Context, keys []string) (map[string]string, error) {
	rows, err := s.q.AppSettings(ctx, keys)
	if err != nil {
		return nil, err
	}
	values := make(map[string]string, len(rows))
	for _, r := range rows {
		values[r.Key] = r.Value
	}
	return values, nil
}

// logInvalid logs each key whose stored value is not valid (the key, not
// the value).
func (s *Service) logInvalid(ctx context.Context, keys []string) {
	for _, key := range keys {
		s.log.WarnContext(ctx, "app setting: the stored value is not valid, served as not set", "key", key)
	}
}

// budgetFrom is the stored budget; nil when not set, or not valid (logged).
func (s *Service) budgetFrom(ctx context.Context, values map[string]string) *int {
	v, ok := values[KeyAIMonthlyBudget]
	if !ok {
		return nil
	}
	dollars, ok := MonthlyAIBudgetFrom(v)
	if !ok {
		s.logInvalid(ctx, []string{KeyAIMonthlyBudget})
		return nil
	}
	return &dollars
}

// MonthlyAIBudget reads the monthly AI budget in dollars; nil when not set.
// A stored value that is not valid is logged (its key) and served as not set.
func (s *Service) MonthlyAIBudget(ctx context.Context) (*int, error) {
	values, err := s.values(ctx, []string{KeyAIMonthlyBudget})
	if err != nil {
		return nil, fmt.Errorf("read the AI budget: %w", err)
	}
	return s.budgetFrom(ctx, values), nil
}

// Support reads the support contacts. A stored value that is not valid is
// logged (its key, not the value) and served as not set.
func (s *Service) Support(ctx context.Context) (Support, error) {
	values, err := s.values(ctx, SupportKeys())
	if err != nil {
		return Support{}, fmt.Errorf("read the support settings: %w", err)
	}
	support, invalid := SupportFrom(values)
	s.logInvalid(ctx, invalid)
	return support, nil
}

// Stores reads the landing page's store links, as Support reads the
// contacts.
func (s *Service) Stores(ctx context.Context) (Stores, error) {
	values, err := s.values(ctx, StoreKeys())
	if err != nil {
		return Stores{}, fmt.Errorf("read the store links: %w", err)
	}
	stores, invalid := StoresFrom(values)
	s.logInvalid(ctx, invalid)
	return stores, nil
}

// All reads every setting the admin panel shows, in one query. The policy's
// invalid values are not logged here: the policy's cache logs them
// (apppolicy), and the panel names them.
func (s *Service) All(ctx context.Context) (Settings, error) {
	keys := append(append(append(SupportKeys(), StoreKeys()...), KeyAIMonthlyBudget), PolicyKeys()...)
	values, err := s.values(ctx, keys)
	if err != nil {
		return Settings{}, fmt.Errorf("read the settings: %w", err)
	}
	support, invalidSupport := SupportFrom(values)
	stores, invalidStores := StoresFrom(values)
	s.logInvalid(ctx, append(invalidSupport, invalidStores...))
	return Settings{Support: support, Stores: stores, MonthlyAIBudget: s.budgetFrom(ctx, values), Policy: s.policyFrom(values)}, nil
}

// Policy reads the mobile app's version policy and maintenance mode (the
// cache in apppolicy logs what is not valid).
func (s *Service) Policy(ctx context.Context) (Policy, error) {
	values, err := s.values(ctx, PolicyKeys())
	if err != nil {
		return Policy{}, fmt.Errorf("read the app policy: %w", err)
	}
	return s.policyFrom(values), nil
}
