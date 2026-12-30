package payments

import (
	"context"
	"encoding/json"
	"fmt"
	"regexp"
	"time"

	"lookly/internal/config"
	"lookly/internal/sealing"
	"lookly/internal/store"
)

// The website's payment ways and their keys (docs/plan/PX-payment-keys.md).
// A way uses the keys a Super Admin connected in the admin panel or, while
// there are none, those of the server's settings (Click and Payme only).
// They are read from the database each time they are needed: a change holds
// at once on every instance.

// Providers.
const (
	Click = "click"
	Payme = "payme"
	PayX  = "payx"
)

// All are the website's payment ways, in the order the website shows them.
var All = []string{Click, Payme, PayX}

// Keys are the ways' keys. An empty secret (ClickSecretKey, PaymeKey,
// PayXToken): the way is not connected.
type Keys struct {
	ClickServiceID, ClickMerchantID, ClickSecretKey, ClickCheckoutURL string
	PaymeMerchantID, PaymeKey, PaymeCheckoutURL                       string
	PayXToken                                                         string
	// PayXWebhookSecret signs PayX's calls; empty: the token does, as
	// PayX's documentation has it.
	PayXWebhookSecret string
	// PayXTest: the token is a sandbox project's, whose payments move no
	// money.
	PayXTest bool
	// PublicBaseURL is the website's origin: the providers send the buyer
	// back to its return page.
	PublicBaseURL string
}

// secret is the way's secret, "" when it is not connected.
func (k Keys) secret(provider string) string {
	switch provider {
	case Click:
		return k.ClickSecretKey
	case Payme:
		return k.PaymeKey
	case PayX:
		return k.PayXToken
	}
	return ""
}

// ready says whether a way has its keys (and the website its origin, for the
// return page).
func (k Keys) ready(provider string) bool { return k.PublicBaseURL != "" && k.secret(provider) != "" }

// Money is which payments a server takes: production real ones only, staging
// test ones only (owner decision, 2026-12-25), a developer's machine both.
type Money struct{ Real, Test bool }

// MoneyOf is the payments the environment takes.
func MoneyOf(env config.Env) Money {
	return Money{Real: env != config.Staging, Test: env != config.Production}
}

func (m Money) takes(test bool) bool { return (test && m.Test) || (!test && m.Real) }

// ClickKeys, PaymeKeys and PayXKeys are one way's keys, as they are sealed.
type (
	ClickKeys struct {
		ServiceID  string `json:"serviceId"`
		MerchantID string `json:"merchantId"`
		SecretKey  string `json:"secretKey"`
	}
	PaymeKeys struct {
		MerchantID string `json:"merchantId"`
		Key        string `json:"key"`
	}
	PayXKeys struct {
		Token         string `json:"token"`
		WebhookSecret string `json:"webhookSecret,omitempty"`
		Test          bool   `json:"test,omitempty"`
	}
)

// A secret's length. The providers' are longer than the least and shorter
// than the most; a shorter one was not copied whole.
const (
	minSecret = 8
	maxSecret = 512
)

// secretText is a secret as a provider's cabinet shows it: visible ASCII
// (it is sent as a header, or hashed as it is).
var secretText = regexp.MustCompile(`^[!-~]+$`)

// ValidSecret says whether s can be a provider's secret.
func ValidSecret(s string) bool {
	return len(s) >= minSecret && len(s) <= maxSecret && secretText.MatchString(s)
}

// keysLabel names the keys' use of the session keys (package sealing).
const keysLabel = "lookly payment keys v1"

// Seals seals the ways' keys for the database and opens them, each bound to
// its way.
type Seals struct{ box sealing.Box }

// NewSeals is a Seals under the session encryption keys.
func NewSeals(keys sealing.Keys) Seals { return Seals{box: sealing.New(keysLabel, keys)} }

// Seal is a way's keys (a ClickKeys, PaymeKeys or PayXKeys) as the database
// keeps them.
func (s Seals) Seal(provider string, keys any) (string, error) {
	plain, err := json.Marshal(keys)
	if err != nil {
		return "", fmt.Errorf("payments: encode the keys: %w", err)
	}
	return s.seal(provider, plain), nil
}

func (s Seals) seal(provider string, plain []byte) string {
	return string(s.box.Seal(plain, "payment-keys/"+provider))
}

// Where a way's keys were set up.
const (
	FromNowhere = "none"
	FromPanel   = "panel"
	FromServer  = "server"
)

// Way is how a payment way stands.
type Way struct {
	// From is FromPanel, FromServer or FromNowhere.
	From string
	// Ready: it can be paid with. Not with FromPanel: its keys can no longer
	// be opened, or take payments this server does not.
	Ready bool
	// Test: its payments are known to move no money.
	Test bool
	// Connectable: this server may take the way's payments at all (Click
	// has no test payments, so staging never does).
	Connectable bool
	ConnectedAt *time.Time
}

// keysNow reads the keys in force. Keys stored in the panel that cannot be
// used leave their way not connected: the server's settings never stand in
// for them.
func (s *Service) keysNow(ctx context.Context) (Keys, map[string]store.PaymentKeys, error) {
	rows, err := s.q.PaymentKeys(ctx)
	if err != nil {
		return Keys{}, nil, fmt.Errorf("payments: read the keys: %w", err)
	}
	keys, stored := s.server, make(map[string]store.PaymentKeys, len(rows))
	for _, row := range rows {
		stored[row.Provider] = row
		plain := s.open(ctx, row)
		switch row.Provider {
		case Click:
			var k ClickKeys
			if plain == nil || !s.money.Real || json.Unmarshal(plain, &k) != nil {
				k = ClickKeys{}
			}
			keys.ClickServiceID, keys.ClickMerchantID, keys.ClickSecretKey = k.ServiceID, k.MerchantID, k.SecretKey
		case Payme:
			var k PaymeKeys
			if plain == nil || json.Unmarshal(plain, &k) != nil {
				k = PaymeKeys{}
			}
			keys.PaymeMerchantID, keys.PaymeKey = k.MerchantID, k.Key
		case PayX:
			var k PayXKeys
			if plain == nil || json.Unmarshal(plain, &k) != nil || !s.money.takes(k.Test) {
				k = PayXKeys{}
			}
			keys.PayXToken, keys.PayXWebhookSecret, keys.PayXTest = k.Token, k.WebhookSecret, k.Test
		}
	}
	return keys, stored, nil
}

// open opens a stored row's keys; nil when it cannot. Keys a retired session
// key opened are sealed again with the active one.
func (s *Service) open(ctx context.Context, row store.PaymentKeys) []byte {
	plain, stale, ok := s.seals.box.Open([]byte(row.Keys), "payment-keys/"+row.Provider)
	if !ok {
		s.log.WarnContext(ctx, "payments: the stored keys cannot be opened with the server's keys: the way must be connected again", "provider", row.Provider)
		return nil
	}
	if stale {
		if err := s.q.ResealPaymentKeys(ctx, store.ResealPaymentKeysParams{Keys: s.seals.seal(row.Provider, plain), Provider: row.Provider, Stored: row.Keys}); err != nil {
			s.log.WarnContext(ctx, "payments: the keys could not be sealed again", "provider", row.Provider, "err", err.Error())
		}
	}
	return plain
}

// Ways is how every payment way stands.
func (s *Service) Ways(ctx context.Context) (map[string]Way, error) {
	keys, stored, err := s.keysNow(ctx)
	if err != nil {
		return nil, err
	}
	out := make(map[string]Way, len(All))
	for _, p := range All {
		w := Way{From: FromNowhere, Ready: keys.ready(p), Connectable: p != Click || s.money.Real}
		switch p {
		case Payme:
			w.Test = w.Ready && s.paymeTest
		case PayX:
			w.Test = w.Ready && keys.PayXTest
		}
		if row, ok := stored[p]; ok {
			at := row.ConnectedAt.UTC()
			w.From, w.ConnectedAt = FromPanel, &at
		} else if s.server.secret(p) != "" {
			w.From = FromServer
		}
		out[p] = w
	}
	return out, nil
}

// Providers are the ways that can be paid with, in the order the website
// shows them.
func (s *Service) Providers(ctx context.Context) ([]string, error) {
	keys, _, err := s.keysNow(ctx)
	if err != nil {
		return nil, err
	}
	out := []string{}
	for _, p := range All {
		if keys.ready(p) {
			out = append(out, p)
		}
	}
	return out, nil
}
