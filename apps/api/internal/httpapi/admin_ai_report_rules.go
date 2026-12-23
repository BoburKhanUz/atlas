package httpapi

import (
	"encoding/json"
	"net/url"
	"strconv"

	"lookly/internal/aireports"
	"lookly/internal/apierr"
)

// AdminAiReportsQuery is the query of GET /api/admin/v1/ai-reports: the
// status (open by default, reviewed or all), the kind (every kind when
// absent) and the page (1 to 10000).
func AdminAiReportsQuery(query url.Values) (url.Values, *apierr.Error) {
	v := &validation{issues: new([]apierr.Detail), members: map[string]json.RawMessage{}}
	for _, name := range []string{"status", "kind"} {
		if values, ok := query[name]; ok {
			encoded, _ := json.Marshal(values[0]) // a string always encodes
			v.members[name] = encoded
		}
	}
	section := map[string]any{}
	v.choice(section, "status", []string{"open", "reviewed", "all"}, false)
	v.choice(section, "kind", aireports.Kinds, false)
	out := url.Values{}
	status, ok := section["status"].(string)
	if !ok {
		status = "open"
	}
	out.Set("status", status)
	if kind, ok := section["kind"].(string); ok {
		out.Set("kind", kind)
	}
	page := 1
	if values, ok := query["page"]; ok {
		if n, ok := v.coercedInteger("page", values[0], 1, 10000); ok {
			page = n
		}
	}
	out.Set("page", strconv.Itoa(page))
	if issues := *v.issues; len(issues) > 0 {
		return nil, apierr.Validation(issues[0].Message, issues[:min(len(issues), 20)]...)
	}
	return out, nil
}
