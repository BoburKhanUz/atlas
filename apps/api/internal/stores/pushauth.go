package stores

import (
	"context"
	"crypto"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math/big"
	"net/http"
	"strings"
	"sync"
	"time"
)

// GoogleCerts is where Google publishes the keys of its OIDC tokens (JWKS).
const GoogleCerts = "https://www.googleapis.com/oauth2/v3/certs"

// ErrPushUnauthorized: the push does not carry Google's token for us.
var ErrPushUnauthorized = errors.New("stores: not Google's push token for this server")

// PushVerifier checks the OIDC token a Pub/Sub push subscription sends in
// its Authorization header: signed by Google (RS256, a key of Google's
// JWKS), issued by accounts.google.com for the configured audience, for the
// configured service account with a verified e-mail, and not expired.
type PushVerifier struct {
	audience string
	email    string
	certsURL string
	client   *http.Client
	now      func() time.Time

	mu      sync.Mutex
	keys    map[string]*rsa.PublicKey
	fetched time.Time
}

// NewPushVerifier returns the verifier; certsURL is GoogleCerts outside tests.
func NewPushVerifier(audience, email, certsURL string, client *http.Client, now func() time.Time) *PushVerifier {
	return &PushVerifier{audience: audience, email: email, certsURL: certsURL, client: client, now: now}
}

// keysFor is how long Google's keys are kept before they are read again
// (Google rotates them over days; an unknown key id reads them at once).
const keysFor = time.Hour

// Verify checks the Authorization header's value.
func (p *PushVerifier) Verify(ctx context.Context, authorization string) error {
	token, ok := strings.CutPrefix(authorization, "Bearer ")
	if !ok || token == "" {
		return ErrPushUnauthorized
	}
	parts := strings.Split(token, ".")
	if len(parts) != 3 {
		return ErrPushUnauthorized
	}
	rawHeader, err1 := base64.RawURLEncoding.DecodeString(parts[0])
	rawClaims, err2 := base64.RawURLEncoding.DecodeString(parts[1])
	sig, err3 := base64.RawURLEncoding.DecodeString(parts[2])
	if err1 != nil || err2 != nil || err3 != nil {
		return ErrPushUnauthorized
	}
	var header struct {
		Alg string `json:"alg"`
		Kid string `json:"kid"`
	}
	if json.Unmarshal(rawHeader, &header) != nil || header.Alg != "RS256" || header.Kid == "" {
		return ErrPushUnauthorized
	}
	key, err := p.key(ctx, header.Kid)
	if err != nil {
		return err
	}
	digest := sha256.Sum256([]byte(parts[0] + "." + parts[1]))
	if rsa.VerifyPKCS1v15(key, crypto.SHA256, digest[:], sig) != nil {
		return ErrPushUnauthorized
	}
	var claims struct {
		Iss           string          `json:"iss"`
		Aud           json.RawMessage `json:"aud"`
		Email         string          `json:"email"`
		EmailVerified bool            `json:"email_verified"`
		Exp           int64           `json:"exp"`
		Iat           int64           `json:"iat"`
	}
	if json.Unmarshal(rawClaims, &claims) != nil {
		return ErrPushUnauthorized
	}
	now := p.now()
	const skew = 5 * time.Minute
	switch {
	case claims.Iss != "https://accounts.google.com" && claims.Iss != "accounts.google.com",
		!audienceIs(claims.Aud, p.audience),
		claims.Email != p.email || !claims.EmailVerified,
		claims.Exp == 0 || now.After(time.Unix(claims.Exp, 0).Add(skew)),
		claims.Iat != 0 && time.Unix(claims.Iat, 0).After(now.Add(skew)):
		return ErrPushUnauthorized
	}
	return nil
}

func audienceIs(raw json.RawMessage, want string) bool {
	var one string
	if json.Unmarshal(raw, &one) == nil {
		return one == want
	}
	var many []string
	if json.Unmarshal(raw, &many) == nil {
		for _, a := range many {
			if a == want {
				return true
			}
		}
	}
	return false
}

// key is Google's key with the id, reading the keys again when they are
// old or the id is unknown (at most once a minute for an unknown id).
func (p *PushVerifier) key(ctx context.Context, kid string) (*rsa.PublicKey, error) {
	p.mu.Lock()
	defer p.mu.Unlock()
	now := p.now()
	if k, ok := p.keys[kid]; ok && now.Sub(p.fetched) < keysFor {
		return k, nil
	}
	if _, known := p.keys[kid]; !known && p.keys != nil && now.Sub(p.fetched) < time.Minute {
		return nil, ErrPushUnauthorized
	}
	keys, err := p.fetch(ctx)
	if err != nil {
		if k, ok := p.keys[kid]; ok {
			return k, nil // Google's keys could not be read again: the ones kept still hold
		}
		return nil, err
	}
	p.keys, p.fetched = keys, now
	if k, ok := keys[kid]; ok {
		return k, nil
	}
	return nil, ErrPushUnauthorized
}

func (p *PushVerifier) fetch(ctx context.Context) (map[string]*rsa.PublicKey, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, p.certsURL, nil)
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrUnavailable, err)
	}
	resp, err := p.client.Do(req)
	if err != nil {
		return nil, fmt.Errorf("%w: Google's keys: %v", ErrUnavailable, err)
	}
	defer func() { _ = resp.Body.Close() }()
	raw, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil || resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("%w: Google's keys answered HTTP %d", ErrUnavailable, resp.StatusCode)
	}
	var set struct {
		Keys []struct {
			Kty, Kid, N, E, Alg string
		} `json:"keys"`
	}
	if err := json.Unmarshal(raw, &set); err != nil {
		return nil, fmt.Errorf("%w: Google's keys: %v", ErrUnavailable, err)
	}
	out := map[string]*rsa.PublicKey{}
	for _, k := range set.Keys {
		if k.Kty != "RSA" || k.Kid == "" {
			continue
		}
		n, err1 := base64.RawURLEncoding.DecodeString(k.N)
		e, err2 := base64.RawURLEncoding.DecodeString(k.E)
		if err1 != nil || err2 != nil || len(e) == 0 || len(e) > 4 {
			continue
		}
		exp := int(new(big.Int).SetBytes(e).Int64())
		out[k.Kid] = &rsa.PublicKey{N: new(big.Int).SetBytes(n), E: exp}
	}
	if len(out) == 0 {
		return nil, fmt.Errorf("%w: Google's keys hold no RSA key", ErrUnavailable)
	}
	return out, nil
}
