// Package admin is the admin panel's side of the server (B8,
// docs/plan/B8.md): the admins' own accounts, apart from the users', their
// sign-in and sessions, the audit log every admin action writes, and the
// server command that creates the first Super Admin or recovers an admin
// who lost their authenticator.
package admin

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"
	"unicode"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/auth"
	"lookly/internal/platform"
	"lookly/internal/quota"
	"lookly/internal/store"
)

// Role is what an admin may do (docs/plan/B8.md, "Roles and permissions").
type Role string

const (
	SuperAdmin Role = "super_admin"
	Admin      Role = "admin"
)

// MinPasswordLength is the shortest admin password, in characters: longer
// than a user's, since an admin's password opens every account's card.
const MinPasswordLength = 12

// MaxNameLength is the longest admin name, in characters.
const MaxNameLength = 100

// ErrAdminExists: an admin with that e-mail is already there.
var ErrAdminExists = errors.New("an admin with this e-mail already exists")

// ErrNoAdmin: no admin has that e-mail.
var ErrNoAdmin = errors.New("no admin has this e-mail")

// AcceptablePassword is the rule for a new admin password: at least
// MinPasswordLength characters with a letter and a digit, and at most what
// bcrypt reads (auth.MaxPasswordBytes).
func AcceptablePassword(plain string) bool {
	if platform.UTF16Length(plain) < MinPasswordLength || len(plain) > auth.MaxPasswordBytes {
		return false
	}
	letter, digit := false, false
	for _, r := range plain {
		letter = letter || unicode.IsLetter(r)
		digit = digit || unicode.IsDigit(r)
	}
	return letter && digit
}

// NormalEmail is an admin's e-mail as stored and looked up: trimmed, in
// lower case. ok is false when it is not an address the API takes.
func NormalEmail(raw string) (email string, ok bool) {
	email = strings.ToLower(strings.TrimSpace(raw))
	return email, platform.ValidEmail(email)
}

// NormalName is an admin's name as stored: trimmed, without NUL. ok is false
// when it is empty or longer than MaxNameLength characters.
func NormalName(raw string) (name string, ok bool) {
	name = strings.TrimSpace(platform.StripNUL(raw))
	n := len([]rune(name))
	return name, n >= 1 && n <= MaxNameLength
}

// Hasher makes and checks password hashes (auth.Bcrypt).
type Hasher interface {
	Hash(plain string) (string, error)
	Verify(plain, hash string) bool
}

// Service is the admins' accounts.
type Service struct {
	pool   *pgxpool.Pool
	hasher Hasher
	now    func() time.Time
	tiers  quota.Tiers
}

// Config is what a Service needs. Now is the clock (time.Now when nil).
// Tiers gives a user card the user's own daily limits while payments are
// on (B11); without it the card shows quota's limits.
type Config struct {
	Pool   *pgxpool.Pool
	Hasher Hasher
	Now    func() time.Time
	Tiers  quota.Tiers
}

// New is a Service.
func New(cfg Config) *Service {
	now := cfg.Now
	if now == nil {
		now = time.Now
	}
	return &Service{pool: cfg.Pool, hasher: cfg.Hasher, now: now, tiers: cfg.Tiers}
}

// Entry is one line of the audit log. AdminID is empty for an action no
// signed-in admin made (a failed sign-in, the server command). Details never
// hold a password, a code, a secret or a token.
type Entry struct {
	AdminID     string
	AdminEmail  string
	Action      string
	TargetType  string
	TargetID    string
	TargetLabel string
	Details     map[string]any
	IP          string
}

// The audit log's actions.
const (
	ActionCreatedByCommand = "admin.created_by_command"
	ActionResetByCommand   = "admin.reset_by_command"
)

// commandActor is the audit log's "admin" for what the server command did.
const commandActor = "server command"

// audit writes an entry with the caller's queries (in its transaction, if
// it has one), at the given time.
func audit(ctx context.Context, q *store.Queries, at time.Time, e Entry) error {
	details := e.Details
	if details == nil {
		details = map[string]any{}
	}
	raw, err := json.Marshal(details)
	if err != nil {
		return fmt.Errorf("audit details: %w", err)
	}
	return q.InsertAdminAudit(ctx, store.InsertAdminAuditParams{
		At:          at.UTC(),
		AdminID:     optional(e.AdminID),
		AdminEmail:  e.AdminEmail,
		Action:      e.Action,
		TargetType:  optional(e.TargetType),
		TargetID:    optional(e.TargetID),
		TargetLabel: optional(e.TargetLabel),
		Details:     raw,
		Ip:          optional(e.IP),
	})
}

func optional(s string) *string {
	if s == "" {
		return nil
	}
	return &s
}

// emailTaken: the insert failed because an admin has the e-mail.
func emailTaken(err error) bool {
	var pg *pgconn.PgError
	return errors.As(err, &pg) && pg.Code == "23505" && pg.ConstraintName == "AdminUser_email_key"
}

// CreateSuperAdmin adds a Super Admin with a password (the server command:
// the first admin, docs/plan/B8.md story 1). The authenticator is set at the
// first sign-in. The inputs must already be normal (NormalEmail, NormalName)
// and the password acceptable (AcceptablePassword).
func (s *Service) CreateSuperAdmin(ctx context.Context, email, name, password string) (string, error) {
	hash, err := s.hasher.Hash(password)
	if err != nil {
		return "", fmt.Errorf("hash the password: %w", err)
	}
	id := platform.NewID()
	err = pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if _, err := q.AdminUserByEmail(ctx, email); err == nil {
			return ErrAdminExists
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return fmt.Errorf("look up the admin: %w", err)
		}
		if err := q.CreateAdminUser(ctx, store.CreateAdminUserParams{
			ID: id, Email: email, Name: name, Role: string(SuperAdmin), PasswordHash: &hash,
		}); err != nil {
			if emailTaken(err) {
				return ErrAdminExists // created at the same moment by another run
			}
			return fmt.Errorf("create the admin: %w", err)
		}
		return audit(ctx, q, s.now(), Entry{
			AdminEmail: commandActor, Action: ActionCreatedByCommand,
			TargetType: "admin", TargetID: id, TargetLabel: email,
			Details: map[string]any{"role": string(SuperAdmin)},
		})
	})
	if err != nil {
		return "", err
	}
	return id, nil
}

// ResetByCommand is the server command's recovery of an admin who lost
// their password or authenticator: a new password, the authenticator set
// again at the next sign-in, no pending invite, enabled again, every session
// ended. It returns how many sessions it ended.
func (s *Service) ResetByCommand(ctx context.Context, email, password string) (int64, error) {
	hash, err := s.hasher.Hash(password)
	if err != nil {
		return 0, fmt.Errorf("hash the password: %w", err)
	}
	var ended int64
	err = pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		row, err := q.ResetAdminUser(ctx, store.ResetAdminUserParams{Email: email, PasswordHash: &hash})
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNoAdmin
		}
		if err != nil {
			return fmt.Errorf("reset the admin: %w", err)
		}
		now := s.now().UTC()
		if ended, err = q.RevokeAdminSessions(ctx, store.RevokeAdminSessionsParams{Now: &now, AdminID: row.ID}); err != nil {
			return fmt.Errorf("end the admin's sessions: %w", err)
		}
		return audit(ctx, q, now, Entry{
			AdminEmail: commandActor, Action: ActionResetByCommand,
			TargetType: "admin", TargetID: row.ID, TargetLabel: row.Email,
			Details: map[string]any{"sessionsEnded": ended},
		})
	})
	return ended, err
}
