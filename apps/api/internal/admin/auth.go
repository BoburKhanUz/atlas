package admin

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"fmt"
	"log/slog"
	"net/netip"
	"sync"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/store"
)

// The admin session's lifetimes (docs/plan/B8.md, engineering defaults).
const (
	// SignInTTL is how long a sign-in waits for its code after the password.
	SignInTTL = 5 * time.Minute
	// IdleTTL ends a session nobody used for this long.
	IdleTTL = 30 * time.Minute
	// SessionTTL ends every session this long after the sign-in.
	SessionTTL = 12 * time.Hour
	// MaxCodeAttempts wrong codes end a sign-in.
	MaxCodeAttempts = 5
)

// The admin sign-in's rate limits: failures per e-mail and per address in
// 15 minutes (a successful sign-in is given back), and password changes per
// admin.
var (
	SignInPerEmail   = ratelimit.Rule{Name: "admin-login:email", Limit: 5, Window: 15 * time.Minute}
	SignInPerAddress = ratelimit.Rule{Name: "admin-login:address", Limit: 20, Window: 15 * time.Minute}
	PasswordPerAdmin = ratelimit.Rule{Name: "admin-password:admin", Limit: 5, Window: 15 * time.Minute}
)

// Messages of the admin sign-in (the admin API answers in Uzbek).
var (
	MsgInvalidCredentials = i18n.T("E-mail yoki parol noto‘g‘ri", "Incorrect e-mail or password", "Неверный e-mail или пароль")
	MsgWrongCode          = i18n.T("Kod noto‘g‘ri", "The code is incorrect", "Неверный код")
	MsgTooManyCodes       = i18n.T("Juda ko‘p noto‘g‘ri kod. Qaytadan kiring.", "Too many incorrect codes. Please sign in again.", "Слишком много неверных кодов. Войдите заново.")
	MsgSignInExpired      = i18n.T("Seans tugadi, qayta kiring", "The session has ended, please sign in again", "Сеанс завершён, войдите снова")
	MsgWrongPassword      = i18n.T("Joriy parol noto‘g‘ri", "The current password is incorrect", "Текущий пароль указан неверно")
	MsgNewPassword        = i18n.T("Parol kamida 12 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin (72 baytdan oshmasin).",
		"The password must be at least 12 characters long and contain a letter and a digit (at most 72 bytes).",
		"Пароль должен содержать не менее 12 символов, включая букву и цифру (не более 72 байт).")
)

// The audit log's sign-in actions.
const (
	ActionSignedIn        = "admin.signed_in"
	ActionSignInFailed    = "admin.sign_in_failed"
	ActionSignedOut       = "admin.signed_out"
	ActionTwoFactorSet    = "admin.2fa_set"
	ActionPasswordChanged = "admin.password_changed"
)

// The session's stages: waiting for the code, waiting for the new
// authenticator's first code, signed in.
const (
	stageCode   = "code"
	stageEnrol  = "enrol"
	stageActive = "active"
)

// Identity is the signed-in admin of a request.
type Identity struct {
	AdminID   string
	Email     string
	Name      string
	Role      Role
	SessionID string
	IP        string
}

// Enrolment is the authenticator an admin adds at the first sign-in.
type Enrolment struct {
	Key string // base32, for typing in
	URI string // otpauth://, for the QR code
}

// Step is what a sign-in needs after the password: a code, or adding the
// authenticator first (Enrolment set).
type Step struct {
	Enrolment *Enrolment
}

// Limiter counts attempts (ratelimit.Limiter).
type Limiter interface {
	Take(ctx context.Context, hits ...ratelimit.Hit) (ratelimit.Decision, error)
	Refund(ctx context.Context, hits ...ratelimit.Hit) error
}

// Auth signs admins in and keeps their sessions.
type Auth struct {
	*Service
	limiter Limiter
	keys    Keys
	log     *slog.Logger

	decoyOnce sync.Once
	decoy     string
}

// AuthConfig is what Auth needs: the accounts, the limiter, the session
// encryption keys the authenticator secrets are sealed under, a log.
type AuthConfig struct {
	Service *Service
	Limiter Limiter
	Keys    Keys
	Log     *slog.Logger
}

// NewAuth is an Auth. It starts hashing the decoy password in the
// background, so the first refused sign-in takes no longer than the others.
func NewAuth(cfg AuthConfig) *Auth {
	a := &Auth{Service: cfg.Service, limiter: cfg.Limiter, keys: cfg.Keys, log: cfg.Log}
	go a.decoyHash() // one hash, then it ends
	return a
}

// newToken is a session's random token and the hash stored for it.
func newToken() (token string, hash []byte) {
	raw := make([]byte, 32)
	rand.Read(raw) // never fails (crypto/rand aborts the program instead)
	token = base64.RawURLEncoding.EncodeToString(raw)
	return token, tokenHash(token)
}

func tokenHash(token string) []byte {
	sum := sha256.Sum256([]byte(token))
	return sum[:]
}

// fallbackDecoy is a bcrypt hash (cost 12) of a random password that was
// thrown away when it was made: the decoy when a fresh one cannot be made.
const fallbackDecoy = "$2a$12$.jtsaS31KgbfiH/KMej9V.x4DIF4QFEKt7LKnYHOkRh2Ea3vuiQQW"

// decoyHash is a hash of nothing anyone knows, checked against when there is
// no admin to check against: a refusal takes as long either way.
func (a *Auth) decoyHash() string {
	a.decoyOnce.Do(func() {
		raw := make([]byte, 24)
		rand.Read(raw)
		hash, err := a.hasher.Hash(base64.RawURLEncoding.EncodeToString(raw))
		if err != nil {
			// A 32-character password always hashes; should it not, a
			// refusal must still cost a comparison, against fallbackDecoy.
			a.log.Error("admin: the decoy password hash could not be made", "err", err.Error())
			hash = fallbackDecoy
		}
		a.decoy = hash
	})
	return a.decoy
}

func (a *Auth) take(ctx context.Context, hits ...ratelimit.Hit) error {
	return take(ctx, a.limiter, hits...)
}

// take counts one attempt against the limits; a limit that is used up
// refuses with RATE_LIMITED and the time left until it lets one pass.
func take(ctx context.Context, limiter Limiter, hits ...ratelimit.Hit) error {
	decision, err := limiter.Take(ctx, hits...)
	if err != nil {
		return err
	}
	if !decision.Allowed {
		return apierr.TooManyAttempts(decision.RetryAfter)
	}
	return nil
}

// signInHits are the limits one sign-in attempt counts against: the
// e-mail's and, when known, the address's. A code counts like a password:
// someone who has the password still gets SignInPerEmail guesses at the
// code per window, not five per sign-in without end.
func signInHits(email string, addr netip.Addr, hasAddr bool) (hits []ratelimit.Hit, ip string) {
	hits = []ratelimit.Hit{SignInPerEmail.For(email)}
	if hasAddr {
		ip = addr.String()
		hits = append(hits, SignInPerAddress.For(ratelimit.AddressSubject(addr)))
	}
	return hits, ip
}

func (a *Auth) refund(ctx context.Context, hits []ratelimit.Hit) {
	if err := a.limiter.Refund(ctx, hits...); err != nil {
		a.log.WarnContext(ctx, "admin sign-in: the attempt could not be given back to the rate limiter", "err", err.Error())
	}
}

// usable: an admin that may sign in (enabled, with a password).
func usable(row store.AdminUser) bool { return row.DisabledAt == nil && row.PasswordHash != nil }

func samePassword(row store.AdminUser, hash string) bool {
	return row.PasswordHash != nil && *row.PasswordHash == hash
}

// SignIn checks an admin's e-mail and password and starts a sign-in that
// waits SignInTTL for the code. The token goes into the admin cookie. A
// wrong password and an unknown, disabled or not yet invited e-mail get the
// same refusal, after the same work. A right password gives its attempt
// back to the limits. Before the authenticator is confirmed, every sign-in
// makes a new secret: the enrolment shown last is the one that works.
func (a *Auth) SignIn(ctx context.Context, rawEmail, password string, addr netip.Addr, hasAddr bool) (Step, string, error) {
	email, _ := NormalEmail(rawEmail)
	hits, ip := signInHits(email, addr, hasAddr)
	if err := a.take(ctx, hits...); err != nil {
		return Step{}, "", err
	}
	now := a.now().UTC()
	refuse := func(e Entry) (Step, string, error) {
		a.auditAlone(ctx, now, e)
		return Step{}, "", apierr.With(apierr.Unauthorized, MsgInvalidCredentials)
	}
	row, err := store.New(a.pool).AdminUserByEmail(ctx, email)
	switch {
	case errors.Is(err, pgx.ErrNoRows) || (err == nil && !usable(row)):
		a.hasher.Verify(password, a.decoyHash())
		failed := Entry{AdminEmail: email, Action: ActionSignInFailed, IP: ip, Details: map[string]any{"reason": "unknown_or_disabled"}}
		if err == nil {
			failed.AdminID = row.ID
		}
		return refuse(failed)
	case err != nil:
		return Step{}, "", fmt.Errorf("look up the admin: %w", err)
	}
	wrongPassword := Entry{AdminID: row.ID, AdminEmail: row.Email, Action: ActionSignInFailed, IP: ip, Details: map[string]any{"reason": "password"}}
	if !a.hasher.Verify(password, *row.PasswordHash) {
		return refuse(wrongPassword)
	}

	step, stage, changed := Step{}, stageCode, false
	token, hash := newToken()
	err = pgx.BeginTxFunc(ctx, a.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		// The password was checked outside the transaction (bcrypt is slow);
		// a change or a disable committed meanwhile wins.
		u, err := q.AdminUserByIDForUpdate(ctx, row.ID)
		if err != nil {
			return fmt.Errorf("lock the admin: %w", err)
		}
		if !usable(u) || !samePassword(u, *row.PasswordHash) {
			changed = true
			return nil
		}
		if u.TotpConfirmedAt == nil {
			secret := newTOTPSecret()
			if err := q.SetAdminPendingTotp(ctx, store.SetAdminPendingTotpParams{ID: u.ID, Secret: sealSecret(secret, u.ID, a.keys)}); err != nil {
				return fmt.Errorf("store the new authenticator: %w", err)
			}
			stage = stageEnrol
			step.Enrolment = &Enrolment{Key: totpKey(secret), URI: totpURI(secret, u.Email)}
		}
		return q.CreateAdminSession(ctx, store.CreateAdminSessionParams{
			ID: platform.NewID(), AdminID: u.ID, TokenHash: hash, Stage: stage,
			Now: now, ExpiresAt: now.Add(SignInTTL), Ip: optional(ip),
		})
	})
	if err != nil {
		return Step{}, "", err
	}
	if changed {
		return refuse(wrongPassword)
	}
	a.refund(ctx, hits)
	return step, token, nil
}

// auditAlone writes an entry in a transaction of its own (a refusal has
// none); a failure to write is logged, never shown as the refusal's cause.
func (a *Auth) auditAlone(ctx context.Context, at time.Time, e Entry) {
	if err := audit(ctx, store.New(a.pool), at, e); err != nil {
		a.log.ErrorContext(ctx, "admin audit: an entry could not be written", "action", e.Action, "err", err.Error())
	}
}

// lockSession finds the session of a token and locks its admin, then the
// session (the lock order in queries/admin.sql). found is false when no
// session has the token.
func lockSession(ctx context.Context, q *store.Queries, token string) (s store.AdminSession, u store.AdminUser, found bool, err error) {
	row, err := q.AdminSessionByToken(ctx, tokenHash(token))
	if errors.Is(err, pgx.ErrNoRows) {
		return s, u, false, nil
	}
	if err != nil {
		return s, u, false, fmt.Errorf("find the admin session: %w", err)
	}
	if u, err = q.AdminUserByIDForUpdate(ctx, row.AdminSession.AdminId); err != nil {
		return s, u, false, fmt.Errorf("lock the admin: %w", err)
	}
	if s, err = q.AdminSessionByIDForUpdate(ctx, row.AdminSession.ID); err != nil {
		return s, u, false, fmt.Errorf("lock the admin session: %w", err)
	}
	return s, u, true, nil
}

// waiting: a sign-in still waiting for its code, of an admin who may sign in.
func waiting(s store.AdminSession, u store.AdminUser, now time.Time) bool {
	return (s.Stage == stageCode || s.Stage == stageEnrol) && s.RevokedAt == nil && now.Before(s.ExpiresAt) && usable(u) && u.TotpSecret != nil
}

// errSecretSealed: an authenticator secret that opens with none of the
// session keys (the key it was sealed under was retired before the admin
// signed in again; docs/architecture/sessions.md). Not the admin's fault and
// not a wrong code: an internal error, logged, until `lookly admin reset`.
func errSecretSealed(adminID string) error {
	return fmt.Errorf("admin %s: the authenticator secret does not open with the session keys; run lookly admin reset", adminID)
}

// ConfirmCode finishes a sign-in with the authenticator's code (at the first
// sign-in, the new authenticator's first code confirms it). The sign-in's
// token is replaced by a new session's token, so a token seen before the
// code is worth nothing after it. A wrong code is a validation error; the
// MaxCodeAttempts-th ends the sign-in. Every code counts against the
// sign-in limits like a password does, and a right one is given back. addr
// is the code request's address: the session's and the audit log's.
func (a *Auth) ConfirmCode(ctx context.Context, token, code string, addr netip.Addr, hasAddr bool) (Identity, string, error) {
	expired := apierr.With(apierr.Unauthorized, MsgSignInExpired)
	if token == "" {
		return Identity{}, "", expired
	}
	pending, err := store.New(a.pool).AdminSessionByToken(ctx, tokenHash(token))
	if errors.Is(err, pgx.ErrNoRows) {
		return Identity{}, "", expired
	}
	if err != nil {
		return Identity{}, "", fmt.Errorf("find the sign-in: %w", err)
	}
	// A sign-in that is already over is refused before the limits: a second
	// click or a code just too late costs no attempt. Checked again under
	// the lock.
	if !waiting(pending.AdminSession, pending.AdminUser, a.now().UTC()) {
		return Identity{}, "", expired
	}
	hits, ip := signInHits(pending.AdminUser.Email, addr, hasAddr)
	if err := a.take(ctx, hits...); err != nil {
		return Identity{}, "", err
	}

	now := a.now().UTC()
	var (
		id      Identity
		newTok  string
		refusal error
	)
	err = pgx.BeginTxFunc(ctx, a.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		s, u, found, err := lockSession(ctx, q, token)
		if err != nil {
			return err
		}
		if !found || !waiting(s, u, now) {
			refusal = expired
			return nil
		}
		secret, stale, ok := openSecret(u.TotpSecret, u.ID, a.keys)
		if !ok {
			return errSecretSealed(u.ID)
		}
		lastStep := u.TotpLastStep
		if s.Stage == stageEnrol {
			lastStep = nil
		}
		step, match := checkTOTP(secret, code, now, lastStep)
		if match {
			var n int64
			if s.Stage == stageEnrol {
				n, err = q.ConfirmAdminTotp(ctx, store.ConfirmAdminTotpParams{ID: u.ID, Now: &now, Step: &step})
			} else {
				n, err = q.UseAdminTotpStep(ctx, store.UseAdminTotpStepParams{ID: u.ID, Step: &step})
			}
			if err != nil {
				return fmt.Errorf("use the code: %w", err)
			}
			match = n == 1 // the admin row is locked: n is 0 only for a used step
		}
		if !match {
			attempts, err := q.CountAdminSessionCode(ctx, s.ID)
			if err != nil {
				return fmt.Errorf("count the code: %w", err)
			}
			if attempts >= MaxCodeAttempts {
				if err := q.RevokeAdminSession(ctx, store.RevokeAdminSessionParams{ID: s.ID, Now: &now}); err != nil {
					return fmt.Errorf("end the sign-in: %w", err)
				}
				if err := audit(ctx, q, now, Entry{AdminID: u.ID, AdminEmail: u.Email, Action: ActionSignInFailed, IP: ip, Details: map[string]any{"reason": "codes"}}); err != nil {
					return err
				}
				refusal = apierr.With(apierr.Unauthorized, MsgTooManyCodes)
				return nil
			}
			refusal = apierr.Validation(MsgWrongCode, apierr.Detail{Path: "code", Message: MsgWrongCode})
			return nil
		}

		if stale {
			if err := q.ResealAdminTotp(ctx, store.ResealAdminTotpParams{ID: u.ID, Secret: sealSecret(secret, u.ID, a.keys)}); err != nil {
				return fmt.Errorf("reseal the authenticator: %w", err)
			}
		}
		if err := q.RevokeAdminSession(ctx, store.RevokeAdminSessionParams{ID: s.ID, Now: &now}); err != nil {
			return fmt.Errorf("end the sign-in: %w", err)
		}
		var hash []byte
		newTok, hash = newToken()
		sessionID := platform.NewID()
		if err := q.CreateAdminSession(ctx, store.CreateAdminSessionParams{
			ID: sessionID, AdminID: u.ID, TokenHash: hash, Stage: stageActive,
			Now: now, ExpiresAt: now.Add(SessionTTL), Ip: optional(ip),
		}); err != nil {
			return fmt.Errorf("start the session: %w", err)
		}
		if err := q.SetAdminLastLogin(ctx, store.SetAdminLastLoginParams{ID: u.ID, Now: &now}); err != nil {
			return fmt.Errorf("record the sign-in: %w", err)
		}
		if s.Stage == stageEnrol {
			if err := audit(ctx, q, now, Entry{AdminID: u.ID, AdminEmail: u.Email, Action: ActionTwoFactorSet, TargetType: "admin", TargetID: u.ID, TargetLabel: u.Email, IP: ip}); err != nil {
				return err
			}
		}
		if err := audit(ctx, q, now, Entry{AdminID: u.ID, AdminEmail: u.Email, Action: ActionSignedIn, IP: ip}); err != nil {
			return err
		}
		id = Identity{AdminID: u.ID, Email: u.Email, Name: u.Name, Role: Role(u.Role), SessionID: sessionID, IP: ip}
		return nil
	})
	if err != nil {
		return Identity{}, "", err
	}
	if refusal != nil {
		return Identity{}, "", refusal
	}
	a.refund(ctx, hits)
	return id, newTok, nil
}

func deref(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}

// live: a signed-in session that has not ended, within SessionTTL of the
// sign-in and IdleTTL of its last use, of an enabled admin with a confirmed
// authenticator.
func live(s store.AdminSession, u store.AdminUser, now time.Time) bool {
	return s.Stage == stageActive && s.RevokedAt == nil && now.Before(s.ExpiresAt) && now.Before(s.LastSeenAt.Add(IdleTTL)) &&
		usable(u) && u.TotpConfirmedAt != nil
}

// Authenticate finds the signed-in admin of a session token (live). A found
// session's last use moves to now. ok is false for "nobody"; err is a
// failure to find out.
func (a *Auth) Authenticate(ctx context.Context, token string) (Identity, bool, error) {
	if token == "" {
		return Identity{}, false, nil
	}
	now := a.now().UTC()
	q := store.New(a.pool)
	row, err := q.AdminSessionByToken(ctx, tokenHash(token))
	if errors.Is(err, pgx.ErrNoRows) {
		return Identity{}, false, nil
	}
	if err != nil {
		return Identity{}, false, fmt.Errorf("find the admin session: %w", err)
	}
	s, u := row.AdminSession, row.AdminUser
	if !live(s, u, now) {
		return Identity{}, false, nil
	}
	if err := q.TouchAdminSession(ctx, store.TouchAdminSessionParams{ID: s.ID, Now: now}); err != nil {
		return Identity{}, false, fmt.Errorf("touch the admin session: %w", err)
	}
	return Identity{AdminID: u.ID, Email: u.Email, Name: u.Name, Role: Role(u.Role), SessionID: s.ID, IP: deref(s.Ip)}, true, nil
}

// SignOut ends the session or sign-in of a token, if there is one. Only the
// end of a live session is a sign-out in the audit log.
func (a *Auth) SignOut(ctx context.Context, token string, ip string) error {
	if token == "" {
		return nil
	}
	now := a.now().UTC()
	return pgx.BeginTxFunc(ctx, a.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		s, u, found, err := lockSession(ctx, q, token)
		if err != nil || !found || s.RevokedAt != nil {
			return err
		}
		if err := q.RevokeAdminSession(ctx, store.RevokeAdminSessionParams{ID: s.ID, Now: &now}); err != nil {
			return fmt.Errorf("end the admin session: %w", err)
		}
		if !live(s, u, now) {
			return nil
		}
		return audit(ctx, q, now, Entry{AdminID: u.ID, AdminEmail: u.Email, Action: ActionSignedOut, IP: ip})
	})
}

// ChangePassword sets a signed-in admin's new password, given the current
// one and a code; the admin's other sessions end, this one stays.
func (a *Auth) ChangePassword(ctx context.Context, who Identity, current, next, code string) error {
	if err := a.take(ctx, PasswordPerAdmin.For(who.AdminID)); err != nil {
		return err
	}
	// bcrypt runs before the transaction, so the admin row is not held
	// locked for it; the transaction then checks the hash did not change.
	before, err := store.New(a.pool).AdminUserByID(ctx, who.AdminID)
	if err != nil {
		return fmt.Errorf("load the admin: %w", err)
	}
	var details []apierr.Detail
	if before.PasswordHash == nil || !a.hasher.Verify(current, *before.PasswordHash) {
		details = append(details, apierr.Detail{Path: "currentPassword", Message: MsgWrongPassword})
	}
	var hash string
	if !AcceptablePassword(next) {
		details = append(details, apierr.Detail{Path: "newPassword", Message: MsgNewPassword})
	} else if hash, err = a.hasher.Hash(next); err != nil {
		return fmt.Errorf("hash the password: %w", err)
	}

	now := a.now().UTC()
	var refusal error
	err = pgx.BeginTxFunc(ctx, a.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		u, err := q.AdminUserByIDForUpdate(ctx, who.AdminID)
		if err != nil {
			return fmt.Errorf("lock the admin: %w", err)
		}
		details := details
		if len(details) == 0 || details[0].Path != "currentPassword" {
			if before.PasswordHash == nil || !samePassword(u, *before.PasswordHash) {
				// Changed by another request since it was checked.
				details = append([]apierr.Detail{{Path: "currentPassword", Message: MsgWrongPassword}}, details...)
			}
		}
		c, err := a.checkCode(u, code, now)
		if err != nil {
			var e *apierr.Error
			if errors.As(err, &e) {
				refusal = e
				return nil
			}
			return err
		}
		if !c.match {
			details = append(details, apierr.Detail{Path: "code", Message: MsgWrongCode})
		}
		if len(details) > 0 {
			refusal = apierr.Validation(details[0].Message, details...)
			return nil
		}
		if err := a.useCode(ctx, q, c); err != nil {
			return err
		}
		if err := q.SetAdminPassword(ctx, store.SetAdminPasswordParams{ID: u.ID, PasswordHash: &hash}); err != nil {
			return fmt.Errorf("store the password: %w", err)
		}
		ended, err := q.RevokeOtherAdminSessions(ctx, store.RevokeOtherAdminSessionsParams{AdminID: u.ID, KeepID: who.SessionID, Now: &now})
		if err != nil {
			return fmt.Errorf("end the other sessions: %w", err)
		}
		return audit(ctx, q, now, Entry{AdminID: u.ID, AdminEmail: u.Email, Action: ActionPasswordChanged, TargetType: "admin", TargetID: u.ID, TargetLabel: u.Email, IP: who.IP, Details: map[string]any{"sessionsEnded": ended}})
	})
	if err != nil {
		return err
	}
	return refusal
}

// codeCheck is an admin's authenticator code checked against the admin's
// row (read under its lock).
type codeCheck struct {
	adminID string
	secret  []byte
	step    int64
	stale   bool // sealed under a decrypt-only key: reseal when used
	match   bool
}

// checkCode checks a code of a signed-in admin against their row. An
// authenticator reset by the server command since the gate let the request
// in is 401: the session is over.
func (a *Auth) checkCode(u store.AdminUser, code string, now time.Time) (codeCheck, error) {
	if u.TotpSecret == nil || u.TotpConfirmedAt == nil {
		return codeCheck{}, apierr.New(apierr.Unauthorized)
	}
	secret, stale, ok := openSecret(u.TotpSecret, u.ID, a.keys)
	if !ok {
		return codeCheck{}, errSecretSealed(u.ID)
	}
	step, match := checkTOTP(secret, code, now, u.TotpLastStep)
	return codeCheck{adminID: u.ID, secret: secret, step: step, stale: stale, match: match}, nil
}

// useCode records a matching code's step, so the code works once, and
// reseals a stale secret under the active key.
func (a *Auth) useCode(ctx context.Context, q *store.Queries, c codeCheck) error {
	if n, err := q.UseAdminTotpStep(ctx, store.UseAdminTotpStepParams{ID: c.adminID, Step: &c.step}); err != nil {
		return fmt.Errorf("use the code: %w", err)
	} else if n != 1 {
		return fmt.Errorf("admin %s: the code's step could not be used under the row lock", c.adminID)
	}
	if c.stale {
		if err := q.ResealAdminTotp(ctx, store.ResealAdminTotpParams{ID: c.adminID, Secret: sealSecret(c.secret, c.adminID, a.keys)}); err != nil {
			return fmt.Errorf("reseal the authenticator: %w", err)
		}
	}
	return nil
}

// UseCodeTx checks a signed-in Super Admin's authenticator code in the caller's
// transaction (an admin's deletion of an account, B8) and, when it matches,
// uses it: the admin's row stays locked until the caller commits, and a
// rolled-back caller leaves the code unused. ok is false for a wrong code
// (or one already used); an authenticator reset meanwhile is 401. The
// locked row must still be an enabled Super Admin's (403): the gate saw
// the session before a demotion or a disabling that committed since.
func (a *Auth) UseCodeTx(ctx context.Context, tx pgx.Tx, adminID, code string) (ok bool, err error) {
	q := store.New(tx)
	u, err := q.AdminUserByIDForUpdate(ctx, adminID)
	if err != nil {
		return false, fmt.Errorf("lock the admin: %w", err)
	}
	if u.Role != string(SuperAdmin) || u.DisabledAt != nil {
		return false, apierr.New(apierr.Forbidden)
	}
	c, err := a.checkCode(u, code, a.now().UTC())
	if err != nil || !c.match {
		return false, err
	}
	return true, a.useCode(ctx, q, c)
}
