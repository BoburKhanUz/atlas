package sms

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"mime/multipart"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"
)

// Eskiz sends through Eskiz (notify.eskiz.uz), as its published API
// describes it: POST /auth/login with the cabinet's e-mail and password
// returns a bearer token (valid for about a month), and POST
// /message/sms/send with that token, the number without its "+", the text
// and the sender name sends one message. The token is kept in memory and
// fetched again once when the service answers 401.
//
// Neither the credentials, the token, the number nor the text ever appears
// in an error: an error names the step and the HTTP status only (the
// service's own answer could repeat what was sent).
type Eskiz struct {
	BaseURL  string // the API root, without a trailing slash
	Email    string
	Password string // secret
	From     string // the sender name approved in the cabinet ("4546" until one is)
	Client   *http.Client

	mu    sync.Mutex
	token string
}

const (
	eskizBaseURL = "https://notify.eskiz.uz/api"
	// eskizTimeout bounds each call to the service.
	eskizTimeout = 10 * time.Second
	// eskizMaxAnswer bounds how much of an answer is read.
	eskizMaxAnswer = 64 << 10
)

// NewEskiz returns a sender for the production service.
func NewEskiz(email, password, from string) *Eskiz {
	return &Eskiz{
		BaseURL: eskizBaseURL, Email: email, Password: password, From: from,
		Client: &http.Client{Timeout: eskizTimeout},
	}
}

// ErrEskizRefused: Eskiz refused the sign-in or the message (an error
// status; the status is in the wrapping error).
var ErrEskizRefused = errors.New("sms: eskiz refused the request")

// Send sends one message. Its error wraps ErrNotSent when the message was
// definitely not sent: the number is not one, the sign-in to Eskiz failed
// (the message never left), the connection was never made, or Eskiz
// refused the message (4xx). A timeout, a 5xx or a cut connection during
// the send leaves the outcome unknown: Eskiz may have taken the message.
func (e *Eskiz) Send(ctx context.Context, phone, text string) error {
	if err := checkNumber(phone); err != nil {
		return err
	}
	token, err := e.currentToken(ctx)
	if err != nil {
		return notSent(err) // no send was attempted
	}
	status, err := e.send(ctx, token, phone, text)
	if err == nil && status == http.StatusUnauthorized {
		// The token expired or was revoked (the message was refused): sign
		// in again, once.
		e.forget(token)
		if token, err = e.currentToken(ctx); err != nil {
			return notSent(err)
		}
		status, err = e.send(ctx, token, phone, text)
	}
	switch {
	case err != nil:
		return err // post says whether the connection was made
	case status >= 200 && status <= 299:
		return nil
	case status >= 400 && status <= 499:
		return fmt.Errorf("%w: %w: send answered %d", ErrNotSent, ErrEskizRefused, status)
	}
	return fmt.Errorf("sms: eskiz send answered %d: the outcome is unknown", status)
}

// currentToken returns the kept token, signing in when there is none. The
// lock is held while signing in, so concurrent sends sign in once.
func (e *Eskiz) currentToken(ctx context.Context) (string, error) {
	e.mu.Lock()
	defer e.mu.Unlock()
	if e.token != "" {
		return e.token, nil
	}
	token, err := e.login(ctx)
	if err != nil {
		return "", err
	}
	e.token = token
	return token, nil
}

// forget drops the token if it is still the one that was refused.
func (e *Eskiz) forget(token string) {
	e.mu.Lock()
	defer e.mu.Unlock()
	if e.token == token {
		e.token = ""
	}
}

func (e *Eskiz) login(ctx context.Context) (string, error) {
	status, body, err := e.post(ctx, "/auth/login", "", [][2]string{{"email", e.Email}, {"password", e.Password}})
	if err != nil {
		return "", err
	}
	if status != http.StatusOK {
		return "", fmt.Errorf("%w: login answered %d", ErrEskizRefused, status)
	}
	var answer struct {
		Data struct {
			Token string `json:"token"`
		} `json:"data"`
	}
	if json.Unmarshal(body, &answer) != nil || strings.TrimSpace(answer.Data.Token) == "" {
		return "", errors.New("sms: eskiz login answered without a token")
	}
	return answer.Data.Token, nil
}

func (e *Eskiz) send(ctx context.Context, token, phone, text string) (int, error) {
	status, _, err := e.post(ctx, "/message/sms/send", token, [][2]string{
		{"mobile_phone", strings.TrimPrefix(phone, "+")}, {"message", text}, {"from", e.From},
	})
	return status, err
}

// post sends a multipart form (as the API's documentation does) and
// returns the status and the start of the answer.
func (e *Eskiz) post(ctx context.Context, path, token string, fields [][2]string) (int, []byte, error) {
	var form bytes.Buffer
	w := multipart.NewWriter(&form)
	for _, f := range fields {
		if err := w.WriteField(f[0], f[1]); err != nil {
			return 0, nil, errors.New("sms: eskiz form")
		}
	}
	if err := w.Close(); err != nil {
		return 0, nil, errors.New("sms: eskiz form")
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, e.BaseURL+path, &form)
	if err != nil {
		return 0, nil, errors.New("sms: eskiz request")
	}
	req.Header.Set("Content-Type", w.FormDataContentType())
	req.Header.Set("Accept", "application/json")
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	client := http.Client{Timeout: eskizTimeout}
	if e.Client != nil {
		client = *e.Client
	}
	// A redirect is never followed: the POST may already have been taken,
	// so a 3xx is an unknown outcome (Send), never the 4xx of whatever it
	// points to read as "not sent".
	client.CheckRedirect = func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }
	resp, err := client.Do(req)
	if err != nil {
		// The cause is kept to its kind (a connection never made, a
		// timeout, a cancellation or a failed exchange): nothing of the
		// request goes into the error. Only a connection that was never
		// made says that nothing reached Eskiz.
		var (
			opErr  *net.OpError
			netErr net.Error
		)
		switch {
		case errors.As(err, &opErr) && (opErr.Op == "dial" || opErr.Op == "proxyconnect"):
			return 0, nil, fmt.Errorf("%w: eskiz %s: the service could not be reached", ErrNotSent, path)
		case errors.Is(err, context.Canceled):
			return 0, nil, fmt.Errorf("sms: eskiz %s: cancelled", path)
		case errors.Is(err, context.DeadlineExceeded) || (errors.As(err, &netErr) && netErr.Timeout()):
			return 0, nil, fmt.Errorf("sms: eskiz %s: timed out", path)
		}
		return 0, nil, fmt.Errorf("sms: eskiz %s: the exchange failed", path)
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(io.LimitReader(resp.Body, eskizMaxAnswer))
	if err != nil {
		return 0, nil, fmt.Errorf("sms: eskiz %s: the answer could not be read", path)
	}
	return resp.StatusCode, body, nil
}
