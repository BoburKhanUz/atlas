package accounts

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/mail"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
	"lookly/internal/store"
)

// Proof before the ways to sign in change, and signing out of the other
// devices (AP, docs/plan/AP-account-protection.md): a signed-in session alone
// changes no way to sign in of an account that has a confirmed one.

// MethodProofTTL is how long a session that proved a way to sign in can
// change them.
const MethodProofTTL = 10 * time.Minute

// SignOutOthersPerUser bounds how often a user signs the other devices out.
var SignOutOthersPerUser = ratelimit.Rule{Name: "sign-out-others:user", Limit: 10, Window: time.Hour}

// The two ways a proof's code travels, as stored; purposeProof names the
// codes in their hash.
const (
	ProofByPhone = "phone"
	ProofByEmail = "email"
	purposeProof = "proof"
)

// signInMethods are the confirmed ways to sign in of a session's account
// (nil, false: none), and whether the session has proven one lately.
type signInMethods struct {
	phone, email     *string
	telegram, proven bool
}

// proofNeeded: a change of the ways to sign in has to wait for a proof.
func (m signInMethods) proofNeeded() bool {
	return !m.proven && (m.phone != nil || m.email != nil || m.telegram)
}

// sentTo is where a code by the channel goes; nil: nowhere.
func (m signInMethods) sentTo(channel string) *string {
	if channel == ProofByPhone {
		return m.phone
	}
	return m.email
}

// methodsOf reads them. A change does it while it holds the session's family
// and the user's row, so that what it read stands until it is made.
func methodsOf(ctx context.Context, q *store.Queries, caller Session) (signInMethods, error) {
	row, err := q.SignInMethods(ctx, store.SignInMethodsParams{UserID: caller.UserID, SessionID: caller.ID, ProofSeconds: MethodProofTTL.Seconds()})
	if errors.Is(err, pgx.ErrNoRows) {
		return signInMethods{}, apierr.New(apierr.Unauthorized) // the account was deleted since the gate
	} else if err != nil {
		return signInMethods{}, fmt.Errorf("read the ways to sign in: %w", err)
	}
	out := signInMethods{telegram: row.Telegram, proven: row.Proven}
	if row.PhoneProven {
		out.phone = row.Phone
	}
	if row.EmailConfirmed {
		out.email = row.Email
	}
	return out, nil
}

// requireProof refuses a change of the ways to sign in of an account that has
// a confirmed one, unless the session proved one lately
// (METHOD_PROOF_REQUIRED). It is asked twice: before a code is sent or a
// password compared, so that nothing is spent on a change that would be
// refused, and with the user's row held, when the change is made.
func requireProof(ctx context.Context, q *store.Queries, caller Session) error {
	methods, err := methodsOf(ctx, q, caller)
	if err != nil {
		return err
	}
	if methods.proofNeeded() {
		return apierr.New(apierr.MethodProofRequired)
	}
	return nil
}

// MethodProof is what a session has to do before it changes the ways to sign
// in. Phone and Email are where a code can be sent now (nil: nowhere).
// Telegram: signing in again through the linked account would prove it.
type MethodProof struct {
	Required     bool
	Phone, Email *string
	Telegram     bool
}

// MethodProof reads it. smsOn, telegramOn: signing in by SMS, and through the
// bot, works for this client now.
func (s *Service) MethodProof(ctx context.Context, caller Session, smsOn, telegramOn bool) (MethodProof, error) {
	methods, err := methodsOf(ctx, store.New(s.pool), caller)
	if err != nil {
		return MethodProof{}, err
	}
	out := MethodProof{Required: methods.proofNeeded(), Telegram: methods.telegram && telegramOn}
	if smsOn {
		out.Phone = methods.phone
	}
	if s.mailEnabled {
		out.Email = methods.email
	}
	return out, nil
}

// ProofCodeSent answers a request for a proof's code.
type ProofCodeSent struct {
	SentTo                 string
	ExpiresIn, ResendAfter time.Duration
}

// errNoSuchMethod: the account has no confirmed number or address to prove.
func errNoSuchMethod() error { return apierr.New(apierr.Conflict) }

// RequestProofCode sends a code to the confirmed number or address of the
// caller's account, for the caller's session family alone. It counts against
// the limits of the sign-in codes. An e-mailed one is made by its job and
// mailed in lang.
func (s *Service) RequestProofCode(ctx context.Context, caller Session, channel string, lang i18n.Lang, c Client) (ProofCodeSent, error) {
	service, smsWorks := s.smsNow(ctx)
	if (channel == ProofByPhone && !smsWorks) || (channel == ProofByEmail && !s.mailEnabled) {
		return ProofCodeSent{}, apierr.New(apierr.FeatureDisabled)
	}
	methods, err := methodsOf(ctx, store.New(s.pool), caller)
	if err != nil {
		return ProofCodeSent{}, err
	}
	to := methods.sentTo(channel)
	if to == nil {
		return ProofCodeSent{}, errNoSuchMethod()
	}
	if channel == ProofByEmail {
		sent, err := s.askMailedCode(ctx, *to, c, func(tx pgx.Tx) error {
			family, err := holdCaller(ctx, tx, caller.ID, caller.UserID)
			if err != nil {
				return err
			}
			id, err := store.New(tx).AskEmailProof(ctx, store.AskEmailProofParams{FamilyID: family, ID: platform.NewID(), SentTo: *to})
			if err != nil {
				return fmt.Errorf("make the code's row: %w", err)
			}
			return s.queue.ProofCodeMailTx(ctx, tx, id, lang)
		})
		return ProofCodeSent{SentTo: *to, ExpiresIn: sent.ExpiresIn, ResendAfter: sent.ResendAfter}, err
	}

	hits, err := s.takeSMSLimits(ctx, service, *to, c)
	if err != nil {
		return ProofCodeSent{}, err
	}
	code, err := newCode()
	if err != nil {
		s.giveBack(ctx, hits)
		return ProofCodeSent{}, err
	}
	var id, hash string
	err = s.sessions.InTransaction(ctx, func(tx pgx.Tx, _ time.Time) error {
		family, err := holdCaller(ctx, tx, caller.ID, caller.UserID)
		if err != nil {
			return err
		}
		hash = s.codeHash(purposeProof, *to, family, code)
		id, err = store.New(tx).PutPhoneProof(ctx, store.PutPhoneProofParams{
			FamilyID: family, ID: platform.NewID(), SentTo: *to, CodeHash: hash, TtlSeconds: PhoneCodeTTL.Seconds(),
		})
		return err
	})
	if err != nil {
		s.giveBack(ctx, hits)
		return ProofCodeSent{}, fmt.Errorf("store the code: %w", err)
	}
	err = s.sendCode(ctx, service, purposeProof, *to, code, hits, func(ctx context.Context) error {
		return store.New(s.pool).ClearUnsentProof(ctx, store.ClearUnsentProofParams{ID: id, CodeHash: hash})
	})
	if err != nil {
		return ProofCodeSent{}, err
	}
	return ProofCodeSent{SentTo: *to, ExpiresIn: PhoneCodeTTL, ResendAfter: PhoneCodeResend}, nil
}

// VerifyProofCode proves a way to sign in with the code sent to it: the
// caller's session family can change them for MethodProofTTL. The code works
// once, in the family that asked for it, while the number or the address is
// still the account's.
func (s *Service) VerifyProofCode(ctx context.Context, caller Session, channel, code string, c Client) error {
	take, answer := s.takeVerifyTry, codeOutcome.err
	hashPurpose, maxTries := purposeProof, PhoneCodeMaxTries
	if channel == ProofByEmail {
		take, answer = s.takeEmailVerifyTry, codeOutcome.emailErr
		hashPurpose, maxTries = emailHashPurpose(purposeProof), EmailCodeMaxTries
	}
	hits, err := take(ctx, c)
	if err != nil {
		return err
	}
	var (
		outcome   codeOutcome
		triesLeft int
	)
	defer func() {
		if !outcome.wrongTry() {
			s.giveBack(ctx, hits)
		}
	}()
	err = s.changeMethods(ctx, caller, func(tx pgx.Tx, family string) error {
		q := store.New(tx)
		outcome = codeExpired
		methods, err := methodsOf(ctx, q, caller)
		if err != nil {
			return err
		}
		row, err := q.LockProof(ctx, family)
		if errors.Is(err, pgx.ErrNoRows) {
			return nil
		} else if err != nil {
			return fmt.Errorf("look up the code: %w", err)
		}
		// Sent the other way, or to what the account no longer has: no code
		// for this one.
		if to := methods.sentTo(channel); row.Channel != channel || to == nil || *to != row.SentTo {
			return nil
		}
		outcome, triesLeft, err = judgeTry(codeTry{
			expired: row.Expired, attempts: row.Attempts, maxTries: maxTries,
			count: func() (int32, error) { return q.CountProofTry(ctx, family) },
			right: func() bool {
				return row.CodeHash != nil && sameHash(*row.CodeHash, hashCode(s.codeKey, hashPurpose, row.SentTo, family, code))
			},
			end: func() error { return q.EndProof(ctx, family) },
			use: func() error { return q.DeleteProof(ctx, family) },
		})
		if err != nil || outcome != codeRight {
			return err // a wrong try commits: it stays counted
		}
		if err := q.ProveSessionFamily(ctx, family); err != nil {
			return fmt.Errorf("keep the proof: %w", err)
		}
		return nil
	})
	if err != nil {
		return err
	}
	if outcome != codeRight {
		return answer(outcome, triesLeft)
	}
	s.log.InfoContext(ctx, "a way to sign in proven", "userId", caller.UserID, "channel", channel)
	return nil
}

// SignOutOthers ends every session family of the user but the caller's, and
// nothing else: the ways to sign in, the password and the linked Telegram
// account stay.
func (s *Service) SignOutOthers(ctx context.Context, caller Session) error {
	if err := s.take(ctx, SignOutOthersPerUser.For(caller.UserID)); err != nil {
		return err
	}
	var families int
	err := s.sessions.InTransaction(ctx, func(tx pgx.Tx, t time.Time) error {
		if err := session.LockUserFamilies(ctx, tx, caller.UserID); err != nil {
			return err
		}
		family, err := holdCaller(ctx, tx, caller.ID, caller.UserID)
		if err != nil {
			return err
		}
		families, _, err = session.RevokeOtherUserFamilies(ctx, tx, caller.UserID, family, t, session.ReasonSignedOutElsewhere)
		return err
	})
	if err != nil {
		return err
	}
	s.log.InfoContext(ctx, "signed out of the other devices", "userId", caller.UserID, "families", families)
	return nil
}

// The message of a proof's code: it says what the code opens, as whoever
// asks for it by telephone would not.
var (
	proofCodeSubject = i18n.T("Lookly: tasdiqlash kodi", "Lookly: your confirmation code", "Lookly: код подтверждения")
	proofCodeLine    = i18n.T("Lookly hisobingizga kirish usullarini o‘zgartirish uchun kod: %s",
		"Your code to change the ways to sign in to your Lookly account: %s", "Код для изменения способов входа в ваш аккаунт Lookly: %s")
	proofCodeNote = i18n.T("Kod 10 daqiqa amal qiladi. Uni hech kimga bermang. Agar siz so‘ramagan bo‘lsangiz, kimdir hisobingizga kirgan bo‘lishi mumkin: ilovada «Kirish usullari» bo‘limini ochib, boshqa qurilmalardan chiqing.",
		"The code is valid for 10 minutes. Do not share it with anyone. If you did not ask for it, someone may be signed in to your account: open “Sign-in methods” in the app and sign out of the other devices.",
		"Код действует 10 минут. Никому его не сообщайте. Если вы его не запрашивали, возможно, кто-то вошёл в ваш аккаунт: откройте в приложении «Способы входа» и выйдите на других устройствах.")
)

// ProofCodeEmail is the message of a code that proves an address (AP).
func ProofCodeEmail(to, code string, lang i18n.Lang) mail.Message {
	return codeMessage(to, proofCodeSubject.In(lang), []string{
		mailHello.In(lang), proofCodeLine.Format(code).In(lang), proofCodeNote.In(lang),
	})
}

// SendProofCode makes a code for the proof's row proofID, stores its hash and
// mails it in lang, as SendSignInCode.
func (m *CodeMailer) SendProofCode(ctx context.Context, proofID string, lang i18n.Lang, requestedAt time.Time) error {
	if m.stale(ctx, "proof code", requestedAt) {
		return nil
	}
	q := store.New(m.pool)
	row, err := q.EmailProof(ctx, proofID)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil // used, cleaned up, or replaced by a code by SMS
	} else if err != nil {
		return fmt.Errorf("load proof code %s: %w", proofID, err)
	}
	code, err := newCode()
	if err != nil {
		return err
	}
	hash := hashCode(m.codeKey, emailHashPurpose(purposeProof), row.SentTo, row.FamilyId, code)
	stored, err := q.PutEmailProof(ctx, store.PutEmailProofParams{ID: proofID, SentTo: row.SentTo, CodeHash: hash, TtlSeconds: EmailCodeTTL.Seconds()})
	if err != nil {
		return fmt.Errorf("store proof code %s: %w", proofID, err)
	}
	if stored == 0 {
		return nil
	}
	if err := m.sender.Send(ctx, ProofCodeEmail(row.SentTo, code, lang)); err != nil {
		cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
		defer cancel()
		if cerr := store.New(m.pool).ClearUnsentProof(cleanup, store.ClearUnsentProofParams{ID: proofID, CodeHash: hash}); cerr != nil {
			m.log.ErrorContext(ctx, "an unsent proof code could not be ended", "proofId", proofID, "err", cerr.Error())
		}
		return fmt.Errorf("send proof code %s: %w", proofID, mail.HideRecipient(err, row.SentTo))
	}
	m.log.InfoContext(ctx, "proof code sent", "proofId", proofID)
	return nil
}
