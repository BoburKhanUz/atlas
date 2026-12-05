// Package appsettings reads the app's settings that the owner edits in the
// admin panel (B8): for now the support contacts the app's "About and help"
// screen shows (GET /api/v1/app/support). Every value is checked when it is
// read: one that is not valid is served as not set, and logged, never
// passed on as stored.
package appsettings

import (
	"context"
	"fmt"
	"log/slog"
	"net/url"
	"regexp"
	"slices"
	"strconv"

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

// The monthly AI budget's range in dollars (docs/plan/B8.md: AI byudjeti).
const (
	MinAIMonthlyBudget = 1
	MaxAIMonthlyBudget = 100000
)

// monthlyBudget is a budget as stored: digits only, no sign or leading zero.
var monthlyBudget = regexp.MustCompile(`^[1-9][0-9]{0,5}$`)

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
	for _, field := range []struct {
		key   string
		valid func(string) bool
		into  **string
	}{
		{KeySupportEmail, validEmail, &s.Email},
		{KeySupportTelegram, telegramUsername.MatchString, &s.Telegram},
		{KeySupportFAQURL, validHTTPSURL, &s.FAQURL},
	} {
		v, ok := values[field.key]
		switch {
		case !ok:
		case field.valid(v):
			*field.into = &v
		default:
			invalid = append(invalid, field.key)
		}
	}
	slices.Sort(invalid)
	return s, invalid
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

// Service reads the settings from the database.
type Service struct {
	q   *store.Queries
	log *slog.Logger
}

// New returns a Service over the database.
func New(db store.DBTX, log *slog.Logger) *Service {
	return &Service{q: store.New(db), log: log}
}

// MonthlyAIBudget reads the monthly AI budget in dollars; nil when not set.
// A stored value that is not valid is logged (its key) and served as not set.
func (s *Service) MonthlyAIBudget(ctx context.Context) (*int, error) {
	rows, err := s.q.AppSettings(ctx, []string{KeyAIMonthlyBudget})
	if err != nil {
		return nil, fmt.Errorf("read the AI budget: %w", err)
	}
	if len(rows) == 0 {
		return nil, nil
	}
	dollars, ok := MonthlyAIBudgetFrom(rows[0].Value)
	if !ok {
		s.log.WarnContext(ctx, "app setting: the stored value is not valid, served as not set", "key", KeyAIMonthlyBudget)
		return nil, nil
	}
	return &dollars, nil
}

// Support reads the support contacts. A stored value that is not valid is
// logged (its key, not the value) and served as not set.
func (s *Service) Support(ctx context.Context) (Support, error) {
	rows, err := s.q.AppSettings(ctx, SupportKeys())
	if err != nil {
		return Support{}, fmt.Errorf("read the support settings: %w", err)
	}
	values := make(map[string]string, len(rows))
	for _, r := range rows {
		values[r.Key] = r.Value
	}
	support, invalid := SupportFrom(values)
	for _, key := range invalid {
		s.log.WarnContext(ctx, "app setting: the stored value is not valid, served as not set", "key", key)
	}
	return support, nil
}
