package accounts

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/auth"
	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
	"lookly/internal/store"
)

// The e-mail codes (B9, docs/plan/B9-email.md): the code that confirms the
// address at registration (while the owner's switch is on), the password
// reset by a code inside the app, and the password change while signed in.
//
//   - A code is six digits from crypto/rand, made by the job that mails it
//     (CodeMailer); only its keyed hash is stored (the phone codes' key), so
//     the code is never in the table, the job's arguments or a log.
//   - It works for EmailCodeTTL and EmailCodeMaxTries tries; the last wrong
//     try ends it. A new code for the same address and purpose replaces it.
//   - The request for a registration code makes the address's code row (no
//     code yet) and queues its job with the row's id, in one transaction:
//     the address never goes into the queue. The request for a reset code
//     queues a job with the account's id, or with none for an address that
//     has no account, which does nothing (the same work either way, as the
//     reset link's).

// The code's rules (docs/plan/B9-email.md).
const (
	EmailCodeTTL      = 10 * time.Minute
	EmailCodeResend   = 60 * time.Second
	EmailCodeMaxTries = 5
)

// The limits of the e-mail codes. Every request for a code that passes
// validation counts; the per-address daily limits end at Tashkent midnight
// (dayHit). Wrong codes count per client address, every operation that takes
// an e-mailed code together: a try is counted before the code is compared and
// given back unless the code was wrong. The shared buckets apply when the
// client's address is not known (no trusted proxy).
var (
	RegisterCodePerMailboxResend = ratelimit.Rule{Name: "email-code:register:mailbox:resend", Limit: 1, Window: EmailCodeResend}
	RegisterCodePerMailboxDay    = ratelimit.Rule{Name: "email-code:register:mailbox:day", Limit: 5}
	RegisterCodePerAddress       = ratelimit.Rule{Name: "email-code:register:address", Limit: 20, Window: time.Hour}
	RegisterCodeShared           = ratelimit.Rule{Name: "email-code:register:shared", Limit: 200, Window: time.Hour}

	// The reset codes' per-mailbox limits are counted for every address
	// alike, so they say nothing about accounts.
	ResetCodePerMailboxResend = ratelimit.Rule{Name: "email-code:reset:mailbox:resend", Limit: 1, Window: EmailCodeResend}
	ResetCodePerMailboxDay    = ratelimit.Rule{Name: "email-code:reset:mailbox:day", Limit: 5}
	ResetCodePerAddress       = ratelimit.Rule{Name: "email-code:reset:address", Limit: 10, Window: time.Hour}
	ResetCodeShared           = ratelimit.Rule{Name: "email-code:reset:shared", Limit: 200, Window: time.Hour}

	EmailVerifyPerAddress = ratelimit.Rule{Name: "email-verify:address", Limit: 30, Window: time.Hour}
	EmailVerifyShared     = ratelimit.Rule{Name: "email-verify:shared", Limit: 200, Window: time.Hour}

	// PasswordChangePerAccount bounds the bcrypt work of the password
	// change: every attempt that reaches it counts, right or wrong, and is
	// never given back.
	PasswordChangePerAccount = ratelimit.Rule{Name: "password-change:account", Limit: 10, Window: time.Hour}
)

// Messages of the e-mail code operations.
var (
	msgMailboxDayUsed = i18n.T("Bugun bu emailga yuboriladigan kodlar soni tugadi. Ertaga qayta urinib ko‘ring.",
		"No more codes can be sent to this email today. Please try again tomorrow.",
		"Лимит кодов для этого email на сегодня исчерпан. Попробуйте завтра.")
	// MsgEmailCodeMissing: registration needs the e-mailed code.
	MsgEmailCodeMissing = i18n.T("Emailga yuborilgan kodni kiriting.", "Enter the code sent to your email.", "Введите код, отправленный на ваш email.")
	// MsgWrongCurrentPassword and MsgNoPassword answer a password change.
	MsgWrongCurrentPassword = i18n.T("Hozirgi parol noto‘g‘ri.", "The current password is incorrect.", "Текущий пароль указан неверно.")
	MsgNoPassword           = i18n.T("Bu hisobda parol o‘rnatilmagan.", "This account has no password.", "Для этого аккаунта пароль не задан.")
)

// The purposes of an e-mail code, as stored, and as the hash names them
// (apart from the SMS codes' purposes).
const (
	emailPurposeRegister = "register"
	emailPurposeReset    = "reset"
	emailPurposeSignIn   = "sign_in"
	emailPurposeLink     = "link"
)

func emailHashPurpose(purpose string) string { return "email:" + purpose }

// EmailCodeSent answers a request for an e-mail code.
type EmailCodeSent struct {
	Email       string
	ExpiresIn   time.Duration
	ResendAfter time.Duration
}

// MailEnabled reports whether the server can send mail.
func (s *Service) MailEnabled() bool { return s != nil && s.mailEnabled }

func (o codeOutcome) emailErr(triesLeft int) error {
	switch o {
	case codeExpired:
		return apierr.New(apierr.EmailCodeExpired)
	case codeFiveWrong:
		return apierr.With(apierr.EmailCodeExpired, msgFiveWrongTries)
	case codeWrong:
		return apierr.With(apierr.EmailCodeInvalid, msgWrongCodeTries.N(triesLeft))
	}
	return nil
}

// takeEmailCodeLimits counts a request for a code to e-mail against its
// limits (takeSteps) and returns the hits taken.
func (s *Service) takeEmailCodeLimits(ctx context.Context, email string, c Client, resend, day, perAddress, shared ratelimit.Rule) ([]ratelimit.Hit, error) {
	now, err := store.New(s.pool).PhoneClock(ctx)
	if err != nil {
		return nil, fmt.Errorf("read the database clock: %w", err)
	}
	return s.takeSteps(ctx, []limitStep{
		{resend.For(email), msgResendTooSoon},
		{day.ForDay(now, email), msgMailboxDayUsed},
		{perClient(c, perAddress, shared), apierr.RateLimited.Message()},
	})
}

func emailCodeSent(email string) EmailCodeSent {
	return EmailCodeSent{Email: email, ExpiresIn: EmailCodeTTL, ResendAfter: EmailCodeResend}
}

// RequestRegisterCode queues a registration code for email, mailed in lang
// (the request's: there is no account yet). The caller checks that the
// owner's switch is on; an address that has an account is CONFLICT, as
// registration answers.
func (s *Service) RequestRegisterCode(ctx context.Context, email string, lang i18n.Lang, c Client) (EmailCodeSent, error) {
	if !s.mailEnabled {
		return EmailCodeSent{}, apierr.New(apierr.FeatureDisabled)
	}
	email = normalizeEmail(email)
	// Counted before the look-up: the limits also bound how fast addresses
	// can be tried for an account.
	hits, err := s.takeEmailCodeLimits(ctx, email, c, RegisterCodePerMailboxResend, RegisterCodePerMailboxDay, RegisterCodePerAddress, RegisterCodeShared)
	if err != nil {
		return EmailCodeSent{}, err
	}
	taken, err := store.New(s.pool).EmailTaken(ctx, email)
	if err != nil {
		s.giveBack(ctx, hits) // nothing was done
		return EmailCodeSent{}, fmt.Errorf("look up the address: %w", err)
	}
	if taken {
		return EmailCodeSent{}, apierr.With(apierr.Conflict, msgEmailTaken)
	}
	ip := c.address()
	// The row and its job, or neither.
	err = pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		id, err := store.New(tx).AskEmailCode(ctx, store.AskEmailCodeParams{ID: platform.NewID(), Purpose: emailPurposeRegister, Email: email, Ip: ip})
		if err != nil {
			return fmt.Errorf("make the code's row: %w", err)
		}
		if err := s.queue.RegisterCodeMailTx(ctx, tx, id, lang); err != nil {
			return fmt.Errorf("queue the code's mail: %w", err)
		}
		return nil
	})
	if err != nil {
		s.giveBack(ctx, hits) // no row and no job: nothing was done
		return EmailCodeSent{}, err
	}
	return emailCodeSent(email), nil
}

// RequestResetCode queues a password reset code for the account of email,
// if there is one. The answer and the work are the same either way.
func (s *Service) RequestResetCode(ctx context.Context, email string, c Client) (EmailCodeSent, error) {
	if !s.mailEnabled {
		return EmailCodeSent{}, apierr.New(apierr.PasswordResetUnavailable)
	}
	email = normalizeEmail(email)
	hits, err := s.takeEmailCodeLimits(ctx, email, c, ResetCodePerMailboxResend, ResetCodePerMailboxDay, ResetCodePerAddress, ResetCodeShared)
	if err != nil {
		return EmailCodeSent{}, err
	}
	userID := ""
	switch row, err := store.New(s.pool).UserByEmail(ctx, email); {
	case err == nil:
		userID = row.ID
	case !errors.Is(err, pgx.ErrNoRows):
		s.giveBack(ctx, hits) // nothing was done
		return EmailCodeSent{}, fmt.Errorf("look up the user: %w", err)
	}
	if err := s.queue.ResetCodeMail(ctx, userID); err != nil {
		s.giveBack(ctx, hits) // no job: nothing was done
		return EmailCodeSent{}, fmt.Errorf("queue the reset code's mail: %w", err)
	}
	return emailCodeSent(email), nil
}

// takeEmailVerifyTry counts a try on an e-mail code against the client's
// limit of wrong tries (as takeVerifyTry does for the SMS codes).
func (s *Service) takeEmailVerifyTry(ctx context.Context, c Client) ([]ratelimit.Hit, error) {
	hits := []ratelimit.Hit{perClient(c, EmailVerifyPerAddress, EmailVerifyShared)}
	if err := s.take(ctx, hits...); err != nil {
		return nil, err
	}
	return hits, nil
}

// tryEmailCode decides a try on the address's code for purpose, inside the
// caller's transaction: no row, or a row of another account, is an expired
// code. An expired code is left for the cleanup (a job may still put a
// newer code in its row); the last wrong try ends the code; a right code
// is removed.
//
// afterLock, when not nil, runs once the code's row is locked (or found
// missing) and before the try is judged: an error from it ends the try
// uncounted (registration's check that the address is still free, which a
// concurrent registration holding the same code would have changed).
func (s *Service) tryEmailCode(ctx context.Context, q *store.Queries, purpose, email, userID, code string, afterLock func() error) (codeOutcome, int, error) {
	row, err := q.LockEmailCode(ctx, store.LockEmailCodeParams{Purpose: purpose, Email: email})
	missing := errors.Is(err, pgx.ErrNoRows)
	if err != nil && !missing {
		return 0, 0, fmt.Errorf("look up the code: %w", err)
	}
	if afterLock != nil {
		if err := afterLock(); err != nil {
			return 0, 0, err
		}
	}
	if missing {
		return codeExpired, 0, nil
	}
	if (row.UserId == nil && userID != "") || (row.UserId != nil && *row.UserId != userID) {
		return codeExpired, 0, nil
	}
	return s.judgeEmailTry(ctx, q, lockedEmailCode{id: row.ID, hash: row.CodeHash, attempts: row.Attempts, expired: row.Expired}, purpose, email, userID, code)
}

// lockedEmailCode is a code's row, locked by the caller.
type lockedEmailCode struct {
	id       string
	hash     *string
	attempts int32
	expired  bool
}

// judgeEmailTry decides a try on a locked e-mail code (see tryEmailCode).
func (s *Service) judgeEmailTry(ctx context.Context, q *store.Queries, row lockedEmailCode, purpose, email, userID, code string) (codeOutcome, int, error) {
	return judgeTry(codeTry{
		expired: row.expired || row.hash == nil, attempts: row.attempts, maxTries: EmailCodeMaxTries,
		count: func() (int32, error) { return q.CountEmailCodeTry(ctx, row.id) },
		right: func() bool {
			return row.hash != nil && sameHash(*row.hash, hashCode(s.codeKey, emailHashPurpose(purpose), email, userID, code))
		},
		end: func() error { return q.EndEmailCode(ctx, row.id) },
		use: func() error { return q.DeleteEmailCode(ctx, row.id) },
	})
}

var errNoEmailAccount = errors.New("accounts: no account for the reset code")

// ResetPasswordWithCode sets a new password with the code e-mailed to the
// account of email and signs every device out, in one session-protocol
// transaction (as ResetPassword). A wrong code is EMAIL_CODE_INVALID; an
// expired, used or ended code, none, or an address without an account is
// EMAIL_CODE_EXPIRED, and changes nothing.
func (s *Service) ResetPasswordWithCode(ctx context.Context, email, code, newPassword string, c Client) error {
	if len(newPassword) > auth.MaxPasswordBytes {
		return passwordTooLong()
	}
	// Every attempt counts here (as a reset by link's): the new password
	// is hashed before the code is looked at, so this bounds the hashing.
	if err := s.take(ctx, perClient(c, ResetPerAddress, ResetShared)); err != nil {
		return err
	}
	hits, err := s.takeEmailVerifyTry(ctx, c)
	if err != nil {
		return err
	}
	var (
		outcome   codeOutcome
		triesLeft int
		userID    string
		families  int
	)
	defer func() {
		if !outcome.wrongTry() {
			s.giveBack(ctx, hits)
		}
	}()
	hash, err := s.hasher.Hash(newPassword)
	if err != nil {
		return fmt.Errorf("hash the password: %w", err)
	}
	email = normalizeEmail(email)
	err = s.sessions.InTransaction(ctx, func(tx pgx.Tx, t time.Time) error {
		q := store.New(tx)
		outcome, userID = codeRight, ""
		row, err := q.UserByEmail(ctx, email)
		if errors.Is(err, pgx.ErrNoRows) {
			return errNoEmailAccount
		} else if err != nil {
			return fmt.Errorf("look up the user: %w", err)
		}
		// Families first, then the user's row, then the user's own rows
		// (the code): docs/architecture/sessions.md.
		if err := session.LockUserFamilies(ctx, tx, row.ID); err != nil {
			return err
		}
		if _, err := q.LockUser(ctx, row.ID); errors.Is(err, pgx.ErrNoRows) {
			return errNoEmailAccount // deleted meanwhile
		} else if err != nil {
			return fmt.Errorf("lock the user: %w", err)
		}
		outcome, triesLeft, err = s.tryEmailCode(ctx, q, emailPurposeReset, email, row.ID, code, nil)
		if err != nil || outcome != codeRight {
			return err // a wrong try commits: it stays counted
		}
		if err := q.SetPasswordHash(ctx, store.SetPasswordHashParams{ID: row.ID, PasswordHash: hash}); err != nil {
			return fmt.Errorf("set the password: %w", err)
		}
		if err := q.DeleteResetTokensOfUser(ctx, row.ID); err != nil {
			return fmt.Errorf("delete the user's reset links: %w", err)
		}
		if err := q.DeleteResetCodesOfUser(ctx, row.ID); err != nil {
			return fmt.Errorf("delete the user's reset codes: %w", err)
		}
		if err := unlinkProfileTelegram(ctx, q, row.ID); err != nil {
			return err
		}
		userID = row.ID
		families, err = session.RevokeUserFamilies(ctx, tx, row.ID, t)
		return err
	})
	if errors.Is(err, errNoEmailAccount) {
		outcome = codeExpired
		return apierr.New(apierr.EmailCodeExpired)
	}
	if err != nil {
		return err
	}
	if outcome != codeRight {
		return outcome.emailErr(triesLeft)
	}
	s.log.InfoContext(ctx, "password reset by code completed", "userId", userID, "families", families)
	return nil
}

var (
	errNoCallerSession = errors.New("accounts: the caller's session is gone")
	errPasswordMoved   = errors.New("accounts: the password changed meanwhile")
)

// ChangePassword sets a new password for the signed-in user after checking
// the present one, as sign-in checks it: a wrong one counts against the
// account's sign-in limit (counted first, given back when right). Every
// attempt that reaches the check also counts against the account's limit
// of password changes (PasswordChangePerAccount). On
// success, in one session-protocol transaction, the hash is set, the
// account's reset links and codes are deleted and every session family but
// the caller's (sessionID's) is revoked.
func (s *Service) ChangePassword(ctx context.Context, userID, sessionID, currentPassword, newPassword string) error {
	if len(newPassword) > auth.MaxPasswordBytes {
		return apierr.Validation(MsgPasswordTooLong, apierr.Detail{Path: "newPassword", Message: MsgPasswordTooLong})
	}
	row, err := store.New(s.pool).UserPassword(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return apierr.New(apierr.Unauthorized) // deleted after the gate let the request in
	} else if err != nil {
		return fmt.Errorf("load the user's password: %w", err)
	}
	// An account made by a code, by SMS or e-mail (AU), has no password.
	if row.PasswordHash == nil || row.Email == nil {
		return apierr.Validation(MsgNoPassword, apierr.Detail{Path: "currentPassword", Message: MsgNoPassword})
	}
	wrong := apierr.Validation(MsgWrongCurrentPassword, apierr.Detail{Path: "currentPassword", Message: MsgWrongCurrentPassword})
	// Both or neither: the account's sign-in failures (given back when the
	// password is right) and its password changes (never given back).
	login := LoginPerAccount.For(*row.Email)
	if err := s.take(ctx, login, PasswordChangePerAccount.For(userID)); err != nil {
		return err
	}
	if !s.hasher.Verify(currentPassword, *row.PasswordHash) {
		return wrong // stays counted
	}
	if err := s.limiter.Refund(ctx, login); err != nil {
		s.log.WarnContext(ctx, "password change: the attempt could not be given back to the rate limiter", "err", err.Error())
	}
	hash, err := s.hasher.Hash(newPassword)
	if err != nil {
		return fmt.Errorf("hash the password: %w", err)
	}
	var families int
	err = s.sessions.InTransaction(ctx, func(tx pgx.Tx, t time.Time) error {
		q := store.New(tx)
		keep, found, err := session.FamilyOfSession(ctx, tx, sessionID, userID)
		if err != nil {
			return err
		}
		if !found {
			return errNoCallerSession
		}
		if err := session.LockUserFamilies(ctx, tx, userID); err != nil {
			return err
		}
		stored, err := q.LockUserPassword(ctx, userID)
		if errors.Is(err, pgx.ErrNoRows) {
			return errNoCallerSession // the account was deleted meanwhile
		} else if err != nil {
			return fmt.Errorf("lock the user: %w", err)
		}
		// The password checked is still the account's: a change or reset
		// that committed in between wins, and this one is refused.
		if stored == nil || *stored != *row.PasswordHash {
			return errPasswordMoved
		}
		if err := q.SetPasswordHash(ctx, store.SetPasswordHashParams{ID: userID, PasswordHash: hash}); err != nil {
			return fmt.Errorf("set the password: %w", err)
		}
		if err := q.DeleteResetTokensOfUser(ctx, userID); err != nil {
			return fmt.Errorf("delete the user's reset links: %w", err)
		}
		if err := q.DeleteResetCodesOfUser(ctx, userID); err != nil {
			return fmt.Errorf("delete the user's reset codes: %w", err)
		}
		if err := unlinkProfileTelegram(ctx, q, userID); err != nil {
			return err
		}
		var kept bool
		families, kept, err = session.RevokeOtherUserFamilies(ctx, tx, userID, keep, t, session.ReasonPasswordChange)
		if err == nil && !kept {
			// The caller's own family ended after the gate let the request
			// in (a logout, a reuse, a block): nothing is changed.
			return errNoCallerSession
		}
		return err
	})
	switch {
	case errors.Is(err, errNoCallerSession):
		return apierr.New(apierr.Unauthorized)
	case errors.Is(err, errPasswordMoved):
		return wrong
	case err != nil:
		return err
	}
	s.log.InfoContext(ctx, "password changed", "userId", userID, "families", families)
	return nil
}
