// Package apppolicy keeps the mobile app's version policy and maintenance
// mode (docs/plan/P0-app-policy.md) in memory for the gate, which reads it
// on every request: a snapshot of the stored settings, read again once its
// lifetime has passed and at once after a Super Admin's save.
//
// It fails open: when the settings cannot be read, the last good snapshot
// stays in force (stale); when none was ever read, nothing is refused and
// maintenance is off (unavailable). The colour profile alone fails closed:
// it is on only in a snapshot that was read (docs/ai/color-profile.md). Both
// states are shown in the admin panel and logged once per change, never once
// per request.
package apppolicy

import (
	"context"
	"fmt"
	"log/slog"
	"slices"
	"sync"
	"time"

	"lookly/internal/appsettings"
)

// DefaultLifetime is how long a snapshot is used before it is read again;
// with several API instances it bounds how long a change takes to reach
// the others.
const DefaultLifetime = 15 * time.Second

// readTimeout bounds one read of the settings.
const readTimeout = 2 * time.Second

// Loader reads the stored policy (appsettings.Service.Policy).
type Loader interface {
	Policy(ctx context.Context) (appsettings.Policy, error)
}

// State says whether the policy in force is the stored one.
type State string

const (
	// OK: the last read succeeded.
	OK State = "ok"
	// Stale: the last read failed; the last good policy is in force, with
	// the colour profile off.
	Stale State = "stale"
	// Unavailable: no read has succeeded since the start; nothing is
	// refused and maintenance is off.
	Unavailable State = "unavailable"
)

// Snapshot is the policy in force and how it was obtained.
type Snapshot struct {
	Policy appsettings.Policy
	State  State
	// Since is when the state began; zero while unavailable from the start.
	Since time.Time
}

// Cache holds the snapshot. It is safe for concurrent use.
type Cache struct {
	loader       Loader
	lifetime     time.Duration
	now          func() time.Time
	log          *slog.Logger
	colorProfile bool

	mu       sync.Mutex
	snap     Snapshot
	readAt   time.Time     // when the last read started; zero: never
	tried    bool          // a read has ended (either way)
	reading  bool          // a read is in progress
	readDone chan struct{} // closed when the read in progress ends
	failing  bool          // the last read failed (logged once)
}

// Config configures a Cache.
type Config struct {
	Loader Loader
	// Lifetime replaces DefaultLifetime (tests).
	Lifetime time.Duration
	// Now is the clock (time.Now when nil).
	Now func() time.Time
	Log *slog.Logger
	// ColorProfile is the server's own flag for the colour profile
	// (config.Config.ColorProfile). Without it the profile is off in every
	// snapshot, whatever the admin panel's switch says.
	ColorProfile bool
}

// New returns a Cache that has read nothing yet: the first Current reads.
func New(cfg Config) *Cache {
	c := &Cache{loader: cfg.Loader, lifetime: cfg.Lifetime, now: cfg.Now, log: cfg.Log, colorProfile: cfg.ColorProfile, snap: Snapshot{State: Unavailable}}
	if c.lifetime <= 0 {
		c.lifetime = DefaultLifetime
	}
	if c.now == nil {
		c.now = time.Now
	}
	return c
}

// Current is the snapshot in force. When its lifetime has passed, the one
// caller that finds it so reads the settings again while every other goes
// on with the current snapshot. Only the first read of all is waited for by
// everyone, so a server that has just started applies the stored policy
// from its first request.
func (c *Cache) Current(ctx context.Context) Snapshot {
	c.mu.Lock()
	fresh := c.tried && c.now().Sub(c.readAt) < c.lifetime
	switch {
	case fresh || (c.reading && c.tried):
		snap := c.snap
		c.mu.Unlock()
		return snap
	case c.reading: // the first read: wait for it
		done := c.readDone
		c.mu.Unlock()
		select {
		case <-done:
		case <-ctx.Done():
		}
		return c.snapshot()
	}
	c.claim() // under the same lock: no other caller can start a read now
	c.mu.Unlock()
	c.read(ctx)
	return c.snapshot()
}

func (c *Cache) snapshot() Snapshot {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.snap
}

// claim marks a read as started; the caller holds mu and must call read.
func (c *Cache) claim() {
	c.reading, c.readDone, c.readAt = true, make(chan struct{}), c.now()
}

// VisionAIAllowed and OutfitAIAllowed are the admin panel's AI switches
// (P1.4) in the policy in force: on unless turned off, and on while no
// policy could be read (fail-open, as everything else here).
func (c *Cache) VisionAIAllowed(ctx context.Context) bool {
	return !c.Current(ctx).Policy.Features.VisionAIOff
}

func (c *Cache) OutfitAIAllowed(ctx context.Context) bool {
	return !c.Current(ctx).Policy.Features.OutfitAIOff
}

// TelegramSignInOn says whether signing in to the app through the Telegram
// bot is switched on (TG2), on some platform at least: the bot asks. Off
// while no policy could be read.
func (c *Cache) TelegramSignInOn(ctx context.Context) bool {
	return c.Current(ctx).Policy.Features.TelegramSignInOn
}

// TelegramNotificationsOn says whether the bot's notifications, and linking
// a Telegram account for them, are switched on (TG3), and TelegramNotices
// which kinds are sent. Off while no policy could be read.
func (c *Cache) TelegramNotificationsOn(ctx context.Context) bool {
	return c.Current(ctx).Policy.Features.TelegramNotificationsOn
}

// TelegramNotices are the kinds of message the bot sends now.
func (c *Cache) TelegramNotices(ctx context.Context) appsettings.TelegramKinds {
	return c.Current(ctx).Policy.Features.NoticesSent()
}

// StylistAllowed says whether the owner left the stylist on (P1.4): the
// worker reads it before preparing an answer (B12 part 2).
func (c *Cache) StylistAllowed(ctx context.Context) bool {
	return !c.Current(ctx).Policy.Features.StylistOff
}

// ColorProfileAllowed says whether the colour profile may be used: the
// server's flag and the admin panel's switch are both on (owner decision of
// 2026-12-28). Unlike the switches above it fails closed: off while the
// policy cannot be read, an earlier read or not.
func (c *Cache) ColorProfileAllowed(ctx context.Context) bool {
	return c.Current(ctx).Policy.Features.ColorProfileOn
}

// Refresh reads the settings now and returns when the read has ended (after
// a Super Admin's save). A read already in progress is waited for and a new
// one made after it, so a save is never followed by what was read before
// it; the wait is not cut short by the request (a read is bounded by
// readTimeout), so a save the admin stopped waiting for is still applied.
func (c *Cache) Refresh(ctx context.Context) {
	for {
		c.mu.Lock()
		if !c.reading {
			c.claim()
			c.mu.Unlock()
			break
		}
		done := c.readDone
		c.mu.Unlock()
		<-done
	}
	c.read(ctx)
}

// read reads the settings for a read claimed by claim and ends it, whatever
// happens: a loader that panics counts as a failed read.
func (c *Cache) read(ctx context.Context) {
	// The read outlives a cancelled request: its result serves every
	// request after it.
	readCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), readTimeout)
	policy, err := c.load(readCtx)
	cancel()

	// The one place the server's flag is applied, so no reader of a snapshot
	// can miss it.
	policy.Features.ColorProfileOn = policy.Features.ColorProfileOn && c.colorProfile

	c.mu.Lock()
	defer c.mu.Unlock()
	c.reading, c.tried = false, true
	close(c.readDone)
	at := c.now()
	if err != nil {
		if c.snap.State == OK {
			c.snap = Snapshot{Policy: c.snap.Policy, State: Stale, Since: at}
			// The last good read may be from before it was switched off.
			c.snap.Policy.Features.ColorProfileOn = false
		}
		if !c.failing {
			c.failing = true
			c.log.ErrorContext(ctx, "app policy unavailable", "state", string(c.snap.State), "err", err.Error())
		}
		return
	}
	if c.failing {
		c.failing = false
		c.log.InfoContext(ctx, "app policy restored")
	}
	before := c.snap
	if before.State == OK {
		c.snap.Policy = policy
	} else {
		c.snap = Snapshot{Policy: policy, State: OK, Since: at}
	}
	if len(policy.Invalid) > 0 && !slices.Equal(policy.Invalid, before.Policy.Invalid) {
		c.log.WarnContext(ctx, "app policy: stored settings are not valid and are ignored", "keys", policy.Invalid)
	}
}

// load asks the loader; a panic is a failed read.
func (c *Cache) load(ctx context.Context) (policy appsettings.Policy, err error) {
	defer func() {
		if r := recover(); r != nil {
			err = fmt.Errorf("read the app policy: panic: %v", r)
		}
	}()
	return c.loader.Policy(ctx)
}
