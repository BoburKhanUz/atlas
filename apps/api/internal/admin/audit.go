package admin

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5/pgtype"

	"lookly/internal/store"
)

// AuditPageSize is the audit log's page (docs/plan/B8.md: Audit jurnali).
const AuditPageSize = 50

// AuditActions are the actions the audit log records, in the contract's
// order (AdminAuditAction): the log's Amal filter takes one of them.
func AuditActions() []string {
	return []string{
		ActionCreatedByCommand, ActionResetByCommand, ActionSignedIn, ActionSignInFailed, ActionSignedOut,
		ActionTwoFactorSet, ActionPasswordChanged, ActionRoleChanged, ActionDisabled, ActionEnabled, ActionTwoFactorReset,
		ActionAdded, ActionInviteResent, ActionInviteAccepted,
		ActionBudgetWarningSent, ActionSettingChanged,
		ActionUserBlocked, ActionUserUnblocked, ActionUserDeleted, ActionUserCardOpened,
		ActionAiReportOpened, ActionAiReportReviewed,
		ActionUserSubscriptionViewed, ActionSubscriptionsListed, ActionUserPremiumEnded,
		ActionTelegramConnected, ActionTelegramDisconnected, ActionTelegramTestLink, ActionTelegramTestSent,
		ActionSMSConnected, ActionSMSLimitChanged, ActionSMSDisconnected, ActionSMSTestSent,
		ActionPaymentWayConnected, ActionPaymentWayDisconnected,
	}
}

// The kinds of an entry's maker (AdminAuditActor).
const (
	ActorAdmin   = "admin"
	ActorCommand = "command"
	ActorServer  = "server"
	ActorUnknown = "unknown"
)

// AuditFilter is what the log is narrowed to; a zero member leaves its
// condition out. Period is "all", "today", "7d", "30d" or "custom"; From
// and To are a custom period's first and last Tashkent days, both included.
type AuditFilter struct {
	AdminID, Action, Target string
	Period                  string
	From, To                time.Time
	Page                    int
}

// AuditEntry is one row of the log.
type AuditEntry struct {
	ID                               int64
	At                               time.Time
	ActorKind                        string
	ActorID, ActorName               *string
	ActorEmail                       string
	Action                           string
	TargetType, TargetID, TargetText *string
	Details                          map[string]any
	IP                               *string
}

// AuditAdmin is an admin for the log's Admin filter.
type AuditAdmin struct{ ID, Name, Email string }

// AuditPage is a page of the log, the entries that match on every page,
// and every admin.
type AuditPage struct {
	Entries []AuditEntry
	Page    int
	Total   int
	Admins  []AuditAdmin
}

// Audit reads a page of the log, newest first, in one snapshot: the total
// and the page agree.
func (s *Service) Audit(ctx context.Context, f AuditFilter) (AuditPage, error) {
	page := max(f.Page, 1)
	out := AuditPage{Entries: []AuditEntry{}, Page: page, Admins: []AuditAdmin{}}
	err := snapshot(ctx, s.pool, func(q *store.Queries, now time.Time) error {
		from, to, err := auditBounds(f, now)
		if err != nil {
			return err
		}
		params := store.CountAdminAuditParams{AdminID: given(f.AdminID), Action: given(f.Action), Target: given(f.Target), FromAt: from, ToAt: to}
		total, err := q.CountAdminAudit(ctx, params)
		if err != nil {
			return fmt.Errorf("count audit entries: %w", err)
		}
		out.Total = int(total)
		admins, err := q.ListAdminsByName(ctx)
		if err != nil {
			return fmt.Errorf("list admins: %w", err)
		}
		for _, a := range admins {
			out.Admins = append(out.Admins, AuditAdmin{ID: a.ID, Name: a.Name, Email: a.Email})
		}
		if (page-1)*AuditPageSize >= out.Total {
			return nil
		}
		rows, err := q.ListAdminAudit(ctx, store.ListAdminAuditParams{
			AdminID: params.AdminID, Action: params.Action, Target: params.Target, FromAt: from, ToAt: to,
			PageSize: AuditPageSize, PageOffset: int32((page - 1) * AuditPageSize),
		})
		if err != nil {
			return fmt.Errorf("list audit entries: %w", err)
		}
		for _, r := range rows {
			e, err := auditEntryOf(r)
			if err != nil {
				return err
			}
			out.Entries = append(out.Entries, e)
		}
		return nil
	})
	if err != nil {
		return AuditPage{}, err
	}
	return out, nil
}

// auditBounds are the period's [from, to) as instants; an open end is left
// unset (not Valid), which the queries read as no bound. A named period
// ends with today (no entry is later than the clock); a custom one at the
// end of its last day.
func auditBounds(f AuditFilter, now time.Time) (from, to pgtype.Timestamptz, err error) {
	switch f.Period {
	case "", "all":
		return from, to, nil
	case "custom":
		first := time.Date(f.From.Year(), f.From.Month(), f.From.Day(), 0, 0, 0, 0, tashkent)
		last := time.Date(f.To.Year(), f.To.Month(), f.To.Day(), 0, 0, 0, 0, tashkent)
		return instant(first), instant(last.AddDate(0, 0, 1)), nil
	}
	days, ok := periodDays(f.Period)
	if !ok {
		return from, to, fmt.Errorf("audit: unknown period %q", f.Period)
	}
	return instant(windowOf(now, days).from), to, nil
}

// auditEntryOf is a row as the panel shows it. The maker's kind comes from
// the entry, never from its e-mail text: anyone can type "server" at the
// sign-in, and that entry has no admin and the sign-in's action.
func auditEntryOf(r store.ListAdminAuditRow) (AuditEntry, error) {
	e := AuditEntry{
		ID: r.ID, At: r.At.UTC(), ActorEmail: r.AdminEmail, Action: r.Action,
		TargetType: r.TargetType, TargetID: r.TargetId, TargetText: r.TargetLabel, IP: r.Ip,
	}
	switch {
	case r.AdminId != nil:
		e.ActorKind, e.ActorID, e.ActorName = ActorAdmin, r.AdminId, r.AdminName
	case r.Action == ActionCreatedByCommand || r.Action == ActionResetByCommand:
		e.ActorKind = ActorCommand
	case r.Action == ActionBudgetWarningSent:
		e.ActorKind = ActorServer
	default:
		e.ActorKind = ActorUnknown
	}
	if err := json.Unmarshal(r.Details, &e.Details); err != nil {
		return AuditEntry{}, fmt.Errorf("audit entry %d: details: %w", r.ID, err)
	}
	if e.Details == nil {
		e.Details = map[string]any{}
	}
	return e, nil
}

// given is s, or nil when s is empty.
func given(s string) *string {
	if s == "" {
		return nil
	}
	return &s
}
