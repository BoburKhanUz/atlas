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

	"lookly/internal/i18n"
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

// The code messages' texts (the Uzbek ones are docs/plan/B9-email.md's).
var (
	mailHello           = i18n.T("Salom!", "Hello!", "Здравствуйте!")
	registerCodeSubject = i18n.T("Lookly: tasdiqlash kodi", "Lookly: your confirmation code", "Lookly: код подтверждения")
	registerCodeLine    = i18n.T("Lookly’da ro‘yxatdan o‘tish uchun kodingiz: %s",
		"Your code to sign up for Lookly: %s", "Ваш код для регистрации в Lookly: %s")
	registerCodeNote = i18n.T("Kod 10 daqiqa amal qiladi. Agar siz ro‘yxatdan o‘tmagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring.",
		"The code is valid for 10 minutes. If you did not sign up, please ignore this email.",
		"Код действует 10 минут. Если вы не регистрировались, просто проигнорируйте это письмо.")
	resetCodeSubject = i18n.T("Lookly: parolni tiklash kodi", "Lookly: password reset code", "Lookly: код для сброса пароля")
	resetCodeLine    = i18n.T("Parolingizni tiklash uchun kod: %s", "Your password reset code: %s", "Код для сброса пароля: %s")
	resetCodeNote    = i18n.T("Kod 10 daqiqa amal qiladi. Agar siz so‘ramagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring: parolingiz o‘zgarmaydi.",
		"The code is valid for 10 minutes. If you did not ask for it, please ignore this email: your password will not change.",
		"Код действует 10 минут. Если вы его не запрашивали, проигнорируйте это письмо: ваш пароль не изменится.")
	signInCodeSubject = i18n.T("Lookly: kirish kodi", "Lookly: your sign-in code", "Lookly: код для входа")
	signInCodeLine    = i18n.T("Lookly’ga kirish uchun kodingiz: %s", "Your code to sign in to Lookly: %s", "Ваш код для входа в Lookly: %s")
	signInCodeNote    = i18n.T("Kod 10 daqiqa amal qiladi. Uni hech kimga bermang. Agar siz so‘ramagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring.",
		"The code is valid for 10 minutes. Do not share it with anyone. If you did not ask for it, please ignore this email.",
		"Код действует 10 минут. Никому его не сообщайте. Если вы его не запрашивали, просто проигнорируйте это письмо.")
	linkCodeSubject = i18n.T("Lookly: emailni bog‘lash kodi", "Lookly: code to link your email", "Lookly: код для привязки email")
	linkCodeLine    = i18n.T("Bu emailni Lookly hisobiga bog‘lash uchun kod: %s", "Your code to link this email to a Lookly account: %s", "Код для привязки этого email к аккаунту Lookly: %s")
	linkCodeNote    = i18n.T("Kod 10 daqiqa amal qiladi. Uni hech kimga bermang. Agar siz so‘ramagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring: email bog‘lanmaydi.",
		"The code is valid for 10 minutes. Do not share it with anyone. If you did not ask for it, please ignore this email: your address will not be linked.",
		"Код действует 10 минут. Никому его не сообщайте. Если вы его не запрашивали, проигнорируйте это письмо: ваш email не будет привязан.")
)

// RegisterCodeEmail is the registration code's message in lang
// (docs/plan/B9-email.md, B10). It names no one: only the code is personal.
func RegisterCodeEmail(to, code string, lang i18n.Lang) mail.Message {
	return codeMessage(to, registerCodeSubject.In(lang), []string{
		mailHello.In(lang), registerCodeLine.Format(code).In(lang), registerCodeNote.In(lang),
	})
}

// ResetCodeEmail is the password reset code's message (as above).
func ResetCodeEmail(to, code string, lang i18n.Lang) mail.Message {
	return codeMessage(to, resetCodeSubject.In(lang), []string{
		mailHello.In(lang), resetCodeLine.Format(code).In(lang), resetCodeNote.In(lang),
	})
}

// SignInCodeEmail is the message of a sign-in code (AU, as above).
func SignInCodeEmail(to, code string, lang i18n.Lang) mail.Message {
	return codeMessage(to, signInCodeSubject.In(lang), []string{
		mailHello.In(lang), signInCodeLine.Format(code).In(lang), signInCodeNote.In(lang),
	})
}

// LinkCodeEmail is the message of a code that links the address to an
// account (AU, as above).
func LinkCodeEmail(to, code string, lang i18n.Lang) mail.Message {
	return codeMessage(to, linkCodeSubject.In(lang), []string{
		mailHello.In(lang), linkCodeLine.Format(code).In(lang), linkCodeNote.In(lang),
	})
}

// CodeMailer makes e-mail codes and mails them: the worker's side of a
// request for a registration, password reset, sign-in or link code. It stores only the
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
// stores its hash (replacing the earlier code) and mails it in lang, the
// language of the request (Uzbek for a job queued without one). It does
// nothing for a row that is gone, an address that has an account by now,
// or a request that waited too long. An error means the code it made does
// not work and was not sent: the job is tried again.
func (m *CodeMailer) SendRegisterCode(ctx context.Context, codeID string, lang i18n.Lang, requestedAt time.Time) error {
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
	if err := m.sender.Send(ctx, RegisterCodeEmail(email, code, lang)); err != nil {
		m.unsent(ctx, "registration code", codeID, hash)
		return fmt.Errorf("send registration code %s: %w", codeID, mail.HideRecipient(err, email))
	}
	m.log.InfoContext(ctx, "registration code sent", "codeId", codeID)
	return nil
}

// SendSignInCode makes a code for the sign-in or link code row codeID (AU),
// stores its hash and mails it in lang, as SendRegisterCode. Whether the
// address has an account is not looked at: a sign-in code works either way,
// and a link code tells only once it is used. A row that asks for another
// address by now gets nothing: its newer request has its own job.
func (m *CodeMailer) SendSignInCode(ctx context.Context, codeID string, lang i18n.Lang, requestedAt time.Time) error {
	if codeID == "" || m.stale(ctx, "sign-in code", requestedAt) {
		return nil
	}
	q := store.New(m.pool)
	row, err := q.SignInEmailCode(ctx, codeID)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil // removed since the request: used, cleaned up, or its account went
	} else if err != nil {
		return fmt.Errorf("load sign-in code %s: %w", codeID, err)
	}
	userID, message := "", SignInCodeEmail
	if row.Purpose == emailPurposeLink {
		message = LinkCodeEmail
	}
	if row.UserId != nil {
		userID = *row.UserId
	}
	code, err := newCode()
	if err != nil {
		return err
	}
	hash := hashCode(m.codeKey, emailHashPurpose(row.Purpose), row.Email, userID, code)
	stored, err := q.PutSignInEmailCode(ctx, store.PutSignInEmailCodeParams{ID: codeID, Email: row.Email, CodeHash: hash, TtlSeconds: EmailCodeTTL.Seconds()})
	if err != nil {
		return fmt.Errorf("store sign-in code %s: %w", codeID, err)
	}
	if stored == 0 {
		return nil
	}
	if err := m.sender.Send(ctx, message(row.Email, code, lang)); err != nil {
		m.unsent(ctx, "sign-in code", codeID, hash)
		return fmt.Errorf("send sign-in code %s: %w", codeID, mail.HideRecipient(err, row.Email))
	}
	m.log.InfoContext(ctx, "sign-in code sent", "codeId", codeID, "purpose", row.Purpose)
	return nil
}

// SendResetCode makes a password reset code for the user, stores its hash
// (replacing the user's earlier code) and mails it in the user's language.
// It does nothing for no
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
	lang, err := userLang(ctx, q, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil // deleted between the two statements
	} else if err != nil {
		return err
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
	if err := m.sender.Send(ctx, ResetCodeEmail(*user.Email, code, lang)); err != nil {
		m.unsent(ctx, "password reset code", codeID, hash)
		return fmt.Errorf("send the reset code of user %s: %w", userID, mail.HideRecipient(err, *user.Email))
	}
	m.log.InfoContext(ctx, "password reset code sent", "userId", userID)
	return nil
}

// userLang is the user's stored language (B10), Uzbek for a value the
// server does not speak. pgx.ErrNoRows: the account is gone.
func userLang(ctx context.Context, q *store.Queries, userID string) (i18n.Lang, error) {
	stored, err := q.UserLanguage(ctx, userID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return "", err
		}
		return "", fmt.Errorf("load the language of user %s: %w", userID, err)
	}
	return storedLang(i18n.Lang(stored)), nil
}
