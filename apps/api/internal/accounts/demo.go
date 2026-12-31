package accounts

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
	"lookly/internal/store"
)

// The limits of the store reviewers' sign-in: failed attempts, as Login's.
// Every one of them is the client address's own: nobody can lock the
// reviewers out from elsewhere, and a password of MinPasswordLength
// (internal/demo) needs no limit over all addresses.
var (
	DemoLoginPerAccount = ratelimit.Rule{Name: "demo-login:account", Limit: 10, Window: 15 * time.Minute}
	DemoLoginPerAddress = ratelimit.Rule{Name: "demo-login:address", Limit: 20, Window: 15 * time.Minute}
	// DemoLoginShared applies when the client's address is not known.
	DemoLoginShared = ratelimit.Rule{Name: "demo-login:shared", Limit: 100, Window: 15 * time.Minute}
)

// DemoLogin signs a store reviewer in to a demo account
// (docs/plan/RV-store-reviewers.md). It reads the demo accounts only: any
// other account is an unknown one here, answered as a wrong password after
// the same work, and its own password is never compared. The caller has
// checked the owner's switch.
func (s *Service) DemoLogin(ctx context.Context, in LoginInput, c Client) (session.User, session.Issued, error) {
	email := normalizeEmail(in.Email)
	client := perClient(c, DemoLoginPerAddress, DemoLoginShared)
	hits := []ratelimit.Hit{DemoLoginPerAccount.For(email + " " + client.Subject), client}
	if err := s.take(ctx, hits...); err != nil {
		return session.User{}, session.Issued{}, err
	}
	refused := apierr.With(apierr.Unauthorized, MsgInvalidCredentials)

	row, err := store.New(s.pool).DemoAccountByEmail(ctx, email)
	hash := row.PasswordHash
	if errors.Is(err, pgx.ErrNoRows) {
		hash, _ = s.decoys()
	} else if err != nil {
		return session.User{}, session.Issued{}, fmt.Errorf("look up the demo account: %w", err)
	}
	if !s.hasher.Verify(in.Password, hash) || row.ID == "" {
		s.log.WarnContext(ctx, "demo sign-in refused")
		return session.User{}, session.Issued{}, refused
	}
	if row.BlockedAt != nil {
		return session.User{}, session.Issued{}, apierr.New(apierr.AccountBlocked)
	}

	user := session.User{ID: row.ID, Email: row.Email, Phone: row.Phone, Name: row.Name}
	issued, err := s.sessions.Start(ctx, user, session.StartOptions{
		ClientType: c.Type, UserAgent: c.UserAgent, DeviceName: c.DeviceName, DemoPasswordHash: &row.PasswordHash,
	})
	if errors.Is(err, session.ErrPasswordChanged) {
		return session.User{}, session.Issued{}, refused // changed, or the account went, meanwhile
	}
	s.giveBack(ctx, hits)
	if err != nil {
		return session.User{}, session.Issued{}, err
	}
	s.log.InfoContext(ctx, "demo sign-in", "userId", user.ID)
	return user, issued, nil
}

// Demo says whether the account is a store reviewers' demo account.
func (s *Service) Demo(ctx context.Context, userID string) (bool, error) {
	demo, err := store.New(s.pool).IsDemoAccount(ctx, userID)
	if err != nil {
		return false, fmt.Errorf("look for a demo account: %w", err)
	}
	return demo, nil
}
