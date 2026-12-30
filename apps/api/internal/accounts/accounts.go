// Package accounts is registration, sign-in and the signed-in user: the
// account side of auth, on top of the session protocol and the rate limiter.
package accounts

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/netip"
	"strings"
	"sync"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/apierr"
	"lookly/internal/auth"
	"lookly/internal/i18n"
	"lookly/internal/legal"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
	"lookly/internal/store"
	"lookly/internal/telegram"
)

// The limits (docs/plan/B2.md). Sign-in counts failed attempts: an attempt
// is counted before the password is checked and given back when it succeeds.
// Registration counts every attempt with a valid request, successful or not.
var (
	LoginPerAccount    = ratelimit.Rule{Name: "login:account", Limit: 10, Window: 15 * time.Minute}
	LoginPerAddress    = ratelimit.Rule{Name: "login:address", Limit: 50, Window: 15 * time.Minute}
	RegisterPerAddress = ratelimit.Rule{Name: "register:address", Limit: 10, Window: time.Hour}
	// RegisterShared applies when the client's address is not known (no
	// trusted proxy): one bucket for everybody, as the Next.js API had.
	RegisterShared = ratelimit.Rule{Name: "register:shared", Limit: 100, Window: time.Hour}
)

// Messages of the account operations (the Next.js API's Uzbek).
var (
	// MsgInvalidCredentials answers a wrong email and a wrong password alike.
	MsgInvalidCredentials = i18n.T("Email yoki parol noto‘g‘ri", "Incorrect email or password", "Неверный email или пароль")
	msgEmailTaken         = i18n.T("Bu email allaqachon ro‘yxatdan o‘tgan", "This email is already registered", "Этот email уже зарегистрирован")
	// MsgUserNotFound answers for an account that is gone.
	MsgUserNotFound = i18n.T("Foydalanuvchi topilmadi", "User not found", "Пользователь не найден")
	// MsgPasswordTooLong: bcrypt reads 72 bytes; a longer password would be
	// cut silently, so it is refused when it is set.
	MsgPasswordTooLong = i18n.T("Parol juda uzun. Qisqaroq parol tanlang: lotin harflarida ko‘pi bilan 72 ta, kirill harflarida 36 ta belgi.",
		"The password is too long. Choose a shorter one: at most 72 Latin or 36 Cyrillic characters.",
		"Пароль слишком длинный. Выберите пароль короче: не более 72 латинских или 36 кириллических символов.")
)

// Hasher hashes and verifies passwords (auth.Bcrypt on the server).
type Hasher interface {
	Hash(plain string) (string, error)
	Verify(plain, hash string) bool
	NeedsRehash(hash string) bool
	// Decoys returns hashes of a password nobody knows, one of the current
	// cost and one of the cost the old server's hashes have.
	Decoys() (current, legacy string, err error)
}

// Queue takes the account operations' background work (the job queue).
type Queue interface {
	// ResetMail queues the making and sending of a password reset link for
	// the user; userID is "" when the address has no account (the job then
	// does nothing: the request costs the same either way).
	ResetMail(ctx context.Context, userID string) error
	// RegisterCodeMailTx queues, inside tx, the making and sending of the
	// registration code of the code row codeID (B9) in lang (B10): the job
	// exists if and only if tx commits.
	RegisterCodeMailTx(ctx context.Context, tx pgx.Tx, codeID string, lang i18n.Lang) error
	// ResetCodeMail queues the making and sending of a password reset code
	// for the user; userID is "" when the address has no account (the job
	// then does nothing).
	ResetCodeMail(ctx context.Context, userID string) error
	// SignInCodeMailTx queues, inside tx, the making and sending of the
	// code of a sign-in or link code row (AU), as RegisterCodeMailTx.
	SignInCodeMailTx(ctx context.Context, tx pgx.Tx, codeID string, lang i18n.Lang) error
	// ProofCodeMailTx queues, inside tx, the making and sending of the
	// e-mailed code of a proof's row (AP), as RegisterCodeMailTx.
	ProofCodeMailTx(ctx context.Context, tx pgx.Tx, proofID string, lang i18n.Lang) error
	// AccountMailTx queues, inside tx, the sending of a mail about a changed
	// way to sign in (AP): the job exists if and only if tx commits.
	AccountMailTx(ctx context.Context, tx pgx.Tx, mailID string) error
	// PurgeImagesTx queues, inside tx, the removal of everything stored for
	// the user: the job exists if and only if tx commits.
	PurgeImagesTx(ctx context.Context, tx pgx.Tx, userID string) error
}

// Config is what the account service is built from.
type Config struct {
	Pool     *pgxpool.Pool
	Sessions *session.Service
	Limiter  *ratelimit.Limiter
	Consent  *legal.Service
	Hasher   Hasher
	Log      *slog.Logger
	Queue    Queue
	// MailEnabled: e-mail can be sent. Without it a password reset cannot
	// be asked for.
	MailEnabled bool
	// SMS sends the phone sign-in codes (B9); nil when the server has no
	// provider, and phone sign-in is then unavailable.
	SMS SMSSender
	// SMSPerDay is how many codes the whole server sends by SMS in a
	// Tashkent day (config.SMS.PerDay); none are sent at zero.
	SMSPerDay int
	// CodeSecret is the server's signing secret: the key of the codes'
	// hashes is derived from it, and that of the Telegram bot's codes.
	CodeSecret []byte
}

// Service is the account use cases.
type Service struct {
	pool        *pgxpool.Pool
	sessions    *session.Service
	limiter     *ratelimit.Limiter
	consent     *legal.Service
	hasher      Hasher
	log         *slog.Logger
	queue       Queue
	mailEnabled bool
	sms         SMSSender
	smsDay      ratelimit.Rule
	codeKey     []byte
	telegramKey telegram.SignInKey

	decoyOnce                 sync.Once
	decoyCurrent, decoyLegacy string
}

// New returns a Service. It starts hashing the decoy passwords in the
// background, so that the server does not wait for them to start and the
// first sign-in rarely does.
func New(c Config) *Service {
	s := &Service{
		pool: c.Pool, sessions: c.Sessions, limiter: c.Limiter, consent: c.Consent, hasher: c.Hasher, log: c.Log,
		queue: c.Queue, mailEnabled: c.MailEnabled, sms: c.SMS, codeKey: codeKeyFrom(c.CodeSecret),
		smsDay:      ratelimit.Rule{Name: "sms:server:day", Limit: c.SMSPerDay},
		telegramKey: telegram.NewSignInKey(c.CodeSecret),
	}
	go s.decoys() // short and bounded: two hashes, then it ends
	return s
}

// decoys are the hashes a failed sign-in is also compared with. Every failed
// attempt costs one comparison at the current cost and one at the legacy
// cost: the account's own hash is one of the two, a decoy the other, and
// for an unknown email both are decoys. So the time an answer takes says
// neither whether the email is registered nor how old its hash is.
func (s *Service) decoys() (current, legacy string) {
	s.decoyOnce.Do(func() {
		var err error
		s.decoyCurrent, s.decoyLegacy, err = s.hasher.Decoys()
		if err != nil {
			// A random password always hashes; if it ever does not, failed
			// sign-ins are not equally slow.
			s.log.Error("the decoy passwords could not be hashed", "err", err.Error())
		}
	})
	return s.decoyCurrent, s.decoyLegacy
}

// Client is what is known about who is asking.
type Client struct {
	Type       session.ClientType
	UserAgent  string
	DeviceName string
	// Addr is the client's address when it can be trusted (HasAddr).
	Addr    netip.Addr
	HasAddr bool
}

// address is the client's address as a code's row records it, nil when it
// is not known.
func (c Client) address() *string {
	if !c.HasAddr {
		return nil
	}
	a := c.Addr.String()
	return &a
}

// perClient is the bucket of the caller: its address when that is known,
// the shared bucket otherwise.
func perClient(c Client, perAddress, shared ratelimit.Rule) ratelimit.Hit {
	if c.HasAddr {
		return perAddress.For(ratelimit.AddressSubject(c.Addr))
	}
	return shared.For("all")
}

func (s *Service) take(ctx context.Context, hits ...ratelimit.Hit) error {
	decision, err := s.limiter.Take(ctx, hits...)
	if err != nil {
		return err
	}
	if !decision.Allowed {
		return apierr.TooManyAttempts(decision.RetryAfter)
	}
	return nil
}

// normalizeEmail is how an email is stored and looked up.
func normalizeEmail(email string) string { return strings.ToLower(strings.TrimSpace(email)) }

// RegisterInput is a validated registration request.
type RegisterInput struct {
	Email        string
	Password     string
	Name         *string
	LegalVersion string    // the accepted version (the current one: validated by the caller)
	Consent      legal.Box // what the consent box said
	// BirthDate is the birth date (of someone old enough: validated by the
	// caller), at midnight UTC. Personal data: never logged.
	BirthDate time.Time
	// Consents are the AI consents given with the registration, if any.
	Consents legal.Given
	// EmailCodeRequired: the e-mail code is on (the owner's switch and the
	// server's mail, decided by the caller); EmailCode is the code the
	// request carries (six digits, validated by the caller), nil for none.
	// While the code is off it is ignored.
	EmailCodeRequired bool
	EmailCode         *string
	// Language is the one the user chose in the app (B10).
	Language i18n.Lang
}

// Register creates an account (user, profile, preferences and the consent,
// in one transaction) and signs it in.
// errEmailTaken: registration found the address taken before judging its
// e-mail code.
var errEmailTaken = errors.New("accounts: the address has an account")

func (s *Service) Register(ctx context.Context, in RegisterInput, c Client) (session.User, session.Issued, error) {
	// Before anything is counted or looked up: this is a rule about the
	// request, like the ones the body was already checked against.
	if len(in.Password) > auth.MaxPasswordBytes {
		return session.User{}, session.Issued{}, passwordTooLong()
	}
	if in.EmailCodeRequired && in.EmailCode == nil {
		return session.User{}, session.Issued{}, apierr.Validation(MsgEmailCodeMissing, apierr.Detail{Path: "emailCode", Message: MsgEmailCodeMissing})
	}
	if err := s.take(ctx, perClient(c, RegisterPerAddress, RegisterShared)); err != nil {
		return session.User{}, session.Issued{}, err
	}
	// The code (B9) is checked in the account's transaction: a right code
	// is used up only when the account is made, a wrong try is counted
	// whatever happens next.
	var (
		outcome   codeOutcome
		triesLeft int
	)
	if in.EmailCodeRequired {
		hits, err := s.takeEmailVerifyTry(ctx, c)
		if err != nil {
			return session.User{}, session.Issued{}, err
		}
		defer func() {
			if !outcome.wrongTry() {
				s.giveBack(ctx, hits)
			}
		}()
	}

	// Whether the email is taken is decided by the database alone (the
	// unique index), not by a look-up first: two registrations at once
	// cannot both pass, and a taken email costs the same work as a new one.
	email := normalizeEmail(in.Email)
	hash, err := s.hasher.Hash(in.Password)
	if err != nil {
		return session.User{}, session.Issued{}, fmt.Errorf("hash the password: %w", err)
	}

	user := session.User{ID: platform.NewID(), Email: &email, Name: storable(in.Name)}
	err = pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		outcome = codeRight
		if in.EmailCodeRequired {
			// A taken address is CONFLICT before the code is judged, so it
			// never spends a try: checked once the code's row is locked, so
			// a registration that used the same code and committed
			// meanwhile is seen.
			taken := func() error {
				switch taken, err := q.EmailTaken(ctx, email); {
				case err != nil:
					return fmt.Errorf("look up the address: %w", err)
				case taken:
					return errEmailTaken
				}
				return nil
			}
			var err error
			outcome, triesLeft, err = s.tryEmailCode(ctx, q, emailPurposeRegister, email, "", *in.EmailCode, taken)
			if err != nil || outcome != codeRight {
				return err // a wrong try commits: it stays counted
			}
		}
		if err := q.CreateUser(ctx, store.CreateUserParams{
			ID: user.ID, Email: email, Name: user.Name, PasswordHash: hash, BirthDate: &in.BirthDate, EmailVerified: in.EmailCodeRequired,
		}); err != nil {
			return fmt.Errorf("create the user: %w", err)
		}
		if err := q.CreateUserProfile(ctx, store.CreateUserProfileParams{ID: platform.NewID(), UserID: user.ID}); err != nil {
			return fmt.Errorf("create the profile: %w", err)
		}
		if err := q.CreateUserPreferences(ctx, store.CreateUserPreferencesParams{ID: platform.NewID(), UserID: user.ID, Language: string(storedLang(in.Language))}); err != nil {
			return fmt.Errorf("create the preferences: %w", err)
		}
		if err := q.CreateLegalConsent(ctx, store.CreateLegalConsentParams{
			ID: platform.NewID(), UserID: user.ID, Version: in.LegalVersion,
			AgeConfirmed: in.Consent.AgeConfirmed, GuardianConsent: in.Consent.GuardianConsent,
		}); err != nil {
			return fmt.Errorf("record the consent: %w", err)
		}
		return in.Consents.RecordIn(ctx, q, user.ID, in.LegalVersion)
	})
	if err != nil {
		// The email is taken, whether long ago or by a registration running
		// at the same moment.
		var pg *pgconn.PgError
		if errors.Is(err, errEmailTaken) || (errors.As(err, &pg) && pg.Code == "23505" && pg.ConstraintName == "User_email_key") {
			return session.User{}, session.Issued{}, apierr.With(apierr.Conflict, msgEmailTaken)
		}
		return session.User{}, session.Issued{}, err
	}
	if outcome != codeRight {
		return session.User{}, session.Issued{}, outcome.emailErr(triesLeft)
	}

	// Only while the password is still the account's: the address's owner
	// may have signed in with an e-mailed code between the two (AU,
	// VerifyEmailSignIn), which made the account theirs, without this
	// password.
	issued, err := s.sessions.Start(ctx, user, session.StartOptions{
		ClientType: c.Type, UserAgent: c.UserAgent, DeviceName: c.DeviceName, PasswordHash: &hash,
		Proven: in.EmailCodeRequired, // the code proved the address
	})
	if errors.Is(err, session.ErrPasswordChanged) {
		return session.User{}, session.Issued{}, apierr.With(apierr.Conflict, msgEmailTaken)
	} else if err != nil {
		return session.User{}, session.Issued{}, err
	}
	return user, issued, nil
}

// LoginInput is a validated sign-in request.
type LoginInput struct {
	Email    string
	Password string
}

// Login signs a user in. A wrong email and a wrong password give the same
// answer after the same work.
func (s *Service) Login(ctx context.Context, in LoginInput, c Client) (session.User, session.Issued, error) {
	email := normalizeEmail(in.Email)
	hits := []ratelimit.Hit{LoginPerAccount.For(email)}
	if c.HasAddr {
		hits = append(hits, LoginPerAddress.For(ratelimit.AddressSubject(c.Addr)))
	}
	if err := s.take(ctx, hits...); err != nil {
		return session.User{}, session.Issued{}, err
	}

	q := store.New(s.pool)
	row, err := q.UserByEmail(ctx, email)
	decoyCurrent, decoyLegacy := s.decoys()
	// An account made by an e-mailed code has no password (AU): it is
	// answered as an unknown e-mail, after the same work, and never compared
	// with "".
	if errors.Is(err, pgx.ErrNoRows) || (err == nil && row.PasswordHash == nil) {
		s.hasher.Verify(in.Password, decoyCurrent)
		s.hasher.Verify(in.Password, decoyLegacy)
		return session.User{}, session.Issued{}, apierr.With(apierr.Unauthorized, MsgInvalidCredentials)
	} else if err != nil {
		return session.User{}, session.Issued{}, fmt.Errorf("look up the user: %w", err)
	}
	if !s.hasher.Verify(in.Password, *row.PasswordHash) {
		// The other half of a failure's work (see decoys).
		if s.hasher.NeedsRehash(*row.PasswordHash) {
			s.hasher.Verify(in.Password, decoyCurrent)
		} else {
			s.hasher.Verify(in.Password, decoyLegacy)
		}
		return session.User{}, session.Issued{}, apierr.With(apierr.Unauthorized, MsgInvalidCredentials)
	}

	// A blocked account (B8) is told so, but only after the right password:
	// the e-mail alone reveals nothing. The attempt stays counted.
	if row.BlockedAt != nil {
		return session.User{}, session.Issued{}, apierr.New(apierr.AccountBlocked)
	}

	verified := s.strengthen(ctx, row.ID, in.Password, *row.PasswordHash)

	// The session is made only while the verified hash is still the
	// account's: a password change or reset that committed while it was
	// being checked makes this the old password, answered as a wrong one
	// and counted as one.
	user := session.User{ID: row.ID, Email: row.Email, Phone: row.Phone, Name: row.Name}
	issued, err := s.sessions.Start(ctx, user, session.StartOptions{
		ClientType: c.Type, UserAgent: c.UserAgent, DeviceName: c.DeviceName, PasswordHash: &verified,
	})
	if errors.Is(err, session.ErrPasswordChanged) {
		return session.User{}, session.Issued{}, apierr.With(apierr.Unauthorized, MsgInvalidCredentials)
	}
	// The attempt succeeded (or failed for a reason of ours): it is not
	// counted. Earlier failures stay.
	if err := s.limiter.Refund(ctx, hits...); err != nil {
		s.log.WarnContext(ctx, "sign-in: the attempt could not be given back to the rate limiter", "err", err.Error())
	}
	if err != nil {
		// The account was deleted after its password was checked: the new
		// session has no user to belong to. There is no such account.
		var pg *pgconn.PgError
		if errors.As(err, &pg) && pg.Code == foreignKeyViolation {
			return session.User{}, session.Issued{}, apierr.With(apierr.Unauthorized, MsgInvalidCredentials)
		}
		return session.User{}, session.Issued{}, err
	}
	return user, issued, nil
}

// foreignKeyViolation is PostgreSQL's code for a row that references a row
// that does not exist.
const foreignKeyViolation = "23503"

// strengthen replaces a hash weaker than the current cost by a new hash of
// the password just verified. It never fails the sign-in: the old hash
// keeps working.
//
// It returns the hash that is now the account's as far as this sign-in
// knows: the stronger one when it was stored, else oldHash.
func (s *Service) strengthen(ctx context.Context, userID, password, oldHash string) string {
	if !s.hasher.NeedsRehash(oldHash) {
		return oldHash
	}
	newHash, err := s.hasher.Hash(password)
	if err != nil {
		// A password over 72 bytes, set under the old server, cannot be
		// hashed again: it stays as it is until it is changed. That is
		// expected; anything else is worth a warning.
		if !errors.Is(err, auth.ErrPasswordTooLong) {
			s.log.WarnContext(ctx, "sign-in: the password could not be hashed again", "userId", userID, "err", err.Error())
		}
		return oldHash
	}
	replaced, err := store.New(s.pool).ReplacePasswordHash(ctx, store.ReplacePasswordHashParams{ID: userID, OldHash: oldHash, NewHash: newHash})
	if err != nil {
		s.log.WarnContext(ctx, "sign-in: the stronger password hash could not be stored", "userId", userID, "err", err.Error())
		return oldHash
	}
	if replaced == 0 {
		return oldHash // the password changed meanwhile: Start refuses the sign-in
	}
	return newHash
}

// Me is the signed-in user.
type Me struct {
	ID string
	// Email is nil for an account made by phone sign-in; Phone is nil until
	// a number is linked (B9).
	Email     *string
	Phone     *string
	Name      *string
	CreatedAt time.Time
	// ConsentRequired: the user must pass the consent step before using the
	// app (legal.Standing); Age says whether it asks for the birth date, or
	// cannot be passed.
	ConsentRequired bool
	Age             legal.AgeStatus
}

// Exists reports whether the account is there.
func (s *Service) Exists(ctx context.Context, userID string) (bool, error) {
	_, err := store.New(s.pool).UserByID(ctx, userID)
	switch {
	case err == nil:
		return true, nil
	case errors.Is(err, pgx.ErrNoRows):
		return false, nil
	default:
		return false, fmt.Errorf("look up the user: %w", err)
	}
}

// Blocked reports whether an admin blocked the account (false when there is
// no account).
func (s *Service) Blocked(ctx context.Context, userID string) (bool, error) {
	blocked, err := store.New(s.pool).UserIsBlocked(ctx, userID)
	if err != nil {
		return false, fmt.Errorf("look up the block: %w", err)
	}
	return blocked, nil
}

// Me returns the user of an authenticated request.
func (s *Service) Me(ctx context.Context, userID string) (Me, error) {
	row, err := store.New(s.pool).UserByID(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return Me{}, apierr.With(apierr.NotFound, MsgUserNotFound)
	} else if err != nil {
		return Me{}, fmt.Errorf("load the user: %w", err)
	}
	standing, err := s.consent.Standing(ctx, row.ID)
	if err != nil {
		return Me{}, err
	}
	return Me{ID: row.ID, Email: row.Email, Phone: row.Phone, Name: row.Name, CreatedAt: row.CreatedAt, ConsentRequired: standing.ConsentRequired, Age: standing.Age}, nil
}

// storable is a name as it can be stored: PostgreSQL refuses the NUL
// character in text, so it is removed (as the session protocol removes it
// from the device name). Nothing left: no name.
func storable(name *string) *string {
	if name == nil {
		return nil
	}
	cleaned := platform.StripNUL(*name)
	if cleaned == "" {
		return nil
	}
	return &cleaned
}

func passwordTooLong() *apierr.Error {
	return apierr.Validation(MsgPasswordTooLong, apierr.Detail{Path: "password", Message: MsgPasswordTooLong})
}

// storedLang is a language as a new account stores it: one of the three,
// Uzbek for none.
func storedLang(l i18n.Lang) i18n.Lang {
	if parsed, ok := i18n.Parse(string(l)); ok {
		return parsed
	}
	return i18n.Uzbek
}
