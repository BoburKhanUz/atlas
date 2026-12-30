package sms

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"strings"
	"sync"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/config"
	"lookly/internal/sealing"
	"lookly/internal/store"
)

// Where the sender in use was set up.
const (
	FromNowhere = "none"   // none is: no code can be sent
	FromPanel   = "panel"  // the admin panel (docs/plan/SP-sms-panel.md)
	FromServer  = "server" // the server's settings (LOOKLY_SMS_PROVIDER)
)

// Current is what sends the SMS now. Sender is nil when nothing does.
type Current struct {
	Sender Sender
	// PerDay is the most SMS the whole server sends in a Tashkent day.
	PerDay int
	From   string
}

// Source says what sends the SMS now.
type Source interface {
	Current(ctx context.Context) Current
}

// Fixed is a Source that never changes: sender (nil: none) as the server's
// settings name it.
func Fixed(sender Sender, perDay int) Source {
	c := Current{Sender: sender, PerDay: perDay, From: FromServer}
	if sender == nil {
		c.From = FromNowhere
	}
	return fixed(c)
}

type fixed Current

func (f fixed) Current(context.Context) Current { return Current(f) }

const (
	// keyLabel names the key's use of the session keys (package sealing) and
	// keyPlace binds a sealed key to its place.
	keyLabel = "lookly sms gateway key v1"
	keyPlace = "sms-gateway"
	// gatewayLifetime is how long what was read is used: with several API
	// instances, how long a change takes to reach the others.
	gatewayLifetime = 15 * time.Second
	// gatewayTimeout bounds one read.
	gatewayTimeout = 2 * time.Second
)

// Keys seals the gateway's key for the database and opens it.
type Keys struct{ box sealing.Box }

// NewKeys is a Keys under the session encryption keys.
func NewKeys(keys sealing.Keys) Keys { return Keys{box: sealing.New(keyLabel, keys)} }

// Seal is the key as the database keeps it.
func (k Keys) Seal(key string) string { return string(k.box.Seal([]byte(key), keyPlace)) }

// Gateway is the Source of a server: the gateway connected in the admin
// panel or, while none is, the sender of the server's settings. It is safe
// for concurrent use.
//
// It keeps what it read for gatewayLifetime. When the database cannot be
// read, what was read last stays in force; before the first read, and when
// the stored key cannot be opened, nothing is sent: the server's setting
// never stands in for a gateway that may be connected.
type Gateway struct {
	pool     *pgxpool.Pool
	keys     Keys
	fallback Current
	baseURL  string
	now      func() time.Time
	log      *slog.Logger

	mu       sync.Mutex
	inUse    Current
	readAt   time.Time     // when the last read started; zero: read again at once
	tried    bool          // a read has ended (either way)
	reading  bool          // a read is in progress
	readDone chan struct{} // closed when the read in progress ends
}

// GatewayConfig is what a Gateway needs. Server is the server's own
// setting; Now replaces the clock (tests).
type GatewayConfig struct {
	Pool   *pgxpool.Pool
	Keys   Keys
	Server config.SMS
	Now    func() time.Time
	Log    *slog.Logger
}

// NewGateway is a Gateway.
func NewGateway(c GatewayConfig) *Gateway {
	g := &Gateway{
		pool: c.Pool, keys: c.Keys, fallback: Fixed(New(c.Server), c.Server.PerDay).Current(context.Background()),
		baseURL: c.Server.OnlineGroupBaseURL, now: c.Now, log: c.Log, inUse: Current{From: FromNowhere},
	}
	if g.now == nil {
		g.now = time.Now
	}
	return g
}

// Current is what sends the SMS now. When what was read is too old, the one
// caller that finds it so reads it again while every other goes on with it;
// only the first read of all is waited for by everyone.
func (g *Gateway) Current(ctx context.Context) Current {
	g.mu.Lock()
	fresh := g.tried && !g.readAt.IsZero() && g.now().Sub(g.readAt) < gatewayLifetime
	switch {
	case fresh || (g.reading && g.tried):
		defer g.mu.Unlock()
		return g.inUse
	case g.reading: // the first read
		done := g.readDone
		g.mu.Unlock()
		select {
		case <-done:
		case <-ctx.Done():
		}
	default:
		g.claim()
		g.mu.Unlock()
		_ = g.read(ctx) // logged; what was read last stays in force
	}
	g.mu.Lock()
	defer g.mu.Unlock()
	return g.inUse
}

// Refresh reads the gateway at once, after a change of it: a read already in
// progress may have started before the change, so it is waited for first.
// When it cannot be read, the next Current tries again.
func (g *Gateway) Refresh(ctx context.Context) {
	g.mu.Lock()
	for g.reading {
		done := g.readDone
		g.mu.Unlock()
		<-done // bounded by gatewayTimeout
		g.mu.Lock()
	}
	g.claim()
	g.mu.Unlock()
	if err := g.read(ctx); err != nil {
		g.mu.Lock()
		g.readAt = time.Time{}
		g.mu.Unlock()
	}
}

// claim marks a read as started; the caller holds mu and must call read.
func (g *Gateway) claim() {
	g.reading, g.readDone, g.readAt = true, make(chan struct{}), g.now()
}

// read reads the gateway. The request that asks does not cut it short:
// others use what it reads.
func (g *Gateway) read(ctx context.Context) error {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), gatewayTimeout)
	defer cancel()
	next, err := g.stored(ctx)
	if err != nil {
		g.log.WarnContext(ctx, "sms: the gateway's settings could not be read", "err", err.Error())
	}
	g.mu.Lock()
	defer g.mu.Unlock()
	if err == nil {
		g.inUse = next
	}
	g.tried, g.reading = true, false
	close(g.readDone)
	return err
}

func (g *Gateway) stored(ctx context.Context) (Current, error) {
	q := store.New(g.pool)
	row, err := q.SmsGateway(ctx)
	if errors.Is(err, pgx.ErrNoRows) {
		return g.fallback, nil
	}
	if err != nil {
		return Current{}, fmt.Errorf("read the gateway: %w", err)
	}
	out := Current{PerDay: int(row.PerDay), From: FromPanel}
	key, stale, ok := g.keys.box.Open([]byte(row.Key), keyPlace)
	if !ok {
		g.log.WarnContext(ctx, "sms: the stored key cannot be opened with the server's keys: the gateway must be connected again")
		return out, nil
	}
	if stale {
		if err := q.ResealSmsGateway(ctx, store.ResealSmsGatewayParams{Key: g.keys.Seal(string(key)), Stored: row.Key}); err != nil {
			g.log.WarnContext(ctx, "sms: the gateway's key could not be sealed again", "err", err.Error())
		}
	}
	out.Sender = NewOnlineGroup(g.baseURL, string(key))
	return out, nil
}

// maxKey is the longest key taken; the gateway's are far shorter.
const maxKey = 200

// ParseKey is a key as an admin entered it, without the white space around
// it. ok is false for what is no key of the gateway: "sk_" and visible
// ASCII characters (it is sent as a header).
func ParseKey(entered string) (key string, ok bool) {
	key = strings.TrimSpace(entered)
	if !strings.HasPrefix(key, "sk_") || len(key) <= len("sk_") || len(key) > maxKey {
		return "", false
	}
	for _, r := range key {
		if r < '!' || r > '~' {
			return "", false
		}
	}
	return key, true
}
