package httpapi

import (
	"context"
	"errors"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/admin"
	"lookly/internal/httpapi/contract"
)

// The admin insights (P1, docs/plan/P1-admin-insights.md).

// dayFormat is a contract date.
const dayFormat = "2006-01-02"

// GetAdminAnalytics is the user analytics of the last 30 days.
func (s *Server) GetAdminAnalytics(ctx context.Context, _ contract.GetAdminAnalyticsRequestObject) (contract.GetAdminAnalyticsResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	a, err := s.s.AdminInsights.Analytics(ctx)
	if err != nil {
		return nil, err
	}
	out := contract.AdminAnalytics{
		From: a.From.Format(dayFormat), To: a.To.UTC(),
		Days: []contract.AdminAnalyticsDay{}, Retention: []contract.AdminRetentionCohort{}, Funnel: []contract.AdminFunnelStep{},
	}
	out.ActiveUsers.Today, out.ActiveUsers.Week, out.ActiveUsers.Month = a.Active.Today, a.Active.Week, a.Active.Month
	out.ActiveUsers.Stickiness = optionalNumber(a.Active.Stickiness)
	for _, d := range a.Days {
		out.Days = append(out.Days, contract.AdminAnalyticsDay{Day: d.Day.Format(dayFormat), Active: d.Active, NewUsers: d.NewUsers})
	}
	for _, c := range a.Retention {
		out.Retention = append(out.Retention, contract.AdminRetentionCohort{
			From: c.From.Format(dayFormat), To: c.To.Format(dayFormat), Size: c.Size,
			Day1: retentionDay(c.Days[0]), Day7: retentionDay(c.Days[1]), Day30: retentionDay(c.Days[2]),
		})
	}
	out.Clients.Web, out.Clients.Mobile = a.Web, a.Mobile
	for _, f := range a.Funnel {
		out.Funnel = append(out.Funnel, contract.AdminFunnelStep{Step: contract.AdminFunnelStepStep(f.Step), Users: f.Users, Share: optionalNumber(f.Share)})
	}
	pc := a.PurchaseChecks
	out.PurchaseChecks = contract.AdminPurchaseChecks{
		Days: []contract.AdminPurchaseCheckDay{}, Checks: pc.Checks, Ready: pc.Ready, Added: pc.Added, AddedShare: optionalNumber(pc.AddedShare),
	}
	for _, d := range pc.Days {
		out.PurchaseChecks.Days = append(out.PurchaseChecks.Days, contract.AdminPurchaseCheckDay{Day: d.Day.Format(dayFormat), Checks: d.Checks, Ready: d.Ready, Added: d.Added})
	}
	return contract.GetAdminAnalytics200JSONResponse(out), nil
}

func retentionDay(d admin.RetentionDay) contract.AdminRetentionDay {
	out := contract.AdminRetentionDay{Users: nullable.NewNullNullable[int](), Share: optionalNumber(d.Share)}
	if d.Users != nil {
		out.Users = nullable.NewNullableWithValue(*d.Users)
	}
	return out
}

// GetAdminClientErrors is the client error statistics of a period. The gate
// has already put the query in canonical form (AdminPeriodQuery).
func (s *Server) GetAdminClientErrors(ctx context.Context, request contract.GetAdminClientErrorsRequestObject) (contract.GetAdminClientErrorsResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	period := request.Params.Period
	if period == nil {
		return nil, errors.New("client errors: the gate gave no period")
	}
	st, err := s.s.AdminInsights.ClientErrors(ctx, string(*period))
	if err != nil {
		return nil, err
	}
	out := contract.AdminClientErrors{
		Period: adminPeriod(st.Period, st.From, st.To), Reports: periodCount(st.Reports), Fatal: st.Fatal,
		Groups: []contract.AdminClientErrorGroup{},
	}
	for _, p := range st.Platforms {
		out.Platforms = append(out.Platforms, struct {
			Platform contract.AdminClientErrorsPlatformsPlatform `json:"platform"`
			Reports  int                                         `json:"reports"`
		}{contract.AdminClientErrorsPlatformsPlatform(p.Platform), p.Reports})
	}
	out.AppVersions = make([]struct {
		AppVersion string `json:"appVersion"`
		Reports    int    `json:"reports"`
	}, len(st.AppVersions))
	for i, v := range st.AppVersions {
		out.AppVersions[i].AppVersion, out.AppVersions[i].Reports = v.AppVersion, v.Reports
	}
	out.Series.Unit, out.Series.Buckets = contract.AdminClientErrorsSeriesUnit(st.Unit), []contract.AdminClientErrorBucket{}
	for _, b := range st.Series {
		out.Series.Buckets = append(out.Series.Buckets, contract.AdminClientErrorBucket{Start: b.Start.UTC(), Reports: b.Reports})
	}
	for _, g := range st.Groups {
		out.Groups = append(out.Groups, contract.AdminClientErrorGroup{
			Platform: contract.AdminClientErrorGroupPlatform(g.Platform), Kind: contract.AdminClientErrorGroupKind(g.Kind),
			ErrorType: g.ErrorType, Message: g.Message, Reports: g.Reports, Fatal: g.Fatal, LastAt: g.LastAt, AppVersion: g.AppVersion,
		})
	}
	return contract.GetAdminClientErrors200JSONResponse(out), nil
}
