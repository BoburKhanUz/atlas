package admin

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
	"lookly/internal/store"
)

// UserActionsPerAdmin limits block, unblock and delete together (story 14),
// so a stolen admin session cannot empty the service in minutes. Every
// attempt that reaches the service counts, the refused ones (404, 409, a
// wrong e-mail) included; the gate's own refusals (a malformed request, an
// Admin on a Super Admin route) never get here. An attempt the limit
// refuses writes no audit entry.
var UserActionsPerAdmin = ratelimit.Rule{Name: "admin-user-action:admin", Limit: 30, Window: time.Hour}

// The audit log's actions on users.
const (
	ActionUserBlocked   = "user.blocked"
	ActionUserUnblocked = "user.unblocked"
	ActionUserDeleted   = "user.deleted"
)

// Messages of the actions on users (the admin API answers in Uzbek).
var (
	MsgAlreadyBlocked = i18n.T("Foydalanuvchi allaqachon bloklangan", "The user is already blocked", "Пользователь уже заблокирован")
	MsgNotBlocked     = i18n.T("Foydalanuvchi bloklanmagan", "The user is not blocked", "Пользователь не заблокирован")
	MsgEmailMismatch  = i18n.T("E-mail foydalanuvchinikiga mos kelmadi", "The e-mail does not match the user's", "E-mail не совпадает с e-mail пользователя")
	MsgEmailRequired  = i18n.T("Tasdiqlash uchun foydalanuvchining e-mailini kiriting", "Enter the user's e-mail to confirm", "Для подтверждения введите e-mail пользователя")
	// MsgPhoneMismatch: an account without an e-mail (phone sign-in, B9) is
	// confirmed by its phone number, typed in the same field.
	MsgPhoneMismatch = i18n.T("Telefon raqami foydalanuvchinikiga mos kelmadi", "The phone number does not match the user's", "Номер телефона не совпадает с номером пользователя")
)

// BlockReasons are the reasons an admin picks from (Spam, Qoidabuzarlik,
// Xavfsizlik, 18 yoshga to‘lmagan, Boshqa); the schema's CHECK holds the same
// list. underage: there is reason to believe the user is under 18, whatever
// birth date they typed (ADR 0024).
var BlockReasons = []string{"spam", "abuse", "security", "underage", "other"}

// MaxBlockNote is the longest note on a block, in characters.
const MaxBlockNote = 500

// Sessions runs a transaction of the session protocol (session.Service).
type Sessions interface {
	InTransaction(ctx context.Context, fn func(tx pgx.Tx, t time.Time) error) error
}

// AccountDeleter deletes an account as the user's own deletion does
// (accounts.Service); check runs in its transaction, after the user's
// session families are locked and before anything is deleted, and an error
// from it stops the deletion.
type AccountDeleter interface {
	DeleteAccountChecked(ctx context.Context, userID string, check func(ctx context.Context, tx pgx.Tx, t time.Time) error) error
}

// Codes checks and uses a signed-in admin's authenticator code in the
// caller's transaction (Auth.UseCodeTx).
type Codes interface {
	UseCodeTx(ctx context.Context, tx pgx.Tx, adminID, code string) (bool, error)
}

// UserActions blocks, unblocks and deletes users (stories 11 to 14).
type UserActions struct {
	service  *Service
	limiter  Limiter
	sessions Sessions
	accounts AccountDeleter
	codes    Codes
}

// UserActionsConfig is what UserActions needs.
type UserActionsConfig struct {
	Service  *Service
	Limiter  Limiter
	Sessions Sessions
	Accounts AccountDeleter
	Codes    Codes
}

// NewUserActions is a UserActions.
func NewUserActions(cfg UserActionsConfig) *UserActions {
	return &UserActions{service: cfg.Service, limiter: cfg.Limiter, sessions: cfg.Sessions, accounts: cfg.Accounts, codes: cfg.Codes}
}

// take counts one action of the admin against UserActionsPerAdmin.
func (u *UserActions) take(ctx context.Context, who Identity) error {
	return take(ctx, u.limiter, UserActionsPerAdmin.For(who.AdminID))
}

// lockUser locks the user the action is on (after the session families,
// in the session protocol's order).
// userLabel names a user in the audit log: the e-mail, or for an account
// without one (phone sign-in, B9) the phone number.
func userLabel(email, phone *string) string {
	switch {
	case email != nil:
		return *email
	case phone != nil:
		return *phone
	}
	return ""
}

// confirmed: what the Super Admin typed to confirm a deletion is the
// account's e-mail (any case) or, for an account without one, its phone
// number in any form people type it.
func confirmed(typed string, email, phone *string) bool {
	if email != nil {
		return strings.EqualFold(strings.TrimSpace(typed), *email)
	}
	if phone != nil {
		n, ok := platform.NormalizeUzPhone(typed)
		return ok && n == *phone
	}
	return false
}

func lockUser(ctx context.Context, q *store.Queries, userID string) (store.LockUserForAdminRow, error) {
	row, err := q.LockUserForAdmin(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return row, apierr.With(apierr.NotFound, MsgUserNotFound)
	}
	if err != nil {
		return row, fmt.Errorf("lock the user: %w", err)
	}
	return row, nil
}

// normalNote is a block's note as stored: trimmed, without NUL; nil when
// nothing is left.
func normalNote(note *string) *string {
	if note == nil {
		return nil
	}
	n := strings.TrimSpace(platform.StripNUL(*note))
	if n == "" {
		return nil
	}
	return &n
}

// Block blocks a user (story 11): one session-protocol transaction ends
// every live session family of the user with the reason "blocked" (the
// families first, as every such transaction locks them), then marks the
// user and writes the audit entry. From the commit, sign-in, refresh and
// every request of the user answer ACCOUNT_BLOCKED; a sign-in that commits
// at the same moment is refused by the mark at its next request. reason is
// one of BlockReasons and note at most MaxBlockNote characters (the
// request's rules).
func (u *UserActions) Block(ctx context.Context, who Identity, userID, reason string, note *string) (Block, error) {
	if err := u.take(ctx, who); err != nil {
		return Block{}, err
	}
	note = normalNote(note)
	var block Block
	err := u.sessions.InTransaction(ctx, func(tx pgx.Tx, t time.Time) error {
		ended, err := session.RevokeUserFamiliesFor(ctx, tx, userID, t, session.ReasonBlocked)
		if err != nil {
			return err
		}
		q := store.New(tx)
		row, err := lockUser(ctx, q, userID)
		if err != nil {
			return err // rolls the revocation back
		}
		if row.BlockedAt != nil {
			return apierr.With(apierr.Conflict, MsgAlreadyBlocked)
		}
		at := t.UTC()
		if err := q.BlockUser(ctx, store.BlockUserParams{At: &at, AdminID: &who.AdminID, Reason: &reason, Note: note, ID: row.ID}); err != nil {
			return fmt.Errorf("mark the user blocked: %w", err)
		}
		block = Block{At: at, By: who.Email, Reason: reason, Note: note}
		details := map[string]any{"reason": reason, "note": nil, "sessionsEnded": ended}
		if note != nil {
			details["note"] = *note
		}
		return audit(ctx, q, at, Entry{
			AdminID: who.AdminID, AdminEmail: who.Email, Action: ActionUserBlocked,
			TargetType: "user", TargetID: row.ID, TargetLabel: userLabel(row.Email, row.Phone), Details: details, IP: who.IP,
		})
	})
	return block, err
}

// Unblock lifts a user's block (story 12): the user can sign in again; the
// sessions the block ended stay ended.
func (u *UserActions) Unblock(ctx context.Context, who Identity, userID string) error {
	if err := u.take(ctx, who); err != nil {
		return err
	}
	return pgx.BeginTxFunc(ctx, u.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		row, err := lockUser(ctx, q, userID)
		if err != nil {
			return err
		}
		if row.BlockedAt == nil {
			return apierr.With(apierr.Conflict, MsgNotBlocked)
		}
		if err := q.UnblockUser(ctx, row.ID); err != nil {
			return fmt.Errorf("unblock the user: %w", err)
		}
		return audit(ctx, q, u.service.now(), Entry{
			AdminID: who.AdminID, AdminEmail: who.Email, Action: ActionUserUnblocked,
			TargetType: "user", TargetID: row.ID, TargetLabel: userLabel(row.Email, row.Phone), IP: who.IP,
		})
	})
}

// Delete deletes a user's account (story 13; a Super Admin's, which the
// gate checks and the code's check checks again under the admin's row
// lock) with the user's own deletion, once the typed e-mail matches
// the user's (trimmed, in any case) and the code is the Super Admin's
// authenticator's (owner decision, 2026-12-05: a stolen session alone
// cannot delete). Both are checked in the deletion's transaction, after the
// user's session families and the user's row are locked and before the
// admin's row is; a refusal rolls back, so the code stays unused. The
// audit entry is written there too: there is one exactly when the account
// is gone.
func (u *UserActions) Delete(ctx context.Context, who Identity, userID, typedEmail, code string) error {
	if err := u.take(ctx, who); err != nil {
		return err
	}
	return u.accounts.DeleteAccountChecked(ctx, userID, func(ctx context.Context, tx pgx.Tx, _ time.Time) error {
		q := store.New(tx)
		row, err := lockUser(ctx, q, userID)
		if err != nil {
			return err
		}
		var details []apierr.Detail
		if !confirmed(typedEmail, row.Email, row.Phone) {
			message := MsgEmailMismatch
			if row.Email == nil {
				message = MsgPhoneMismatch
			}
			details = append(details, apierr.Detail{Path: "email", Message: message})
		}
		ok, err := u.codes.UseCodeTx(ctx, tx, who.AdminID, code)
		if err != nil {
			return err
		}
		if !ok {
			details = append(details, apierr.Detail{Path: "code", Message: MsgWrongCode})
		}
		if len(details) > 0 {
			return apierr.Validation(details[0].Message, details...)
		}
		return audit(ctx, q, u.service.now(), Entry{
			AdminID: who.AdminID, AdminEmail: who.Email, Action: ActionUserDeleted,
			TargetType: "user", TargetID: row.ID, TargetLabel: userLabel(row.Email, row.Phone), IP: who.IP,
		})
	})
}
