package sms

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

// OnlineGroup sends through the owner's gateway (sms.onlinegroup.uz), as
// its API description (the owner's "API hujjati") gives it: POST /v1/sms
// with the app's key in X-API-Key and a JSON body {phone, text, kind,
// ttl_seconds}. The gateway answers 201 when the message is queued (200
// for a repeated Idempotency-Key), and sends it later over the SIM cards of
// Android phones, so an accepted message can still end failed or expired
// and never arrive: the same "may still arrive" uncertainty B9 handles
// after a timeout (docs/plan/B9.md).
//
// The code goes as an ordinary transactional message with our own text,
// not through the gateway's OTP endpoints: the code's rules live in
// internal/accounts for every provider alike (docs/plan/B9.md, "The
// onlinegroup gateway").
//
// No Idempotency-Key is sent. The gateway remembers a key as long as the
// message exists and answers a repeated one with the first message, sending
// nothing; a key only helps when the same send is repeated, and nothing
// repeats one: Send is called once per code and does not retry, and the
// Sender interface carries nothing that identifies a send (a key made from
// the number and the text would repeat whenever a number gets the same
// code again, and the gateway would then silently drop the new message; a
// random key per call would never repeat and so do nothing).
//
// Neither the key, the number nor the text ever appears in an error: an
// error names the HTTP status only (the gateway's answer repeats the
// number).
type OnlineGroup struct {
	BaseURL string // the gateway's origin, without a trailing slash
	APIKey  string // secret
	Client  *http.Client
}

const (
	onlineGroupBaseURL = "https://sms.onlinegroup.uz"
	// OnlineGroupTTL is the message's ttl_seconds: the gateway drops a
	// message it could not send by then, so a code never arrives after it
	// expired. It is the code's lifetime, accounts.PhoneCodeTTL (that
	// package imports this one; a test there pins the two together).
	OnlineGroupTTL = 5 * time.Minute
	// onlineGroupTimeout bounds each call to the gateway.
	onlineGroupTimeout = 10 * time.Second
	// onlineGroupMaxAnswer bounds how much of an answer is read; the
	// documented answer is a few hundred bytes.
	onlineGroupMaxAnswer = 64 << 10
	// onlineGroupSend is the call that queues a message.
	onlineGroupSend = "/v1/sms"
)

// NewOnlineGroup returns a sender for the gateway at baseURL (an origin;
// the configuration's default is https://sms.onlinegroup.uz).
func NewOnlineGroup(baseURL, apiKey string) *OnlineGroup {
	if baseURL == "" {
		baseURL = onlineGroupBaseURL
	}
	return &OnlineGroup{BaseURL: baseURL, APIKey: apiKey, Client: &http.Client{Timeout: onlineGroupTimeout}}
}

// ErrOnlineGroupRefused: the gateway refused the message (a 4xx status,
// named in the wrapping error).
var ErrOnlineGroupRefused = errors.New("sms: onlinegroup refused the message")

// ErrOnlineGroupKey: it was refused for the key (401 or 403): a wrong or
// deleted key, or one without the sms:send scope. It comes with
// ErrOnlineGroupRefused.
var ErrOnlineGroupKey = errors.New("sms: onlinegroup does not take the key")

// onlineGroupMessage is the body of POST /v1/sms.
type onlineGroupMessage struct {
	Phone      string `json:"phone"`
	Text       string `json:"text"`
	Kind       string `json:"kind"`
	TTLSeconds int    `json:"ttl_seconds"`
}

// Send queues one message. Its error wraps ErrNotSent when the message was
// definitely not sent: the number is not one, the connection was never
// made, or the gateway refused the request (any 4xx: a missing or deleted
// key, a scope the key lacks, a number it does not take, its per-minute
// limit; nothing is queued then). A timeout, a cut connection, a 3xx, a 5xx,
// or a 2xx other than 200 and 201 or without a message id leaves the
// outcome unknown: the gateway may have queued the message.
func (g *OnlineGroup) Send(ctx context.Context, phone, text string) error {
	if err := checkNumber(phone); err != nil {
		return err
	}
	body, err := json.Marshal(onlineGroupMessage{
		Phone: phone, Text: text, Kind: "transactional", TTLSeconds: int(OnlineGroupTTL / time.Second),
	})
	if err != nil {
		return notSent(errors.New("sms: onlinegroup message"))
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, g.BaseURL+onlineGroupSend, bytes.NewReader(body))
	if err != nil {
		return notSent(errors.New("sms: onlinegroup request"))
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")
	req.Header.Set("X-API-Key", g.APIKey)
	client := noRedirects(g.Client, onlineGroupTimeout)
	resp, err := client.Do(req)
	if err != nil {
		return exchangeFailed("onlinegroup "+onlineGroupSend, err)
	}
	defer resp.Body.Close()
	status := resp.StatusCode
	switch {
	case status == http.StatusCreated || status == http.StatusOK:
		return queued(resp.Body, status)
	case status >= 400 && status <= 499:
		// The answer's detail is never read: it repeats the number.
		_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, onlineGroupMaxAnswer))
		if status == http.StatusUnauthorized || status == http.StatusForbidden {
			return fmt.Errorf("%w: %w: %w: answered %d", ErrNotSent, ErrOnlineGroupRefused, ErrOnlineGroupKey, status)
		}
		return fmt.Errorf("%w: %w: answered %d", ErrNotSent, ErrOnlineGroupRefused, status)
	}
	return fmt.Errorf("sms: onlinegroup answered %d: the outcome is unknown", status)
}

// queued reads an accepting answer: the message is queued only when the
// answer is the documented one, a JSON object with the message's id.
func queued(answer io.Reader, status int) error {
	raw, err := io.ReadAll(io.LimitReader(answer, onlineGroupMaxAnswer+1))
	if err != nil {
		return fmt.Errorf("sms: onlinegroup answered %d, but the answer could not be read: the outcome is unknown", status)
	}
	var message struct {
		ID string `json:"id"`
	}
	if len(raw) > onlineGroupMaxAnswer || json.Unmarshal(raw, &message) != nil || strings.TrimSpace(message.ID) == "" {
		return fmt.Errorf("sms: onlinegroup answered %d without a message id: the outcome is unknown", status)
	}
	return nil
}
