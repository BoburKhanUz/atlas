package telegram

import (
	"context"
	"errors"
	"fmt"
	"net/url"
	"strings"

	"lookly/internal/sealing"
	"lookly/internal/store"
)

// tokenLabel names the bot token's use of the session keys (package
// sealing); tokenPlace binds a sealed token to its place,
// and secretPlace the sealed secret of its webhook.
const (
	tokenLabel  = "lookly telegram bot token v1"
	tokenPlace  = "telegram-bot"
	secretPlace = "telegram-bot-webhook"
)

// ErrSealed: the stored token cannot be opened: it was sealed with a key
// the server no longer has. The bot must be connected again.
var ErrSealed = errors.New("telegram: the stored token cannot be opened with the server's keys")

// Tokens seals the bot's token for the database and opens it.
type Tokens struct{ box sealing.Box }

// NewTokens is a Tokens under the session encryption keys.
func NewTokens(keys sealing.Keys) Tokens { return Tokens{box: sealing.New(tokenLabel, keys)} }

// Seal is the token as the database keeps it.
func (t Tokens) Seal(token Token) string { return string(t.box.Seal([]byte(token), tokenPlace)) }

// SealSecret is the webhook's secret as the database keeps it.
func (t Tokens) SealSecret(secret string) string {
	return string(t.box.Seal([]byte(secret), secretPlace))
}

// OpenSecret opens a secret SealSecret sealed; ok is false when no key does.
func (t Tokens) OpenSecret(stored string) (secret string, ok bool) {
	plain, _, ok := t.box.Open([]byte(stored), secretPlace)
	return string(plain), ok
}

// Open reads the token of the connected bot. A bot sealed with a key that is being
// retired is sealed again with the active one, its webhook's secret too.
func (t Tokens) Open(ctx context.Context, q *store.Queries, bot store.TelegramBot) (Token, error) {
	plain, stale, ok := t.box.Open([]byte(bot.Token), tokenPlace)
	if !ok {
		return "", ErrSealed
	}
	token := Token(plain)
	if stale {
		secret := bot.WebhookSecret
		if s, ok := t.OpenSecret(secret); ok {
			secret = t.SealSecret(s)
		}
		if err := q.ResealTelegramBot(ctx, store.ResealTelegramBotParams{Token: t.Seal(token), WebhookSecret: secret, Stored: bot.Token}); err != nil {
			return "", fmt.Errorf("seal the bot's token again: %w", err)
		}
	}
	return token, nil
}

// WebhookPath is where Telegram sends the bot's updates.
const WebhookPath = "/api/v1/telegram/webhook"

// WebhookURL is the webhook's address on the site's public origin. ok is
// false when Telegram could not call it: no origin, or not https on one of
// the ports Telegram takes (443, 80, 88 and 8443). A stand-in for Telegram
// (real is false) takes any origin.
func WebhookURL(origin string, real bool) (address string, ok bool) {
	u, err := url.Parse(origin)
	if err != nil || u.Host == "" {
		return "", false
	}
	if real {
		if u.Scheme != "https" {
			return "", false
		}
		switch u.Port() {
		case "", "443", "80", "88", "8443":
		default:
			return "", false
		}
	}
	return strings.TrimSuffix(origin, "/") + WebhookPath, true
}
