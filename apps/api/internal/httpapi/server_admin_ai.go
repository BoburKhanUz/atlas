package httpapi

import (
	"context"
	"errors"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/admin"
	"lookly/internal/httpapi/contract"
)

// GetAdminAiCentre is the AI centre of a period (story 19). The gate has
// already put the query in canonical form (AdminPeriodQuery).
func (s *Server) GetAdminAiCentre(ctx context.Context, request contract.GetAdminAiCentreRequestObject) (contract.GetAdminAiCentreResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	// The gate has put the period in every request (AdminPeriodQuery).
	period := request.Params.Period
	if period == nil {
		return nil, errors.New("ai centre: the gate gave no period")
	}
	c, err := s.s.AdminAI.Read(ctx, string(*period))
	if err != nil {
		return nil, err
	}
	out := contract.AdminAiCentre{
		Period:   adminPeriod(c.Period, c.From, c.To),
		Totals:   aiFigures(c.Totals),
		Previous: aiFigures(c.Previous),
		Parts:    []contract.AdminAiPart{}, Models: []contract.AdminAiModel{}, RecentFailures: []contract.AdminAiFailure{},
		Latency: []contract.AdminAiLatency{}, ErrorCodes: []contract.AdminAiErrorCode{},
		Budget: contract.AdminAiBudget{
			Month: c.Budget.Month, CostUsd: optionalNumber(c.Budget.CostUSD), BudgetUsd: optionalInt(c.Budget.BudgetUSD), Share: optionalNumber(c.Budget.Share),
		},
		Settings: contract.AdminAiSettings{
			Routes: []contract.AdminAiRoute{}, Keys: []contract.AdminAiKey{}, DailyLimits: []contract.AdminAiLimit{},
		},
	}
	versions := &out.Settings.PromptVersions
	versions.Stylist, versions.ClothingAnalysis = c.Settings.Prompts.Stylist, c.Settings.Prompts.ClothingAnalysis
	versions.OutfitRanking, versions.OutfitEngine = c.Settings.Prompts.OutfitRanking, c.Settings.Prompts.OutfitEngine
	versions.ColorAnalysis = c.Settings.Prompts.ColorAnalysis
	for _, p := range c.Parts {
		out.Parts = append(out.Parts, contract.AdminAiPart{Feature: contract.AdminAiPartFeature(p.Feature), Figures: aiFigures(p.Figures)})
	}
	for _, m := range c.Models {
		out.Models = append(out.Models, contract.AdminAiModel{Provider: m.Provider, Model: m.Model, Figures: aiFigures(m.Figures)})
	}
	for _, f := range c.RecentFailures {
		out.RecentFailures = append(out.RecentFailures, contract.AdminAiFailure{
			At: f.At.UTC(), Feature: contract.AdminAiFailureFeature(f.Feature), Provider: f.Provider, Model: f.Model,
			Outcome: contract.AdminAiFailureOutcome(f.Outcome), ErrorCode: f.ErrorCode, LatencyMs: f.LatencyMs,
		})
	}
	for _, l := range c.Latency {
		out.Latency = append(out.Latency, contract.AdminAiLatency{
			Feature: contract.AdminAiLatencyFeature(l.Feature), Calls: l.Calls, P50Ms: optionalInt(l.P50), P95Ms: optionalInt(l.P95),
		})
	}
	for _, e := range c.ErrorCodes {
		out.ErrorCodes = append(out.ErrorCodes, contract.AdminAiErrorCode{
			Feature: contract.AdminAiErrorCodeFeature(e.Feature), Outcome: contract.AdminAiErrorCodeOutcome(e.Outcome), ErrorCode: e.ErrorCode, Calls: e.Calls,
		})
	}
	for _, r := range c.Settings.Routes {
		out.Settings.Routes = append(out.Settings.Routes, contract.AdminAiRoute{Feature: contract.AdminAiRouteFeature(r.Feature), Provider: r.Provider, Model: r.Model})
	}
	for _, k := range c.Settings.Keys {
		out.Settings.Keys = append(out.Settings.Keys, contract.AdminAiKey{Provider: k.Provider, Set: k.Set})
	}
	for _, l := range c.Settings.DailyLimits {
		out.Settings.DailyLimits = append(out.Settings.DailyLimits, contract.AdminAiLimit{Feature: contract.AdminAiLimitFeature(l.Feature), Limit: l.Limit, PremiumLimit: l.Premium})
	}
	return contract.GetAdminAiCentre200JSONResponse(out), nil
}

func aiFigures(f admin.AIFigures) contract.AdminAiFigures {
	return contract.AdminAiFigures{
		Calls: f.Calls, Failures: f.Failures, FailureShare: optionalNumber(f.FailureShare), AvgLatencyMs: optionalInt(f.AvgLatencyMs),
		InputTokens: int(f.InputTokens), OutputTokens: int(f.OutputTokens), CostUsd: optionalNumber(f.CostUSD),
	}
}

func optionalNumber(v *float64) nullable.Nullable[float64] {
	if v == nil {
		return nullable.NewNullNullable[float64]()
	}
	return nullable.NewNullableWithValue(*v)
}

func optionalInt(v *int) nullable.Nullable[int] {
	if v == nil {
		return nullable.NewNullNullable[int]()
	}
	return nullable.NewNullableWithValue(*v)
}
