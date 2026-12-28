package legal

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/platform"
	"lookly/internal/store"
)

// The consents for each purpose (A1, ADR 0024): one record for each, given
// and withdrawn on its own, never implied by accepting the terms.

// Kind is what a consent is for.
type Kind string

const (
	// AIProcessing: the user's photos, messages and the summary that goes
	// with them are processed by the AI service.
	AIProcessing Kind = "ai_processing"
	// CrossBorder: that data is transferred abroad.
	CrossBorder Kind = "cross_border"
)

// Kinds are all the consents, in the order they are listed. The database
// names them once too ("UserConsent_kind_check"), and the contract
// (ConsentKind); a test compares the three.
var Kinds = []Kind{AIProcessing, CrossBorder}

// aiKinds are what every AI function needs: the only providers are abroad.
var aiKinds = []Kind{AIProcessing, CrossBorder}

// ParseKind is the kind a request names.
func ParseKind(s string) (Kind, bool) {
	k := Kind(s)
	return k, slices.Contains(Kinds, k)
}

// Via is the channel a consent is given or withdrawn through.
type Via string

const (
	ViaWeb     Via = "web"
	ViaAndroid Via = "android"
	ViaIOS     Via = "ios"
	// ViaMobile: the app, in a request that names no platform.
	ViaMobile Via = "mobile"
	// ViaServer: the server itself, for the demo account it makes.
	ViaServer Via = "server"
)

// Channel is where a consent came from: the channel, and the app's version
// when the request named one.
type Channel struct {
	Via        Via
	AppVersion string
}

func (c Channel) version() *string {
	if c.AppVersion == "" {
		return nil
	}
	return &c.AppVersion
}

// Consent is the user's last consent of a kind.
type Consent struct {
	Kind Kind
	// Granted: in force now (given, not withdrawn, to texts that still count).
	Granted bool
	// Version, GrantedAt: of the last one given; nil when none ever was.
	Version   *string
	GrantedAt *time.Time
	// WithdrawnAt: nil while the last one is not withdrawn.
	WithdrawnAt *time.Time
}

// ErrStepDue: a consent cannot be given while the account is held at the
// consent step (ConsentRequired).
var ErrStepDue = errors.New("legal: the consent step comes first")

// Consents lists the user's consents, one for each kind in the order of Kinds.
func (s *Service) Consents(ctx context.Context, userID string) ([]Consent, error) {
	return consentsIn(ctx, store.New(s.pool), userID)
}

func consentsIn(ctx context.Context, q *store.Queries, userID string) ([]Consent, error) {
	rows, err := q.LastConsents(ctx, userID)
	if err != nil {
		return nil, fmt.Errorf("read the user's consents: %w", err)
	}
	out := make([]Consent, len(Kinds))
	for i, kind := range Kinds {
		out[i].Kind = kind
		for _, row := range rows {
			if row.Kind == string(kind) {
				out[i].Version, out[i].GrantedAt, out[i].WithdrawnAt = &row.Version, &row.GrantedAt, row.WithdrawnAt
				out[i].Granted = row.WithdrawnAt == nil && StillValid(row.Version)
			}
		}
	}
	return out, nil
}

// Grant records the user's consent of the kind to the current texts (the
// version the caller checked) and lists the consents after it. One already
// given to them is left as it is. ErrNoUser; ErrStepDue.
func (s *Service) Grant(ctx context.Context, userID string, kind Kind, via Channel) ([]Consent, error) {
	return s.change(ctx, userID, "give a consent", func(q *store.Queries) error {
		row, err := q.AccountStanding(ctx, store.AccountStandingParams{UserID: userID, Limit: ConsentsRead})
		if err != nil {
			return err
		}
		if s.standing(row).ConsentRequired {
			return ErrStepDue
		}
		return grantIn(ctx, q, userID, kind, Version, via)
	})
}

// Withdraw ends the user's consent of the kind, when there is one, and lists
// the consents after it. ErrNoUser.
func (s *Service) Withdraw(ctx context.Context, userID string, kind Kind, via Channel) ([]Consent, error) {
	return s.change(ctx, userID, "withdraw a consent", func(q *store.Queries) error {
		return q.WithdrawOpenConsent(ctx, store.WithdrawOpenConsentParams{
			UserID: userID, Kind: string(kind), Via: string(via.Via), AppVersion: via.version(),
		})
	})
}

// change runs one change of the user's consents in a transaction that holds
// the user's row, so two at once go one after the other.
func (s *Service) change(ctx context.Context, userID, what string, do func(*store.Queries) error) (after []Consent, err error) {
	err = pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if err := lockUser(ctx, q, userID); err != nil {
			return err
		}
		if err := do(q); err != nil {
			return err
		}
		after, err = consentsIn(ctx, q, userID)
		return err
	})
	switch {
	case errors.Is(err, ErrNoUser), errors.Is(err, ErrStepDue):
		return nil, err
	case err != nil:
		return nil, fmt.Errorf("%s: %w", what, err)
	}
	return after, nil
}

// Given are the consents a request gives together with something else (a
// registration, the consent step): true gives one, false gives none and
// withdraws none.
type Given struct {
	AIProcessing, CrossBorder bool
	Channel                   Channel
}

// RecordIn records the given consents to version inside the caller's
// transaction, which holds the user's row or has just made it.
func (g Given) RecordIn(ctx context.Context, q *store.Queries, userID, version string) error {
	for _, c := range []struct {
		given bool
		kind  Kind
	}{{g.AIProcessing, AIProcessing}, {g.CrossBorder, CrossBorder}} {
		if !c.given {
			continue
		}
		if err := grantIn(ctx, q, userID, c.kind, version, g.Channel); err != nil {
			return err
		}
	}
	return nil
}

// grantIn records a consent of the kind to version. One already given to
// that version is left as it is; one given to another is replaced.
func grantIn(ctx context.Context, q *store.Queries, userID string, kind Kind, version string, via Channel) error {
	open, err := q.OpenConsentVersion(ctx, store.OpenConsentVersionParams{UserID: userID, Kind: string(kind)})
	switch {
	case errors.Is(err, pgx.ErrNoRows):
	case err != nil:
		return fmt.Errorf("read the open consent: %w", err)
	case open == version:
		return nil
	default:
		if err := q.ReplaceOpenConsent(ctx, store.ReplaceOpenConsentParams{UserID: userID, Kind: string(kind)}); err != nil {
			return fmt.Errorf("replace the open consent: %w", err)
		}
	}
	if err := q.CreateUserConsent(ctx, store.CreateUserConsentParams{
		ID: platform.NewID(), UserID: userID, Kind: string(kind), Version: version, Via: string(via.Via), AppVersion: via.version(),
	}); err != nil {
		return fmt.Errorf("record the consent: %w", err)
	}
	return nil
}

// AIAllowed reports whether anything of the user's may be sent to the AI
// service now: both AI consents are in force, and the account stands, is not
// blocked and is an adult's. The gate asks it before a request's body is
// read; the worker asks it again right before each call, because a consent
// can be withdrawn, or an account blocked, while the work waits. An error is
// no answer: nothing may be sent on it.
func (s *Service) AIAllowed(ctx context.Context, userID string) (bool, error) {
	q := store.New(s.pool)
	row, err := q.AccountStanding(ctx, store.AccountStandingParams{UserID: userID, Limit: ConsentsRead})
	if errors.Is(err, pgx.ErrNoRows) {
		return false, nil
	}
	if err != nil {
		return false, fmt.Errorf("read the account's standing: %w", err)
	}
	if row.Blocked || AgeOf(row.BirthDate, s.now()) != AgeOK {
		return false, nil
	}
	return inForce(ctx, q, userID, aiKinds...)
}

// inForce reports whether the user's consents of all the kinds are in force.
func inForce(ctx context.Context, q *store.Queries, userID string, kinds ...Kind) (bool, error) {
	for _, kind := range kinds {
		version, err := q.OpenConsentVersion(ctx, store.OpenConsentVersionParams{UserID: userID, Kind: string(kind)})
		if errors.Is(err, pgx.ErrNoRows) {
			return false, nil
		}
		if err != nil {
			return false, fmt.Errorf("read the consent: %w", err)
		}
		if !StillValid(version) {
			return false, nil
		}
	}
	return true, nil
}
