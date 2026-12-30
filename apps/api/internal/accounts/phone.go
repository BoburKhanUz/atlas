package accounts

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"math/big"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
	"lookly/internal/sms"
	"lookly/internal/store"
)

// Sign-in with a phone number and an SMS code, and linking a number to an
// account (B9, docs/plan/B9.md; owner decisions of 2026-12-07).

// The code's rules (owner decisions).
const (
	PhoneCodeTTL      = 5 * time.Minute
	PhoneCodeResend   = 60 * time.Second
	PhoneCodeMaxTries = 5
	// smsSendTimeout bounds the provider's call; the request waits for it.
	smsSendTimeout = 10 * time.Second
)

// The SMS limits. Every request for a code that passes validation counts,
// for sign-in and linking together; a send that definitely failed
// (sms.ErrNotSent) is given back, one whose outcome is unknown is not.
// The daily limits' windows end at Tashkent midnight (ratelimit.Rule.ForDay).
var (
	SMSPerNumberResend = ratelimit.Rule{Name: "sms:number:resend", Limit: 1, Window: PhoneCodeResend}
	SMSPerNumberDay    = ratelimit.Rule{Name: "sms:number:day", Limit: 5}
	SMSPerAddressDay   = ratelimit.Rule{Name: "sms:address:day", Limit: 20}
	// SMSSharedDay applies when the client's address is not known (no
	// trusted proxy): one bucket for everybody (B2's rule).
	SMSSharedDay = ratelimit.Rule{Name: "sms:shared:day", Limit: 200}
	// Every code by SMS also counts against the whole server's day
	// (smsServerDay; sms.Current.PerDay), for every client and purpose:
	// what a day's SMS can cost at most, however many numbers and addresses
	// ask. smsDayNoted holds each of the log's two lines to one a day
	// for each limit: the panel can raise it during the day.
	smsDayNoted = ratelimit.Rule{Name: "sms:server:day:noted", Limit: 1}

	// PhoneVerifyPerAddress bounds wrong codes per client address (an IPv6
	// address by its /64), sign-in and linking together (B9 review): a try
	// is counted before the code is compared and given back unless the
	// code was wrong. PhoneVerifyShared takes its place without a trusted
	// proxy: one bucket for everybody, ten times the address limit, as
	// SMSSharedDay is ten times SMSPerAddressDay.
	PhoneVerifyPerAddress = ratelimit.Rule{Name: "phone-verify:address", Limit: 30, Window: time.Hour}
	PhoneVerifyShared     = ratelimit.Rule{Name: "phone-verify:shared", Limit: 300, Window: time.Hour}
)

// Messages of the phone operations.
var (
	msgResendTooSoon = i18n.T("Yangi kodni so‘rashdan oldin biroz kuting.",
		"Please wait a little before asking for a new code.", "Подождите немного, прежде чем запрашивать новый код.")
	msgNumberDayUsed = i18n.T("Bugun bu raqamga yuboriladigan kodlar soni tugadi. Ertaga qayta urinib ko‘ring.",
		"No more codes can be sent to this number today. Please try again tomorrow.",
		"Лимит кодов для этого номера на сегодня исчерпан. Попробуйте завтра.")
	msgAddressDayUsed = i18n.T("Bugun juda ko‘p kod so‘raldi. Ertaga qayta urinib ko‘ring.",
		"Too many codes have been requested today. Please try again tomorrow.",
		"Сегодня запрошено слишком много кодов. Попробуйте завтра.")
	msgServerDayUsed = i18n.T("Bugun SMS orqali kod yuborib bo‘lmaydi. Ertaga qayta urinib ko‘ring.",
		"No more codes can be sent by SMS today. Please try again tomorrow.",
		"Сегодня отправить код по SMS больше нельзя. Попробуйте завтра.")
	msgFiveWrongTries = i18n.T("Kod 5 marta noto‘g‘ri kiritildi. Yangi kod so‘rang.",
		"The code was entered incorrectly 5 times. Please request a new code.",
		"Код введён неверно 5 раз. Запросите новый код.")
	msgWrongCodeTries = i18n.P("Kod noto‘g‘ri. Yana %d marta urinib ko‘rishingiz mumkin.",
		"The code is incorrect. You can try %d more time.", "The code is incorrect. You can try %d more times.",
		"Неверный код. Осталась %d попытка.", "Неверный код. Осталось %d попытки.", "Неверный код. Осталось %d попыток.")
	// MsgPhoneAlreadyYours: the number to link is the account's own.
	MsgPhoneAlreadyYours = i18n.T("Bu raqam hisobingizga allaqachon ulangan.",
		"This number is already linked to your account.", "Этот номер уже привязан к вашему аккаунту.")
)

// phoneSignInAttempts is as emailSignInAttempts.
const phoneSignInAttempts = 3

// The purposes of a code, as stored.
const (
	purposeSignIn = "sign_in"
	purposeLink   = "link"
)

// CodeSent answers a request for a code.
type CodeSent struct {
	Phone       string
	ExpiresIn   time.Duration
	ResendAfter time.Duration
}

// smsNow is what sends the SMS now. ok is false when nothing does.
func (s *Service) smsNow(ctx context.Context) (now sms.Current, ok bool) {
	if s == nil || s.sms == nil {
		return sms.Current{}, false
	}
	now = s.sms.Current(ctx)
	return now, now.Sender != nil
}

// SMSAvailable reports whether the server can send codes at all: a gateway
// is connected in the admin panel, or the server's settings name a provider.
func (s *Service) SMSAvailable(ctx context.Context) bool {
	_, ok := s.smsNow(ctx)
	return ok
}

// smsServerDay is the whole server's day of SMS.
func smsServerDay(service sms.Current) ratelimit.Rule {
	return ratelimit.Rule{Name: "sms:server:day", Limit: service.PerDay}
}

// codeKeyFrom derives the key of the codes' hashes from the server's
// signing secret, for this use only (as the rate limiter derives its own).
func codeKeyFrom(secret []byte) []byte {
	derive := hmac.New(sha256.New, secret)
	derive.Write([]byte("lookly sms code hashes v1"))
	return derive.Sum(nil)
}

// codeHash is the stored form of a code: a keyed hash over the purpose,
// the number, the account (for a link) and the code. Without the server's
// secret a copy of the table does not give the codes.
func (s *Service) codeHash(purpose, phone, userID, code string) string {
	return hashCode(s.codeKey, purpose, phone, userID, code)
}

// hashCode is the keyed hash of a code (SMS or e-mail) for its purpose,
// its number or address, and its account ("" for none). The purposes of
// the two kinds differ, so a code of one kind never matches the other's.
func hashCode(key []byte, purpose, subject, userID, code string) string {
	mac := hmac.New(sha256.New, key)
	for _, part := range []string{purpose, subject, userID} {
		mac.Write([]byte(part))
		mac.Write([]byte{0}) // no part holds NUL: parts cannot run together
	}
	mac.Write([]byte(code))
	return hex.EncodeToString(mac.Sum(nil))
}

// sameCode compares a code with a stored hash in constant time.
func (s *Service) sameCode(storedHash, purpose, phone, userID, code string) bool {
	return sameHash(storedHash, s.codeHash(purpose, phone, userID, code))
}

// sameHash compares two hashes in constant time.
func sameHash(a, b string) bool { return hmac.Equal([]byte(a), []byte(b)) }

// newCode is six random digits.
func newCode() (string, error) {
	n, err := rand.Int(rand.Reader, big.NewInt(1_000_000))
	if err != nil {
		return "", fmt.Errorf("make a code: %w", err)
	}
	return fmt.Sprintf("%06d", n.Int64()), nil
}

// takeSMSLimits counts a request for a code to phone against the limits,
// together (takeSteps); a refused request is counted nowhere, and its answer
// names the limit reached: the whole server's day last. It returns the hits
// to give back if the send fails.
func (s *Service) takeSMSLimits(ctx context.Context, service sms.Current, phone string, c Client) ([]ratelimit.Hit, error) {
	now, err := store.New(s.pool).PhoneClock(ctx)
	if err != nil {
		return nil, fmt.Errorf("read the database clock: %w", err)
	}
	client := SMSSharedDay.ForDay(now, "all")
	if c.HasAddr {
		client = SMSPerAddressDay.ForDay(now, ratelimit.AddressSubject(c.Addr))
	}
	hits, counts, err := s.takeCounted(ctx, []limitStep{
		{SMSPerNumberResend.For(phone), msgResendTooSoon},
		{SMSPerNumberDay.ForDay(now, phone), msgNumberDayUsed},
		{client, msgAddressDayUsed},
		{smsServerDay(service).ForDay(now, "all"), msgServerDayUsed},
	})
	if err != nil {
		return nil, err
	}
	s.noteSMSDay(ctx, now, counts[len(counts)-1], service.PerDay)
	return hits, nil
}

// noteSMSDay logs, once a Tashkent day each, that the server's codes by SMS
// are near their ceiling (80 percent) and that they reached it: past it
// nobody can sign in by SMS until the day ends.
func (s *Service) noteSMSDay(ctx context.Context, now time.Time, sent, limit int) {
	state := "near"
	switch {
	case sent >= limit:
		state = "reached"
	case sent*100 < limit*80:
		return
	}
	first, err := s.limiter.Take(context.WithoutCancel(ctx), smsDayNoted.ForDay(now, fmt.Sprintf("%s:%d", state, limit)))
	if err != nil || first.Allowed { // not known: said again rather than never
		s.log.WarnContext(ctx, "sms.day_ceiling", "state", state, "sent", sent, "limit", limit)
	}
}

// limitStep is one limit of a request, with the message of its refusal.
type limitStep struct {
	hit     ratelimit.Hit
	message i18n.Text
}

// takeSteps counts a request against all its limits at once, or against
// none, and answers with the first limit reached in the order of the steps.
// At once, so that a refused request never holds a limit another client
// needs (the 60 seconds between codes, a mailbox's or number's day), not
// even until it could give it back. It returns the hits taken, for the
// caller to give back if the request then fails.
func (s *Service) takeSteps(ctx context.Context, steps []limitStep) ([]ratelimit.Hit, error) {
	hits, _, err := s.takeCounted(ctx, steps)
	return hits, err
}

// takeCounted is takeSteps that also returns the count of each limit, with
// this request.
func (s *Service) takeCounted(ctx context.Context, steps []limitStep) ([]ratelimit.Hit, []int, error) {
	hits := make([]ratelimit.Hit, len(steps))
	for i, step := range steps {
		hits[i] = step.hit
	}
	decision, err := s.limiter.Take(ctx, hits...)
	if err != nil {
		return nil, nil, err
	}
	if !decision.Allowed {
		first := decision.Refused[0]
		e := apierr.With(apierr.RateLimited, steps[first.Hit].message)
		e.RetryAfter = first.RetryAfter
		return nil, nil, e
	}
	return hits, decision.Counts, nil
}

func (s *Service) giveBack(ctx context.Context, hits []ratelimit.Hit) {
	if len(hits) == 0 {
		return
	}
	if err := s.limiter.Refund(context.WithoutCancel(ctx), hits...); err != nil {
		s.log.WarnContext(ctx, "an attempt could not be given back to the rate limiter", "err", err.Error())
	}
}

// RequestSignInCode sends a sign-in code to phone (normalised by the
// caller). It answers the same whether the number has an account or not.
func (s *Service) RequestSignInCode(ctx context.Context, phone string, c Client) (CodeSent, error) {
	return s.requestCode(ctx, purposeSignIn, phone, "", "", c)
}

// RequestLinkCode sends a code for linking phone to the user's account.
// Whether another account has the number is not said here (see VerifyLink).
// sessionID is the caller's session, which must still stand when the code is
// stored: before anything is sent.
func (s *Service) RequestLinkCode(ctx context.Context, userID, sessionID, phone string, c Client) (CodeSent, error) {
	current, err := store.New(s.pool).UserPhone(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return CodeSent{}, apierr.New(apierr.Unauthorized) // deleted after the gate let the request in
	} else if err != nil {
		return CodeSent{}, fmt.Errorf("look up the user's number: %w", err)
	}
	if current != nil && *current == phone {
		return CodeSent{}, apierr.Validation(MsgPhoneAlreadyYours, apierr.Detail{Path: "phone", Message: MsgPhoneAlreadyYours})
	}
	if err := requireProof(ctx, store.New(s.pool), Session{ID: sessionID, UserID: userID}); err != nil {
		return CodeSent{}, err
	}
	return s.requestCode(ctx, purposeLink, phone, userID, sessionID, c)
}

func (s *Service) requestCode(ctx context.Context, purpose, phone, userID, sessionID string, c Client) (CodeSent, error) {
	service, ok := s.smsNow(ctx)
	if !ok {
		return CodeSent{}, apierr.New(apierr.FeatureDisabled)
	}
	hits, err := s.takeSMSLimits(ctx, service, phone, c)
	if err != nil {
		return CodeSent{}, err
	}
	code, err := newCode()
	if err != nil {
		s.giveBack(ctx, hits)
		return CodeSent{}, err
	}
	hash := s.codeHash(purpose, phone, userID, code)
	ip := c.address()
	q := store.New(s.pool)
	ttl := PhoneCodeTTL.Seconds()
	var id string
	if purpose == purposeSignIn {
		id, err = q.PutSignInCode(ctx, store.PutSignInCodeParams{ID: platform.NewID(), Phone: phone, CodeHash: hash, TtlSeconds: ttl, Ip: ip})
	} else {
		err = s.sessions.InTransaction(ctx, func(tx pgx.Tx, _ time.Time) error {
			if _, err := holdCaller(ctx, tx, sessionID, userID); err != nil {
				return err
			}
			var err error
			id, err = store.New(tx).PutLinkCode(ctx, store.PutLinkCodeParams{ID: platform.NewID(), Phone: phone, UserID: userID, CodeHash: hash, TtlSeconds: ttl, Ip: ip})
			return err
		})
	}
	if err != nil {
		s.giveBack(ctx, hits)
		return CodeSent{}, fmt.Errorf("store the code: %w", err)
	}

	err = s.sendCode(ctx, service, purpose, phone, code, hits, func(ctx context.Context) error {
		return store.New(s.pool).DeleteUnsentPhoneCode(ctx, store.DeleteUnsentPhoneCodeParams{ID: id, CodeHash: hash})
	})
	if err != nil {
		return CodeSent{}, err
	}
	return CodeSent{Phone: phone, ExpiresIn: PhoneCodeTTL, ResendAfter: PhoneCodeResend}, nil
}

// sendCode sends a stored code to phone, counted by hits. One that was
// definitely not sent is removed (forget) and given back.
func (s *Service) sendCode(ctx context.Context, service sms.Current, purpose, phone, code string, hits []ratelimit.Hit, forget func(context.Context) error) error {
	// Sent in the request, bounded, and not cut short by a client that
	// stops waiting: what the answer says matches what was sent.
	sendCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), smsSendTimeout)
	err := service.Sender.Send(sendCtx, phone, sms.CodeText(code))
	cancel()
	if err != nil {
		outcome := "unknown"
		if errors.Is(err, sms.ErrNotSent) {
			// Definitely not sent (refused, or never reached): no code is
			// left behind and nothing stays counted.
			outcome = "not sent"
			if derr := forget(context.WithoutCancel(ctx)); derr != nil {
				s.log.WarnContext(ctx, "sms: the unsent code could not be removed", "err", derr.Error())
			}
			s.giveBack(ctx, hits)
		}
		// Otherwise the message may still arrive: its code stays valid and
		// the limits stay counted, or a slow provider would make SMS free
		// of them (B9 review). The user is told nothing was confirmed.
		s.log.WarnContext(ctx, "sms: the code could not be sent", "purpose", purpose, "phone", platform.MaskPhone(phone), "outcome", outcome, "err", err.Error())
		return apierr.New(apierr.SmsUnavailable)
	}
	s.log.InfoContext(ctx, "sms: code sent", "purpose", purpose, "phone", platform.MaskPhone(phone))
	return nil
}

// codeOutcome is what a try on a code came to, decided inside the code's
// transaction and answered after it committed (a wrong try must stay
// counted).
type codeOutcome int

const (
	codeRight codeOutcome = iota
	codeExpired
	codeWrong
	codeFiveWrong
)

func (o codeOutcome) err(triesLeft int) error {
	switch o {
	case codeExpired:
		return apierr.New(apierr.PhoneCodeExpired)
	case codeFiveWrong:
		return apierr.With(apierr.PhoneCodeExpired, msgFiveWrongTries)
	case codeWrong:
		return apierr.With(apierr.PhoneCodeInvalid, msgWrongCodeTries.N(triesLeft))
	}
	return nil
}

// tryCode decides a try on a locked code row: an expired or used-up code
// is removed; otherwise the try is counted before the code is compared,
// and a right code is removed (it works once).
func (s *Service) tryCode(ctx context.Context, q *store.Queries, id, storedHash string, attempts int32, expired bool, purpose, phone, userID, code string) (codeOutcome, int, error) {
	remove := func() error { return q.DeletePhoneCode(ctx, id) }
	return judgeTry(codeTry{
		expired: expired, attempts: attempts, maxTries: PhoneCodeMaxTries,
		count: func() (int32, error) { return q.CountPhoneCodeTry(ctx, id) },
		right: func() bool { return s.sameCode(storedHash, purpose, phone, userID, code) },
		drop:  remove, end: remove, use: remove,
	})
}

// codeTry is one try on a locked code row, for judgeTry.
type codeTry struct {
	expired  bool
	attempts int32
	maxTries int
	// count adds the try to the row and returns the tries so far; right
	// compares the code; drop removes an expired or used-up code (nil:
	// leave it), end ends it after the last wrong try, use removes a right
	// one (it works once).
	count          func() (int32, error)
	right          func() bool
	drop, end, use func() error
}

// judgeTry decides a try: an expired or used-up code is dropped;
// otherwise the try is counted before the code is compared.
func judgeTry(c codeTry) (codeOutcome, int, error) {
	if c.expired || int(c.attempts) >= c.maxTries {
		if c.drop != nil {
			if err := c.drop(); err != nil {
				return 0, 0, fmt.Errorf("remove the code: %w", err)
			}
		}
		return codeExpired, 0, nil
	}
	tries, err := c.count()
	if err != nil {
		return 0, 0, fmt.Errorf("count the try: %w", err)
	}
	if !c.right() {
		if int(tries) >= c.maxTries {
			if err := c.end(); err != nil {
				return 0, 0, fmt.Errorf("end the code: %w", err)
			}
			return codeFiveWrong, 0, nil
		}
		return codeWrong, c.maxTries - int(tries), nil
	}
	if err := c.use(); err != nil {
		return 0, 0, fmt.Errorf("remove the code: %w", err)
	}
	return codeRight, 0, nil
}

// wrongTry reports whether a try came to a wrong code (the fifth wrong
// one included): only those stay counted against the client's limit.
func (o codeOutcome) wrongTry() bool { return o == codeWrong || o == codeFiveWrong }

// takeVerifyTry counts a try on a code against the client's limit of wrong
// tries, before the code is looked at: a refused try (RATE_LIMITED) never
// reaches the code, so it uses none of the code's tries. The caller gives
// the try back (giveBack) unless the code was wrong. The outcome is set
// only inside the code's transaction, and a wrong one ends it without an
// error, so a transaction that failed (busy, an internal error) left the
// outcome at codeRight and its try is given back; only a commit that fails
// after a wrong try would keep the try counted, erring toward the limit.
func (s *Service) takeVerifyTry(ctx context.Context, c Client) ([]ratelimit.Hit, error) {
	hits := []ratelimit.Hit{perClient(c, PhoneVerifyPerAddress, PhoneVerifyShared)}
	if err := s.take(ctx, hits...); err != nil {
		return nil, err
	}
	return hits, nil
}

// VerifySignIn signs in with a code sent to phone: to the number's account,
// or to a new account made for it (created true). A new account has no
// e-mail, no password and no consent yet: the app asks for the consent
// next (CONSENT_REQUIRED), as after an e-mail registration. A new account
// is given language (B10); an existing one keeps its own. An account the
// Telegram bot made, whose number nobody had proven, is first secured for
// whoever proves it (secureByNumber).
func (s *Service) VerifySignIn(ctx context.Context, phone, code string, language i18n.Lang, c Client) (session.User, session.Issued, bool, error) {
	if !s.SMSAvailable(ctx) {
		return session.User{}, session.Issued{}, false, apierr.New(apierr.FeatureDisabled)
	}
	hits, err := s.takeVerifyTry(ctx, c)
	if err != nil {
		return session.User{}, session.Issued{}, false, err
	}
	var (
		outcome   codeOutcome
		triesLeft int
		user      session.User
		created   bool
		blocked   bool
		held      numberAccount
	)
	defer func() {
		if !outcome.wrongTry() {
			s.giveBack(ctx, hits)
		}
	}()
	attempt := func(tx pgx.Tx, t time.Time) error {
		q := store.New(tx)
		created, blocked, held = false, false, numberAccount{}
		row, err := q.LockSignInCode(ctx, phone)
		if errors.Is(err, pgx.ErrNoRows) {
			outcome = codeExpired
			return nil
		} else if err != nil {
			return fmt.Errorf("look up the code: %w", err)
		}
		outcome, triesLeft, err = s.tryCode(ctx, q, row.ID, row.CodeHash, row.Attempts, row.Expired, purposeSignIn, phone, "", code)
		if err != nil || outcome != codeRight {
			return err
		}
		found, err := q.UserByPhone(ctx, phone)
		switch {
		case err == nil:
			user = session.User{ID: found.ID, Email: found.Email, Phone: found.Phone, Name: found.Name}
			blocked = found.BlockedAt != nil
			if found.PhoneProven {
				return nil
			}
			if held, err = holdNumberAccount(ctx, tx, t, found.ID, phone); err != nil {
				return err
			}
			user, blocked = held.user, held.blocked
			return nil
		case !errors.Is(err, pgx.ErrNoRows):
			return fmt.Errorf("look up the number's account: %w", err)
		}
		user, err = createPhoneAccount(ctx, q, phone, true, language)
		created = err == nil
		return err
	}
	// A session-protocol transaction, as linking's: bounded lock waits,
	// and a store too busy is SESSION_BUSY.
	for range phoneSignInAttempts {
		// The number was linked to an account while this one was being
		// made, or its account lost it: the whole try is rolled back and run
		// again, and then finds what is there.
		if err = s.sessions.InTransaction(ctx, attempt); !numberMoved(err) {
			break
		}
	}
	if numberMoved(err) {
		err = apierr.Busy()
	}
	if err != nil {
		return session.User{}, session.Issued{}, false, err
	}
	if outcome != codeRight {
		return session.User{}, session.Issued{}, false, outcome.err(triesLeft)
	}
	// A blocked account (B8) is told so after the right code, as after a
	// right password; the code is used up.
	if blocked {
		return session.User{}, session.Issued{}, false, apierr.New(apierr.AccountBlocked)
	}
	if created {
		s.log.InfoContext(ctx, "phone sign-in: account created", "userId", user.ID, "phone", platform.MaskPhone(phone))
	}
	if held.secured {
		s.log.InfoContext(ctx, "phone sign-in: number proven for the first time, the account secured for its owner", "userId", user.ID, "families", held.families)
	}
	// No password is involved: the code was the proof, and it is used up.
	// The session is made only while the number is still the account's: the
	// account may have been deleted since, or its address's owner have
	// taken it back (VerifyEmailSignIn), which takes the number off it.
	issued, err := s.sessions.Start(ctx, user, session.StartOptions{ClientType: c.Type, UserAgent: c.UserAgent, DeviceName: c.DeviceName, Phone: &phone, Proven: true})
	if errors.Is(err, session.ErrPhoneChanged) {
		return session.User{}, session.Issued{}, false, apierr.New(apierr.PhoneCodeExpired)
	} else if err != nil {
		return session.User{}, session.Issued{}, false, err
	}
	return user, issued, created, nil
}

// numberMoved: the number got an account, or its account lost it, while a
// try was deciding.
func numberMoved(err error) bool {
	return errors.Is(err, errAccountMoved) || isUniqueViolation(err, "User_phone_key")
}

// numberAccount is the account of a number just proven by SMS, with its
// families and its row held.
type numberAccount struct {
	user session.User
	// blocked: an admin blocked it, nothing was changed; secured: the number
	// was proven for the first time, and families of its sessions ended.
	blocked, secured bool
	families         int
}

// holdNumberAccount locks the account a proven number was found to belong
// to, its families first and then its row (docs/architecture/sessions.md),
// looks again (errAccountMoved when it went or has another number), and
// secures it at the number's first proof.
func holdNumberAccount(ctx context.Context, tx pgx.Tx, t time.Time, userID, phone string) (numberAccount, error) {
	if err := session.LockUserFamilies(ctx, tx, userID); err != nil {
		return numberAccount{}, err
	}
	row, err := store.New(tx).LockNumberUser(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return numberAccount{}, errAccountMoved
	} else if err != nil {
		return numberAccount{}, fmt.Errorf("lock the user: %w", err)
	}
	if row.Phone == nil || *row.Phone != phone {
		return numberAccount{}, errAccountMoved
	}
	out := numberAccount{user: session.User{ID: row.ID, Email: row.Email, Phone: row.Phone, Name: row.Name}, blocked: row.BlockedAt != nil}
	if out.blocked || row.PhoneProven {
		return out, nil
	}
	if out.families, err = secureByNumber(ctx, tx, t, userID); err != nil {
		return numberAccount{}, err
	}
	out.secured, out.user.Email = true, nil
	return out, nil
}

// secureByNumber makes an account whose number nobody had proven the
// number's holder's alone, when they first prove it by SMS: the bot made it
// for a number a Telegram account keeps, and Telegram accounts outlive the
// number they were made with. Every session ends, the Telegram account
// linked to it goes, and so do the password and the e-mail address, which
// only somebody signed in through that Telegram account can have added; and
// what startOver takes. What the account holds stays: normally both are the
// same person. The caller holds the account's families and row. It returns
// how many families ended.
func secureByNumber(ctx context.Context, tx pgx.Tx, t time.Time, userID string) (int, error) {
	q := store.New(tx)
	families, err := session.RevokeUserFamiliesFor(ctx, tx, userID, t, session.ReasonPhoneProven)
	if err != nil {
		return 0, err
	}
	if err := q.SecureByNumber(ctx, userID); err != nil {
		return 0, fmt.Errorf("secure the account: %w", err)
	}
	if err := tellUnlinked(ctx, q)(q.UnlinkTelegram(ctx, userID)); err != nil {
		return 0, err
	}
	return families, startOver(ctx, q, userID, t)
}

// createPhoneAccount makes the account of a new number: its profile and
// preferences, no e-mail, no password and no consent yet. proven: the number
// was proven by SMS.
func createPhoneAccount(ctx context.Context, q *store.Queries, phone string, proven bool, language i18n.Lang) (session.User, error) {
	user := session.User{ID: platform.NewID(), Phone: &phone}
	if err := q.CreatePhoneUser(ctx, store.CreatePhoneUserParams{ID: user.ID, Phone: phone, Proven: proven}); err != nil {
		return session.User{}, fmt.Errorf("create the user: %w", err)
	}
	if err := q.CreateUserProfile(ctx, store.CreateUserProfileParams{ID: platform.NewID(), UserID: user.ID}); err != nil {
		return session.User{}, fmt.Errorf("create the profile: %w", err)
	}
	if err := q.CreateUserPreferences(ctx, store.CreateUserPreferencesParams{ID: platform.NewID(), UserID: user.ID, Language: string(storedLang(language))}); err != nil {
		return session.User{}, fmt.Errorf("create the preferences: %w", err)
	}
	return user, nil
}

// VerifyLink links phone to the user's account with the code sent to it,
// replacing the account's earlier number. A number another account has is
// refused (PHONE_IN_USE) without saying which account, and only after the
// right code: asking for a code never tells whether a number is taken. That
// goes for an account whose number was never proven too: whoever holds the
// number signs in to that account by SMS, which secures it for them.
// sessionID is the caller's session: one that ended since the gate let the
// request in links nothing, and one that has proven no way to sign in lately
// changes none (requireProof). An added or replaced number is told
// by mail.
func (s *Service) VerifyLink(ctx context.Context, userID, sessionID, phone, code string, c Client) (string, error) {
	if !s.SMSAvailable(ctx) {
		return "", apierr.New(apierr.FeatureDisabled)
	}
	hits, err := s.takeVerifyTry(ctx, c)
	if err != nil {
		return "", err
	}
	var (
		outcome   codeOutcome
		triesLeft int
		taken     bool
	)
	defer func() {
		if !outcome.wrongTry() {
			s.giveBack(ctx, hits)
		}
	}()
	// A session-protocol transaction: bounded lock waits, and a store too
	// busy (a lock timeout, a deadlock) is SESSION_BUSY, not an internal
	// error. The caller's session family is locked first, then the
	// account's row, then its link code, in the order an account deletion
	// takes them (docs/architecture/sessions.md).
	err = s.sessions.InTransaction(ctx, func(tx pgx.Tx, _ time.Time) error {
		q := store.New(tx)
		if _, err := holdCaller(ctx, tx, sessionID, userID); err != nil {
			return err
		}
		if _, err := q.LockPhoneLinkUser(ctx, userID); errors.Is(err, pgx.ErrNoRows) {
			return apierr.New(apierr.Unauthorized) // the account was deleted meanwhile
		} else if err != nil {
			return fmt.Errorf("lock the user: %w", err)
		}
		methods, err := methodsOf(ctx, q, Session{ID: sessionID, UserID: userID})
		if err != nil {
			return err
		}
		if methods.proofNeeded() {
			return apierr.New(apierr.MethodProofRequired) // the code is not looked at, and still works
		}
		row, err := q.LockLinkCode(ctx, userID)
		if errors.Is(err, pgx.ErrNoRows) {
			outcome = codeExpired
			return nil
		} else if err != nil {
			return fmt.Errorf("look up the code: %w", err)
		}
		if row.Phone != phone {
			// The code was sent to another number: no code for this one
			// (and the try is not counted against the other number's).
			outcome = codeExpired
			return nil
		}
		outcome, triesLeft, err = s.tryCode(ctx, q, row.ID, row.CodeHash, row.Attempts, row.Expired, purposeLink, phone, userID, code)
		if err != nil || outcome != codeRight {
			return err
		}
		if taken, err = q.PhoneTakenByOther(ctx, store.PhoneTakenByOtherParams{Phone: phone, UserID: userID}); err != nil || taken {
			return err // taken: the code stays used up
		}
		// A linked Telegram account stands on the number it was linked with.
		gone, err := q.UnlinkTelegramOfOtherPhone(ctx, store.UnlinkTelegramOfOtherPhoneParams{UserID: userID, Phone: phone})
		if err := tellUnlinked(ctx, q)(gone, err); err != nil {
			return err
		}
		if err := q.SetUserPhone(ctx, store.SetUserPhoneParams{Phone: phone, ID: userID}); err != nil {
			return fmt.Errorf("link the number: %w", err)
		}
		masked := platform.MaskPhone(phone)
		change := accountChange{Kind: mailPhoneChanged, Detail: &masked, TelegramUnlinked: len(gone) > 0}
		if methods.phone == nil { // none before, or one nobody had proven
			change.Kind = mailPhoneAdded
		}
		return s.tellByMail(ctx, tx, userID, change)
	})
	if isUniqueViolation(err, "User_phone_key") {
		// Another account took the number between the check and the
		// update (two links at once).
		return "", apierr.New(apierr.PhoneInUse)
	}
	if err != nil {
		return "", err
	}
	if outcome != codeRight {
		return "", outcome.err(triesLeft)
	}
	if taken {
		return "", apierr.New(apierr.PhoneInUse)
	}
	s.log.InfoContext(ctx, "phone linked", "userId", userID, "phone", platform.MaskPhone(phone))
	return phone, nil
}

func isUniqueViolation(err error, constraint string) bool {
	var pg *pgconn.PgError
	return errors.As(err, &pg) && pg.Code == "23505" && pg.ConstraintName == constraint
}
