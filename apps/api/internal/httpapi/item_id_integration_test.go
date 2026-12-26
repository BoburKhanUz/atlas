//go:build integration

package httpapi_test

import (
	"net/http"
	"strings"
	"testing"
)

// An id in the path that PostgreSQL cannot hold as text (a NUL, or bytes
// that are not UTF-8) is a bad request on every route that takes one, not
// a database error and a 500.
func TestAnIDTheDatabaseCannotHoldIsABadRequest(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	phone := a.mobileRegister(nil)
	admin := a.signedInAdmin()
	for _, id := range []string{"%00", "abc%00def", "%FF", "a%C3"} {
		for _, c := range []call{
			{method: http.MethodGet, path: "/api/v1/wardrobe/items/" + id, contract: "/api/v1/wardrobe/items/{id}", bearer: phone.accessToken},
			{method: http.MethodDelete, path: "/api/v1/outfits/" + id, contract: "/api/v1/outfits/{id}", bearer: phone.accessToken},
			{method: http.MethodGet, path: "/api/v1/stylist/conversations/" + id, contract: "/api/v1/stylist/conversations/{id}", bearer: phone.accessToken},
			{method: http.MethodGet, path: "/api/admin/v1/users/" + id, contract: "/api/admin/v1/users/{id}", cookies: adminCookies(admin)},
			{path: "/api/admin/v1/users/" + id + "/block", contract: "/api/admin/v1/users/{id}/block", body: map[string]any{"reason": "spam"}, cookies: adminCookies(admin)},
			{path: "/api/admin/v1/users/" + id + "/unblock", contract: "/api/admin/v1/users/{id}/unblock", cookies: adminCookies(admin)},
			{path: "/api/admin/v1/users/" + id + "/delete", contract: "/api/admin/v1/users/{id}/delete", body: map[string]any{"email": "a@b.uz", "code": "123456"}, cookies: adminCookies(admin)},
		} {
			if c.method == "" {
				c.method = http.MethodPost
			}
			if got := a.do(c); got.status != http.StatusBadRequest || got.body["code"] != "BAD_REQUEST" {
				t.Errorf("%s %s: %d %s, want 400 BAD_REQUEST", c.method, c.path, got.status, got.raw)
			}
		}
	}
	// As pgx writes the error: the bare number also turns up in a time or an id.
	if strings.Contains(a.logs(), "SQLSTATE 22021") {
		t.Errorf("the database saw an id it cannot hold:\n%s", a.logs())
	}
}
