package httpapi

import (
	"context"
	"time"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/admin"
	"lookly/internal/appsettings"
	"lookly/internal/httpapi/contract"
)

// GetAdminStatus is the system status (B8.7c) for both roles.
func (s *Server) GetAdminStatus(ctx context.Context, _ contract.GetAdminStatusRequestObject) (contract.GetAdminStatusResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	st, err := s.s.AdminStatus.Read(ctx)
	if err != nil {
		return nil, err
	}
	var out contract.AdminSystemStatus
	out.CheckedAt = st.CheckedAt
	out.Api.State, out.Api.Version, out.Api.StartedAt = contract.AdminStatusState(st.API.State), st.API.Version, st.API.StartedAt
	out.Database.State, out.Database.PingMs = contract.AdminStatusState(st.Database.State), optionalMs(st.Database.PingMs)
	out.Worker.State, out.Worker.LeaderUntil, out.Worker.BeatAt = contract.AdminStatusState(st.Worker.State), optionalTime(st.Worker.LeaderUntil), optionalTime(st.Worker.BeatAt)
	out.Storage.State, out.Storage.CheckMs, out.Storage.CheckedAt = contract.AdminStatusState(st.Storage.State), optionalMs(st.Storage.CheckMs), st.Storage.CheckedAt
	out.Openai.State, out.Openai.Calls, out.Openai.Failed, out.Openai.MedianMs = contract.AdminStatusState(st.OpenAI.State), st.OpenAI.Calls, st.OpenAI.Failed, optionalMs(st.OpenAI.MedianMs)
	out.Jobs = make([]contract.AdminStatusJob, 0, len(st.Jobs))
	for _, j := range st.Jobs {
		out.Jobs = append(out.Jobs, contract.AdminStatusJob{
			Kind: contract.AdminStatusJobKind(j.Kind), IntervalMinutes: int(j.Interval / time.Minute),
			LastSuccessAt: optionalTime(j.LastSuccess), State: contract.AdminStatusState(j.State),
		})
	}
	out.Queue.Waiting, out.Queue.Retrying, out.Queue.Failed24h = st.Queue.Waiting, st.Queue.Retrying, st.Queue.Failed
	out.Versions.Server, out.Versions.Schema, out.Versions.MinAppVersion = st.Versions.Server, int(st.Versions.Schema), optionalText(st.Versions.MinApp)
	// The app's policy as the gate uses it now (docs/plan/P0-app-policy.md).
	policy := s.appPolicy(ctx)
	out.Versions.Android = versionText(policy.Policy.EnforcedMinimum(appsettings.Android))
	out.Versions.Ios = versionText(policy.Policy.EnforcedMinimum(appsettings.IOS))
	out.AppPolicy.State = contract.AdminStatusState(admin.AppPolicyState(policy))
	out.AppPolicy.Policy = contract.AdminSystemStatusAppPolicyPolicy(policy.State)
	out.AppPolicy.Since = nullable.NewNullNullable[time.Time]()
	if !policy.Since.IsZero() {
		out.AppPolicy.Since = nullable.NewNullableWithValue(policy.Since.UTC())
	}
	out.AppPolicy.InvalidKeys = policy.Policy.Invalid
	if out.AppPolicy.InvalidKeys == nil {
		out.AppPolicy.InvalidKeys = []string{}
	}
	return contract.GetAdminStatus200JSONResponse(out), nil
}

// optionalMs is a measured time in milliseconds, or null.
func optionalMs(ms *int64) nullable.Nullable[int] {
	if ms == nil {
		return nullable.NewNullNullable[int]()
	}
	return nullable.NewNullableWithValue(int(*ms))
}
