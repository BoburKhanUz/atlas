package telegram_test

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"lookly/internal/telegram"
)

const token = telegram.Token("123456789:AAtest_token-test_token-test_token1")

// answering is a Bot API that answers every call the same.
func answering(t *testing.T, status int, body string) *telegram.Client {
	t.Helper()
	s := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(status)
		io.WriteString(w, body)
	}))
	t.Cleanup(s.Close)
	return telegram.NewClient(s.URL)
}

func TestATokenIsReadAsBotFatherShowsIt(t *testing.T) {
	t.Parallel()
	if got, ok := telegram.ParseToken("  " + string(token) + "\n"); !ok || got != token {
		t.Errorf("a good token with spaces around it: %q, %v", string(got), ok)
	}
	for _, bad := range []string{"", "123456789", ":AAtest_token-test_token-test_token1", "123456789:short",
		"123456789:AAtest_token test_token-test_token1", "123456789:AAtest_token/test_token-test_token1",
		"12ab56789:AAtest_token-test_token-test_token1", "123456789:" + strings.Repeat("a", 101)} {
		if _, ok := telegram.ParseToken(bad); ok {
			t.Errorf("%q was read as a token", bad)
		}
	}
}

// Whoever prints, logs or encodes a token by mistake gives nothing away.
func TestATokenDoesNotPrintItself(t *testing.T) {
	t.Parallel()
	var log bytes.Buffer
	slog.New(slog.NewJSONHandler(&log, nil)).Info("x", "token", token, "in", struct{ T telegram.Token }{token})
	encoded, err := json.Marshal(map[string]any{"token": token})
	if err != nil {
		t.Fatal(err)
	}
	for name, got := range map[string]string{
		"%v": fmt.Sprintf("%v", token), "String": token.String(), "%q": fmt.Sprintf("%q", token), "%#v": fmt.Sprintf("%#v", token),
		"in a struct": fmt.Sprintf("%+v", struct{ T telegram.Token }{token}), "a log": log.String(), "JSON": string(encoded),
	} {
		if strings.Contains(got, "AAtest") || strings.Contains(got, "123456789") {
			t.Errorf("%s gives the token: %s", name, got)
		}
	}
}

// Every way a call can fail: the kind of the error, and never the token,
// which is in the address the HTTP client's errors quote.
func TestAFailedCallSaysWhyWithoutTheToken(t *testing.T) {
	t.Parallel()
	gone := httptest.NewServer(http.NotFoundHandler())
	gone.Close()
	slow := httptest.NewServer(http.HandlerFunc(func(_ http.ResponseWriter, r *http.Request) {
		io.Copy(io.Discard, r.Body)
		<-r.Context().Done()
	}))
	t.Cleanup(slow.Close)
	var followed bool
	elsewhere := httptest.NewServer(http.HandlerFunc(func(http.ResponseWriter, *http.Request) { followed = true }))
	t.Cleanup(elsewhere.Close)
	redirecting := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, elsewhere.URL+r.URL.Path, http.StatusTemporaryRedirect)
	}))
	t.Cleanup(redirecting.Close)

	send := func(ctx context.Context, c *telegram.Client) error { return c.Send(ctx, token, 5, "x") }
	me := func(ctx context.Context, c *telegram.Client) error { _, err := c.Me(ctx, token); return err }
	for name, c := range map[string]struct {
		client *telegram.Client
		call   func(context.Context, *telegram.Client) error
		want   error
	}{
		"an unknown token":              {answering(t, 401, `{"ok":false,"error_code":401,"description":"Unauthorized"}`), me, telegram.ErrToken},
		"a token of another shape":      {answering(t, 404, `{"ok":false,"error_code":404,"description":"Not Found"}`), me, telegram.ErrToken},
		"a blocked bot":                 {answering(t, 403, `{"ok":false,"error_code":403,"description":"Forbidden: bot was blocked by the user"}`), send, telegram.ErrChat},
		"a chat that is gone":           {answering(t, 400, `{"ok":false,"error_code":400,"description":"Bad Request: chat not found"}`), send, telegram.ErrChat},
		"a bot that was never started":  {answering(t, 403, `{"ok":false,"error_code":403,"description":"Forbidden: bot can't initiate conversation with a user"}`), send, telegram.ErrNotStarted},
		"too many calls":                {answering(t, 429, `{"ok":false,"error_code":429,"description":"Too Many Requests: retry after 5"}`), send, telegram.ErrUnavailable},
		"too many, for how long unsaid": {answering(t, 429, `{"ok":false,"error_code":429,"description":"Too Many Requests"}`), send, telegram.ErrNotTaken},
		"a refused message":             {answering(t, 400, `{"ok":false,"error_code":400,"description":"Bad Request: message is too long"}`), send, telegram.ErrRefused},
		"an error of Telegram's":        {answering(t, 500, `{"ok":false,"error_code":500,"description":"Internal"}`), me, telegram.ErrUnavailable},
		"a page instead of JSON":        {answering(t, 502, `<html>Bad gateway</html>`), me, telegram.ErrUnavailable},
		"an answer without end":         {answering(t, 200, `{"ok":true,"result":"`+strings.Repeat("a", 300<<10)+`"}`), me, telegram.ErrUnavailable},
		"a result of another kind":      {answering(t, 200, `{"ok":true,"result":[]}`), me, telegram.ErrUnavailable},
		"a user, not a bot":             {answering(t, 200, `{"ok":true,"result":{"id":5,"is_bot":false,"username":"someone"}}`), me, telegram.ErrUnavailable},
		"nobody there":                  {telegram.NewClient(gone.URL), me, telegram.ErrUnavailable},
		"a message nobody took":         {telegram.NewClient(gone.URL), send, telegram.ErrNotTaken},
		"no answer in time":             {telegram.NewClient(slow.URL), me, telegram.ErrUnavailable},
		"a redirect":                    {telegram.NewClient(redirecting.URL), me, telegram.ErrUnavailable},
		"an address that is none":       {telegram.NewClient("http://bad host"), me, telegram.ErrUnavailable},
	} {
		ctx, cancel := context.WithTimeout(context.Background(), 300*time.Millisecond)
		err := c.call(ctx, c.client)
		cancel()
		if !errors.Is(err, c.want) {
			t.Errorf("%s: %v, want %v", name, err, c.want)
			continue
		}
		// Only what surely was not taken may be sent again.
		if again := errors.Is(err, telegram.ErrNotTaken); again && c.want != telegram.ErrNotTaken && name != "nobody there" && name != "an address that is none" && name != "too many calls" {
			t.Errorf("%s: it is said to be not taken", name)
		}
		if s := err.Error(); strings.Contains(s, "AAtest") || strings.Contains(s, "123456789") {
			t.Errorf("%s: the error gives the token: %s", name, s)
		}
	}
	if followed {
		t.Error("a redirect was followed: the token went elsewhere")
	}
}

func TestTheWebhooksState(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	got, err := answering(t, 200, `{"ok":true,"result":{"url":"https://a.example/x","pending_update_count":3,"last_error_date":1798506000,"last_error_message":"Wrong response from the webhook: 502 Bad Gateway"}}`).Webhook(ctx, token)
	if err != nil || got.URL != "https://a.example/x" || got.Pending != 3 || got.ErrorText != "Wrong response from the webhook: 502 Bad Gateway" ||
		got.ErrorAt == nil || !got.ErrorAt.Equal(time.Date(2026, 12, 29, 1, 0, 0, 0, time.UTC)) {
		t.Errorf("a failing webhook: %+v, %v", got, err)
	}
	got, err = answering(t, 200, `{"ok":true,"result":{"url":"","pending_update_count":0}}`).Webhook(ctx, token)
	if err != nil || got != (telegram.WebhookInfo{}) {
		t.Errorf("no webhook: %+v, %v", got, err)
	}
}

func TestTheWebhooksAddress(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		origin string
		real   bool
		want   string
	}{
		{"https://lookly.uz", true, "https://lookly.uz/api/v1/telegram/webhook"},
		{"https://staging.lookly.uz:8443", true, "https://staging.lookly.uz:8443/api/v1/telegram/webhook"},
		{"https://lookly.uz:3000", true, ""}, // Telegram calls four ports only
		{"http://lookly.uz", true, ""},
		{"http://localhost:3000", true, ""},
		{"", true, ""},
		{"http://localhost:3000", false, "http://localhost:3000/api/v1/telegram/webhook"},
		{"", false, ""},
	} {
		if got, ok := telegram.WebhookURL(c.origin, c.real); got != c.want || ok != (c.want != "") {
			t.Errorf("%q (real %v): %q, %v; want %q", c.origin, c.real, got, ok, c.want)
		}
	}
}
