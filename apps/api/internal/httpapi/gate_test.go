package httpapi_test

import (
	"encoding/json"
	"os"
	"slices"
	"strings"
	"testing"

	"lookly/internal/contracttest"
	"lookly/internal/httpapi"
)

// The gate's table says who may call each route; the contract says the same
// in its "security" field. They must agree for every route the server
// serves: a route the contract secures can never be public here.
func TestTheGateTableAgreesWithTheContract(t *testing.T) {
	t.Parallel()
	raw, err := os.ReadFile(contracttest.RepoPath("docs/api/openapi.json"))
	if err != nil {
		t.Fatal(err)
	}
	var doc struct {
		Paths map[string]map[string]struct {
			OperationID string                `json:"operationId"`
			Security    []map[string][]string `json:"security"`
			AdminRole   string                `json:"x-admin-role"`
		} `json:"paths"`
	}
	if err := json.Unmarshal(raw, &doc); err != nil {
		t.Fatal(err)
	}
	// What the contract says, for every operation.
	contract := map[string]string{}
	for path, item := range doc.Paths {
		for method, op := range item {
			access := "required"
			admin := slices.ContainsFunc(op.Security, func(s map[string][]string) bool { _, ok := s["adminCookie"]; return ok })
			switch {
			// The admin panel's routes (B8) name the admin cookie and the
			// role (x-admin-role) the gate requires.
			case admin && op.AdminRole == "sign-in":
				access = "admin sign-in"
			case admin && op.AdminRole == "admin":
				access = "admin"
			case admin && op.AdminRole == "super_admin":
				access = "super admin"
			case admin:
				access = "admin without x-admin-role"
			case strings.HasPrefix(path, "/api/admin/") && len(op.Security) > 0:
				access = "an admin route secured by a user's credentials"
			case len(op.Security) == 0:
				access = "public"
			case slices.ContainsFunc(op.Security, func(s map[string][]string) bool { return len(s) == 0 }):
				access = "optional" // an empty requirement among the alternatives
			}
			contract[strings.ToUpper(method)+" "+path] = access
		}
	}
	// The routes that stay open to a user whose consent is out of date: to
	// see who they are (and that consent is required), to accept the texts,
	// to see and withdraw the AI consents (a withdrawal waits for nothing),
	// and to delete the account instead.
	exempt := []string{"GET /api/v1/auth/me", "POST /api/v1/legal/consent", "GET /api/v1/consents", "PUT /api/v1/consents/{kind}", "DELETE /api/v1/account"}

	rules := httpapi.RouteRules()
	for pattern, rule := range rules {
		want, known := contract[pattern]
		if !known {
			t.Errorf("%s is in the gate's table and not in the contract", pattern)
			continue
		}
		if slices.Contains(exempt, pattern) {
			want += " exempt"
		}
		if rule != want {
			t.Errorf("%s: the gate says %q, the contract %q", pattern, rule, want)
		}
	}
	for _, pattern := range exempt {
		if _, listed := rules[pattern]; !listed {
			t.Errorf("%s is exempt from the consent check and missing from the gate's table", pattern)
		}
	}
	// Every route the server serves is in the table, so that what is public
	// is public on purpose (anything else is closed by default).
	served := httpapi.ServedRoutes()
	if len(served) < 6 {
		t.Fatalf("the generated router serves %v", served)
	}
	for _, pattern := range served {
		if _, known := contract[pattern]; !known {
			t.Errorf("the router serves %s, which is not in the contract", pattern)
		}
		if _, listed := rules[pattern]; !listed && contract[pattern] != "required" {
			t.Errorf("%s is %s in the contract and not in the gate's table: it would need a session", pattern, contract[pattern])
		}
	}
	for pattern := range rules {
		if !slices.Contains(served, pattern) {
			t.Errorf("%s is in the gate's table and not served", pattern)
		}
	}
}

// The routes that need both AI consents are the ones whose 403 the contract
// documents with AI_CONSENT_REQUIRED.
func TestTheRoutesThatNeedTheAIConsentsAreTheContracts(t *testing.T) {
	t.Parallel()
	raw, err := os.ReadFile("contract/openapi.json")
	if err != nil {
		t.Fatal(err)
	}
	var doc struct {
		Paths map[string]map[string]struct {
			Responses map[string]struct {
				Codes []string `json:"x-error-codes"`
			} `json:"responses"`
		} `json:"paths"`
	}
	if err := json.Unmarshal(raw, &doc); err != nil {
		t.Fatal(err)
	}
	var want []string
	for path, item := range doc.Paths {
		for method, op := range item {
			for status, r := range op.Responses {
				if !slices.Contains(r.Codes, "AI_CONSENT_REQUIRED") {
					continue
				}
				if status != "403" {
					t.Errorf("%s %s documents AI_CONSENT_REQUIRED under %s", method, path, status)
				}
				want = append(want, strings.ToUpper(method)+" "+path)
			}
		}
	}
	slices.Sort(want)
	if got := httpapi.AIRoutes(); len(want) != 6 || !slices.Equal(got, want) {
		t.Errorf("the gate asks for the AI consents on %v, the contract on %v", got, want)
	}
}
