package accounts

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/session"
	"lookly/internal/store"
)

var errNoSuchUser = errors.New("accounts: no such user")

// DeleteAccount deletes the user and everything the user owns, at once and
// for good (docs/plan/B3.md): one session-protocol transaction that
//
//   - locks the user's session families first, as every transaction that
//     touches sessions does, so a refresh in flight finishes before it
//     rather than deadlocking with it;
//   - queues the job that removes the user's images, so that job exists if
//     and only if the deletion commits;
//   - deletes the user's row; the schema's cascades remove the rest.
//
// The user's sessions are among what is removed: every token of the account
// stops working with the commit. sessionID is the caller's session: one that
// ended since the gate let the request in deletes nothing (UNAUTHORIZED),
// unless the account is gone already, which stays NOT_FOUND: the app reads
// that as deleted.
func (s *Service) DeleteAccount(ctx context.Context, userID, sessionID string) error {
	return s.DeleteAccountChecked(ctx, userID, func(ctx context.Context, tx pgx.Tx, _ time.Time) error {
		_, ended := holdCaller(ctx, tx, sessionID, userID)
		if ended == nil {
			return nil
		}
		if _, err := store.New(tx).LockUser(ctx, userID); errors.Is(err, pgx.ErrNoRows) {
			return errNoSuchUser
		} else if err != nil {
			return fmt.Errorf("look up the user: %w", err)
		}
		return ended
	})
}

// DeleteAccountChecked is DeleteAccount with a check (an admin's deletion,
// B8): check runs in the deletion's transaction once the user's session
// families are locked, before anything is queued or deleted; an error from
// it is returned as it is and nothing is deleted. A nil check is none.
func (s *Service) DeleteAccountChecked(ctx context.Context, userID string, check func(ctx context.Context, tx pgx.Tx, t time.Time) error) error {
	err := s.sessions.InTransaction(ctx, func(tx pgx.Tx, t time.Time) error {
		if err := session.LockUserFamilies(ctx, tx, userID); err != nil {
			return err
		}
		if check != nil {
			if err := check(ctx, tx, t); err != nil {
				return err
			}
		}
		if err := s.queue.PurgeImagesTx(ctx, tx, userID); err != nil {
			return fmt.Errorf("queue the removal of the images: %w", err)
		}
		deleted, err := store.New(tx).DeleteUser(ctx, userID)
		if err != nil {
			return fmt.Errorf("delete the user: %w", err)
		}
		if deleted == 0 {
			return errNoSuchUser // rolls the queued job back
		}
		return nil
	})
	if errors.Is(err, errNoSuchUser) {
		return apierr.With(apierr.NotFound, MsgUserNotFound)
	}
	if err != nil {
		return err
	}
	s.log.InfoContext(ctx, "account deleted", "userId", userID)
	return nil
}
