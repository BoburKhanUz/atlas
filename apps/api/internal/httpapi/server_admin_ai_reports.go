package httpapi

import (
	"context"
	"fmt"
	"strings"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/admin"
	"lookly/internal/httpapi/contract"
)

// The admin panel's "Shikoyatlar" (docs/plan/R4.md). Both roles may use
// them; the gate has checked the admin session and put the list's query in
// canonical form (AdminAiReportsQuery).

// ListAdminAiReports is a page of the reports, with no content.
func (s *Server) ListAdminAiReports(ctx context.Context, request contract.ListAdminAiReportsRequestObject) (contract.ListAdminAiReportsResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	p := request.Params
	f := admin.AiReportFilter{Status: "open", Page: 1}
	if p.Status != nil {
		f.Status = string(*p.Status)
	}
	if p.Kind != nil {
		f.Kind = string(*p.Kind)
	}
	if p.Page != nil {
		f.Page = *p.Page
	}
	page, err := s.s.AdminAiReports.List(ctx, f)
	if err != nil {
		return nil, err
	}
	out := contract.AdminAiReportList{Reports: []contract.AdminAiReportRow{}, Page: page.Page, PageSize: admin.AiReportsPageSize, Total: page.Total}
	for _, r := range page.Reports {
		out.Reports = append(out.Reports, aiReportRow(r))
	}
	return contract.ListAdminAiReports200JSONResponse(out), nil
}

// GetAdminAiReport is one report with what the user reported; the service
// audits the opening.
func (s *Server) GetAdminAiReport(ctx context.Context, request contract.GetAdminAiReportRequestObject) (contract.GetAdminAiReportResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	r, err := s.s.AdminAiReports.Open(ctx, who, strings.TrimSpace(request.Id))
	if err != nil {
		return nil, err
	}
	row := aiReportRow(r.AiReportRow)
	out := contract.AdminAiReport{
		Id: row.Id, Kind: row.Kind, Reason: row.Reason, HasNote: row.HasNote, CreatedAt: row.CreatedAt, Status: row.Status,
		ReviewedAt: row.ReviewedAt, User: row.User, Note: optionalText(r.Note), Review: nullable.NewNullNullable[contract.AdminAiReportReview](),
	}
	// The copy as the report keeps it: written by the server in the
	// contract's shape (aireports), passed on as it is.
	if err := out.Content.UnmarshalJSON(r.Content); err != nil {
		return nil, fmt.Errorf("ai report %s: the copy: %w", r.ID, err)
	}
	if review, ok := aiReportReview(r); ok {
		out.Review = nullable.NewNullableWithValue(review)
	}
	return contract.GetAdminAiReport200JSONResponse(out), nil
}

// ReviewAdminAiReport marks a report reviewed, once; it answers the row and
// the review, no content (decision 2 of R4.0: only the audited opening
// shows a report's content).
func (s *Server) ReviewAdminAiReport(ctx context.Context, request contract.ReviewAdminAiReportRequestObject) (contract.ReviewAdminAiReportResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	r, err := s.s.AdminAiReports.Review(ctx, who, strings.TrimSpace(request.Id))
	if err != nil {
		return nil, err
	}
	review, ok := aiReportReview(r)
	if !ok {
		return nil, fmt.Errorf("ai report %s: no review after the review", r.ID)
	}
	return contract.ReviewAdminAiReport200JSONResponse(contract.AdminAiReportReviewResponse{Report: aiReportRow(r.AiReportRow), Review: review}), nil
}

func aiReportRow(r admin.AiReportRow) contract.AdminAiReportRow {
	status := contract.AdminAiReportStatusOpen
	if r.ReviewedAt != nil {
		status = contract.AdminAiReportStatusReviewed
	}
	return contract.AdminAiReportRow{
		Id: r.ID, Kind: contract.AiReportKind(r.Kind), Reason: contract.AiReportReason(r.Reason), HasNote: r.HasNote, CreatedAt: r.CreatedAt.UTC(),
		Status: status, ReviewedAt: optionalTime(r.ReviewedAt),
		User: contract.AdminAiReportUser{Id: r.UserID, Email: optionalText(r.Email), Phone: optionalText(r.Phone)},
	}
}

func aiReportReview(r admin.AiReport) (contract.AdminAiReportReview, bool) {
	if r.ReviewedAt == nil {
		return contract.AdminAiReportReview{}, false
	}
	return contract.AdminAiReportReview{At: r.ReviewedAt.UTC(), By: optionalText(r.ReviewedBy)}, true
}
