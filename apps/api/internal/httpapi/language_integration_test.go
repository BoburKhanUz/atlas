//go:build integration

// B10 (docs/plan/B10.md): the API answers in Uzbek, English or Russian.
// Through the real router, gate and services on a real PostgreSQL; every
// response is checked against the contract (api.do).

package httpapi_test

import (
	"net/http"
	"testing"
)

// TestRefusalsAreInTheRequestsLanguage: Accept-Language picks the language
// of a refusal's message and details; the code and the status stay.
func TestRefusalsAreInTheRequestsLanguage(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	cases := []struct{ accept, missing, invalid string }{
		{"", "Noto‘g‘ri kirish: kutilgan string, qabul qilingan undefined", "Email yoki parol noto‘g‘ri"},
		{"en-GB,en;q=0.9", "Invalid input: expected string, received undefined", "Incorrect email or password"},
		{"ru", "Неверный ввод: ожидался тип «строка», получен тип «undefined»", "Неверный email или пароль"},
		{"fr-FR", "Noto‘g‘ri kirish: kutilgan string, qabul qilingan undefined", "Email yoki parol noto‘g‘ri"},
	}
	for _, c := range cases {
		headers := map[string]string{}
		if c.accept != "" {
			headers["Accept-Language"] = c.accept
		}
		// A body rule's refusal: the member named, the message translated.
		got := a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": "a@lookly.uz"}, headers: headers})
		a.refusedOn(got, "password", c.missing)
		// A service's refusal.
		got = a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": "nobody@lookly.uz", "password": "Parol-2026"}, headers: headers})
		wantError(t, got, http.StatusUnauthorized, "UNAUTHORIZED", c.invalid)
	}
}

// TestTheAdminAPIIsInUzbekWhateverTheBrowserSays: the panel is a Uzbek
// page, and a browser sends its own language with every request.
func TestTheAdminAPIIsInUzbekWhateverTheBrowserSays(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	got := a.do(call{path: "/api/admin/v1/auth/login", body: map[string]any{"email": adminEmail, "password": "Boshqa-parol-2026"},
		headers: map[string]string{"Accept-Language": "ru-RU,ru;q=0.9"}})
	wantError(t, got, http.StatusUnauthorized, "UNAUTHORIZED", "E-mail yoki parol noto‘g‘ri")
}
