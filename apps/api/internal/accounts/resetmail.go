package accounts

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/url"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/auth"
	"lookly/internal/i18n"
	"lookly/internal/mail"
	"lookly/internal/platform"
	"lookly/internal/store"
)

// ResetRequestMaxAge: a request for a link that waited longer than this in
// the queue is dropped. The user has asked again by then, or gone.
const ResetRequestMaxAge = 30 * time.Minute

// ResetLink is the address a reset e-mail points to: the website's reset
// page. For English and Russian it names the page's language (`lang`, read
// by apps/web/src/proxy.ts); an Uzbek link names none, as the page's default
// is Uzbek, and stays the Next.js server's byte for byte.
func ResetLink(origin, token string, lang i18n.Lang) string {
	link := origin + "/reset-password?token=" + url.QueryEscape(token)
	switch lang {
	case i18n.English, i18n.Russian:
		link += "&lang=" + string(lang)
	}
	return link
}

// htmlEscaper writes the five characters as the Next.js server writes them.
var htmlEscaper = strings.NewReplacer("&", "&#38;", "<", "&#60;", ">", "&#62;", `"`, "&#34;", "'", "&#39;")

// The reset message's texts (the Uzbek ones are the Next.js server's).
var (
	resetSubject = i18n.T("Lookly: parolni tiklash", "Lookly: reset your password", "Lookly: сброс пароля")
	resetAsked   = i18n.T("Lookly hisobingiz uchun parolni tiklash so‘raldi. Yangi parol o‘rnatish uchun havolani oching:",
		"A password reset was requested for your Lookly account. Open the link to set a new password:",
		"Для вашего аккаунта Lookly запрошен сброс пароля. Чтобы задать новый пароль, откройте ссылку:")
	resetLinkText = i18n.T("Yangi parol o‘rnatish", "Set a new password", "Задать новый пароль")
	resetLinkLife = i18n.P("Havola %d daqiqa amal qiladi va faqat bir marta ishlaydi. Yangi parol o‘rnatilgach, barcha qurilmalardagi kirishlar yakunlanadi.",
		"The link is valid for %d minute and works only once. Once the new password is set, you will be signed out on every device.",
		"The link is valid for %d minutes and works only once. Once the new password is set, you will be signed out on every device.",
		"Ссылка действует %d минуту и срабатывает только один раз. После установки нового пароля вы выйдете из аккаунта на всех устройствах.",
		"Ссылка действует %d минуты и срабатывает только один раз. После установки нового пароля вы выйдете из аккаунта на всех устройствах.",
		"Ссылка действует %d минут и срабатывает только один раз. После установки нового пароля вы выйдете из аккаунта на всех устройствах.")
	resetNotAsked = i18n.T("Agar buni siz so‘ramagan bo‘lsangiz, xatni e’tiborsiz qoldiring: parolingiz o‘zgarmaydi.",
		"If you did not ask for this, please ignore this email: your password will not change.",
		"Если вы этого не запрашивали, проигнорируйте письмо: ваш пароль не изменится.")
)

// ResetEmail is the reset message in lang (B10); the Uzbek one is the
// Next.js server's byte for byte (apps/web/src/server/password-reset.ts).
// It names no one: only the link is personal.
func ResetEmail(to, link string, lang i18n.Lang) mail.Message {
	lines := []string{
		mailHello.In(lang),
		resetAsked.In(lang),
		link,
		resetLinkLife.N(int(ResetTokenTTL / time.Minute)).In(lang),
		resetNotAsked.In(lang),
		"Lookly",
	}
	html := make([]string, len(lines))
	for i, line := range lines {
		if i == 2 {
			html[i] = `<p><a href="` + htmlEscaper.Replace(link) + `">` + htmlEscaper.Replace(resetLinkText.In(lang)) + `</a></p>`
		} else {
			html[i] = "<p>" + htmlEscaper.Replace(line) + "</p>"
		}
	}
	return mail.Message{To: to, Subject: resetSubject.In(lang), Text: strings.Join(lines, "\n\n"), HTML: strings.Join(html, "\n")}
}

// ResetMailer makes reset links and e-mails them: the worker's side of a
// password reset request.
type ResetMailer struct {
	pool   *pgxpool.Pool
	sender mail.Sender
	origin string // of the links
	log    *slog.Logger
}

// NewResetMailer returns a ResetMailer whose links point to origin.
func NewResetMailer(pool *pgxpool.Pool, sender mail.Sender, origin string, log *slog.Logger) *ResetMailer {
	return &ResetMailer{pool: pool, sender: sender, origin: origin, log: log}
}

// Send makes a link for the user and e-mails it in the user's language;
// once it has left, the
// user's earlier links stop working. It does nothing for no user (a request
// for an address without an account), for an account that is gone, and for
// a request that waited too long. An error means the attempt left nothing
// behind that works and was not sent (earlier links stay as they were): the
// job is tried again.
func (m *ResetMailer) Send(ctx context.Context, userID string, requestedAt time.Time) error {
	if userID == "" {
		return nil
	}
	if age := time.Since(requestedAt); age > ResetRequestMaxAge {
		m.log.WarnContext(ctx, "password reset request dropped: it waited too long", "userId", userID, "age", age.Round(time.Second).String())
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
		// An account without an e-mail (phone sign-in, B9) is never found by
		// the request's look-up; one whose e-mail went meanwhile gets nothing.
		return nil
	}
	lang, err := userLang(ctx, q, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil // deleted between the two statements
	} else if err != nil {
		return err
	}
	token := auth.NewRefreshToken() // 32 random bytes, base64url
	tokenHash := auth.HashToken(token)
	err = q.CreateResetToken(ctx, store.CreateResetTokenParams{
		ID: platform.NewID(), UserID: userID, TokenHash: tokenHash, TtlSeconds: ResetTokenTTL.Seconds(),
	})
	var pg *pgconn.PgError
	if errors.As(err, &pg) && pg.Code == foreignKeyViolation {
		return nil // deleted between the two statements
	} else if err != nil {
		return fmt.Errorf("store the reset link of user %s: %w", userID, err)
	}
	if err := m.sender.Send(ctx, ResetEmail(*user.Email, ResetLink(m.origin, token, lang), lang)); err != nil {
		// The link never left: it must not stay valid. (The job's own
		// context may be the reason the send failed.)
		cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
		defer cancel()
		if cerr := store.New(m.pool).DeleteResetToken(cleanup, tokenHash); cerr != nil {
			m.log.ErrorContext(ctx, "an unsent password reset link could not be deleted", "userId", userID, "err", cerr.Error())
		}
		return fmt.Errorf("send the reset mail of user %s: %w", userID, err)
	}
	// Only the links made before this one: another job for the same user
	// may have made and sent a newer one meanwhile. A failure here is
	// retried: the next attempt sends another link and ends the earlier
	// ones, this one included.
	if err := q.DeleteEarlierResetTokens(ctx, tokenHash); err != nil {
		return fmt.Errorf("end the earlier reset links of user %s: %w", userID, err)
	}
	m.log.InfoContext(ctx, "password reset link sent", "userId", userID)
	return nil
}
