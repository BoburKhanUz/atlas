// Package telegram is Lookly's Telegram bot (docs/plan/TG-telegram-bot.md,
// ADR 0026): the client of Telegram's Bot API, the bot's token as the
// database keeps it, and the webhook its updates arrive at. The admin panel
// connects and manages the bot (internal/admin/telegram.go).
package telegram

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptrace"
	"regexp"
	"strings"
	"sync/atomic"
	"time"
)

// API is the Bot API's address.
const API = "https://api.telegram.org"

const (
	// callTimeout bounds one call to the Bot API.
	callTimeout = 10 * time.Second
	// maxAnswer bounds how much of an answer is read: the answers used here
	// are a few hundred bytes, a sent message a few thousand.
	maxAnswer = 256 << 10
	// mostRetryAfter bounds, in seconds, how long Telegram's word makes a
	// caller wait: a day, longer than anything here waits.
	mostRetryAfter = 24 * 60 * 60
)

// Token is a bot's token: whoever holds it is the bot. The Bot API takes it
// in the address of every call, so nothing here puts an address, or an
// error of the HTTP client (which quotes it), into an error or a log; and
// printing a Token by mistake prints "[token]".
type Token string

var tokenShape = regexp.MustCompile(`^[0-9]{5,20}:[A-Za-z0-9_-]{30,100}$`)

// ParseToken reads a token as BotFather shows it, spaces around it dropped.
func ParseToken(s string) (Token, bool) {
	s = strings.TrimSpace(s)
	return Token(s), tokenShape.MatchString(s)
}

// String keeps the token out of fmt output.
func (Token) String() string { return "[token]" }

// GoString keeps the token out of %#v.
func (Token) GoString() string { return "[token]" }

// LogValue keeps the token out of logs.
func (Token) LogValue() slog.Value { return slog.StringValue("[token]") }

// MarshalJSON keeps the token out of anything written as JSON.
func (Token) MarshalJSON() ([]byte, error) { return []byte(`"[token]"`), nil }

var (
	// ErrToken: Telegram does not know the token (it was mistyped, or
	// revoked in BotFather).
	ErrToken = errors.New("telegram: the token is not valid")
	// ErrUnavailable: Telegram did not answer, or not as documented.
	ErrUnavailable = errors.New("telegram: the service is not available")
	// ErrChat: the message cannot reach the chat: the user blocked the bot,
	// or the chat is gone.
	ErrChat = errors.New("telegram: the chat does not take messages")
	// ErrNotStarted is an ErrChat: the user never started this bot, so it may
	// not write to them. Another bot was connected since they linked it.
	ErrNotStarted = fmt.Errorf("%w: the bot was never started there", ErrChat)
	// ErrNotTaken: the call surely changed nothing, and may be made again:
	// it never left, or Telegram takes no more now without saying for how
	// long. Always with ErrUnavailable.
	ErrNotTaken = errors.New("telegram: the call was not taken")
	// ErrRefused: Telegram refused the call itself; the same call again is
	// refused again. Always with ErrUnavailable.
	ErrRefused = errors.New("telegram: the call was refused")
)

// LaterError: Telegram takes no more calls before After has passed (its
// flood control, 429 with retry_after).
type LaterError struct{ After time.Duration }

func (e *LaterError) Error() string {
	return fmt.Sprintf("telegram: too many calls, the next one in %s", e.After)
}

// Unwrap makes it one kind of ErrUnavailable.
func (e *LaterError) Unwrap() error { return ErrUnavailable }

// Client calls the Bot API.
type Client struct {
	base string
	http *http.Client
}

// NewClient is a Client of the Bot API at base (API, or a test's stand-in).
func NewClient(base string) *Client {
	return &Client{base: base, http: &http.Client{
		Timeout: callTimeout,
		// The Bot API never redirects; following one would send the token,
		// which is in the address, somewhere else.
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}}
}

// envelope is every answer of the Bot API.
type envelope struct {
	OK          bool            `json:"ok"`
	Result      json.RawMessage `json:"result"`
	ErrorCode   int             `json:"error_code"`
	Description string          `json:"description"`
	Parameters  struct {
		RetryAfter int64 `json:"retry_after"` // seconds
	} `json:"parameters"`
}

// call calls a method and reads its result into out (nil: not read).
func (c *Client) call(ctx context.Context, token Token, method string, params, out any) error {
	body, err := json.Marshal(params)
	if err != nil {
		return fmt.Errorf("telegram: %s: the parameters: %w", method, err)
	}
	// Set once the call may have left: what fails before it was not taken.
	var written atomic.Bool
	ctx = httptrace.WithClientTrace(ctx, &httptrace.ClientTrace{WroteHeaders: func() { written.Store(true) }})
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.base+"/bot"+string(token)+"/"+method, bytes.NewReader(body))
	if err != nil {
		return fmt.Errorf("%w: %s: the request could not be made", ErrUnavailable, method) // err quotes the address
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := c.http.Do(req)
	if err != nil && !written.Load() {
		return fmt.Errorf("%w: %w: %s: %s", ErrUnavailable, ErrNotTaken, method, kind(err)) // err quotes the address
	}
	if err != nil {
		return fmt.Errorf("%w: %s: %s", ErrUnavailable, method, kind(err)) // as above
	}
	defer resp.Body.Close()
	raw, err := io.ReadAll(io.LimitReader(resp.Body, maxAnswer+1))
	if err != nil {
		return fmt.Errorf("%w: %s: the answer was cut", ErrUnavailable, method)
	}
	var e envelope
	if len(raw) > maxAnswer || json.Unmarshal(raw, &e) != nil {
		return fmt.Errorf("%w: %s: answered %d, not as documented", ErrUnavailable, method, resp.StatusCode)
	}
	if !e.OK {
		return refusal(method, e)
	}
	if out == nil {
		return nil
	}
	if err := json.Unmarshal(e.Result, out); err != nil {
		return fmt.Errorf("%w: %s: the result is not as documented", ErrUnavailable, method)
	}
	return nil
}

// kind names a failed exchange without quoting the error, which holds the
// address and so the token.
func kind(err error) string {
	var timeout interface{ Timeout() bool }
	switch {
	case errors.Is(err, context.Canceled):
		return "cancelled"
	case errors.Is(err, context.DeadlineExceeded), errors.As(err, &timeout) && timeout.Timeout():
		return "timed out"
	}
	return "the exchange failed"
}

// refusal is Telegram's "no" to a call. 401 is a token it does not know,
// and so is 404: the token is part of the address, and the methods called
// here exist. The description is Telegram's own words and names no user.
func refusal(method string, e envelope) error {
	switch {
	case e.ErrorCode == http.StatusUnauthorized, e.ErrorCode == http.StatusNotFound:
		return fmt.Errorf("%w (%s answered %d)", ErrToken, method, e.ErrorCode)
	case method == "sendMessage" && (strings.Contains(e.Description, "can't initiate conversation") || strings.Contains(e.Description, "chat not found")):
		return ErrNotStarted
	case method == "sendMessage" && e.ErrorCode == http.StatusForbidden:
		return ErrChat
	case e.ErrorCode == http.StatusTooManyRequests && e.Parameters.RetryAfter > 0:
		return &LaterError{After: time.Duration(min(e.Parameters.RetryAfter, mostRetryAfter)) * time.Second}
	case e.ErrorCode == http.StatusTooManyRequests:
		return fmt.Errorf("%w: %w: %s answered %d", ErrUnavailable, ErrNotTaken, method, e.ErrorCode)
	case e.ErrorCode >= 400 && e.ErrorCode < 500:
		return fmt.Errorf("%w: %w: %s answered %d: %s", ErrUnavailable, ErrRefused, method, e.ErrorCode, clip(e.Description))
	}
	return fmt.Errorf("%w: %s answered %d: %s", ErrUnavailable, method, e.ErrorCode, clip(e.Description))
}

// clip bounds a text of Telegram's that is logged or shown.
func clip(s string) string {
	const most = 300
	if r := []rune(s); len(r) > most {
		return string(r[:most])
	}
	return s
}

// Bot is who a token belongs to.
type Bot struct {
	ID       int64  `json:"id"`
	IsBot    bool   `json:"is_bot"`
	Name     string `json:"first_name"`
	Username string `json:"username"`
}

// Me asks who the token belongs to.
func (c *Client) Me(ctx context.Context, token Token) (Bot, error) {
	var b Bot
	if err := c.call(ctx, token, "getMe", struct{}{}, &b); err != nil {
		return Bot{}, err
	}
	if b.ID <= 0 || !b.IsBot || b.Username == "" {
		return Bot{}, fmt.Errorf("%w: getMe: the result is not a bot", ErrUnavailable)
	}
	return b, nil
}

// allowedUpdates are the updates the webhook reads: messages, and the news
// that a user blocked or unblocked the bot.
var allowedUpdates = []string{"message", "my_chat_member"}

// webhookConnections is how many updates Telegram sends at a time: few
// enough to leave the database's connections to the app's users.
const webhookConnections = 10

// SetWebhook makes Telegram send the bot's updates to url, each with secret
// in the header SecretHeader.
func (c *Client) SetWebhook(ctx context.Context, token Token, url, secret string) error {
	return c.call(ctx, token, "setWebhook", map[string]any{
		"url": url, "secret_token": secret, "allowed_updates": allowedUpdates, "max_connections": webhookConnections,
	}, nil)
}

// DeleteWebhook stops the bot's updates and drops the ones waiting.
func (c *Client) DeleteWebhook(ctx context.Context, token Token) error {
	return c.call(ctx, token, "deleteWebhook", map[string]any{"drop_pending_updates": true}, nil)
}

// WebhookInfo is how Telegram sees the webhook.
type WebhookInfo struct {
	URL       string
	Pending   int
	ErrorAt   *time.Time
	ErrorText string
}

// Webhook asks how the webhook is doing.
func (c *Client) Webhook(ctx context.Context, token Token) (WebhookInfo, error) {
	var r struct {
		URL              string `json:"url"`
		PendingCount     int    `json:"pending_update_count"`
		LastErrorDate    int64  `json:"last_error_date"`
		LastErrorMessage string `json:"last_error_message"`
	}
	if err := c.call(ctx, token, "getWebhookInfo", struct{}{}, &r); err != nil {
		return WebhookInfo{}, err
	}
	info := WebhookInfo{URL: r.URL, Pending: max(r.PendingCount, 0), ErrorText: clip(r.LastErrorMessage)}
	if r.LastErrorDate > 0 {
		at := time.Unix(r.LastErrorDate, 0).UTC()
		info.ErrorAt = &at
	}
	return info, nil
}

// Describe sets the bot's command menu and description, in each language
// and, for a user of any other, in Uzbek.
func (c *Client) Describe(ctx context.Context, token Token) error {
	for _, p := range presentations() {
		commands := make([]map[string]string, len(p.commands))
		for i, m := range p.commands {
			commands[i] = map[string]string{"command": m.name, "description": m.text}
		}
		if err := c.call(ctx, token, "setMyCommands", map[string]any{"commands": commands, "language_code": p.code}, nil); err != nil {
			return err
		}
		if err := c.call(ctx, token, "setMyDescription", map[string]any{"description": p.description, "language_code": p.code}, nil); err != nil {
			return err
		}
	}
	return nil
}

// Send sends a plain text to a chat.
func (c *Client) Send(ctx context.Context, token Token, chatID int64, text string) error {
	return c.call(ctx, token, "sendMessage", message(chatID, text), nil)
}

// message is a text for a chat: no formatting (nothing in it is read as
// markup) and no preview of its links.
func message(chatID int64, text string) map[string]any {
	return map[string]any{"chat_id": chatID, "text": text, "link_preview_options": map[string]bool{"is_disabled": true}}
}
