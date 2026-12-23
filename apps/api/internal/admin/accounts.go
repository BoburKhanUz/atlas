package admin

import (
	"context"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/store"
)

// The audit log's actions on admins (B8.7d).
const (
	ActionRoleChanged    = "admin.role_changed"
	ActionDisabled       = "admin.disabled"
	ActionEnabled        = "admin.enabled"
	ActionTwoFactorReset = "admin.2fa_reset"
)

// Messages of the changes to admins (the admin API answers in Uzbek).
var (
	MsgAdminNotFound   = i18n.T("Admin topilmadi", "Admin not found", "Администратор не найден")
	MsgNotOnYourself   = i18n.T("O‘zingizga bu amalni qo‘llab bo‘lmaydi", "You cannot do this to yourself", "Это действие нельзя применить к себе")
	MsgSameRole        = i18n.T("Admin allaqachon shu rolda", "The admin already has this role", "У администратора уже эта роль")
	MsgAlreadyDisabled = i18n.T("Admin allaqachon o‘chirilgan", "The admin is already disabled", "Администратор уже отключён")
	MsgNotDisabled     = i18n.T("Admin o‘chirilmagan", "The admin is not disabled", "Администратор не отключён")
	MsgTwoFactorNotSet = i18n.T("Adminning 2FA si hali o‘rnatilmagan", "The admin has not set up 2FA yet", "Администратор ещё не настроил 2FA")
)

// An account's 2FA states and statuses (AdminAccount).
const (
	TwoFactorEnabled      = "enabled"
	TwoFactorPending      = "pending"
	AccountStatusActive   = "active"
	AccountStatusDisabled = "disabled"
	AccountStatusInvited  = "invited"
)

// Accounts lists the admins, adds them and changes them for a Super Admin
// (B8.7d, B8.7e).
type Accounts struct {
	service     *Service
	limiter     Limiter
	queue       InviteQueue
	mailEnabled bool
}

// AccountsConfig configures Accounts.
type AccountsConfig struct {
	Service *Service
	// Limiter counts the changes against ChangesPerAdmin, together with
	// the settings saves.
	Limiter Limiter
	// Queue queues the invite e-mails.
	Queue InviteQueue
	// MailEnabled: e-mail can be sent. Without it no invite is sent.
	MailEnabled bool
}

// NewAccounts is an Accounts.
func NewAccounts(c AccountsConfig) *Accounts {
	return &Accounts{service: c.Service, limiter: c.Limiter, queue: c.Queue, mailEnabled: c.MailEnabled}
}

// Account is an admin as the Adminlar page shows it. TwoFactor is enabled
// or pending; Status is disabled, else invited while no password is set,
// else active.
type Account struct {
	ID, Email, Name string
	Role            Role
	TwoFactor       string
	LastLoginAt     *time.Time
	Status          string
	InviteExpiresAt *time.Time
}

func accountOf(a store.AdminUser) Account {
	out := Account{ID: a.ID, Email: a.Email, Name: a.Name, Role: Role(a.Role), TwoFactor: TwoFactorPending, Status: AccountStatusActive}
	if a.TotpConfirmedAt != nil {
		out.TwoFactor = TwoFactorEnabled
	}
	switch {
	case a.DisabledAt != nil:
		out.Status = AccountStatusDisabled
	case a.PasswordHash == nil:
		out.Status = AccountStatusInvited
	}
	if a.LastLoginAt != nil {
		t := a.LastLoginAt.UTC()
		out.LastLoginAt = &t
	}
	if a.InviteExpiresAt != nil {
		t := a.InviteExpiresAt.UTC()
		out.InviteExpiresAt = &t
	}
	return out
}

// List lists every admin by name for a Super Admin (the gate checks the
// role too).
func (s *Accounts) List(ctx context.Context, who Identity) ([]Account, error) {
	if who.Role != SuperAdmin {
		return nil, apierr.New(apierr.Forbidden)
	}
	rows, err := store.New(s.service.pool).ListAdminAccounts(ctx)
	if err != nil {
		return nil, fmt.Errorf("list the admins: %w", err)
	}
	out := make([]Account, 0, len(rows))
	for _, r := range rows {
		out = append(out, accountOf(r))
	}
	return out, nil
}

// ChangeRole gives the admin another role and ends their sessions.
func (s *Accounts) ChangeRole(ctx context.Context, who Identity, id string, role Role) (Account, error) {
	return s.changeAccount(ctx, who, id, func(_ pgx.Tx, q *store.Queries, target store.AdminUser, now time.Time) (string, map[string]any, error) {
		if target.Role == string(role) {
			return "", nil, apierr.With(apierr.Conflict, MsgSameRole)
		}
		if err := q.SetAdminRole(ctx, store.SetAdminRoleParams{ID: target.ID, Role: string(role)}); err != nil {
			return "", nil, fmt.Errorf("change the role: %w", err)
		}
		ended, err := endSessions(ctx, q, target.ID, now)
		return ActionRoleChanged, map[string]any{"from": target.Role, "to": string(role), "sessionsEnded": ended}, err
	})
}

// Disable stops the admin from signing in, ends their sessions and their
// invite link (enabling them again does not bring it back); admins are
// never deleted, since the audit log refers to them.
func (s *Accounts) Disable(ctx context.Context, who Identity, id string) (Account, error) {
	return s.changeAccount(ctx, who, id, func(_ pgx.Tx, q *store.Queries, target store.AdminUser, now time.Time) (string, map[string]any, error) {
		if target.DisabledAt != nil {
			return "", nil, apierr.With(apierr.Conflict, MsgAlreadyDisabled)
		}
		if err := q.SetAdminDisabled(ctx, store.SetAdminDisabledParams{ID: target.ID, DisabledAt: &now}); err != nil {
			return "", nil, fmt.Errorf("disable the admin: %w", err)
		}
		if err := q.ClearAdminInvite(ctx, target.ID); err != nil {
			return "", nil, fmt.Errorf("end the invite link: %w", err)
		}
		ended, err := endSessions(ctx, q, target.ID, now)
		return ActionDisabled, map[string]any{"sessionsEnded": ended}, err
	})
}

// Enable lets a disabled admin sign in again.
func (s *Accounts) Enable(ctx context.Context, who Identity, id string) (Account, error) {
	return s.changeAccount(ctx, who, id, func(_ pgx.Tx, q *store.Queries, target store.AdminUser, _ time.Time) (string, map[string]any, error) {
		if target.DisabledAt == nil {
			return "", nil, apierr.With(apierr.Conflict, MsgNotDisabled)
		}
		if err := q.SetAdminDisabled(ctx, store.SetAdminDisabledParams{ID: target.ID}); err != nil {
			return "", nil, fmt.Errorf("enable the admin: %w", err)
		}
		return ActionEnabled, nil, nil
	})
}

// ResetTwoFactor removes the admin's authenticator, so the next sign-in
// sets it again, and ends their sessions.
func (s *Accounts) ResetTwoFactor(ctx context.Context, who Identity, id string) (Account, error) {
	return s.changeAccount(ctx, who, id, func(_ pgx.Tx, q *store.Queries, target store.AdminUser, now time.Time) (string, map[string]any, error) {
		if target.TotpConfirmedAt == nil {
			return "", nil, apierr.With(apierr.Conflict, MsgTwoFactorNotSet)
		}
		if err := q.ClearAdminTotp(ctx, target.ID); err != nil {
			return "", nil, fmt.Errorf("remove the authenticator: %w", err)
		}
		ended, err := endSessions(ctx, q, target.ID, now)
		return ActionTwoFactorReset, map[string]any{"sessionsEnded": ended}, err
	})
}

// accountChange changes the admin acted on in the caller's transaction and
// gives the audit entry's action and details.
type accountChange func(tx pgx.Tx, q *store.Queries, target store.AdminUser, now time.Time) (action string, details map[string]any, err error)

// changeAccount runs a Super Admin's change to another admin: it counts
// against ChangesPerAdmin first (an attempt the limit refuses writes
// nothing), is refused on yourself, and then runs in asSuperAdmin with the
// admin acted on, who must exist (404); the change and its audit entry are
// written together. This is what keeps a Super Admin: only an enabled one
// acts, never on themselves, so the last one cannot be disabled or demoted,
// and two acting on each other at once wait for each other's lock and the
// second is refused.
func (s *Accounts) changeAccount(ctx context.Context, who Identity, id string, change accountChange) (Account, error) {
	if err := s.take(ctx, who); err != nil {
		return Account{}, err
	}
	if id == who.AdminID {
		return Account{}, apierr.With(apierr.Conflict, MsgNotOnYourself)
	}
	var out Account
	err := s.asSuperAdmin(ctx, who, []string{id}, func(tx pgx.Tx, q *store.Queries, locked map[string]store.AdminUser, now time.Time) error {
		target, ok := locked[id]
		if !ok {
			return apierr.With(apierr.NotFound, MsgAdminNotFound)
		}
		action, details, err := change(tx, q, target, now)
		if err != nil {
			return err
		}
		changed, err := q.AdminUserByID(ctx, target.ID)
		if err != nil {
			return fmt.Errorf("read the admin: %w", err)
		}
		out = accountOf(changed)
		return audit(ctx, q, now, Entry{
			AdminID: who.AdminID, AdminEmail: who.Email, Action: action,
			TargetType: "admin", TargetID: target.ID, TargetLabel: target.Email, Details: details, IP: who.IP,
		})
	})
	if err != nil {
		return Account{}, err
	}
	return out, nil
}

// take counts one attempt at a change against ChangesPerAdmin.
func (s *Accounts) take(ctx context.Context, who Identity) error {
	return take(ctx, s.limiter, ChangesPerAdmin.For(who.AdminID))
}

// asSuperAdmin runs fn in one transaction with the acting admin and the
// others locked (in id order); the acting one must still be an enabled
// Super Admin (403). locked holds the rows found, the acting admin's too.
func (s *Accounts) asSuperAdmin(ctx context.Context, who Identity, others []string, fn func(tx pgx.Tx, q *store.Queries, locked map[string]store.AdminUser, now time.Time) error) error {
	return pgx.BeginTxFunc(ctx, s.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		rows, err := q.LockAdminAccounts(ctx, append([]string{who.AdminID}, others...))
		if err != nil {
			return fmt.Errorf("lock the admins: %w", err)
		}
		locked := make(map[string]store.AdminUser, len(rows))
		for _, r := range rows {
			locked[r.ID] = r
		}
		actor, ok := locked[who.AdminID]
		if !ok || actor.Role != string(SuperAdmin) || actor.DisabledAt != nil {
			return apierr.New(apierr.Forbidden)
		}
		return fn(tx, q, locked, s.service.now().UTC())
	})
}

// endSessions ends every session of the admin.
func endSessions(ctx context.Context, q *store.Queries, adminID string, now time.Time) (int64, error) {
	ended, err := q.RevokeAdminSessions(ctx, store.RevokeAdminSessionsParams{Now: &now, AdminID: adminID})
	if err != nil {
		return 0, fmt.Errorf("end the admin's sessions: %w", err)
	}
	return ended, nil
}
