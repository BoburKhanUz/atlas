package sms_test

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
	"unicode/utf8"

	"lookly/internal/config"
	"lookly/internal/sms"
)

const phone = "+998901234567"

func TestTheCodeTextIsOneGSMPart(t *testing.T) {
	t.Parallel()
	text := sms.CodeText("123456")
	if text != "Lookly kodingiz: 123456. Uni hech kimga bermang." {
		t.Errorf("text %q", text)
	}
	// One GSM-7 part holds 160 characters; the text is ASCII.
	if utf8.RuneCountInString(text) > 160 || strings.ContainsFunc(text, func(r rune) bool { return r > 126 }) {
		t.Errorf("not one plain part: %q", text)
	}
}

func TestNewPicksTheConfiguredSender(t *testing.T) {
	t.Parallel()
	if s := sms.New(config.SMS{}); s != nil {
		t.Errorf("no provider: %T", s)
	}
	if s, ok := sms.New(config.SMS{Provider: config.SMSFake, OutboxDir: t.TempDir()}).(*sms.Outbox); !ok || s == nil {
		t.Error("fake: not an outbox")
	}
	s, ok := sms.New(config.SMS{Provider: config.SMSEskiz, EskizEmail: "e", EskizPassword: "p", EskizFrom: "4546"}).(*sms.Eskiz)
	if !ok || s.BaseURL != "https://notify.eskiz.uz/api" || s.From != "4546" || s.Client == nil || s.Client.Timeout != 10*time.Second {
		t.Errorf("eskiz: %+v", s)
	}
}

func TestTheOutboxWritesOneOwnerOnlyFilePerMessage(t *testing.T) {
	t.Parallel()
	dir := filepath.Join(t.TempDir(), "outbox")
	o := &sms.Outbox{Dir: dir}
	for range 2 {
		if err := o.Send(context.Background(), phone, sms.CodeText("123456")); err != nil {
			t.Fatal(err)
		}
	}
	info, err := os.Stat(dir)
	if err != nil || info.Mode().Perm() != 0o700 {
		t.Fatalf("directory: %v, %v", err, info.Mode())
	}
	files, _ := os.ReadDir(dir)
	if len(files) != 2 {
		t.Fatalf("%d files", len(files))
	}
	for _, f := range files {
		fi, _ := f.Info()
		if fi.Mode().Perm() != 0o600 {
			t.Errorf("%s: mode %v", f.Name(), fi.Mode())
		}
		raw, _ := os.ReadFile(filepath.Join(dir, f.Name()))
		var rec struct{ Phone, Text, CreatedAt string }
		if err := json.Unmarshal(raw, &rec); err != nil || rec.Phone != phone || rec.Text != sms.CodeText("123456") || rec.CreatedAt == "" {
			t.Errorf("%s: %v %+v", f.Name(), err, rec)
		}
	}
	if err := o.Send(context.Background(), "901234567", "x"); err == nil {
		t.Error("a number that is not normalised was written")
	}
}

// eskizFake is the Eskiz API as its documentation describes it.
type eskizFake struct {
	mu        sync.Mutex
	logins    int
	sends     []map[string]string
	tokens    []string // the token each send carried
	token     string   // the token the next login hands out
	valid     string   // the token sends accept
	loginCode int
	sendCode  int
	refuseAll bool // every send answers 401
}

func (f *eskizFake) handler(t *testing.T) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost || !strings.HasPrefix(r.Header.Get("Content-Type"), "multipart/form-data") {
			t.Errorf("%s %s %s", r.Method, r.URL.Path, r.Header.Get("Content-Type"))
		}
		if err := r.ParseMultipartForm(1 << 20); err != nil {
			t.Errorf("form: %v", err)
		}
		f.mu.Lock()
		defer f.mu.Unlock()
		switch r.URL.Path {
		case "/api/auth/login":
			f.logins++
			if r.FormValue("email") != "cabinet@example.uz" || r.FormValue("password") != "s3cret" || f.loginCode != 0 {
				code := f.loginCode
				if code == 0 {
					code = http.StatusUnauthorized
				}
				w.WriteHeader(code)
				_, _ = io.WriteString(w, `{"message":"Invalid credentials"}`)
				return
			}
			f.valid = f.token
			_, _ = io.WriteString(w, `{"message":"token_generated","data":{"token":"`+f.token+`"},"token_type":"bearer"}`)
		case "/api/message/sms/send":
			got := strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer ")
			f.tokens = append(f.tokens, got)
			if got != f.valid || f.refuseAll {
				w.WriteHeader(http.StatusUnauthorized)
				_, _ = io.WriteString(w, `{"status":"token-invalid","message":"Expired"}`)
				return
			}
			f.sends = append(f.sends, map[string]string{"mobile_phone": r.FormValue("mobile_phone"), "message": r.FormValue("message"), "from": r.FormValue("from")})
			if f.sendCode != 0 {
				w.WriteHeader(f.sendCode)
				_, _ = io.WriteString(w, `{"status":"error","message":"`+r.FormValue("mobile_phone")+` `+r.FormValue("message")+`"}`)
				return
			}
			_, _ = io.WriteString(w, `{"id":"59bf10a2-aba8-4694-8fd5-0be20102a580","message":"Waiting for SMS provider","status":"waiting"}`)
		default:
			t.Errorf("path %s", r.URL.Path)
			w.WriteHeader(http.StatusNotFound)
		}
	})
}

func newEskiz(t *testing.T, f *eskizFake) *sms.Eskiz {
	t.Helper()
	srv := httptest.NewServer(f.handler(t))
	t.Cleanup(srv.Close)
	e := sms.NewEskiz("cabinet@example.uz", "s3cret", "4546")
	e.BaseURL = srv.URL + "/api"
	e.Client = srv.Client()
	e.Client.Timeout = 2 * time.Second
	return e
}

// noSecrets: an error never carries the password, the token, the number or
// the text.
func noSecrets(t *testing.T, err error) {
	t.Helper()
	for _, s := range []string{"s3cret", "tok-", "901234567", "kodingiz", "cabinet@"} {
		if err != nil && strings.Contains(err.Error(), s) {
			t.Errorf("the error shows %q: %v", s, err)
		}
	}
}

func TestEskizSignsInOnceAndSends(t *testing.T) {
	t.Parallel()
	f := &eskizFake{token: "tok-1"}
	e := newEskiz(t, f)
	for range 2 {
		if err := e.Send(context.Background(), phone, sms.CodeText("123456")); err != nil {
			t.Fatal(err)
		}
	}
	if f.logins != 1 || len(f.sends) != 2 {
		t.Fatalf("logins %d, sends %d", f.logins, len(f.sends))
	}
	want := map[string]string{"mobile_phone": "998901234567", "message": sms.CodeText("123456"), "from": "4546"}
	for k, v := range want {
		if f.sends[0][k] != v {
			t.Errorf("%s = %q, want %q", k, f.sends[0][k], v)
		}
	}
}

func TestEskizSignsInAgainOnceWhenTheTokenExpires(t *testing.T) {
	t.Parallel()
	f := &eskizFake{token: "tok-1"}
	e := newEskiz(t, f)
	if err := e.Send(context.Background(), phone, "a"); err != nil {
		t.Fatal(err)
	}
	f.mu.Lock()
	f.valid, f.token = "tok-expired-elsewhere", "tok-2"
	f.mu.Unlock()
	if err := e.Send(context.Background(), phone, "b"); err != nil {
		t.Fatal(err)
	}
	if f.logins != 2 || len(f.sends) != 2 || strings.Join(f.tokens, ",") != "tok-1,tok-1,tok-2" {
		t.Errorf("logins %d, sends %d, tokens %v", f.logins, len(f.sends), f.tokens)
	}
}

func TestEskizDoesNotSignInMoreThanOnceForOneMessage(t *testing.T) {
	t.Parallel()
	f := &eskizFake{token: "tok-1", refuseAll: true}
	e := newEskiz(t, f)
	err := e.Send(context.Background(), phone, "c")
	if !errors.Is(err, sms.ErrEskizRefused) || !strings.Contains(err.Error(), "send answered 401") {
		t.Errorf("refused token: %v", err)
	}
	if f.logins != 2 || len(f.tokens) != 2 {
		t.Errorf("logins %d, send attempts %d", f.logins, len(f.tokens))
	}
	noSecrets(t, err)
}

func TestEskizRefusalsCarryNoSecret(t *testing.T) {
	t.Parallel()
	// Wrong credentials: login refused.
	f := &eskizFake{token: "tok-1"}
	e := newEskiz(t, f)
	e.Password = "wrong-s3cret"
	err := e.Send(context.Background(), phone, sms.CodeText("123456"))
	if !errors.Is(err, sms.ErrEskizRefused) || !strings.Contains(err.Error(), "login answered 401") {
		t.Errorf("login refused: %v", err)
	}
	noSecrets(t, err)

	// The send refused (no balance, a text that is not a registered
	// template): the service's answer repeats the number and the text.
	f = &eskizFake{token: "tok-1", sendCode: http.StatusBadRequest}
	e = newEskiz(t, f)
	err = e.Send(context.Background(), phone, sms.CodeText("123456"))
	if !errors.Is(err, sms.ErrEskizRefused) || !strings.Contains(err.Error(), "send answered 400") {
		t.Errorf("send refused: %v", err)
	}
	noSecrets(t, err)

	// A login that answers without a token.
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		_, _ = io.WriteString(w, `{"message":"token_generated","data":{}}`)
	}))
	defer srv.Close()
	e = sms.NewEskiz("cabinet@example.uz", "s3cret", "4546")
	e.BaseURL = srv.URL
	if err := e.Send(context.Background(), phone, "x"); err == nil || !strings.Contains(err.Error(), "without a token") {
		t.Errorf("no token: %v", err)
	}

	// A number that is not normalised is not sent at all.
	f = &eskizFake{token: "tok-1"}
	e = newEskiz(t, f)
	if err := e.Send(context.Background(), "+79161234567", "x"); err == nil || f.logins != 0 {
		t.Errorf("another country: %v, %d logins", err, f.logins)
	}
}

func TestEskizGivesUpAtTheDeadline(t *testing.T) {
	t.Parallel()
	release := make(chan struct{})
	srv := httptest.NewServer(http.HandlerFunc(func(_ http.ResponseWriter, r *http.Request) {
		select {
		case <-release:
		case <-r.Context().Done():
		}
	}))
	defer srv.Close()
	defer close(release)
	e := sms.NewEskiz("cabinet@example.uz", "s3cret", "4546")
	e.BaseURL = srv.URL
	ctx, cancel := context.WithTimeout(context.Background(), 100*time.Millisecond)
	defer cancel()
	start := time.Now()
	err := e.Send(ctx, phone, "x")
	if err == nil || !strings.Contains(err.Error(), "timed out") || time.Since(start) > 5*time.Second {
		t.Errorf("deadline: %v after %s", err, time.Since(start))
	}
	noSecrets(t, err)
}

// eskizScripted is an Eskiz whose login works and whose send does what
// the test says.
func eskizScripted(t *testing.T, send http.HandlerFunc) *sms.Eskiz {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/api/auth/login" {
			_, _ = io.WriteString(w, `{"message":"token_generated","data":{"token":"tok-1"}}`)
			return
		}
		send(w, r)
	}))
	t.Cleanup(srv.Close)
	e := sms.NewEskiz("cabinet@example.uz", "s3cret", "4546")
	e.BaseURL = srv.URL + "/api"
	return e
}

// sendTo is a transport that lets the sign-in through and sends the send
// request to closed, an address nobody listens on: directly, or (proxy)
// through a proxy at that address.
func sendTo(t *testing.T, closed string, proxy bool) http.RoundTripper {
	t.Helper()
	target, err := url.Parse(closed)
	if err != nil {
		t.Fatal(err)
	}
	direct := &http.Transport{Proxy: nil}
	viaProxy := &http.Transport{Proxy: http.ProxyURL(target)}
	t.Cleanup(direct.CloseIdleConnections)
	return roundTripper(func(r *http.Request) (*http.Response, error) {
		if !strings.HasSuffix(r.URL.Path, "/message/sms/send") {
			return direct.RoundTrip(r)
		}
		if proxy {
			return viaProxy.RoundTrip(r)
		}
		r = r.Clone(r.Context())
		r.URL.Host = target.Host
		return direct.RoundTrip(r)
	})
}

type roundTripper func(*http.Request) (*http.Response, error)

func (f roundTripper) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

// hangUp never answers: it reads the request (so that the server notices
// the client leaving) and waits until the client gives up.
func hangUp(_ http.ResponseWriter, r *http.Request) {
	_, _ = io.Copy(io.Discard, r.Body)
	<-r.Context().Done()
}

// A sender says when a message was definitely not sent (ErrNotSent): the
// provider refused it (4xx), the connection was never made, or the message
// never left (a login that failed, a number that is not one). Anything else
// (a timeout, a 5xx, a cut connection) may have been delivered: its outcome
// is unknown (B9 review).
func TestTheSendersSayWhatWasDefinitelyNotSent(t *testing.T) {
	t.Parallel()
	closed := httptest.NewServer(http.NotFoundHandler())
	closedURL := closed.URL
	closed.Close()
	notADir := filepath.Join(t.TempDir(), "file")
	if err := os.WriteFile(notADir, nil, 0o600); err != nil {
		t.Fatal(err)
	}

	cases := []struct {
		name    string
		send    func(t *testing.T, ctx context.Context) error
		notSent bool
	}{
		{"eskiz refuses the message (400)", func(t *testing.T, ctx context.Context) error {
			return newEskiz(t, &eskizFake{token: "tok-1", sendCode: http.StatusBadRequest}).Send(ctx, phone, "x")
		}, true},
		{"eskiz refuses the renewed token too (401)", func(t *testing.T, ctx context.Context) error {
			return newEskiz(t, &eskizFake{token: "tok-1", refuseAll: true}).Send(ctx, phone, "x")
		}, true},
		{"eskiz refuses the login", func(t *testing.T, ctx context.Context) error {
			e := newEskiz(t, &eskizFake{token: "tok-1"})
			e.Password = "wrong"
			return e.Send(ctx, phone, "x")
		}, true},
		{"eskiz's login fails (500)", func(t *testing.T, ctx context.Context) error {
			return newEskiz(t, &eskizFake{token: "tok-1", loginCode: http.StatusInternalServerError}).Send(ctx, phone, "x")
		}, true},
		{"eskiz's login does not answer in time", func(t *testing.T, ctx context.Context) error {
			srv := httptest.NewServer(http.HandlerFunc(hangUp))
			t.Cleanup(srv.Close)
			e := sms.NewEskiz("cabinet@example.uz", "s3cret", "4546")
			e.BaseURL = srv.URL + "/api"
			ctx, cancel := context.WithTimeout(ctx, 200*time.Millisecond)
			defer cancel()
			return e.Send(ctx, phone, "x")
		}, true},
		{"eskiz cannot be reached", func(_ *testing.T, ctx context.Context) error {
			e := sms.NewEskiz("cabinet@example.uz", "s3cret", "4546")
			e.BaseURL = closedURL + "/api"
			return e.Send(ctx, phone, "x")
		}, true},
		{"eskiz signs in, but the send cannot connect", func(t *testing.T, ctx context.Context) error {
			e := eskizScripted(t, func(http.ResponseWriter, *http.Request) { t.Error("the send reached the server") })
			e.Client = &http.Client{Timeout: 2 * time.Second, Transport: sendTo(t, closedURL, false)}
			return e.Send(ctx, phone, "x")
		}, true},
		{"eskiz signs in, but the send's proxy cannot be reached", func(t *testing.T, ctx context.Context) error {
			e := eskizScripted(t, func(http.ResponseWriter, *http.Request) { t.Error("the send reached the server") })
			e.Client = &http.Client{Timeout: 2 * time.Second, Transport: sendTo(t, closedURL, true)}
			return e.Send(ctx, phone, "x")
		}, true},
		{"eskiz redirects the send (307) to a refusal", func(t *testing.T, ctx context.Context) error {
			e := eskizScripted(t, func(w http.ResponseWriter, r *http.Request) {
				if r.URL.Path == "/api/message/sms/refused" {
					t.Error("the redirect was followed")
					w.WriteHeader(http.StatusBadRequest)
					return
				}
				http.Redirect(w, r, "/api/message/sms/refused", http.StatusTemporaryRedirect)
			})
			return e.Send(ctx, phone, "x")
		}, false},
		{"eskiz: not a number", func(t *testing.T, ctx context.Context) error {
			return newEskiz(t, &eskizFake{token: "tok-1"}).Send(ctx, "+79161234567", "x")
		}, true},
		{"eskiz fails while sending (500)", func(t *testing.T, ctx context.Context) error {
			return newEskiz(t, &eskizFake{token: "tok-1", sendCode: http.StatusInternalServerError}).Send(ctx, phone, "x")
		}, false},
		{"eskiz is unavailable (503)", func(t *testing.T, ctx context.Context) error {
			return newEskiz(t, &eskizFake{token: "tok-1", sendCode: http.StatusServiceUnavailable}).Send(ctx, phone, "x")
		}, false},
		{"eskiz does not answer the send in time", func(t *testing.T, ctx context.Context) error {
			e := eskizScripted(t, hangUp)
			ctx, cancel := context.WithTimeout(ctx, 200*time.Millisecond)
			defer cancel()
			return e.Send(ctx, phone, "x")
		}, false},
		{"eskiz cuts the connection during the send", func(t *testing.T, ctx context.Context) error {
			e := eskizScripted(t, func(w http.ResponseWriter, _ *http.Request) {
				conn, _, err := w.(http.Hijacker).Hijack()
				if err != nil {
					t.Error(err)
					return
				}
				_ = conn.Close()
			})
			return e.Send(ctx, phone, "x")
		}, false},
		{"outbox: not a number", func(t *testing.T, ctx context.Context) error {
			return (&sms.Outbox{Dir: t.TempDir()}).Send(ctx, "901234567", "x")
		}, true},
		{"outbox: the directory cannot be made", func(_ *testing.T, ctx context.Context) error {
			return (&sms.Outbox{Dir: filepath.Join(notADir, "outbox")}).Send(ctx, phone, "x")
		}, true},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			err := c.send(t, context.Background())
			if err == nil {
				t.Fatal("no error")
			}
			if got := errors.Is(err, sms.ErrNotSent); got != c.notSent {
				t.Errorf("definitely not sent = %v, want %v (%v)", got, c.notSent, err)
			}
			noSecrets(t, err)
		})
	}
}
