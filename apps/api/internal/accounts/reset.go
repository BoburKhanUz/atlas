package accounts

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/auth"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
	"lookly/internal/store"
)

// Password reset by an e-mailed link (docs/plan/B3.md).
//
//   - A request gets the same answer after the same work whether or not the
//     address has an account: one look-up and one queued job either way.
//     The job makes the link and sends it (ResetMailer).
//   - The link carries a 256-bit random token; only its SHA-256 hash is
//     stored. It works once, for ResetTokenTTL. A new link, once sent, ends
//     the user's earlier ones.
//   - The reset is one session-protocol transaction: the user's session
//     families are locked, then the user's row and the token's; the new
//     password hash is set, the user's links are deleted and every live
//     family is revoked, so every device signs in again. On an account whose
//     address nobody had confirmed, it is the address's first confirmation
//     (resetByMail).

// ResetTokenTTL is how long a reset link works.
const ResetTokenTTL = 60 * time.Minute

// The limits. Only requests with a valid body are counted. Behind the
// trusted proxy they are per client address; without it one bucket is
// shared by everybody, as the Next.js API had (there on top of the others).
var (
	// ResetRequestPerMailbox is counted for every address alike, so the
	// limit says nothing about accounts.
	ResetRequestPerMailbox = ratelimit.Rule{Name: "password-forgot:mailbox", Limit: 3, Window: time.Hour}
	ResetRequestPerAddress = ratelimit.Rule{Name: "password-forgot:address", Limit: 10, Window: time.Hour}
	ResetRequestShared     = ratelimit.Rule{Name: "password-forgot:shared", Limit: 200, Window: time.Hour}
	// ResetPerAddress also bounds the hashing a reset costs: the new
	// password is hashed before the token is looked at.
	ResetPerAddress = ratelimit.Rule{Name: "password-reset:address", Limit: 20, Window: time.Hour}
	ResetShared     = ratelimit.Rule{Name: "password-reset:shared", Limit: 300, Window: time.Hour}
)

// RequestPasswordReset queues a reset link for the account of the address,
// if there is one. The caller learns nothing about that.
func (s *Service) RequestPasswordReset(ctx context.Context, email string, c Client) error {
	if !s.mailEnabled {
		return apierr.New(apierr.PasswordResetUnavailable)
	}
	email = normalizeEmail(email)
	if err := s.take(ctx, perClient(c, ResetRequestPerAddress, ResetRequestShared), ResetRequestPerMailbox.For(email)); err != nil {
		return err
	}
	userID := ""
	switch id, err := store.New(s.pool).UserForResetByEmail(ctx, email); {
	case err == nil:
		userID = id
	case !errors.Is(err, pgx.ErrNoRows):
		return fmt.Errorf("look up the user: %w", err)
	}
	if err := s.queue.ResetMail(ctx, userID); err != nil {
		return fmt.Errorf("queue the reset mail: %w", err)
	}
	return nil
}

var errResetTokenInvalid = errors.New("accounts: reset token unknown, used or expired")

// ResetPassword sets a new password with a reset token and signs every
// device out. An unknown, used or expired token is RESET_TOKEN_INVALID and
// changes nothing.
func (s *Service) ResetPassword(ctx context.Context, token, newPassword string, c Client) error {
	if len(newPassword) > auth.MaxPasswordBytes {
		return passwordTooLong()
	}
	if err := s.take(ctx, perClient(c, ResetPerAddress, ResetShared)); err != nil {
		return err
	}
	// Hashed before the transaction (it is slow), also for a bad token.
	hash, err := s.hasher.Hash(newPassword)
	if err != nil {
		return fmt.Errorf("hash the password: %w", err)
	}
	tokenHash := auth.HashToken(token)
	var userID string
	var families int
	err = s.sessions.InTransaction(ctx, func(tx pgx.Tx, t time.Time) error {
		q := store.New(tx)
		id, err := q.ResetTokenUser(ctx, tokenHash)
		if errors.Is(err, pgx.ErrNoRows) {
			return errResetTokenInvalid
		} else if err != nil {
			return fmt.Errorf("find the reset token: %w", err)
		}
		// Families first, then the user's row (session.LockUserFamilies).
		if err := session.LockUserFamilies(ctx, tx, id); err != nil {
			return err
		}
		confirmed, err := lockForReset(ctx, q, id)
		if errors.Is(err, pgx.ErrNoRows) {
			return errResetTokenInvalid // the account was deleted meanwhile
		} else if err != nil {
			return fmt.Errorf("lock the user: %w", err)
		}
		// Under the user's lock: a reset that ran in between used the token up.
		expiresAt, err := q.LockResetToken(ctx, tokenHash)
		if errors.Is(err, pgx.ErrNoRows) || (err == nil && !expiresAt.After(t)) {
			return errResetTokenInvalid
		} else if err != nil {
			return fmt.Errorf("lock the reset token: %w", err)
		}
		userID = id
		families, err = s.resetByMail(ctx, tx, t, id, confirmed, hash)
		return err
	})
	if errors.Is(err, errResetTokenInvalid) {
		return apierr.New(apierr.ResetTokenInvalid)
	}
	if err != nil {
		return err
	}
	s.log.InfoContext(ctx, "password reset completed", "userId", userID, "families", families)
	return nil
}

// lockForReset takes the user's row for a reset, and says whether the
// account's address was ever confirmed. pgx.ErrNoRows: the account is gone. The
// caller holds the account's families. A first confirmation may remove the
// number, a unique key, and takes the row FOR UPDATE; any other reset takes no
// more than its columns need, and so waits for no session being created.
func lockForReset(ctx context.Context, q *store.Queries, userID string) (confirmed bool, err error) {
	if confirmed, err = q.EmailConfirmed(ctx, userID); err != nil {
		return false, err
	}
	if confirmed {
		_, err = q.LockUser(ctx, userID)
	} else {
		_, err = q.LockEmailUser(ctx, userID)
	}
	return confirmed, err
}

// resetByMail gives the account a new password for whoever has its address,
// which a link or a code mailed there just showed, and signs every device
// out. When nobody had confirmed the address, this is its first confirmation,
// and the account is made its owner's alone as at a sign-in (secureForOwner):
// what whoever registered it linked would else outlive the reset. An account an
// admin blocked keeps its ways to sign in, as at a sign-in with an e-mailed
// code: a number or a Telegram account taken off it could make another. The
// answer is the same; the block is told at the sign-in. The caller holds the
// account's families and its row (lockForReset). It returns how many families
// ended.
func (s *Service) resetByMail(ctx context.Context, tx pgx.Tx, t time.Time, userID string, confirmed bool, hash string) (int, error) {
	q := store.New(tx)
	families, err := session.RevokeUserFamilies(ctx, tx, userID, t)
	if err != nil {
		return 0, err
	}
	blocked, err := q.UserIsBlocked(ctx, userID)
	if err != nil {
		return 0, fmt.Errorf("read whether the user is blocked: %w", err)
	}
	if !confirmed && !blocked {
		if _, err := secureForOwner(ctx, tx, t, userID, "", false); err != nil {
			return 0, err
		}
	}
	if err := q.SetPasswordHash(ctx, store.SetPasswordHashParams{ID: userID, PasswordHash: hash}); err != nil {
		return 0, fmt.Errorf("set the password: %w", err)
	}
	// The links and the codes, whichever of them was used: one asked for
	// before the reset must not set the password again afterwards.
	if err := q.DeleteResetTokensOfUser(ctx, userID); err != nil {
		return 0, fmt.Errorf("delete the user's reset links: %w", err)
	}
	if err := q.DeleteResetCodesOfUser(ctx, userID); err != nil {
		return 0, fmt.Errorf("delete the user's reset codes: %w", err)
	}
	if blocked {
		return families, nil
	}
	return families, s.unlinkProfileTelegram(ctx, tx, userID)
}
