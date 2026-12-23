package admin

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/ratelimit"
	"lookly/internal/store"
)

// The AI content reports in the admin panel (Shikoyatlar, docs/plan/R4.md).
// Both roles see, open and review them: it is moderation, like blocking.
// The list carries no note and no copy; opening one report shows what the
// user sent for review, the panel's one named exception to its privacy
// rule, and every opening is audited in the same transaction.

// The audit actions of the AI content reports; the user is the target, the
// report's id and kind are the details (never its note or copy).
const (
	// ActionAiReportOpened: an admin opened a report, which shows its content.
	ActionAiReportOpened = "ai_report.opened"
	// ActionAiReportReviewed: an admin marked a report reviewed (once).
	ActionAiReportReviewed = "ai_report.reviewed"
)

// AiReportsPageSize is how many reports a page of the list holds.
const AiReportsPageSize = 25

// MsgAiReportNotFound: a report that is not there (deleted with its
// account, or a wrong link).
var MsgAiReportNotFound = i18n.T("Shikoyat topilmadi", "Report not found", "Жалоба не найдена")

// AiReportReviewsPerAdmin limits the reviews of one admin. Every attempt
// that reaches the service counts, a 404 and a repeat included; the gate's
// own refusals never get here. An attempt the limit refuses writes nothing.
var AiReportReviewsPerAdmin = ratelimit.Rule{Name: "admin-ai-report-review:admin", Limit: 120, Window: time.Hour}

// AiReportFilter is the list's filters, already checked: Status is "open",
// "reviewed" or "all"; Kind is a report kind or "" for every kind; Page
// starts at 1.
type AiReportFilter struct {
	Status string
	Kind   string
	Page   int
}

// AiReportRow is a report in the list: no note and no copy.
type AiReportRow struct {
	ID, Kind, Reason string
	HasNote          bool
	CreatedAt        time.Time
	// ReviewedAt is nil while the report is open.
	ReviewedAt *time.Time
	// UserID, Email and Phone: whose it is (Email nil for a phone account,
	// Phone nil when no number is linked).
	UserID       string
	Email, Phone *string
}

// AiReportPage is a page of the list and how many reports match in all.
type AiReportPage struct {
	Reports []AiReportRow
	Page    int
	Total   int
}

// AiReport is one report with what the user reported.
type AiReport struct {
	AiReportRow
	Note *string
	// Content is the copy the report keeps (AdminAiReportContent), as stored.
	Content json.RawMessage
	// ReviewedBy is the reviewing admin's e-mail; nil while open or when
	// that admin's record is gone.
	ReviewedBy *string
}

// AiReports lists, opens and reviews the reports.
type AiReports struct {
	service *Service
	limiter Limiter
}

// NewAiReports is an AiReports.
func NewAiReports(service *Service, limiter Limiter) *AiReports {
	return &AiReports{service: service, limiter: limiter}
}

// List is a page of the reports, newest first (ties by id).
func (r *AiReports) List(ctx context.Context, f AiReportFilter) (AiReportPage, error) {
	var kind *string
	if f.Kind != "" {
		kind = &f.Kind
	}
	page := max(f.Page, 1)
	out := AiReportPage{Reports: []AiReportRow{}, Page: page}
	err := pgx.BeginTxFunc(ctx, r.service.pool, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}, func(tx pgx.Tx) error {
		q := store.New(tx)
		total, err := q.CountAdminAiReports(ctx, store.CountAdminAiReportsParams{Status: f.Status, Kind: kind})
		if err != nil {
			return err
		}
		rows, err := q.AdminAiReports(ctx, store.AdminAiReportsParams{
			Status: f.Status, Kind: kind, RowLimit: AiReportsPageSize, RowOffset: int32((page - 1) * AiReportsPageSize),
		})
		if err != nil {
			return err
		}
		out.Total = int(total)
		for _, row := range rows {
			out.Reports = append(out.Reports, AiReportRow{
				ID: row.ID, Kind: row.Kind, Reason: row.Reason, HasNote: row.HasNote, CreatedAt: row.CreatedAt, ReviewedAt: row.ReviewedAt,
				UserID: row.UserId, Email: row.Email, Phone: row.Phone,
			})
		}
		return nil
	})
	if err != nil {
		return AiReportPage{}, fmt.Errorf("admin: the reports: %w", err)
	}
	return out, nil
}

// Open is one report with its note and copy; the opening is audited in the
// same transaction, so a report whose opening cannot be written is not
// shown. NOT_FOUND when there is no such report.
func (r *AiReports) Open(ctx context.Context, who Identity, id string) (AiReport, error) {
	var out AiReport
	err := pgx.BeginTxFunc(ctx, r.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		report, err := aiReport(ctx, q, id)
		if err != nil {
			return err
		}
		out = report
		return r.audit(ctx, q, who, ActionAiReportOpened, report)
	})
	return out, err
}

// Review marks a report reviewed by the admin, once: a reviewed report
// keeps its first review and nothing is written. It answers the report as
// it is then. RATE_LIMITED past AiReportReviewsPerAdmin, NOT_FOUND when
// there is no such report.
func (r *AiReports) Review(ctx context.Context, who Identity, id string) (AiReport, error) {
	if err := take(ctx, r.limiter, AiReportReviewsPerAdmin.For(who.AdminID)); err != nil {
		return AiReport{}, err
	}
	var out AiReport
	err := pgx.BeginTxFunc(ctx, r.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		changed, err := q.ReviewAiReport(ctx, store.ReviewAiReportParams{AdminID: who.AdminID, ID: id})
		if err != nil {
			return fmt.Errorf("review the report: %w", err)
		}
		out, err = aiReport(ctx, q, id)
		if err != nil || changed == 0 {
			return err
		}
		return r.audit(ctx, q, who, ActionAiReportReviewed, out)
	})
	return out, err
}

func (r *AiReports) audit(ctx context.Context, q *store.Queries, who Identity, action string, report AiReport) error {
	return audit(ctx, q, r.service.now(), Entry{
		AdminID: who.AdminID, AdminEmail: who.Email, Action: action, TargetType: "user", TargetID: report.UserID,
		TargetLabel: userLabel(report.Email, report.Phone), Details: map[string]any{"id": report.ID, "kind": report.Kind}, IP: who.IP,
	})
}

func aiReport(ctx context.Context, q *store.Queries, id string) (AiReport, error) {
	row, err := q.AdminAiReport(ctx, id)
	if errors.Is(err, pgx.ErrNoRows) {
		return AiReport{}, apierr.With(apierr.NotFound, MsgAiReportNotFound)
	}
	if err != nil {
		return AiReport{}, fmt.Errorf("read the report: %w", err)
	}
	return AiReport{
		AiReportRow: AiReportRow{
			ID: row.ID, Kind: row.Kind, Reason: row.Reason, HasNote: row.Note != nil, CreatedAt: row.CreatedAt, ReviewedAt: row.ReviewedAt,
			UserID: row.UserId, Email: row.Email, Phone: row.Phone,
		},
		Note: row.Note, Content: row.Content, ReviewedBy: row.Reviewer,
	}, nil
}
