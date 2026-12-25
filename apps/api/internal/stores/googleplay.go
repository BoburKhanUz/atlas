package stores

import (
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"lookly/internal/subscriptions"
)

// GooglePlayAPI is the Play Developer API's address.
const GooglePlayAPI = "https://androidpublisher.googleapis.com"

const androidPublisherScope = "https://www.googleapis.com/auth/androidpublisher"

// GooglePlay asks the Play Developer API about the app's subscriptions as
// the configured service account.
type GooglePlay struct {
	email    string
	key      *rsa.PrivateKey
	tokenURL string
	pkg      string
	baseURL  string
	client   *http.Client
	now      func() time.Time
	takes    GoogleTakes

	mu      sync.Mutex
	token   string
	expires time.Time
}

// GoogleTakes says which purchases the server takes, by Google's own answer
// (its testPurchase field, never the app's word): real ones, and test ones
// (licence testers, paid with test cards). Production takes the real ones
// only, staging the test ones only. The zero value takes none.
type GoogleTakes struct{ Real, Test bool }

// NewGooglePlay returns the client. baseURL is GooglePlayAPI outside tests.
func NewGooglePlay(email, privateKeyPEM, tokenURL, pkg, baseURL string, client *http.Client, takes GoogleTakes, now func() time.Time) (*GooglePlay, error) {
	block, _ := pem.Decode([]byte(privateKeyPEM))
	if block == nil {
		return nil, errors.New("stores: the service account holds no PEM key")
	}
	parsed, err := x509.ParsePKCS8PrivateKey(block.Bytes)
	if err != nil {
		return nil, fmt.Errorf("stores: the service account's key: %w", err)
	}
	key, ok := parsed.(*rsa.PrivateKey)
	if !ok {
		return nil, errors.New("stores: the service account's key is not RSA")
	}
	return &GooglePlay{email: email, key: key, tokenURL: tokenURL, pkg: pkg, baseURL: strings.TrimSuffix(baseURL, "/"), client: client, takes: takes, now: now}, nil
}

// GoogleSubscription is the part of a SubscriptionPurchaseV2 the server reads.
type GoogleSubscription struct {
	StartTime            time.Time `json:"startTime"`
	SubscriptionState    string    `json:"subscriptionState"`
	AcknowledgementState string    `json:"acknowledgementState"`
	LinkedPurchaseToken  string    `json:"linkedPurchaseToken"`
	TestPurchase         *struct{} `json:"testPurchase"`
	LineItems            []struct {
		ProductID        string    `json:"productId"`
		ExpiryTime       time.Time `json:"expiryTime"`
		AutoRenewingPlan *struct {
			AutoRenewEnabled bool `json:"autoRenewEnabled"`
		} `json:"autoRenewingPlan"`
		OfferDetails *struct {
			BasePlanID string `json:"basePlanId"`
		} `json:"offerDetails"`
	} `json:"lineItems"`
	ExternalAccountIdentifiers *struct {
		ObfuscatedExternalAccountID string `json:"obfuscatedExternalAccountId"`
	} `json:"externalAccountIdentifiers"`
}

// The subscription states of SubscriptionPurchaseV2.
const (
	googleActive          = "SUBSCRIPTION_STATE_ACTIVE"
	googleCanceled        = "SUBSCRIPTION_STATE_CANCELED"
	googleInGrace         = "SUBSCRIPTION_STATE_IN_GRACE_PERIOD"
	googleOnHold          = "SUBSCRIPTION_STATE_ON_HOLD"
	googlePaused          = "SUBSCRIPTION_STATE_PAUSED"
	googleExpired         = subscriptions.GoogleStateExpired
	googleAckPending      = "ACKNOWLEDGEMENT_STATE_PENDING"
	googlePending         = "SUBSCRIPTION_STATE_PENDING"
	googlePendingCanceled = "SUBSCRIPTION_STATE_PENDING_PURCHASE_CANCELED"
)

// Subscription reads a purchase token's subscription
// (purchases.subscriptionsv2.get). A token Google does not know is
// ErrInvalid; no answer, or a refusal of our credentials, is ErrUnavailable.
func (g *GooglePlay) Subscription(ctx context.Context, purchaseToken string) (GoogleSubscription, error) {
	endpoint := fmt.Sprintf("%s/androidpublisher/v3/applications/%s/purchases/subscriptionsv2/tokens/%s",
		g.baseURL, url.PathEscape(g.pkg), url.PathEscape(purchaseToken))
	var out GoogleSubscription
	if err := g.call(ctx, http.MethodGet, endpoint, &out); err != nil {
		return GoogleSubscription{}, err
	}
	if out.TestPurchase != nil && !g.takes.Test {
		return GoogleSubscription{}, invalid("a test purchase: not taken here")
	}
	if out.TestPurchase == nil && !g.takes.Real {
		return GoogleSubscription{}, invalid("a real purchase: not taken here")
	}
	return out, nil
}

// Acknowledge acknowledges a subscription purchase (Google refunds one that
// is not acknowledged within three days).
func (g *GooglePlay) Acknowledge(ctx context.Context, subscriptionID, purchaseToken string) error {
	endpoint := fmt.Sprintf("%s/androidpublisher/v3/applications/%s/purchases/subscriptions/%s/tokens/%s:acknowledge",
		g.baseURL, url.PathEscape(g.pkg), url.PathEscape(subscriptionID), url.PathEscape(purchaseToken))
	return g.call(ctx, http.MethodPost, endpoint, nil)
}

func (g *GooglePlay) call(ctx context.Context, method, endpoint string, out any) error {
	token, err := g.accessToken(ctx)
	if err != nil {
		return err
	}
	var body io.Reader
	if method == http.MethodPost {
		body = strings.NewReader("{}")
	}
	req, err := http.NewRequestWithContext(ctx, method, endpoint, body)
	if err != nil {
		return fmt.Errorf("%w: %v", ErrUnavailable, err)
	}
	req.Header.Set("Authorization", "Bearer "+token)
	if body != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	resp, err := g.client.Do(req)
	if err != nil {
		// The client's error names the URL, which carries the purchase
		// token: only the cause is kept.
		var ue *url.Error
		if errors.As(err, &ue) {
			err = ue.Err
		}
		return fmt.Errorf("%w: the Play Developer API (%s): %v", ErrUnavailable, method, err)
	}
	defer func() { _ = resp.Body.Close() }()
	raw, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return fmt.Errorf("%w: the Play Developer API: %v", ErrUnavailable, err)
	}
	switch {
	case resp.StatusCode == http.StatusNotFound || resp.StatusCode == http.StatusGone || resp.StatusCode == http.StatusBadRequest:
		return invalid("Google does not know the purchase (HTTP %d)", resp.StatusCode)
	case resp.StatusCode == http.StatusUnauthorized || resp.StatusCode == http.StatusForbidden:
		g.forgetToken()
		return fmt.Errorf("%w: the Play Developer API refused the service account (HTTP %d)", ErrUnavailable, resp.StatusCode)
	case resp.StatusCode/100 != 2:
		return fmt.Errorf("%w: the Play Developer API answered HTTP %d", ErrUnavailable, resp.StatusCode)
	}
	if out == nil {
		return nil
	}
	if err := json.Unmarshal(raw, out); err != nil {
		return fmt.Errorf("%w: the Play Developer API's answer: %v", ErrUnavailable, err)
	}
	return nil
}

func (g *GooglePlay) forgetToken() {
	g.mu.Lock()
	g.token = ""
	g.mu.Unlock()
}

// accessToken is an OAuth access token for the service account (the JWT
// bearer grant, RFC 7523), kept until a minute before it expires.
func (g *GooglePlay) accessToken(ctx context.Context) (string, error) {
	g.mu.Lock()
	defer g.mu.Unlock()
	now := g.now()
	if g.token != "" && now.Before(g.expires.Add(-time.Minute)) {
		return g.token, nil
	}
	assertion, err := signRS256(g.key, map[string]any{
		"iss": g.email, "scope": androidPublisherScope, "aud": g.tokenURL,
		"iat": now.Unix(), "exp": now.Add(time.Hour).Unix(),
	})
	if err != nil {
		return "", fmt.Errorf("%w: sign the assertion: %v", ErrUnavailable, err)
	}
	form := url.Values{"grant_type": {"urn:ietf:params:oauth:grant-type:jwt-bearer"}, "assertion": {assertion}}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, g.tokenURL, strings.NewReader(form.Encode()))
	if err != nil {
		return "", fmt.Errorf("%w: %v", ErrUnavailable, err)
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	resp, err := g.client.Do(req)
	if err != nil {
		return "", fmt.Errorf("%w: Google's token service: %v", ErrUnavailable, err)
	}
	defer func() { _ = resp.Body.Close() }()
	var answer struct {
		AccessToken string `json:"access_token"`
		ExpiresIn   int64  `json:"expires_in"`
	}
	raw, err := io.ReadAll(io.LimitReader(resp.Body, 1<<16))
	if err != nil || resp.StatusCode != http.StatusOK || json.Unmarshal(raw, &answer) != nil || answer.AccessToken == "" {
		return "", fmt.Errorf("%w: Google's token service answered HTTP %d", ErrUnavailable, resp.StatusCode)
	}
	g.token, g.expires = answer.AccessToken, now.Add(time.Duration(answer.ExpiresIn)*time.Second)
	return g.token, nil
}

// signRS256 makes a compact JWT signed with RS256.
func signRS256(key *rsa.PrivateKey, claims map[string]any) (string, error) {
	header := base64.RawURLEncoding.EncodeToString([]byte(`{"alg":"RS256","typ":"JWT"}`))
	payload, err := json.Marshal(claims)
	if err != nil {
		return "", err
	}
	signing := header + "." + base64.RawURLEncoding.EncodeToString(payload)
	digest := sha256.Sum256([]byte(signing))
	sig, err := rsa.SignPKCS1v15(rand.Reader, key, crypto.SHA256, digest[:])
	if err != nil {
		return "", err
	}
	return signing + "." + base64.RawURLEncoding.EncodeToString(sig), nil
}
