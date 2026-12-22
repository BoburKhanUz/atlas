package accounts

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/mail"
	"lookly/internal/platform"
	"lookly/internal/store"
)

// EmailCodeRequestMaxAge: a request for a code that waited longer than
// this in the queue is dropped. A code works no longer than that: the user
// has asked again by then, or gone.
const EmailCodeRequestMaxAge = EmailCodeTTL

// codeMessage is a code's message: the paragraphs as text, and as HTML
// for the HTML part every message carries (the same words).
func codeMessage(to, subject string, paragraphs []string) mail.Message {
	html := make([]string, len(paragraphs))
	for i, p := range paragraphs {
		html[i] = "<p>" + htmlEscaper.Replace(p) + "</p>"
	}
	return mail.Message{To: to, Subject: subject, Text: strings.Join(paragraphs, "\n\n"), HTML: strings.Join(html, "\n")}
}

// RegisterCodeEmail is the registration code's message (Uzbek,
// docs/plan/B9-email.md). It names no one: only the code is personal.
func RegisterCodeEmail(to, code string) mail.Message {
	return codeMessage(to, "Lookly: tasdiqlash kodi", []string{
		"Salom!",
		"Lookly’da ro‘yxatdan o‘tish uchun kodingiz: " + code,
		"Kod 10 daqiqa amal qiladi. Agar siz ro‘yxatdan o‘tmagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring.",
	})
}

// ResetCodeEmail is the password reset code's message (as above).
func ResetCodeEmail(to, code string) mail.Message {
	return codeMessage(to, "Lookly: parolni tiklash kodi", []string{
		"Salom!",
		"Parolingizni tiklash uchun kod: " + code,
		"Kod 10 daqiqa amal qiladi. Agar siz so‘ramagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring: parolingiz o‘zgarmaydi.",
	})
}

// CodeMailer makes e-mail codes and mails them: the worker's side of a
// request for a registration or password reset code. It stores only the
// code's keyed hash, and never logs the code or the address.
type CodeMailer struct {
	pool    *pgxpool.Pool
	sender  mail.Sender
	codeKey []byte
	log     *slog.Logger
}

// NewCodeMailer returns a CodeMailer whose codes are hashed with the key
// derived from secret (the server's signing secret, as the API's).
func NewCodeMailer(pool *pgxpool.Pool, sender mail.Sender, secret []byte, log *slog.Logger) *CodeMailer {
	return &CodeMailer{pool: pool, sender: sender, codeKey: codeKeyFrom(secret), log: log}
}

// stale reports (and logs) a request that waited too long.
func (m *CodeMailer) stale(ctx context.Context, kind string, requestedAt time.Time) bool {
	age := time.Since(requestedAt)
	if age <= EmailCodeRequestMaxAge {
		return false
	}
	m.log.WarnContext(ctx, kind+" request dropped: it waited too long", "age", age.Round(time.Second).String())
	return true
}

// unsent ends a code whose mail did not leave (unless a newer code
// replaced it meanwhile). The job's own context may be why the send
// failed.
func (m *CodeMailer) unsent(ctx context.Context, kind, codeID, hash string) {
	cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
	defer cancel()
	if err := store.New(m.pool).ClearUnsentEmailCode(cleanup, store.ClearUnsentEmailCodeParams{ID: codeID, CodeHash: hash}); err != nil {
		m.log.ErrorContext(ctx, "an unsent "+kind+" could not be ended", "codeId", codeID, "err", err.Error())
	}
}

// SendRegisterCode makes a code for the registration code row codeID,
// stores its hash (replacing the earlier code) and mails it. It does
// nothing for a row that is gone, an address that has an account by now,
// or a request that waited too long. An error means the code it made does
// not work and was not sent: the job is tried again.
func (m *CodeMailer) SendRegisterCode(ctx context.Context, codeID string, requestedAt time.Time) error {
	if codeID == "" || m.stale(ctx, "registration code", requestedAt) {
		return nil
	}
	q := store.New(m.pool)
	email, err := q.RegisterCodeEmail(ctx, codeID)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil // removed by the cleanup since the request
	} else if err != nil {
		return fmt.Errorf("load registration code %s: %w", codeID, err)
	}
	taken, err := q.EmailTaken(ctx, email)
	if err != nil {
		return fmt.Errorf("look up the address of registration code %s: %w", codeID, err)
	}
	if taken {
		// Registered since the request: a code could not be used.
		m.log.InfoContext(ctx, "registration code not sent: the address has an account now", "codeId", codeID)
		return nil
	}
	code, err := newCode()
	if err != nil {
		return err
	}
	hash := hashCode(m.codeKey, emailHashPurpose(emailPurposeRegister), email, "", code)
	if _, err := q.PutRegisterCode(ctx, store.PutRegisterCodeParams{ID: codeID, CodeHash: hash, TtlSeconds: EmailCodeTTL.Seconds()}); errors.Is(err, pgx.ErrNoRows) {
		return nil
	} else if err != nil {
		return fmt.Errorf("store registration code %s: %w", codeID, err)
	}
	if err := m.sender.Send(ctx, RegisterCodeEmail(email, code)); err != nil {
		m.unsent(ctx, "registration code", codeID, hash)
		return fmt.Errorf("send registration code %s: %w", codeID, mail.HideRecipient(err, email))
	}
	m.log.InfoContext(ctx, "registration code sent", "codeId", codeID)
	return nil
}

// SendResetCode makes a password reset code for the user, stores its hash
// (replacing the user's earlier code) and mails it. It does nothing for no
// user (a request for an address without an account), an account that is
// gone or has no e-mail, and a request that waited too long. An error
// means the code it made does not work and was not sent: the job is tried
// again.
func (m *CodeMailer) SendResetCode(ctx context.Context, userID string, requestedAt time.Time) error {
	if userID == "" {
		return nil
	}
	if m.stale(ctx, "password reset code", requestedAt) {
		return nil
	}
	q := store.New(m.pool)
	user, err := q.UserByID(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil // the account was deleted since the request
	} else if err != nil {
		return fmt.Errorf("load user %s: %w", userID, err)
	}
	if user.Email == nil {
		return nil // never found by the request's look-up
	}
	code, err := newCode()
	if err != nil {
		return err
	}
	hash := hashCode(m.codeKey, emailHashPurpose(emailPurposeReset), *user.Email, userID, code)
	codeID, err := q.PutResetCode(ctx, store.PutResetCodeParams{
		ID: platform.NewID(), Email: *user.Email, UserID: userID, CodeHash: hash, TtlSeconds: EmailCodeTTL.Seconds(),
	})
	var pg *pgconn.PgError
	if errors.As(err, &pg) && pg.Code == foreignKeyViolation {
		return nil // deleted between the two statements
	} else if err != nil {
		return fmt.Errorf("store the reset code of user %s: %w", userID, err)
	}
	if err := m.sender.Send(ctx, ResetCodeEmail(*user.Email, code)); err != nil {
		m.unsent(ctx, "password reset code", codeID, hash)
		return fmt.Errorf("send the reset code of user %s: %w", userID, mail.HideRecipient(err, *user.Email))
	}
	m.log.InfoContext(ctx, "password reset code sent", "userId", userID)
	return nil
}
