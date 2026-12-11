package contracttest

import (
	"slices"
	"testing"
)

// The validator must reject what the contract forbids, including 3.1
// keywords (const, oneOf by const) and the lookahead email pattern.
func TestTheValidatorEnforcesTheContract(t *testing.T) {
	t.Parallel()
	cases := []struct {
		schema, body string
		ok           bool
	}{
		{"ErrorResponse", `{"error":"x","code":"NOT_FOUND","requestId":"r"}`, true},
		{"ErrorResponse", `{"error":"x","code":"NOPE"}`, false},
		{"ErrorResponse", `{"error":"x","code":"NOT_FOUND","extra":1}`, false},
		{"ErrorResponse", `{"code":"NOT_FOUND"}`, false},
		{"HealthResponse", `{"status":"ok","database":"ok","version":"1"}`, true},
		{"HealthResponse", `{"status":"fine","database":"ok","version":"1"}`, false},
		{"ImageObject", `{"id":"i","url":"u","thumbnailUrl":null,"urlExpiresAt":"2026-01-01T00:00:00Z","isPrimary":true,"width":null,"height":null}`, true},
		{"ImageObject", `{"id":"i","url":"u","thumbnailUrl":5,"urlExpiresAt":"2026-01-01T00:00:00Z","isPrimary":true,"width":null,"height":null}`, false},
		{"ColorProfileResponse", `{"status":"not_analyzed","colorProfile":null,"message":"m"}`, true},
		{"ColorProfileResponse", `{"status":"bogus","colorProfile":null,"message":"m"}`, false},
		{"OkResponse", `{"ok":true}`, true},
		{"OkResponse", `{"ok":false}`, false},
		{"LoginRequest", `{"email":"a@b.uz","password":"x"}`, true},
		{"LoginRequest", `{"email":".a@b.uz","password":"x"}`, false},
		{"LoginRequest", `{"email":"a..b@b.uz","password":"x"}`, false},
		// The version answer: a server without the P0 policy sends
		// minimumVersion alone; minimumVersion is always required.
		{"AppVersionResponse", `{"minimumVersion":"1.2.0"}`, true},
		{"AppVersionResponse", `{"minimumVersion":null}`, true},
		{"AppVersionResponse", `{"latestVersion":"1.2.0"}`, false},
		{"AppVersionResponse", `{"minimumVersion":"1.2.0","maintenance":null}`, false},
		{"AppVersionResponse", `{"minimumVersion":"1.2.0","latestVersion":"1.2"}`, false},
	}
	for _, c := range cases {
		schema := Document(t).Components.Schemas[c.schema].Value
		if err := visit(schema, []byte(c.body)); (err == nil) != c.ok {
			t.Errorf("%s %s: want ok=%v, got err=%v", c.schema, c.body, c.ok, err)
		}
	}
}

// The client error statistics serve stored reports as they were accepted:
// the kinds and platforms a report may have are the ones the admin answer
// may show (docs/plan/P1-admin-insights.md), or a stored report would break
// the admin page's contract.
func TestTheClientErrorStatisticsShowEveryKindAReportMayHave(t *testing.T) {
	t.Parallel()
	schemas := Document(t).Components.Schemas
	enum := func(schema, property string) []string {
		var out []string
		for _, v := range schemas[schema].Value.Properties[property].Value.Enum {
			out = append(out, v.(string))
		}
		slices.Sort(out)
		return out
	}
	for _, property := range []string{"kind", "platform"} {
		if report, group := enum("ClientErrorReport", property), enum("AdminClientErrorGroup", property); !slices.Equal(report, group) || len(report) == 0 {
			t.Errorf("%s: a report may have %v, the admin answer shows %v", property, report, group)
		}
	}
}

// An error answer must carry one of the codes the contract lists for its
// status: the apps act on those codes.
func TestAnErrorCodeMustBeListedForItsStatus(t *testing.T) {
	t.Parallel()
	responses := Document(t).Paths.Find("/api/v1/account").GetOperation("DELETE").Responses
	cases := []struct {
		status int
		body   string
		ok     bool
	}{
		{503, `{"error":"x","code":"SESSION_BUSY","requestId":"r"}`, true},
		{503, `{"error":"x","code":"MAINTENANCE","requestId":"r"}`, true},
		{503, `{"error":"x","code":"AI_UNAVAILABLE","requestId":"r"}`, false},
		{401, `{"error":"x","requestId":"r"}`, false},
	}
	for _, c := range cases {
		err := listedCode(responses.Status(c.status).Value.Extensions, []byte(c.body))
		if (err == nil) != c.ok {
			t.Errorf("%d %s: want ok=%v, got err=%v", c.status, c.body, c.ok, err)
		}
	}
	// A status without a list (a success) is not checked.
	if err := listedCode(responses.Status(200).Value.Extensions, []byte(`{"ok":true}`)); err != nil {
		t.Errorf("200: %v", err)
	}
}

// A code list that holds something other than codes is a broken contract,
// never a pass for a body without a code.
func TestAnErrorCodeListMustHoldCodes(t *testing.T) {
	t.Parallel()
	for _, list := range []any{"SESSION_BUSY", []any{1}, []any{nil}} {
		if err := listedCode(map[string]any{"x-error-codes": list}, []byte(`{"error":"x"}`)); err == nil {
			t.Errorf("%#v passed", list)
		}
	}
}
