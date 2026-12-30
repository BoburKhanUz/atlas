package sms_test

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"reflect"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/config"
	"lookly/internal/sms"
)

// ogKey is the app key of the tests; noSecrets looks for "s3cret".
const ogKey = "sk_s3cret"

// ogQueued is the gateway's answer to a new message, as its API
// description shows it (the text is never returned).
const ogQueued = `{"id":"3f8a1c52-7d0e-4b8e-9a51-2f6d7c1e9b40","phone":"+998901234567","kind":"transactional",` +
	`"status":"queued","provider":"device","segments":1,"attempts":0,"error_code":null,` +
	`"queued_at":"2026-12-08T10:00:00Z","sent_at":null,"delivered_at":null}`

// ogRequest is what the fake gateway received.
type ogRequest struct {
	method, path, query string
	header              http.Header
	body                []byte
}

// ogFake is the onlinegroup gateway: it records each request and answers
// as answer says (status and body), echoing the number, the text and the
// key in its refusals, as a careless service could.
type ogFake struct {
	mu       sync.Mutex
	requests []ogRequest
}

func (f *ogFake) server(t *testing.T, answer http.HandlerFunc) *httptest.Server {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body, _ := io.ReadAll(r.Body)
		f.mu.Lock()
		f.requests = append(f.requests, ogRequest{r.Method, r.URL.Path, r.URL.RawQuery, r.Header.Clone(), body})
		f.mu.Unlock()
		r.Body = io.NopCloser(bytes.NewReader(body))
		answer(w, r)
	}))
	t.Cleanup(srv.Close)
	return srv
}

func (f *ogFake) count() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.requests)
}

// answerWith answers status with body; a refusal's body repeats what was
// sent.
func answerWith(status int, body string) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if body == "" && status >= 400 {
			raw, _ := io.ReadAll(r.Body)
			body = `{"detail":"rad etildi: ` + strings.ReplaceAll(string(raw), `"`, `'`) + ` ` + r.Header.Get("X-API-Key") + `"}`
		}
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(status)
		_, _ = io.WriteString(w, body)
	}
}

func newOnlineGroup(t *testing.T, f *ogFake, answer http.HandlerFunc) *sms.OnlineGroup {
	t.Helper()
	srv := f.server(t, answer)
	g := sms.NewOnlineGroup(srv.URL, ogKey)
	g.Client = srv.Client()
	g.Client.Timeout = 2 * time.Second
	return g
}

func TestOnlineGroupSendsTheDocumentedRequest(t *testing.T) {
	t.Parallel()
	f := &ogFake{}
	g := newOnlineGroup(t, f, answerWith(http.StatusCreated, ogQueued))
	if err := g.Send(context.Background(), phone, sms.CodeText("123456")); err != nil {
		t.Fatal(err)
	}
	if f.count() != 1 {
		t.Fatalf("%d requests", f.count())
	}
	r := f.requests[0]
	if r.method != http.MethodPost || r.path != "/v1/sms" || r.query != "" {
		t.Errorf("request %s %s?%s", r.method, r.path, r.query)
	}
	if got := r.header.Get("X-API-Key"); got != ogKey {
		t.Errorf("X-API-Key %q", got)
	}
	if got := r.header.Get("Content-Type"); got != "application/json" {
		t.Errorf("Content-Type %q", got)
	}
	// The key goes only in X-API-Key (the gateway knows no other way); no
	// Idempotency-Key is sent (see OnlineGroup).
	for _, h := range []string{"Authorization", "Cookie", "Idempotency-Key"} {
		if v, ok := r.header[h]; ok {
			t.Errorf("header %s sent: %q", h, v)
		}
	}
	var body map[string]any
	dec := json.NewDecoder(bytes.NewReader(r.body))
	dec.UseNumber()
	if err := dec.Decode(&body); err != nil {
		t.Fatalf("body %q: %v", r.body, err)
	}
	want := map[string]any{
		"phone":       "+998901234567",
		"text":        "Lookly kodingiz: 123456. Uni hech kimga bermang.",
		"kind":        "transactional",
		"ttl_seconds": json.Number("300"), // the code's 5 minutes
	}
	if !reflect.DeepEqual(body, want) {
		t.Errorf("body %s, want %v", r.body, want)
	}
}

func TestNewPicksOnlineGroup(t *testing.T) {
	t.Parallel()
	s, ok := sms.New(config.SMS{Provider: config.SMSOnlineGroup, OnlineGroupAPIKey: ogKey, OnlineGroupBaseURL: "https://sms.onlinegroup.uz"}).(*sms.OnlineGroup)
	if !ok || s.BaseURL != "https://sms.onlinegroup.uz" || s.APIKey != ogKey || s.Client == nil || s.Client.Timeout != 10*time.Second {
		t.Errorf("onlinegroup: %T %+v", s, s)
	}
	// The gateway drops a message it could not send within the code's
	// lifetime (accounts.PhoneCodeTTL, pinned by an accounts test).
	if sms.OnlineGroupTTL != 5*time.Minute {
		t.Errorf("ttl %s", sms.OnlineGroupTTL)
	}
}

// A message is accepted when the gateway answers 201 (queued) or 200 (the
// same message again); a refusal (4xx, 429 included) or a connection never
// made is definitely not sent; anything else leaves the outcome unknown
// (Sender). Every error is free of the number, the text and the key.
func TestOnlineGroupOutcomes(t *testing.T) {
	t.Parallel()
	closed := httptest.NewServer(http.NotFoundHandler())
	closedURL := closed.URL
	closed.Close()

	type outcome int
	const (
		accepted outcome = iota
		notSent
		unknown
	)
	cases := []struct {
		name string
		// answer is the gateway's handler; send overrides the whole call.
		answer http.HandlerFunc
		send   func(t *testing.T, f *ogFake) error
		want   outcome
	}{
		{name: "201 queued", answer: answerWith(http.StatusCreated, ogQueued), want: accepted},
		{name: "200 the same message again", answer: answerWith(http.StatusOK, ogQueued), want: accepted},
		{name: "400 bad request", answer: answerWith(http.StatusBadRequest, ""), want: notSent},
		{name: "401 no or wrong key", answer: answerWith(http.StatusUnauthorized, `{"detail":"API kalit noto'g'ri"}`), want: notSent},
		{name: "403 key deleted or scope missing", answer: answerWith(http.StatusForbidden, ""), want: notSent},
		{name: "404", answer: answerWith(http.StatusNotFound, ""), want: notSent},
		{name: "422 not an Uzbek number", answer: answerWith(http.StatusUnprocessableEntity,
			`{"detail":[{"type":"value_error","loc":["body","phone"],"msg":"Value error, O'zbekiston raqami emas: '+998901234567'"}]}`), want: notSent},
		{name: "429 over the limit", answer: answerWith(http.StatusTooManyRequests, `{"detail":"Juda ko'p so'rov"}`), want: notSent},
		{name: "500", answer: answerWith(http.StatusInternalServerError, ""), want: unknown},
		{name: "502", answer: answerWith(http.StatusBadGateway, "<html>bad gateway</html>"), want: unknown},
		{name: "503", answer: answerWith(http.StatusServiceUnavailable, ""), want: unknown},
		{name: "202, an answer the gateway does not document", answer: answerWith(http.StatusAccepted, ogQueued), want: unknown},
		{name: "201 that is not JSON", answer: answerWith(http.StatusCreated, "<html>ok</html>"), want: unknown},
		{name: "201 without a message id", answer: answerWith(http.StatusCreated, `{"status":"queued"}`), want: unknown},
		{name: "201 longer than an answer can be", answer: func(w http.ResponseWriter, _ *http.Request) {
			// Valid JSON with an id, but over the size read: never read whole.
			w.WriteHeader(http.StatusCreated)
			_, _ = io.WriteString(w, `{"id":"3f8a1c52-7d0e-4b8e-9a51-2f6d7c1e9b40","pad":"`+strings.Repeat("a", 1<<20)+`"}`)
		}, want: unknown},
		{name: "201 cut in the middle of its answer", answer: func(w http.ResponseWriter, _ *http.Request) {
			w.Header().Set("Content-Length", "500")
			w.WriteHeader(http.StatusCreated)
			_, _ = io.WriteString(w, `{"id":"3f8a1c52`)
			w.(http.Flusher).Flush()
			conn, _, err := w.(http.Hijacker).Hijack()
			if err == nil {
				_ = conn.Close()
			}
		}, want: unknown},
		{name: "the connection cut before an answer", answer: func(w http.ResponseWriter, _ *http.Request) {
			conn, _, err := w.(http.Hijacker).Hijack()
			if err == nil {
				_ = conn.Close()
			}
		}, want: unknown},
		{name: "a redirect (307) to a refusal is not followed", send: func(t *testing.T, f *ogFake) error {
			g := newOnlineGroup(t, f, func(w http.ResponseWriter, r *http.Request) {
				if r.URL.Path == "/v1/refused" {
					t.Error("the redirect was followed")
					w.WriteHeader(http.StatusBadRequest)
					return
				}
				http.Redirect(w, r, "/v1/refused", http.StatusTemporaryRedirect)
			})
			err := g.Send(context.Background(), phone, sms.CodeText("123456"))
			if f.count() != 1 {
				t.Errorf("%d requests", f.count())
			}
			return err
		}, want: unknown},
		{name: "no answer before the deadline", send: func(t *testing.T, f *ogFake) error {
			g := newOnlineGroup(t, f, hangUp)
			ctx, cancel := context.WithTimeout(context.Background(), 200*time.Millisecond)
			defer cancel()
			return g.Send(ctx, phone, sms.CodeText("123456"))
		}, want: unknown},
		{name: "no answer within the client's timeout", send: func(t *testing.T, f *ogFake) error {
			g := newOnlineGroup(t, f, hangUp)
			g.Client.Timeout = 200 * time.Millisecond
			return g.Send(context.Background(), phone, sms.CodeText("123456"))
		}, want: unknown},
		{name: "the gateway cannot be reached", send: func(_ *testing.T, _ *ogFake) error {
			return sms.NewOnlineGroup(closedURL, ogKey).Send(context.Background(), phone, sms.CodeText("123456"))
		}, want: notSent},
		{name: "the proxy cannot be reached", send: func(t *testing.T, _ *ogFake) error {
			proxy, err := url.Parse(closedURL)
			if err != nil {
				t.Fatal(err)
			}
			g := sms.NewOnlineGroup("http://sms.onlinegroup.test", ogKey)
			g.Client = &http.Client{Timeout: 2 * time.Second, Transport: &http.Transport{Proxy: http.ProxyURL(proxy)}}
			return g.Send(context.Background(), phone, sms.CodeText("123456"))
		}, want: notSent},
		{name: "not a number: nothing is asked", send: func(t *testing.T, f *ogFake) error {
			g := newOnlineGroup(t, f, answerWith(http.StatusCreated, ogQueued))
			err := g.Send(context.Background(), "+79161234567", sms.CodeText("123456"))
			if f.count() != 0 {
				t.Errorf("%d requests for a foreign number", f.count())
			}
			return err
		}, want: notSent},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			f := &ogFake{}
			var err error
			if c.send != nil {
				err = c.send(t, f)
			} else {
				err = newOnlineGroup(t, f, c.answer).Send(context.Background(), phone, sms.CodeText("123456"))
				if f.count() != 1 {
					t.Errorf("%d requests, want 1 (no retry)", f.count())
				}
			}
			switch c.want {
			case accepted:
				if err != nil {
					t.Errorf("not accepted: %v", err)
				}
			case notSent:
				if !errors.Is(err, sms.ErrNotSent) {
					t.Errorf("want definitely not sent, got %v", err)
				}
			case unknown:
				if err == nil || errors.Is(err, sms.ErrNotSent) {
					t.Errorf("want an unknown outcome, got %v", err)
				}
			}
			noSecrets(t, err)
			if err != nil && strings.Contains(err.Error(), ogKey) {
				t.Errorf("the error shows the key: %v", err)
			}
		})
	}
}

// A refusal names the gateway's status, so that the log says why.
func TestOnlineGroupRefusalsNameTheStatus(t *testing.T) {
	t.Parallel()
	for _, status := range []int{http.StatusUnauthorized, http.StatusForbidden, http.StatusUnprocessableEntity, http.StatusTooManyRequests} {
		err := newOnlineGroup(t, &ogFake{}, answerWith(status, "")).Send(context.Background(), phone, sms.CodeText("123456"))
		if !errors.Is(err, sms.ErrOnlineGroupRefused) || !strings.Contains(err.Error(), "answered "+strconv.Itoa(status)) {
			t.Errorf("%d: %v", status, err)
		}
	}
}

// Only a refusal of the key is told as one.
func TestOnlineGroupTellsARefusedKey(t *testing.T) {
	t.Parallel()
	for status, want := range map[int]bool{http.StatusUnauthorized: true, http.StatusForbidden: true, http.StatusUnprocessableEntity: false, http.StatusTooManyRequests: false} {
		err := newOnlineGroup(t, &ogFake{}, answerWith(status, "")).Send(context.Background(), phone, sms.TestText)
		if errors.Is(err, sms.ErrOnlineGroupKey) != want || !errors.Is(err, sms.ErrOnlineGroupRefused) || !errors.Is(err, sms.ErrNotSent) {
			t.Errorf("%d: %v", status, err)
		}
	}
}
