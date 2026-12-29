package legal

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/platform"
	"lookly/internal/session"
	"lookly/internal/store"
)

// Service answers consent questions from the database.
type Service struct {
	pool *pgxpool.Pool
	// now is the clock ages are judged by.
	now func() time.Time
}

// NewService returns a Service over the pool.
func NewService(pool *pgxpool.Pool) *Service { return &Service{pool: pool, now: time.Now} }

// ConsentsRead is how many of a user's consents the check reads, the newest
// first. A consent is recorded once per version and only for the texts
// current at that moment, so the newest decide.
const ConsentsRead = 20

var (
	// ErrNoUser: the account does not exist (any more).
	ErrNoUser = errors.New("legal: no such user")
	// ErrBirthDateMissing: the account has no birth date and none was given.
	ErrBirthDateMissing = errors.New("legal: the account has no birth date")
	// ErrBirthDateDiffers: another birth date than the account's was given.
	ErrBirthDateDiffers = errors.New("legal: another birth date than the account's")
	// ErrUnderAge: the birth date is of someone under MinimumAge.
	ErrUnderAge = errors.New("legal: under the minimum age")
)

// Standing is whether an account may be used, and whether its data may be
// sent to the AI service, both as they stood at one moment.
type Standing struct {
	// ConsentRequired: the account is held at the consent step: none of its
	// acceptances covers the current texts, or its age is not AgeOK.
	ConsentRequired bool
	Age             AgeStatus
	// AIAllowed: the account is an adult's that is not blocked, and every
	// consent the AI needs is in force.
	AIAllowed bool
}

func (s *Service) standing(row store.AccountStandingRow) Standing {
	age := AgeOf(row.BirthDate, s.now())
	inForce := func(kind Kind) bool {
		i := slices.Index(row.ConsentKinds, string(kind))
		return i >= 0 && StillValid(row.ConsentVersions[i])
	}
	return Standing{
		ConsentRequired: age != AgeOK || !slices.ContainsFunc(row.AcceptedVersions, StillValid),
		Age:             age,
		AIAllowed:       age == AgeOK && !row.Blocked && !slices.ContainsFunc(aiKinds, func(k Kind) bool { return !inForce(k) }),
	}
}

// Standing reads the account's standing. An account that is gone (deleted
// since the request's session was read) has nothing to hold, and nothing to
// send: the caller answers for it, as for one deleted a moment later.
func (s *Service) Standing(ctx context.Context, userID string) (Standing, error) {
	row, err := store.New(s.pool).AccountStanding(ctx, store.AccountStandingParams{UserID: userID, Limit: ConsentsRead})
	if errors.Is(err, pgx.ErrNoRows) {
		return Standing{Age: AgeMissing}, nil
	}
	if err != nil {
		return Standing{}, fmt.Errorf("read the account's standing: %w", err)
	}
	return s.standing(row), nil
}

// Box is what the user's consent box said: AgeConfirmed, that the user
// accepts the texts and is 18 or older; GuardianConsent, the box of the apps
// released from 2026-12-03 to 2026-12-28, which also covered a guardian's
// agreement. The request's rule holds that one of them is true; each is
// recorded as it was sent.
type Box struct {
	AgeConfirmed    bool
	GuardianConsent bool
}

// Acceptance is what a user gives at the consent step.
type Acceptance struct {
	// Version is the accepted version (the current one: checked by the caller).
	Version string
	Box     Box
	// BirthDate, at midnight UTC, of an account that has none; nil when the
	// request names none. Personal data: never logged.
	BirthDate *time.Time
	Consents  Given
}

// Accept records what the user gave at the consent step, all or none: the
// birth date of an account without one, the acceptance of the texts and the
// consents given with it. A repeat records nothing. It happens only while the
// request's session stands (held), and the user's row is locked meanwhile, so
// two requests at once record one of each. ErrNoUser,
// ErrBirthDateMissing, ErrBirthDateDiffers, ErrUnderAge.
func (s *Service) Accept(ctx context.Context, held session.Held, userID string, a Acceptance) error {
	err := held(ctx, func(tx pgx.Tx) error {
		q := store.New(tx)
		if err := lockUser(ctx, q, userID); err != nil {
			return err
		}
		if err := s.settleAge(ctx, q, userID, a.BirthDate); err != nil {
			return err
		}
		recorded, err := q.ConsentRecorded(ctx, store.ConsentRecordedParams{UserID: userID, Version: a.Version})
		if err != nil {
			return err
		}
		if !recorded {
			if err := q.CreateLegalConsent(ctx, store.CreateLegalConsentParams{
				ID: platform.NewID(), UserID: userID, Version: a.Version, AgeConfirmed: a.Box.AgeConfirmed, GuardianConsent: a.Box.GuardianConsent,
			}); err != nil {
				return err
			}
		}
		return a.Consents.RecordIn(ctx, q, userID, a.Version)
	})
	for _, refusal := range []error{ErrNoUser, ErrBirthDateMissing, ErrBirthDateDiffers, ErrUnderAge} {
		if errors.Is(err, refusal) {
			return refusal
		}
	}
	if err != nil {
		return fmt.Errorf("record the consent: %w", err)
	}
	return nil
}

// settleAge holds the locked account to the age rule: it has, or is given
// now, the birth date of someone old enough.
func (s *Service) settleAge(ctx context.Context, q *store.Queries, userID string, given *time.Time) error {
	row, err := q.AccountStanding(ctx, store.AccountStandingParams{UserID: userID, Limit: ConsentsRead})
	if err != nil {
		return err
	}
	switch AgeOf(row.BirthDate, s.now()) {
	case AgeUnder:
		return ErrUnderAge
	case AgeOK:
		if given != nil && !given.Equal(*row.BirthDate) {
			return ErrBirthDateDiffers
		}
		return nil
	}
	switch AgeOf(given, s.now()) {
	case AgeMissing:
		return ErrBirthDateMissing
	case AgeUnder:
		return ErrUnderAge
	}
	return q.SetUserBirthDate(ctx, store.SetUserBirthDateParams{ID: userID, BirthDate: given})
}

// StartOver puts an account back at the consent step inside the caller's
// transaction, which holds the user's row, because whoever passed it may not
// have been the account's owner (AU: the owner of its address confirmed it
// for the first time at t). The acceptance of the texts ends, the consents
// are withdrawn through the server's own channel, and the birth date goes:
// the owner gives their own. The records stay, as after any withdrawal.
//
// A birth date of someone under MinimumAge stays (an account of before A1):
// it holds the account, and clearing it would let the same person give
// another, which the consent step refuses (ErrUnderAge).
func StartOver(ctx context.Context, q *store.Queries, userID string, t time.Time) error {
	row, err := q.AccountStanding(ctx, store.AccountStandingParams{UserID: userID, Limit: ConsentsRead})
	if err != nil {
		return fmt.Errorf("read the account's standing: %w", err)
	}
	if err := q.EndLegalConsents(ctx, userID); err != nil {
		return fmt.Errorf("end the acceptance of the texts: %w", err)
	}
	for _, kind := range Kinds {
		if err := q.WithdrawOpenConsent(ctx, store.WithdrawOpenConsentParams{UserID: userID, Kind: string(kind), Via: string(ViaServer)}); err != nil {
			return fmt.Errorf("withdraw the consent %s: %w", kind, err)
		}
	}
	if AgeOf(row.BirthDate, t) == AgeOK {
		if err := q.ClearUserBirthDate(ctx, userID); err != nil {
			return fmt.Errorf("clear the birth date: %w", err)
		}
	}
	return nil
}

func lockUser(ctx context.Context, q *store.Queries, userID string) error {
	_, err := q.LockUser(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrNoUser
	}
	return err
}
