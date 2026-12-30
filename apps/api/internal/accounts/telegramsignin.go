package accounts

import (
	"context"
	"crypto/subtle"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
	"lookly/internal/store"
	"lookly/internal/telegram"
)

// Sign-in through the Telegram bot (docs/plan/TG-telegram-bot.md, "TG2
// design"): the app starts an attempt and opens its link in Telegram, the
// bot (internal/telegram) learns the number and sends a code, and the code
// signs in, together with the attempt and the secret only the app holds. A
// number that has an account needs an SMS code too, once.

const (
	// telegramOpenTime is how long an attempt waits for the number, and
	// telegramProofTime how long, after the bot's code, for the SMS proof.
	telegramOpenTime  = 10 * time.Minute
	telegramProofTime = 10 * time.Minute
	// telegramSignInAttempts is as emailSignInAttempts.
	telegramSignInAttempts = 3
	// purposeTelegram is the purpose of an SMS proof's code, hashed with the
	// attempt in the account's place.
	purposeTelegram = "telegram"
)

// The attempts started per client address, the wrong bot codes, and the tries
// on unknown attempts; the shared ones take their place when the address is
// not known, as PhoneVerifyShared does. Each is counted alone: tries anybody
// can make up must not close the sign-in, by SMS or by the bot, to those who
// share the limit.
var (
	TelegramStartPerAddress = ratelimit.Rule{Name: "telegram-start:address", Limit: 30, Window: time.Hour}
	TelegramStartShared     = ratelimit.Rule{Name: "telegram-start:shared", Limit: 300, Window: time.Hour}

	TelegramVerifyPerAddress = ratelimit.Rule{Name: "telegram-verify:address", Limit: 30, Window: time.Hour}
	TelegramVerifyShared     = ratelimit.Rule{Name: "telegram-verify:shared", Limit: 300, Window: time.Hour}

	TelegramUnknownPerAddress = ratelimit.Rule{Name: "telegram-unknown:address", Limit: 30, Window: time.Hour}
	TelegramUnknownShared     = ratelimit.Rule{Name: "telegram-unknown:shared", Limit: 300, Window: time.Hour}
)

// TelegramAttempt names an attempt: ID is in the link, Secret with the app
// alone.
type TelegramAttempt struct{ ID, Secret string }

// TelegramStart is an attempt that was started. URL opens it in Telegram;
// ExpiresIn is the longest its code can take to be typed.
type TelegramStart struct {
	TelegramAttempt
	URL       string
	ExpiresIn time.Duration
}

// StartTelegramSignIn starts an attempt. The bot writes in lang, and a new
// account is given it.
func (s *Service) StartTelegramSignIn(ctx context.Context, lang i18n.Lang, c Client) (TelegramStart, error) {
	hits := []ratelimit.Hit{perClient(c, TelegramStartPerAddress, TelegramStartShared)}
	if err := s.take(ctx, hits...); err != nil {
		return TelegramStart{}, err
	}
	q := store.New(s.pool)
	bot, err := q.TelegramBot(ctx)
	if errors.Is(err, pgx.ErrNoRows) {
		s.giveBack(ctx, hits)
		return TelegramStart{}, apierr.New(apierr.FeatureDisabled) // disconnected just now
	}
	id := telegram.NewSignInID()
	secret, secretHash := telegram.NewSecret()
	if err == nil {
		err = q.StartTelegramSignIn(ctx, store.StartTelegramSignInParams{
			ID: platform.NewID(), StartHash: telegram.HashSecret(id), SecretHash: secretHash,
			Language: string(storedLang(lang)), OpenSeconds: telegramOpenTime.Seconds(),
		})
	}
	if err != nil {
		s.giveBack(ctx, hits)
		return TelegramStart{}, fmt.Errorf("start the attempt: %w", err)
	}
	return TelegramStart{
		TelegramAttempt: TelegramAttempt{ID: id, Secret: secret}, URL: telegram.SignInLink(bot.Username, id),
		ExpiresIn: telegramOpenTime + telegram.CodeTTL,
	}, nil
}

// telegramSignIn is what a proof came to.
type telegramSignIn struct {
	// refused answers the try after its transaction committed (what it
	// counted, and an attempt it ended, stay); nil: signed in.
	refused error
	// wrong: the code was wrong: the try stays counted against the client's
	// limit. unknown: there is no such attempt, or it is not the caller's.
	wrong, unknown bool
	user           session.User
	created        bool
	linked         bool
	// secured, replaced: other sessions of the account ended, families of
	// them: the number was proven for the first time (secureByNumber), or
	// another Telegram account's link was replaced.
	secured, replaced bool
	families          int
	issued            session.Issued
}

// errTelegramOver answers for every attempt that cannot go on, without
// saying why.
func errTelegramOver() error { return apierr.New(apierr.TelegramSignInExpired) }

// VerifyTelegramCode signs in with the bot's code: to the Telegram account's
// user, or to a new account made for the number shared (created true). A
// number that has an account, from a Telegram account that is not linked to
// it, is TELEGRAM_PROOF_REQUIRED (TELEGRAM_NOT_LINKED while smsOn is false):
// a Telegram account can keep a number its owner has lost. From then on the
// attempt waits for the SMS proof and gets the same answer here whatever the
// code is, also when the number's account has gone.
//
// The code, the account, the link and the session are one session-protocol
// transaction. The attempt's row is locked first
// (docs/architecture/sessions.md).
func (s *Service) VerifyTelegramCode(ctx context.Context, a TelegramAttempt, code string, smsOn bool, c Client) (session.User, session.Issued, bool, error) {
	bot := perClient(c, TelegramVerifyPerAddress, TelegramVerifyShared)
	proofRequired := telegramSignIn{refused: apierr.New(apierr.TelegramProofRequired)}
	if !smsOn {
		proofRequired.refused = apierr.New(apierr.TelegramNotLinked)
	}
	return s.telegramProof(ctx, a, c, bot, func(tx pgx.Tx, t time.Time, row store.LockTelegramSignInRow) (telegramSignIn, error) {
		if row.Proven {
			return proofRequired, nil
		}
		q := store.New(tx)
		outcome, triesLeft, err := judgeTry(codeTry{
			attempts: row.Attempts, maxTries: PhoneCodeMaxTries,
			count: func() (int32, error) { return q.CountTelegramSignInTry(ctx, row.ID) },
			right: func() bool {
				return subtle.ConstantTimeCompare([]byte(s.telegramKey.Code(row.ID)), []byte(code)) == 1 && row.Coded
			},
			drop: func() error { return endTelegramSignIn(ctx, q, row.ID) },
			end:  func() error { return endTelegramSignIn(ctx, q, row.ID) },
			use:  func() error { return nil }, // by what follows
		})
		switch {
		case err != nil:
			return telegramSignIn{}, err
		case outcome == codeWrong:
			return telegramSignIn{refused: outcome.err(triesLeft), wrong: true}, nil
		case outcome != codeRight:
			return telegramSignIn{refused: errTelegramOver(), wrong: outcome.wrongTry()}, nil
		}
		linked, err := q.TelegramAccountUser(ctx, *row.TelegramId)
		if err == nil {
			return s.signInLinked(ctx, tx, row, linked)
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return telegramSignIn{}, fmt.Errorf("look up the Telegram account: %w", err)
		}
		if row.Phone == nil {
			// It was linked when the code was asked for, and is not now.
			return telegramSignIn{refused: errTelegramOver()}, endTelegramSignIn(ctx, q, row.ID)
		}
		switch _, err := q.UserByPhone(ctx, *row.Phone); {
		case errors.Is(err, pgx.ErrNoRows):
			return s.signInNew(ctx, tx, row, false)
		case err != nil:
			return telegramSignIn{}, fmt.Errorf("look up the number's account: %w", err)
		}
		if err := q.ProveTelegramSignIn(ctx, store.ProveTelegramSignInParams{ID: row.ID, ProofSeconds: telegramProofTime.Seconds()}); err != nil {
			return telegramSignIn{}, fmt.Errorf("keep the proof: %w", err)
		}
		return proofRequired, nil
	})
}

// RequestTelegramSMSCode sends the SMS proof of an attempt whose bot code
// was right, to the number that was shared; the code works together with the
// attempt only. The limits are the SMS codes' own.
func (s *Service) RequestTelegramSMSCode(ctx context.Context, a TelegramAttempt, c Client) (CodeSent, error) {
	service, ok := s.smsNow(ctx)
	if !ok {
		return CodeSent{}, apierr.New(apierr.FeatureDisabled)
	}
	var (
		row   store.LockTelegramSignInRow
		known bool
	)
	err := s.sessions.InTransaction(ctx, func(tx pgx.Tx, _ time.Time) (err error) {
		row, known, err = lockTelegramSignIn(ctx, store.New(tx), a)
		return err
	})
	switch {
	case err != nil:
		return CodeSent{}, err
	case !known:
		return CodeSent{}, s.unknownTelegramSignIn(ctx, c)
	case row.Expired || !row.Proven:
		return CodeSent{}, errTelegramOver()
	}
	hits, err := s.takeSMSLimits(ctx, service, *row.Phone, c)
	if err != nil {
		return CodeSent{}, err
	}
	code, err := newCode()
	if err != nil {
		s.giveBack(ctx, hits)
		return CodeSent{}, err
	}
	hash := s.codeHash(purposeTelegram, *row.Phone, row.ID, code)
	seconds, err := store.New(s.pool).PutTelegramSmsCode(ctx, store.PutTelegramSmsCodeParams{ID: row.ID, CodeHash: hash, TtlSeconds: PhoneCodeTTL.Seconds()})
	if err != nil {
		s.giveBack(ctx, hits)
		if errors.Is(err, pgx.ErrNoRows) {
			return CodeSent{}, errTelegramOver() // over since it was looked up
		}
		return CodeSent{}, fmt.Errorf("store the code: %w", err)
	}
	err = s.sendCode(ctx, service, purposeTelegram, *row.Phone, code, hits, func(ctx context.Context) error {
		return store.New(s.pool).ClearTelegramSmsCode(ctx, store.ClearTelegramSmsCodeParams{ID: row.ID, CodeHash: hash})
	})
	if err != nil {
		return CodeSent{}, err
	}
	return CodeSent{Phone: *row.Phone, ExpiresIn: time.Duration(seconds) * time.Second, ResendAfter: PhoneCodeResend}, nil
}

// VerifyTelegramSMSCode signs in with the SMS proof, and links the Telegram
// account to the number's account (in place of an earlier one). The number
// is looked up now: with its account gone meanwhile, a new one is made, as
// at an SMS sign-in. The number's first proof secures its account
// (secureByNumber).
func (s *Service) VerifyTelegramSMSCode(ctx context.Context, a TelegramAttempt, code string, c Client) (session.User, session.Issued, bool, error) {
	if !s.SMSAvailable(ctx) {
		return session.User{}, session.Issued{}, false, apierr.New(apierr.FeatureDisabled)
	}
	return s.telegramProof(ctx, a, c, perClient(c, PhoneVerifyPerAddress, PhoneVerifyShared), func(tx pgx.Tx, t time.Time, row store.LockTelegramSignInRow) (telegramSignIn, error) {
		q := store.New(tx)
		if row.SmsCodeHash == nil {
			return telegramSignIn{refused: codeExpired.err(0)}, nil
		}
		outcome, triesLeft, err := judgeTry(codeTry{
			expired: row.SmsExpired, attempts: row.SmsAttempts, maxTries: PhoneCodeMaxTries,
			count: func() (int32, error) { return q.CountTelegramSmsTry(ctx, row.ID) },
			right: func() bool { return s.sameCode(*row.SmsCodeHash, purposeTelegram, *row.Phone, row.ID, code) },
			end: func() error {
				return q.ClearTelegramSmsCode(ctx, store.ClearTelegramSmsCodeParams{ID: row.ID, CodeHash: *row.SmsCodeHash})
			},
			use: func() error { return nil }, // by what follows
		})
		if err != nil {
			return telegramSignIn{}, err
		}
		if outcome != codeRight {
			return telegramSignIn{refused: outcome.err(triesLeft), wrong: outcome.wrongTry()}, nil
		}
		found, err := q.UserByPhone(ctx, *row.Phone)
		if err != nil && !errors.Is(err, pgx.ErrNoRows) {
			return telegramSignIn{}, fmt.Errorf("look up the number's account: %w", err)
		}
		free := err != nil
		linked, err := q.TelegramAccountUser(ctx, *row.TelegramId)
		if err != nil && !errors.Is(err, pgx.ErrNoRows) {
			return telegramSignIn{}, fmt.Errorf("look up the Telegram account: %w", err)
		}
		if err == nil && (free || linked != found.ID) {
			// The Telegram account came to be another user's meanwhile; it is
			// not taken from them.
			return telegramSignIn{refused: errTelegramOver()}, endTelegramSignIn(ctx, q, row.ID)
		}
		if free {
			return s.signInNew(ctx, tx, row, true)
		}
		return s.signInProven(ctx, tx, t, row, found.ID)
	})
}

// telegramProof runs one try on an attempt: decide gets the attempt, locked,
// and says what the try comes to; then the session is made, in the same
// transaction, so that nothing comes between the proof and the session and
// a right code makes one session. codes is the limit of the client's wrong
// codes, taken as takeVerifyTry takes it.
func (s *Service) telegramProof(ctx context.Context, a TelegramAttempt, c Client, codes ratelimit.Hit, decide func(pgx.Tx, time.Time, store.LockTelegramSignInRow) (telegramSignIn, error)) (session.User, session.Issued, bool, error) {
	if err := s.take(ctx, codes); err != nil {
		return session.User{}, session.Issued{}, false, err
	}
	var out telegramSignIn
	attempt := func(tx pgx.Tx, t time.Time) error {
		out = telegramSignIn{}
		row, known, err := lockTelegramSignIn(ctx, store.New(tx), a)
		if err != nil {
			return err
		}
		if !known || row.Expired {
			out = telegramSignIn{refused: errTelegramOver(), unknown: !known}
			return nil
		}
		result, err := decide(tx, t, row)
		if err != nil {
			return err
		}
		out = result
		if out.refused != nil {
			return nil
		}
		out.issued, err = s.sessions.StartIn(ctx, tx, t, out.user, session.StartOptions{ClientType: c.Type, UserAgent: c.UserAgent, DeviceName: c.DeviceName, Proven: true})
		return err
	}
	var err error
	for range telegramSignInAttempts {
		if err = s.sessions.InTransaction(ctx, attempt); !telegramAccountMoved(err) {
			break
		}
	}
	if err != nil || !out.wrong {
		s.giveBack(ctx, []ratelimit.Hit{codes})
	}
	if telegramAccountMoved(err) {
		err = apierr.Busy()
	}
	if err != nil {
		return session.User{}, session.Issued{}, false, err
	}
	if out.unknown {
		return session.User{}, session.Issued{}, false, s.unknownTelegramSignIn(ctx, c)
	}
	if out.refused != nil {
		return session.User{}, session.Issued{}, false, out.refused
	}
	switch {
	case out.created:
		s.log.InfoContext(ctx, "telegram sign-in: account created", "userId", out.user.ID)
	case out.linked:
		s.log.InfoContext(ctx, "telegram sign-in: Telegram account linked", "userId", out.user.ID)
	}
	if out.secured || out.replaced {
		s.log.InfoContext(ctx, "telegram sign-in: number proven by SMS, the account's other sessions ended", "userId", out.user.ID, "firstProof", out.secured, "families", out.families)
	}
	return out.user, out.issued, out.created, nil
}

// unknownTelegramSignIn answers a try on an attempt there is not, or whose
// secret is another, and counts it against a limit of its own. After the
// attempt was looked for, not before: a known one is never refused for the
// unknown ones of others.
func (s *Service) unknownTelegramSignIn(ctx context.Context, c Client) error {
	if err := s.take(ctx, perClient(c, TelegramUnknownPerAddress, TelegramUnknownShared)); err != nil {
		return err
	}
	return errTelegramOver()
}

// telegramAccountMoved: the number or the Telegram account got a user, or
// lost it, while the try was deciding: the try is rolled back and run again,
// and then finds what is there.
func telegramAccountMoved(err error) bool {
	return errors.Is(err, errAccountMoved) || isUniqueViolation(err, "User_phone_key") ||
		isUniqueViolation(err, "TelegramAccount_pkey") || isUniqueViolation(err, "TelegramAccount_userId_key")
}

// lockTelegramSignIn locks the attempt; known is false when there is none,
// or the secret is not its own.
func lockTelegramSignIn(ctx context.Context, q *store.Queries, a TelegramAttempt) (row store.LockTelegramSignInRow, known bool, err error) {
	row, err = q.LockTelegramSignIn(ctx, telegram.HashSecret(a.ID))
	if errors.Is(err, pgx.ErrNoRows) {
		return row, false, nil
	} else if err != nil {
		return row, false, fmt.Errorf("look up the attempt: %w", err)
	}
	return row, subtle.ConstantTimeCompare(telegram.HashSecret(a.Secret), row.SecretHash) == 1, nil
}

// endTelegramSignIn removes an attempt that is over, with its number and
// Telegram id.
func endTelegramSignIn(ctx context.Context, q *store.Queries, id string) error {
	if err := q.DeleteTelegramSignIns(ctx, []string{id}); err != nil {
		return fmt.Errorf("end the attempt: %w", err)
	}
	return nil
}

// signInLinked signs in to the account the Telegram account is linked to.
func (s *Service) signInLinked(ctx context.Context, tx pgx.Tx, row store.LockTelegramSignInRow, userID string) (telegramSignIn, error) {
	q := store.New(tx)
	user, err := q.ShareTelegramUser(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return telegramSignIn{}, errAccountMoved // deleted meanwhile
	} else if err != nil {
		return telegramSignIn{}, fmt.Errorf("hold the user: %w", err)
	}
	// Whoever removes the link holds the user's row, so it now stands.
	if linked, err := q.TelegramAccountUser(ctx, *row.TelegramId); errors.Is(err, pgx.ErrNoRows) || (err == nil && linked != userID) {
		return telegramSignIn{}, errAccountMoved
	} else if err != nil {
		return telegramSignIn{}, fmt.Errorf("look up the Telegram account: %w", err)
	}
	out := telegramSignIn{user: session.User{ID: user.ID, Email: user.Email, Phone: user.Phone, Name: user.Name}}
	if user.BlockedAt != nil {
		out.refused = apierr.New(apierr.AccountBlocked)
	}
	return out, endTelegramSignIn(ctx, q, row.ID)
}

// signInProven links the Telegram account to the account of a number proven
// by SMS, and signs in to it. In the place of another Telegram account: then
// the account's other sessions end too, which may be of whoever has that one.
func (s *Service) signInProven(ctx context.Context, tx pgx.Tx, t time.Time, row store.LockTelegramSignInRow, userID string) (telegramSignIn, error) {
	q := store.New(tx)
	held, err := holdNumberAccount(ctx, tx, t, userID, *row.Phone)
	if err != nil {
		return telegramSignIn{}, err
	}
	out := telegramSignIn{user: held.user, secured: held.secured, families: held.families}
	if held.blocked {
		out.refused = apierr.New(apierr.AccountBlocked) // nothing of the account is changed
		return out, endTelegramSignIn(ctx, q, row.ID)
	}
	earlier, err := q.TelegramOfUser(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return s.linkProven(ctx, tx, out, row)
	} else if err != nil {
		return telegramSignIn{}, fmt.Errorf("look up the earlier Telegram account: %w", err)
	}
	if earlier == *row.TelegramId {
		return out, endTelegramSignIn(ctx, q, row.ID) // linked meanwhile
	}
	if out.families, err = session.RevokeUserFamiliesFor(ctx, tx, userID, t, session.ReasonPhoneProven); err != nil {
		return telegramSignIn{}, err
	}
	out.replaced = true
	if err := tellUnlinked(ctx, q)(q.UnlinkTelegram(ctx, userID)); err != nil {
		return telegramSignIn{}, err
	}
	return s.linkProven(ctx, tx, out, row)
}

// linkProven links the Telegram account to an account there was before, whose
// owner is told by mail.
func (s *Service) linkProven(ctx context.Context, tx pgx.Tx, out telegramSignIn, row store.LockTelegramSignInRow) (telegramSignIn, error) {
	if err := s.tellByMail(ctx, tx, out.user.ID, accountChange{Kind: mailTelegramLinked}); err != nil {
		return telegramSignIn{}, err
	}
	return out.link(ctx, store.New(tx), row)
}

// signInNew makes the account of a number nobody has, as an SMS sign-in
// does, linked. proven: the number was proven by SMS, not only shared with
// the bot.
func (s *Service) signInNew(ctx context.Context, tx pgx.Tx, row store.LockTelegramSignInRow, proven bool) (telegramSignIn, error) {
	q := store.New(tx)
	user, err := createPhoneAccount(ctx, q, *row.Phone, proven, i18n.Lang(row.Language))
	if err != nil {
		return telegramSignIn{}, err
	}
	return telegramSignIn{user: user, created: true}.link(ctx, q, row)
}

// link links the attempt's Telegram account to the user, and ends the
// attempt.
func (o telegramSignIn) link(ctx context.Context, q *store.Queries, row store.LockTelegramSignInRow) (telegramSignIn, error) {
	if err := q.LinkTelegram(ctx, store.LinkTelegramParams{TelegramID: *row.TelegramId, UserID: o.user.ID}); err != nil {
		return telegramSignIn{}, fmt.Errorf("link the Telegram account: %w", err)
	}
	o.linked = true
	return o, endTelegramSignIn(ctx, q, row.ID)
}
