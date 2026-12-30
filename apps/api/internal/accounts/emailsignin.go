package accounts

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/legal"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
	"lookly/internal/store"
)

// Sign-in with a code sent to an e-mail address, and linking an address to
// an account (AU, docs/plan/AU-one-sign-in.md; owner decision of
// 2026-12-29): the e-mail twin of phone.go, with the codes of email.go (made
// by the job that mails them, their keyed hash alone stored).

// The limits of the sign-in and link codes, counted together; every request
// that passes validation counts. Wrong codes share EmailVerifyPerAddress.
// A mailbox's day is counted for each client address, so that a stranger who
// asks for codes to it does not lock its owner out, and in all, so that many
// clients cannot flood it. Without a trusted proxy every client looks alike:
// only the limit in all applies.
var (
	SignInCodePerMailboxResend = ratelimit.Rule{Name: "email-code:sign-in:mailbox:resend", Limit: 1, Window: EmailCodeResend}
	SignInCodePerMailboxClient = ratelimit.Rule{Name: "email-code:sign-in:mailbox-client:day", Limit: 10}
	SignInCodePerMailboxDay    = ratelimit.Rule{Name: "email-code:sign-in:mailbox:day", Limit: 30}
	SignInCodePerAddress       = ratelimit.Rule{Name: "email-code:sign-in:address", Limit: 20, Window: time.Hour}
	SignInCodeShared           = ratelimit.Rule{Name: "email-code:sign-in:shared", Limit: 200, Window: time.Hour}
)

// Messages of the e-mail sign-in operations.
var (
	// MsgEmailAlreadyYours: the address to link is the account's own.
	MsgEmailAlreadyYours = i18n.T("Bu email hisobingizga allaqachon ulangan.",
		"This email is already linked to your account.", "Этот email уже привязан к вашему аккаунту.")
	msgEmailOfAnother = i18n.T("Bu email boshqa hisobga ulangan.",
		"This email is linked to another account.", "Этот email привязан к другому аккаунту.")
)

// emailSignInAttempts bounds how often a sign-in whose account changed under
// it (made, deleted or given another address by a request running at the
// same moment) is run again.
const emailSignInAttempts = 3

// errAccountMoved: the account a sign-in found is not the address's any more
// once it is locked. The sign-in is rolled back and run again.
var errAccountMoved = errors.New("accounts: the address's account changed meanwhile")

// RequestEmailSignInCode queues a sign-in code for email, mailed in lang
// (the request's). Whether the address has an account is not looked at: the
// answer and the work are the same either way.
func (s *Service) RequestEmailSignInCode(ctx context.Context, email string, lang i18n.Lang, c Client) (EmailCodeSent, error) {
	if !s.mailEnabled {
		return EmailCodeSent{}, apierr.New(apierr.FeatureDisabled)
	}
	email = normalizeEmail(email)
	return s.askSignInCode(ctx, email, lang, c, func(tx pgx.Tx) (string, error) {
		return store.New(tx).AskEmailCode(ctx, store.AskEmailCodeParams{ID: platform.NewID(), Purpose: emailPurposeSignIn, Email: email, Ip: c.address()})
	})
}

// RequestEmailLinkCode queues a code for linking email to the user's
// account, mailed in lang. The account's own address may be asked for only
// while it is not confirmed (the code then confirms it). Whether another
// account has the address is not said here (see VerifyEmailLink). sessionID
// is the caller's session, which must still stand when the code's row is
// made.
func (s *Service) RequestEmailLinkCode(ctx context.Context, userID, sessionID, email string, lang i18n.Lang, c Client) (EmailCodeSent, error) {
	if !s.mailEnabled {
		return EmailCodeSent{}, apierr.New(apierr.FeatureDisabled)
	}
	email = normalizeEmail(email)
	current, err := store.New(s.pool).UserEmail(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return EmailCodeSent{}, apierr.New(apierr.Unauthorized) // deleted after the gate let the request in
	} else if err != nil {
		return EmailCodeSent{}, fmt.Errorf("look up the user's address: %w", err)
	}
	if current.Email != nil && *current.Email == email && current.Verified {
		return EmailCodeSent{}, apierr.Validation(MsgEmailAlreadyYours, apierr.Detail{Path: "email", Message: MsgEmailAlreadyYours})
	}
	if err := requireProof(ctx, store.New(s.pool), Session{ID: sessionID, UserID: userID}); err != nil {
		return EmailCodeSent{}, err
	}
	return s.askSignInCode(ctx, email, lang, c, func(tx pgx.Tx) (string, error) {
		if _, err := holdCaller(ctx, tx, sessionID, userID); err != nil {
			return "", err
		}
		return store.New(tx).AskLinkEmailCode(ctx, store.AskLinkEmailCodeParams{ID: platform.NewID(), Email: email, UserID: userID, Ip: c.address()})
	})
}

// holdCaller holds the session a signed-in request came with
// (session.HoldSession); one that has ended is UNAUTHORIZED.
func holdCaller(ctx context.Context, tx pgx.Tx, sessionID, userID string) (string, error) {
	family, err := session.HoldSession(ctx, tx, sessionID, userID)
	if errors.Is(err, session.ErrSessionEnded) {
		return "", apierr.New(apierr.Unauthorized)
	}
	return family, err
}

// takeSignInCodeLimits counts a request for a sign-in or link code to email
// against its limits (takeSteps) and returns the hits taken.
func (s *Service) takeSignInCodeLimits(ctx context.Context, email string, c Client) ([]ratelimit.Hit, error) {
	now, err := store.New(s.pool).PhoneClock(ctx)
	if err != nil {
		return nil, fmt.Errorf("read the database clock: %w", err)
	}
	steps := []limitStep{{SignInCodePerMailboxResend.For(email), msgResendTooSoon}}
	if c.HasAddr {
		// A client's address holds no "|": the two parts cannot run together.
		steps = append(steps, limitStep{SignInCodePerMailboxClient.ForDay(now, ratelimit.AddressSubject(c.Addr)+"|"+email), msgMailboxDayUsed})
	}
	return s.takeSteps(ctx, append(steps,
		limitStep{SignInCodePerMailboxDay.ForDay(now, email), msgMailboxDayUsed},
		limitStep{perClient(c, SignInCodePerAddress, SignInCodeShared), apierr.RateLimited.Message()},
	))
}

// askSignInCode is askMailedCode for a sign-in or link code: ask makes its
// row, whose job is queued.
func (s *Service) askSignInCode(ctx context.Context, email string, lang i18n.Lang, c Client, ask func(pgx.Tx) (string, error)) (EmailCodeSent, error) {
	return s.askMailedCode(ctx, email, c, func(tx pgx.Tx) error {
		id, err := ask(tx)
		if err != nil {
			return fmt.Errorf("make the code's row: %w", err)
		}
		return s.queue.SignInCodeMailTx(ctx, tx, id, lang)
	})
}

// askMailedCode counts a request for a code to email and, in one
// session-protocol transaction, has ask make its row and queue the job that
// mails the code.
func (s *Service) askMailedCode(ctx context.Context, email string, c Client, ask func(pgx.Tx) error) (EmailCodeSent, error) {
	hits, err := s.takeSignInCodeLimits(ctx, email, c)
	if err != nil {
		return EmailCodeSent{}, err
	}
	err = s.sessions.InTransaction(ctx, func(tx pgx.Tx, _ time.Time) error {
		return ask(tx)
	})
	if err != nil {
		s.giveBack(ctx, hits) // no row and no job: nothing was done
		return EmailCodeSent{}, err
	}
	return emailCodeSent(email), nil
}

// VerifyEmailSignIn signs in with a code sent to email: to the address's
// account, or to a new account made for it (created true). A new account has
// the confirmed address and no password, number or consent: the app asks for
// the consent next (CONSENT_REQUIRED), as after a phone sign-in. It is given
// language; an existing one keeps its own.
//
// The code, the account and the session are one session-protocol
// transaction, so nothing can come between the proof and the session. The
// code's row is locked first, then, for an account whose address nobody had
// confirmed, its session families and its row
// (docs/architecture/sessions.md): see secureForOwner.
func (s *Service) VerifyEmailSignIn(ctx context.Context, email, code string, language i18n.Lang, c Client) (session.User, session.Issued, bool, error) {
	if !s.mailEnabled {
		return session.User{}, session.Issued{}, false, apierr.New(apierr.FeatureDisabled)
	}
	hits, err := s.takeEmailVerifyTry(ctx, c)
	if err != nil {
		return session.User{}, session.Issued{}, false, err
	}
	email = normalizeEmail(email)
	var (
		outcome   codeOutcome
		triesLeft int
		result    emailSignIn
		issued    session.Issued
	)
	defer func() {
		if !outcome.wrongTry() {
			s.giveBack(ctx, hits)
		}
	}()
	attempt := func(tx pgx.Tx, t time.Time) error {
		q := store.New(tx)
		result = emailSignIn{}
		var err error
		outcome, triesLeft, err = s.tryEmailCode(ctx, q, emailPurposeSignIn, email, "", code, nil)
		if err != nil || outcome != codeRight {
			return err // a wrong try commits: it stays counted
		}
		result, err = s.accountOfAddress(ctx, tx, t, email, language)
		if err != nil || result.blocked {
			return err // blocked: the code stays used up
		}
		issued, err = s.sessions.StartIn(ctx, tx, t, result.user, session.StartOptions{ClientType: c.Type, UserAgent: c.UserAgent, DeviceName: c.DeviceName, Proven: true})
		return err
	}
	for range emailSignInAttempts {
		err = s.sessions.InTransaction(ctx, attempt)
		// The address got an account while this one was being made, or its
		// account went: the whole try, the code's use included, is rolled
		// back and run again, and then finds what is there.
		if !errors.Is(err, errAccountMoved) && !isUniqueViolation(err, "User_email_key") {
			break
		}
	}
	if errors.Is(err, errAccountMoved) || isUniqueViolation(err, "User_email_key") {
		return session.User{}, session.Issued{}, false, apierr.Busy()
	}
	if err != nil {
		return session.User{}, session.Issued{}, false, err
	}
	if outcome != codeRight {
		return session.User{}, session.Issued{}, false, outcome.emailErr(triesLeft)
	}
	// A blocked account (B8) is told so after the right code, as after a
	// right password.
	if result.blocked {
		return session.User{}, session.Issued{}, false, apierr.New(apierr.AccountBlocked)
	}
	if result.created {
		s.log.InfoContext(ctx, "e-mail sign-in: account created", "userId", result.user.ID)
	}
	if result.secured {
		s.log.InfoContext(ctx, "e-mail sign-in: address confirmed, the account secured for its owner", "userId", result.user.ID, "families", result.families)
	}
	return result.user, issued, result.created, nil
}

// emailSignIn is the account a right code signs in to.
type emailSignIn struct {
	user session.User
	// created: made now; blocked: an admin blocked it, nothing was changed;
	// secured: its address was confirmed now, and families of its sessions
	// ended (secureForOwner).
	created, blocked, secured bool
	families                  int
}

// accountOfAddress is the account of an address whose owner just proved
// themselves, inside the sign-in's transaction, with its row locked until
// the session is made: the one there is, or a new one.
func (s *Service) accountOfAddress(ctx context.Context, tx pgx.Tx, t time.Time, email string, language i18n.Lang) (emailSignIn, error) {
	q := store.New(tx)
	found, err := q.EmailSignInUser(ctx, email)
	if errors.Is(err, pgx.ErrNoRows) {
		return createEmailAccount(ctx, q, email, language)
	} else if err != nil {
		return emailSignIn{}, fmt.Errorf("look up the address's account: %w", err)
	}
	if found.Verified {
		row, err := q.ShareEmailUser(ctx, found.ID)
		if errors.Is(err, pgx.ErrNoRows) {
			return emailSignIn{}, errAccountMoved // deleted meanwhile
		} else if err != nil {
			return emailSignIn{}, fmt.Errorf("hold the user: %w", err)
		}
		if row.Email == nil || *row.Email != email || !row.Verified {
			return emailSignIn{}, errAccountMoved
		}
		return emailSignIn{user: session.User{ID: row.ID, Email: row.Email, Phone: row.Phone, Name: row.Name}, blocked: row.BlockedAt != nil}, nil
	}
	// Families first, then the user's row, then the user's own rows.
	if err := session.LockUserFamilies(ctx, tx, found.ID); err != nil {
		return emailSignIn{}, err
	}
	row, err := q.LockEmailUser(ctx, found.ID)
	if errors.Is(err, pgx.ErrNoRows) {
		return emailSignIn{}, errAccountMoved
	} else if err != nil {
		return emailSignIn{}, fmt.Errorf("lock the user: %w", err)
	}
	if row.Email == nil || *row.Email != email {
		return emailSignIn{}, errAccountMoved
	}
	out := emailSignIn{user: session.User{ID: row.ID, Email: row.Email, Phone: row.Phone, Name: row.Name}, blocked: row.BlockedAt != nil}
	if out.blocked || row.Verified {
		return out, nil // confirmed while this waited for the locks: an ordinary sign-in
	}
	if out.families, err = secureForOwner(ctx, tx, t, row.ID, "", false); err != nil {
		return emailSignIn{}, err
	}
	out.secured, out.user.Phone = true, nil
	return out, nil
}

// secureForOwner makes an account whose address nobody had confirmed the
// address owner's alone, when they first prove themselves, by signing in or
// in the profile: anybody could have registered it with their address and a
// password of their own, and waited. Every session but keep ends (the one
// that confirms; "" for a sign-in, whose session is not made yet), the
// password and the number go, with the linked Telegram account; and what startOver takes. The caller holds the account's families
// and row. It returns how many families ended.
//
// keepNumber: the code was sent to another address than the registered one
// (VerifyEmailLink), which says nothing about whose the account is, while the
// number was proven by SMS. It stays, or whoever knows the password could
// lock the owner out of their own number. An account registered with an
// address has no other number: an unproven one comes only with an account
// the Telegram bot made, whose addresses are all confirmed when they are
// added, so that such an account never comes here (secureByNumber is its
// own first proof). A Telegram account linked through the number stays with
// it.
func secureForOwner(ctx context.Context, tx pgx.Tx, t time.Time, userID, keep string, keepNumber bool) (int, error) {
	q := store.New(tx)
	families, _, err := session.RevokeOtherUserFamilies(ctx, tx, userID, keep, t, session.ReasonEmailConfirmed)
	if err != nil {
		return 0, err
	}
	if err := q.ConfirmEmailTakeover(ctx, store.ConfirmEmailTakeoverParams{ID: userID, KeepNumber: keepNumber}); err != nil {
		return 0, fmt.Errorf("confirm the address: %w", err)
	}
	// A Telegram account linked through the number goes with it. One linked
	// in the profile goes always: a session that now ends may have done it.
	unlink := q.UnlinkTelegram
	if keepNumber {
		unlink = q.UnlinkTelegramNotByNumber
	}
	if err := tellUnlinked(ctx, q)(unlink(ctx, userID)); err != nil {
		return 0, err
	}
	return families, startOver(ctx, q, userID, t)
}

// startOver is what secures an account whichever proof does it: every link
// or code that could bring another way in back goes, and what was accepted at
// the consent step and the birth date, which were somebody's who may not be
// the owner, are asked for again (legal.StartOver).
func startOver(ctx context.Context, q *store.Queries, userID string, t time.Time) error {
	if err := q.DeleteResetTokensOfUser(ctx, userID); err != nil {
		return fmt.Errorf("delete the user's reset links: %w", err)
	}
	if err := q.DeleteResetCodesOfUser(ctx, userID); err != nil {
		return fmt.Errorf("delete the user's reset codes: %w", err)
	}
	if err := q.DeleteLinkCodesOfUser(ctx, userID); err != nil {
		return fmt.Errorf("delete the user's link codes: %w", err)
	}
	if err := q.DeleteTelegramLinkOfUser(ctx, userID); err != nil {
		return fmt.Errorf("end the user's attempt to link a Telegram account: %w", err)
	}
	return legal.StartOver(ctx, q, userID, t)
}

// createEmailAccount makes the account of a new address, as a phone
// sign-in's: its profile and preferences, no consent yet.
func createEmailAccount(ctx context.Context, q *store.Queries, email string, language i18n.Lang) (emailSignIn, error) {
	id := platform.NewID()
	if err := q.CreateEmailUser(ctx, store.CreateEmailUserParams{ID: id, Email: email}); err != nil {
		return emailSignIn{}, fmt.Errorf("create the user: %w", err)
	}
	if err := q.CreateUserProfile(ctx, store.CreateUserProfileParams{ID: platform.NewID(), UserID: id}); err != nil {
		return emailSignIn{}, fmt.Errorf("create the profile: %w", err)
	}
	if err := q.CreateUserPreferences(ctx, store.CreateUserPreferencesParams{ID: platform.NewID(), UserID: id, Language: string(storedLang(language))}); err != nil {
		return emailSignIn{}, fmt.Errorf("create the preferences: %w", err)
	}
	return emailSignIn{user: session.User{ID: id, Email: &email}, created: true}, nil
}

// VerifyEmailLink links email to the user's account with the code sent to
// it, confirmed, replacing the account's earlier address. An address another
// account has is refused (CONFLICT) without saying which account, and only
// after the right code. The sessions, the number and the password stay, as
// when a number is linked; a reset link or code sent to a replaced address
// stops working. When the account had an address nobody had confirmed, this
// is its first confirmation, and the account is made the caller's alone, as
// at a sign-in (secureForOwner); the caller's session stays, and so does the
// number when the address is another than the registered one. sessionID is the
// caller's session: one that ended since the gate let the request in links
// nothing, and one that has proven no way to sign in lately changes none
// (requireProof). A confirmed address that is replaced is told, and the linked
// Telegram account of a first or another address.
func (s *Service) VerifyEmailLink(ctx context.Context, userID, sessionID, email, code string, c Client) (string, error) {
	if !s.mailEnabled {
		return "", apierr.New(apierr.FeatureDisabled)
	}
	hits, err := s.takeEmailVerifyTry(ctx, c)
	if err != nil {
		return "", err
	}
	email = normalizeEmail(email)
	var (
		outcome   codeOutcome
		triesLeft int
		taken     bool
		secured   bool
		families  int
	)
	defer func() {
		if !outcome.wrongTry() {
			s.giveBack(ctx, hits)
		}
	}()
	// The account's families (the caller's must still stand), its row, then
	// its link code, as VerifyLink; all the families, because a first
	// confirmation ends the others.
	err = s.sessions.InTransaction(ctx, func(tx pgx.Tx, t time.Time) error {
		q := store.New(tx)
		if err := session.LockUserFamilies(ctx, tx, userID); err != nil {
			return err
		}
		caller, err := holdCaller(ctx, tx, sessionID, userID)
		if err != nil {
			return err
		}
		user, err := q.LockEmailUser(ctx, userID)
		if errors.Is(err, pgx.ErrNoRows) {
			return apierr.New(apierr.Unauthorized) // the account was deleted meanwhile
		} else if err != nil {
			return fmt.Errorf("lock the user: %w", err)
		}
		if err := requireProof(ctx, q, Session{ID: sessionID, UserID: userID}); err != nil {
			return err // the code is not looked at, and still works
		}
		row, err := q.LockLinkEmailCode(ctx, userID)
		if errors.Is(err, pgx.ErrNoRows) || (err == nil && row.Email != email) {
			// No code, or one sent to another address: none for this one
			// (and the try is not counted against the other address's).
			outcome = codeExpired
			return nil
		} else if err != nil {
			return fmt.Errorf("look up the code: %w", err)
		}
		outcome, triesLeft, err = s.judgeEmailTry(ctx, q, lockedEmailCode{
			id: row.ID, hash: row.CodeHash, attempts: row.Attempts, expired: row.Expired,
		}, emailPurposeLink, email, userID, code)
		if err != nil || outcome != codeRight {
			return err
		}
		if taken, err = q.EmailTakenByOther(ctx, store.EmailTakenByOtherParams{Email: email, UserID: userID}); err != nil || taken {
			return err // taken: the code stays used up
		}
		if err := q.SetUserEmail(ctx, store.SetUserEmailParams{Email: email, ID: userID}); err != nil {
			return fmt.Errorf("link the address: %w", err)
		}
		if user.Email != nil && !user.Verified {
			secured = true
			families, err = secureForOwner(ctx, tx, t, userID, caller, *user.Email != email)
			return err
		}
		if user.Email == nil {
			// The first address: nobody can be told by mail but whoever added it.
			return tellTelegramOfEmail(ctx, q, userID, "email_added")
		}
		if *user.Email == email {
			return nil
		}
		if err := q.DeleteResetTokensOfUser(ctx, userID); err != nil {
			return fmt.Errorf("delete the user's reset links: %w", err)
		}
		if err := q.DeleteResetCodesOfUser(ctx, userID); err != nil {
			return fmt.Errorf("delete the user's reset codes: %w", err)
		}
		if err := tellTelegramOfEmail(ctx, q, userID, "email_changed"); err != nil {
			return err
		}
		masked := platform.MaskEmail(email)
		return s.tellByMail(ctx, tx, userID, accountChange{Kind: mailEmailChanged, SendTo: user.Email, Detail: &masked})
	})
	// Another account took the address between the check and the update.
	if taken || isUniqueViolation(err, "User_email_key") {
		return "", apierr.With(apierr.Conflict, msgEmailOfAnother)
	}
	if err != nil {
		return "", err
	}
	if outcome != codeRight {
		return "", outcome.emailErr(triesLeft)
	}
	s.log.InfoContext(ctx, "e-mail address linked", "userId", userID)
	if secured {
		s.log.InfoContext(ctx, "e-mail address confirmed for the first time, the account secured for its owner", "userId", userID, "families", families)
	}
	return email, nil
}

// tellTelegramOfEmail leaves the linked Telegram account, if there is one, a
// word that the account has an address (email_added), or another one
// (email_changed).
func tellTelegramOfEmail(ctx context.Context, q *store.Queries, userID, kind string) error {
	if err := q.AddEmailNotice(ctx, store.AddEmailNoticeParams{Kind: kind, UserID: userID}); err != nil {
		return fmt.Errorf("tell the Telegram account of the new address: %w", err)
	}
	return nil
}
