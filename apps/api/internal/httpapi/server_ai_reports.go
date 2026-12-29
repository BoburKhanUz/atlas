package httpapi

import (
	"context"
	"errors"

	"lookly/internal/aireports"
	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
	"lookly/internal/i18n"
)

// msgNothingToReport answers a report of an object that is missing, not the
// caller's or not reportable now: one answer for all three.
var msgNothingToReport = i18n.T("Shikoyat qilinadigan javob topilmadi.", "There is no answer to report.", "Ответ для жалобы не найден.")

// ReportAiContent: the caller reports an AI text (docs/plan/R4.md); 201 for
// a new report, 200 with the caller's report of the same text. The gate's
// body rule has judged the body.
func (s *Server) ReportAiContent(ctx context.Context, request contract.ReportAiContentRequestObject) (contract.ReportAiContentResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errors.New("ai report: the gate's body rule left no body")
	}
	body := request.Body
	if body.Kind == contract.AiReportKind(aireports.ColorProfile) {
		// A report copies the profile: none is made while the feature is off.
		if err := s.colorProfileOn(ctx); err != nil {
			return nil, err
		}
	}
	in := aireports.Request{Kind: string(body.Kind), ID: body.Id, Reason: string(body.Reason)}
	if at, err := body.AnalyzedAt.Get(); err == nil {
		in.AnalyzedAt = &at
	}
	if note, err := body.Note.Get(); err == nil {
		in.Note = &note
	}
	report, created, err := s.s.AiReports.Report(ctx, id.UserID, in)
	var limited *aireports.LimitError
	switch {
	case errors.Is(err, aireports.ErrNotFound):
		return nil, apierr.With(apierr.NotFound, msgNothingToReport)
	case errors.As(err, &limited):
		return nil, apierr.TooManyAttempts(limited.RetryAfter)
	case errors.Is(err, aireports.ErrNoUser):
		return nil, apierr.New(apierr.Unauthorized)
	case err != nil:
		return nil, err
	}
	answer := contract.AiReportResponse{Report: contract.AiReport{
		Id: report.ID, Kind: contract.AiReportKind(report.Kind), Reason: contract.AiReportReason(report.Reason), CreatedAt: report.CreatedAt.UTC(),
	}}
	if created {
		return contract.ReportAiContent201JSONResponse(answer), nil
	}
	return contract.ReportAiContent200JSONResponse(answer), nil
}
