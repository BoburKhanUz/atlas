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

	"lookly/internal/platform"
	"lookly/internal/store"
)

// The keys of the support contacts in "AppSetting".
const (
	KeySupportEmail    = "support.email"
	KeySupportTelegram = "support.telegram"
	KeySupportFAQURL   = "support.faqUrl"
)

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
