package admin

import (
	"context"
	"errors"
	"fmt"
	htmlpkg "html"
	"log/slog"
	"net/netip"
	"net/url"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/mail"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/store"
)

// The audit log's actions on invites (B8.7e).
const (
	ActionAdded          = "admin.added"
	ActionInviteResent   = "admin.invite_resent"
	ActionInviteAccepted = "admin.invite_accepted"
)

// Messages of the invites (the admin API answers in Uzbek).
var (
	MsgAdminExists      = i18n.T("Bu e-mail bilan admin allaqachon bor", "An admin with this e-mail already exists", "Администратор с таким e-mail уже есть")
	MsgAdminName        = i18n.T("Ism 1 dan 100 belgigacha bo‘lsin", "The name must be 1 to 100 characters long", "Имя должно содержать от 1 до 100 символов")
	MsgInviteAccepted   = i18n.T("Admin taklifni allaqachon qabul qilgan", "The admin has already accepted the invitation", "Администратор уже принял приглашение")
	MsgInviteToDisabled = i18n.T("O‘chirilgan adminga taklif yuborib bo‘lmaydi", "An invitation cannot be sent to a disabled admin", "Нельзя отправить приглашение отключённому администратору")
	MsgMailDisabled     = i18n.T("Serverda e-mail yuborish sozlanmagan", "Sending e-mail is not set up on the server", "Отправка e-mail на сервере не настроена")
	MsgInviteInvalid    = i18n.T("Taklif havolasi yaroqsiz yoki muddati tugagan. Super Admindan taklifni qayta yuborishni so‘rang.",
		"The invitation link is invalid or has expired. Ask a Super Admin to send the invitation again.",
		"Ссылка-приглашение недействительна или устарела. Попросите Super Admin отправить приглашение ещё раз.")
)

// InviteTTL is how long an invite link works from when its e-mail is made
// (decision D2).
const InviteTTL = 24 * time.Hour

// InvitePerAddress bounds the invite page's attempts from one address, and
// InviteShared everyone's when the address is not known (no trusted proxy
// names it). The link's 32 random bytes cannot be guessed; the limits keep
// the lookups and the password hashing in check.
var (
	InvitePerAddress = ratelimit.Rule{Name: "admin-invite:address", Limit: 10, Window: 15 * time.Minute}
	InviteShared     = ratelimit.Rule{Name: "admin-invite:shared", Limit: 30, Window: 15 * time.Minute}
)

// InviteQueue queues the invite e-mails: inside the transaction that adds
// the admin or asks again, so the job exists if and only if it commits.
type InviteQueue interface {
	InviteMailTx(ctx context.Context, tx pgx.Tx, adminID string) error
}

// Add adds an admin with no password and queues their invite e-mail. The
// e-mail and the name are normalised here (NormalEmail, NormalName); the
// body rule has already checked the address.
func (s *Accounts) Add(ctx context.Context, who Identity, rawEmail, rawName string, role Role) (Account, error) {
	if err := s.take(ctx, who); err != nil {
		return Account{}, err
	}
	if !s.mailEnabled {
		return Account{}, apierr.With(apierr.Conflict, MsgMailDisabled)
	}
	email, _ := NormalEmail(rawEmail)
	name, ok := NormalName(rawName)
	if !ok {
		return Account{}, apierr.Validation(MsgAdminName, apierr.Detail{Path: "name", Message: MsgAdminName})
	}
	var out Account
	err := s.asSuperAdmin(ctx, who, nil, func(tx pgx.Tx, q *store.Queries, _ map[string]store.AdminUser, now time.Time) error {
		id := platform.NewID()
		err := q.CreateAdminUser(ctx, store.CreateAdminUserParams{ID: id, Email: email, Name: name, Role: string(role)})
		if emailTaken(err) {
			return apierr.With(apierr.Conflict, MsgAdminExists)
		} else if err != nil {
			return fmt.Errorf("add the admin: %w", err)
		}
		if err := s.queue.InviteMailTx(ctx, tx, id); err != nil {
			return fmt.Errorf("queue the invite: %w", err)
		}
		added, err := q.AdminUserByID(ctx, id)
		if err != nil {
			return fmt.Errorf("read the admin: %w", err)
		}
		out = accountOf(added)
		return audit(ctx, q, now, Entry{
			AdminID: who.AdminID, AdminEmail: who.Email, Action: ActionAdded,
			TargetType: "admin", TargetID: id, TargetLabel: email, Details: map[string]any{"role": string(role)}, IP: who.IP,
		})
	})
	if err != nil {
		return Account{}, err
	}
	return out, nil
}

// ResendInvite ends the admin's invite link at once and queues a new
// invite e-mail, while they have set no password and are enabled.
func (s *Accounts) ResendInvite(ctx context.Context, who Identity, id string) (Account, error) {
	return s.changeAccount(ctx, who, id, func(tx pgx.Tx, q *store.Queries, target store.AdminUser, _ time.Time) (string, map[string]any, error) {
		switch {
		case !s.mailEnabled:
			return "", nil, apierr.With(apierr.Conflict, MsgMailDisabled)
		case target.PasswordHash != nil:
			return "", nil, apierr.With(apierr.Conflict, MsgInviteAccepted)
		case target.DisabledAt != nil:
			return "", nil, apierr.With(apierr.Conflict, MsgInviteToDisabled)
		}
		if err := q.ClearAdminInvite(ctx, target.ID); err != nil {
			return "", nil, fmt.Errorf("end the invite link: %w", err)
		}
		if err := s.queue.InviteMailTx(ctx, tx, target.ID); err != nil {
			return "", nil, fmt.Errorf("queue the invite: %w", err)
		}
		return ActionInviteResent, nil, nil
	})
}

// AcceptInvite is the invite page's step: it sets the invited admin's
// password, uses the link up and starts a sign-in at the enrolment step,
// which ConfirmCode finishes as at a first sign-in. The token goes into the
// admin cookie. A link that is unknown, expired, used, replaced or of a
// disabled admin is refused alike (404).
func (a *Auth) AcceptInvite(ctx context.Context, link, password string, addr netip.Addr, hasAddr bool) (Step, string, error) {
	ip, hit := "", InviteShared.For("all")
	if hasAddr {
		ip, hit = addr.String(), InvitePerAddress.For(ratelimit.AddressSubject(addr))
	}
	if err := a.take(ctx, hit); err != nil {
		return Step{}, "", err
	}
	// The link first: an expired one is told before the password's rule.
	checked := a.now().UTC()
	byInvite := store.AdminByInviteParams{InviteHash: tokenHash(link), Now: &checked}
	if _, err := store.New(a.pool).AdminByInvite(ctx, byInvite); errors.Is(err, pgx.ErrNoRows) {
		return Step{}, "", apierr.With(apierr.NotFound, MsgInviteInvalid)
	} else if err != nil {
		return Step{}, "", fmt.Errorf("look up the invite: %w", err)
	}
	if !AcceptablePassword(password) {
		return Step{}, "", apierr.Validation(MsgNewPassword, apierr.Detail{Path: "password", Message: MsgNewPassword})
	}
	// bcrypt is slow: only for a working link, and before the transaction,
	// which then finds the link still working.
	hash, err := a.hasher.Hash(password)
	if err != nil {
		return Step{}, "", fmt.Errorf("hash the password: %w", err)
	}
	now := a.now().UTC()
	byInvite.Now = &now
	step, gone := Step{}, false
	token, sessionHash := newToken()
	err = pgx.BeginTxFunc(ctx, a.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		u, err := q.AdminByInvite(ctx, byInvite)
		if errors.Is(err, pgx.ErrNoRows) {
			gone = true // used, replaced or disabled meanwhile
			return nil
		} else if err != nil {
			return fmt.Errorf("lock the invited admin: %w", err)
		}
		if err := q.AcceptAdminInvite(ctx, store.AcceptAdminInviteParams{ID: u.ID, PasswordHash: &hash}); err != nil {
			return fmt.Errorf("store the password: %w", err)
		}
		secret := newTOTPSecret()
		if err := q.SetAdminPendingTotp(ctx, store.SetAdminPendingTotpParams{ID: u.ID, Secret: sealSecret(secret, u.ID, a.keys)}); err != nil {
			return fmt.Errorf("store the new authenticator: %w", err)
		}
		step.Enrolment = &Enrolment{Key: totpKey(secret), URI: totpURI(secret, u.Email)}
		if err := q.CreateAdminSession(ctx, store.CreateAdminSessionParams{
			ID: platform.NewID(), AdminID: u.ID, TokenHash: sessionHash, Stage: stageEnrol,
			Now: now, ExpiresAt: now.Add(SignInTTL), Ip: optional(ip),
		}); err != nil {
			return fmt.Errorf("start the sign-in: %w", err)
		}
		return audit(ctx, q, now, Entry{AdminID: u.ID, AdminEmail: u.Email, Action: ActionInviteAccepted, TargetType: "admin", TargetID: u.ID, TargetLabel: u.Email, IP: ip})
	})
	if err != nil {
		return Step{}, "", err
	}
	if gone {
		return Step{}, "", apierr.With(apierr.NotFound, MsgInviteInvalid)
	}
	return step, token, nil
}

// InviteLink is the address an invite e-mail points to: the token is in the
// fragment, which the browser sends to no server.
func InviteLink(origin, token string) string {
	return origin + "/admin/invite#token=" + url.QueryEscape(token)
}

// InviteMailer makes invite links and e-mails them: the worker's side of
// an invite.
type InviteMailer struct {
	service *Service
	sender  mail.Sender
	origin  string
	log     *slog.Logger
}

// NewInviteMailer is an InviteMailer whose links point to origin.
func NewInviteMailer(service *Service, sender mail.Sender, origin string, log *slog.Logger) *InviteMailer {
	return &InviteMailer{service: service, sender: sender, origin: origin, log: log}
}

// Send makes a link for the admin and e-mails it, while the admin is still
// invited and enabled (else there is nothing to do). The new link replaces
// any earlier one; a link that was not sent stops working. An error makes
// the job retry, with another link. With mail disabled nothing is retried:
// the Adminlar page shows no expiry, and the invite can be sent again.
func (m *InviteMailer) Send(ctx context.Context, adminID string) error {
	q := store.New(m.service.pool)
	u, err := q.AdminUserByID(ctx, adminID)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	} else if err != nil {
		return fmt.Errorf("load admin %s: %w", adminID, err)
	}
	token, hash := newToken()
	expires := m.service.now().UTC().Add(InviteTTL)
	set, err := q.SetAdminInvite(ctx, store.SetAdminInviteParams{ID: adminID, InviteHash: hash, ExpiresAt: &expires})
	if err != nil {
		return fmt.Errorf("store the invite link of admin %s: %w", adminID, err)
	}
	if set == 0 {
		m.log.InfoContext(ctx, "admin invite not sent: the admin is no longer invited or is disabled", "adminId", adminID)
		return nil
	}
	err = m.sender.Send(ctx, InviteEmail(u.Email, u.Name, Role(u.Role), InviteLink(m.origin, token)))
	if err == nil {
		m.log.InfoContext(ctx, "admin invite sent", "adminId", adminID)
		return nil
	}
	// The link never left: it must not stay valid. (The job's own context
	// may be the reason the send failed.)
	cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
	defer cancel()
	if cerr := store.New(m.service.pool).DropAdminInvite(cleanup, hash); cerr != nil {
		m.log.ErrorContext(ctx, "an unsent admin invite link could not be ended", "adminId", adminID, "err", cerr.Error())
	}
	if errors.Is(err, mail.ErrDisabled) {
		m.log.ErrorContext(ctx, "admin invite not sent: mail is disabled", "adminId", adminID)
		return nil
	}
	return fmt.Errorf("send the invite of admin %s: %w", adminID, err)
}

// roleNames are the roles as the e-mail names them.
var roleNames = map[Role]string{SuperAdmin: "Super Admin", Admin: "Admin"}

// InviteEmail is the invite message (Uzbek).
func InviteEmail(to, name string, role Role, link string) mail.Message {
	lines := []string{
		"Assalomu alaykum, " + name + "!",
		"Sizni Lookly admin paneliga " + roleNames[role] + " sifatida taklif qilishdi. Parol va autentifikator ilovasini o‘rnatish uchun havolani oching:",
		link,
		"Havola 24 soat amal qiladi va faqat bir marta ishlaydi.",
		"Agar bu taklifni kutmagan bo‘lsangiz, xatni e’tiborsiz qoldiring.",
		"Lookly",
	}
	html := make([]string, len(lines))
	for i, line := range lines {
		if i == 2 {
			html[i] = `<p><a href="` + htmlpkg.EscapeString(link) + `">Taklifni qabul qilish</a></p>`
		} else {
			html[i] = "<p>" + htmlpkg.EscapeString(line) + "</p>"
		}
	}
	return mail.Message{To: to, Subject: "Lookly: admin paneliga taklif", Text: strings.Join(lines, "\n\n"), HTML: strings.Join(html, "\n")}
}
