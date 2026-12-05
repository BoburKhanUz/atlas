package httpapi

import (
	"context"
	"errors"

	"lookly/internal/httpapi/contract"
)

// GetAdminDashboard is the dashboard of a period (story 15). The gate has
// already put the query in canonical form (AdminPeriodQuery).
func (s *Server) GetAdminDashboard(ctx context.Context, request contract.GetAdminDashboardRequestObject) (contract.GetAdminDashboardResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	period := request.Params.Period
	if period == nil {
		return nil, errors.New("dashboard: the gate gave no period")
	}
	d, err := s.s.AdminDashboard.Read(ctx, string(*period))
	if err != nil {
		return nil, err
	}
	out := contract.AdminDashboard{
		Period: contract.AdminAiPeriod{Key: contract.AdminAiPeriodKey(d.Period), From: d.From.UTC(), To: d.To.UTC()},
		Budget: contract.AdminAiBudget{
			Month: d.Budget.Month, CostUsd: optionalNumber(d.Budget.CostUSD), BudgetUsd: optionalInt(d.Budget.BudgetUSD), Share: optionalNumber(d.Budget.Share),
		},
		Corrections: contract.AdminDashboardCorrections{
			AnalysedItems: d.Corrections.Analysed, CorrectedItems: d.Corrections.Corrected, CorrectedShare: optionalNumber(d.Corrections.Share),
		},
		Activity: contract.AdminDashboardActivity{
			ItemsAdded: d.Activity.ItemsAdded, CandidatesShown: d.Activity.CandidatesShown,
			SavedOutfits: d.Activity.SavedOutfits, StylistMessages: d.Activity.StylistMessages,
		},
		Series: contract.AdminDashboardSeries{Unit: contract.AdminDashboardSeriesUnit(d.Unit), Buckets: []contract.AdminDashboardBucket{}},
	}
	out.Users.Total = d.Users.Total
	out.Users.NewUsers.Current, out.Users.NewUsers.Previous = d.Users.New.Current, d.Users.New.Previous
	out.Users.Active.Current, out.Users.Active.Previous = d.Users.Active.Current, optionalInt(d.Users.Active.Previous)
	out.Ai.Current, out.Ai.Previous = aiFigures(d.AI), aiFigures(d.Previous)
	for _, b := range d.Series {
		bucket := contract.AdminDashboardBucket{Start: b.Start.UTC(), NewUsers: b.NewUsers, AiCalls: []contract.AdminDashboardPartCalls{}}
		for _, c := range b.AICalls {
			bucket.AiCalls = append(bucket.AiCalls, contract.AdminDashboardPartCalls{Feature: contract.AdminDashboardPartCallsFeature(c.Feature), Calls: c.Calls})
		}
		out.Series.Buckets = append(out.Series.Buckets, bucket)
	}
	return contract.GetAdminDashboard200JSONResponse(out), nil
}
