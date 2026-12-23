// Package storestest stands in for the app stores at their HTTP boundary in
// tests: an Apple-shaped certificate chain that signs JWS as the App Store
// does, and a fake Google (OAuth token service, Play Developer API, OIDC
// keys and push tokens). No test calls a real store.
package storestest

import (
	"crypto"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/asn1"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"fmt"
	"math/big"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"
)

// AppleChain is a root named Apple Root CA - G3, an intermediate and a leaf
// with Apple's marker extensions, as the App Store signs with.
type AppleChain struct {
	Root         *x509.Certificate
	intermediate *x509.Certificate
	leaf         *x509.Certificate
	leafKey      *ecdsa.PrivateKey
}

// Options change the chain to test the refusals.
type Options struct {
	RootName           string // default "Apple Root CA - G3"
	NoLeafMarker       bool
	NoIntermediateMark bool
}

// NewAppleChain makes a chain valid for a year around now.
func NewAppleChain(t testing.TB, o Options) *AppleChain {
	t.Helper()
	if o.RootName == "" {
		o.RootName = "Apple Root CA - G3"
	}
	notBefore, notAfter := time.Now().Add(-365*24*time.Hour), time.Now().Add(365*24*time.Hour)
	rootKey := ecKey(t)
	rootTpl := &x509.Certificate{SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: o.RootName}, NotBefore: notBefore, NotAfter: notAfter,
		IsCA: true, BasicConstraintsValid: true, KeyUsage: x509.KeyUsageCertSign}
	root := cert(t, rootTpl, rootTpl, &rootKey.PublicKey, rootKey)

	intKey := ecKey(t)
	intTpl := &x509.Certificate{SerialNumber: big.NewInt(2), Subject: pkix.Name{CommonName: "Apple Worldwide Developer Relations Certification Authority"},
		NotBefore: notBefore, NotAfter: notAfter, IsCA: true, BasicConstraintsValid: true, KeyUsage: x509.KeyUsageCertSign}
	if !o.NoIntermediateMark {
		intTpl.ExtraExtensions = []pkix.Extension{{Id: asn1.ObjectIdentifier{1, 2, 840, 113635, 100, 6, 2, 1}, Value: []byte{5, 0}}}
	}
	intermediate := cert(t, intTpl, root, &intKey.PublicKey, rootKey)

	leafKey := ecKey(t)
	leafTpl := &x509.Certificate{SerialNumber: big.NewInt(3), Subject: pkix.Name{CommonName: "Prod ECC Mac App Store and iTunes Store Receipt Signing"},
		NotBefore: notBefore, NotAfter: notAfter, KeyUsage: x509.KeyUsageDigitalSignature}
	if !o.NoLeafMarker {
		leafTpl.ExtraExtensions = []pkix.Extension{{Id: asn1.ObjectIdentifier{1, 2, 840, 113635, 100, 6, 11, 1}, Value: []byte{5, 0}}}
	}
	leaf := cert(t, leafTpl, intermediate, &leafKey.PublicKey, intKey)
	return &AppleChain{Root: root, intermediate: intermediate, leaf: leaf, leafKey: leafKey}
}

func ecKey(t testing.TB) *ecdsa.PrivateKey {
	t.Helper()
	k, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	return k
}

func cert(t testing.TB, tpl, parent *x509.Certificate, pub, signer any) *x509.Certificate {
	t.Helper()
	der, err := x509.CreateCertificate(rand.Reader, tpl, parent, pub, signer)
	if err != nil {
		t.Fatal(err)
	}
	c, err := x509.ParseCertificate(der)
	if err != nil {
		t.Fatal(err)
	}
	return c
}

// RootPEM is the root as a PEM file's contents.
func (c *AppleChain) RootPEM() []byte {
	return pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: c.Root.Raw})
}

// Sign signs the payload as the App Store does (ES256, x5c of the chain).
func (c *AppleChain) Sign(t testing.TB, payload any) string {
	t.Helper()
	x5c := []string{
		base64.StdEncoding.EncodeToString(c.leaf.Raw), base64.StdEncoding.EncodeToString(c.intermediate.Raw), base64.StdEncoding.EncodeToString(c.Root.Raw),
	}
	header, err := json.Marshal(map[string]any{"alg": "ES256", "x5c": x5c})
	if err != nil {
		t.Fatal(err)
	}
	body, err := json.Marshal(payload)
	if err != nil {
		t.Fatal(err)
	}
	signing := base64.RawURLEncoding.EncodeToString(header) + "." + base64.RawURLEncoding.EncodeToString(body)
	digest := sha256.Sum256([]byte(signing))
	r, s, err := ecdsa.Sign(rand.Reader, c.leafKey, digest[:])
	if err != nil {
		t.Fatal(err)
	}
	sig := make([]byte, 64)
	r.FillBytes(sig[:32])
	s.FillBytes(sig[32:])
	return signing + "." + base64.RawURLEncoding.EncodeToString(sig)
}

// Transaction is a JWSTransactionDecodedPayload of a Premium subscription.
func Transaction(bundleID, environment, product, originalID, accountToken string, purchase, expires time.Time) map[string]any {
	return map[string]any{
		"transactionId": originalID + "-" + fmt.Sprint(purchase.UnixMilli()), "originalTransactionId": originalID, "bundleId": bundleID,
		"productId": product, "purchaseDate": purchase.UnixMilli(), "originalPurchaseDate": purchase.UnixMilli(), "expiresDate": expires.UnixMilli(),
		"type": "Auto-Renewable Subscription", "appAccountToken": accountToken, "environment": environment,
		"inAppOwnershipType": "PURCHASED", "signedDate": time.Now().UnixMilli(),
	}
}

// Google stands in for Google: its token service, the Play Developer API
// and the keys and tokens of its Pub/Sub pushes.
type Google struct {
	Server *httptest.Server
	// ServiceAccountKey is the service account's key (PEM PKCS #8), and
	// ClientEmail its address.
	ServiceAccountKey string
	ClientEmail       string

	pushKey *rsa.PrivateKey
	mu      sync.Mutex
	subs    map[string]map[string]any
	acked   map[string]int
	calls   map[string]int
	down    bool
	ackDown bool
}

// NewGoogle starts the fake.
func NewGoogle(t testing.TB) *Google {
	t.Helper()
	saKey, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	der, err := x509.MarshalPKCS8PrivateKey(saKey)
	if err != nil {
		t.Fatal(err)
	}
	pushKey, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	g := &Google{
		ServiceAccountKey: string(pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: der})), ClientEmail: "billing@lookly-test.iam.gserviceaccount.com",
		pushKey: pushKey, subs: map[string]map[string]any{}, acked: map[string]int{}, calls: map[string]int{},
	}
	mux := http.NewServeMux()
	mux.HandleFunc("POST /token", func(w http.ResponseWriter, r *http.Request) {
		if err := r.ParseForm(); err != nil || r.PostForm.Get("grant_type") != "urn:ietf:params:oauth:grant-type:jwt-bearer" || !g.validAssertion(r.PostForm.Get("assertion"), &saKey.PublicKey) {
			http.Error(w, `{"error":"invalid_grant"}`, http.StatusBadRequest)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"access_token":"play-access-token","expires_in":3600,"token_type":"Bearer"}`))
	})
	mux.HandleFunc("GET /androidpublisher/v3/applications/{pkg}/purchases/subscriptionsv2/tokens/{token}", func(w http.ResponseWriter, r *http.Request) {
		g.mu.Lock()
		defer g.mu.Unlock()
		g.calls["get"]++
		if g.down {
			http.Error(w, "unavailable", http.StatusServiceUnavailable)
			return
		}
		if r.Header.Get("Authorization") != "Bearer play-access-token" {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		sub, ok := g.subs[r.PathValue("pkg")+"/"+r.PathValue("token")]
		if !ok {
			http.Error(w, `{"error":{"code":404}}`, http.StatusNotFound)
			return
		}
		if g.acked[r.PathValue("token")] > 0 {
			sub["acknowledgementState"] = "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED"
		}
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(sub)
	})
	mux.HandleFunc("POST /androidpublisher/v3/applications/{pkg}/purchases/subscriptions/{id}/tokens/{rest}", func(w http.ResponseWriter, r *http.Request) {
		token, ok := strings.CutSuffix(r.PathValue("rest"), ":acknowledge")
		g.mu.Lock()
		defer g.mu.Unlock()
		if !ok || r.Header.Get("Authorization") != "Bearer play-access-token" {
			http.Error(w, "bad", http.StatusBadRequest)
			return
		}
		if g.ackDown {
			http.Error(w, "unavailable", http.StatusServiceUnavailable)
			return
		}
		g.acked[token]++
		w.WriteHeader(http.StatusOK)
	})
	mux.HandleFunc("GET /certs", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{"keys": []map[string]string{{
			"kty": "RSA", "kid": "push-key", "alg": "RS256", "use": "sig",
			"n": base64.RawURLEncoding.EncodeToString(pushKey.N.Bytes()),
			"e": base64.RawURLEncoding.EncodeToString(big.NewInt(int64(pushKey.E)).Bytes()),
		}}})
	})
	g.Server = httptest.NewServer(mux)
	t.Cleanup(g.Server.Close)
	return g
}

func (g *Google) validAssertion(assertion string, key *rsa.PublicKey) bool {
	parts := strings.Split(assertion, ".")
	if len(parts) != 3 {
		return false
	}
	sig, err := base64.RawURLEncoding.DecodeString(parts[2])
	if err != nil {
		return false
	}
	digest := sha256.Sum256([]byte(parts[0] + "." + parts[1]))
	if rsa.VerifyPKCS1v15(key, crypto.SHA256, digest[:], sig) != nil {
		return false
	}
	raw, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return false
	}
	var claims map[string]any
	return json.Unmarshal(raw, &claims) == nil && claims["iss"] == g.ClientEmail && claims["scope"] == "https://www.googleapis.com/auth/androidpublisher"
}

// TokenURL, CertsURL and APIURL are the fake's addresses.
func (g *Google) TokenURL() string { return g.Server.URL + "/token" }
func (g *Google) CertsURL() string { return g.Server.URL + "/certs" }
func (g *Google) APIURL() string   { return g.Server.URL }

// SetSubscription makes Google know the purchase token's subscription
// (a SubscriptionPurchaseV2).
func (g *Google) SetSubscription(pkg, token string, sub map[string]any) {
	g.mu.Lock()
	defer g.mu.Unlock()
	g.subs[pkg+"/"+token] = sub
}

// SetDown makes the Play Developer API answer 503.
func (g *Google) SetDown(down bool) {
	g.mu.Lock()
	defer g.mu.Unlock()
	g.down = down
}

// SetAcknowledgeDown makes the acknowledge call answer 503 (the reads still
// work).
func (g *Google) SetAcknowledgeDown(down bool) {
	g.mu.Lock()
	defer g.mu.Unlock()
	g.ackDown = down
}

// Acknowledged is how many times the token was acknowledged.
func (g *Google) Acknowledged(token string) int {
	g.mu.Lock()
	defer g.mu.Unlock()
	return g.acked[token]
}

// Subscription is a SubscriptionPurchaseV2 of Premium.
func Subscription(state, basePlan, accountToken string, start, expiry time.Time, autoRenew bool) map[string]any {
	return map[string]any{
		"kind": "androidpublisher#subscriptionPurchaseV2", "regionCode": "UZ", "startTime": start.UTC().Format(time.RFC3339Nano),
		"subscriptionState": state, "latestOrderId": "GPA.0000-0000-0000-00000", "acknowledgementState": "ACKNOWLEDGEMENT_STATE_PENDING",
		"externalAccountIdentifiers": map[string]string{"obfuscatedExternalAccountId": accountToken},
		"lineItems": []map[string]any{{
			"productId": "premium", "expiryTime": expiry.UTC().Format(time.RFC3339Nano),
			"autoRenewingPlan": map[string]any{"autoRenewEnabled": autoRenew}, "offerDetails": map[string]any{"basePlanId": basePlan},
		}},
	}
}

// PushToken is an OIDC token as Pub/Sub sends with a push; change edits
// the claims before signing.
func (g *Google) PushToken(t testing.TB, audience, email string, change func(map[string]any)) string {
	t.Helper()
	claims := map[string]any{
		"iss": "https://accounts.google.com", "aud": audience, "email": email, "email_verified": true,
		"iat": time.Now().Unix(), "exp": time.Now().Add(time.Hour).Unix(), "sub": "1234567890",
	}
	if change != nil {
		change(claims)
	}
	header := base64.RawURLEncoding.EncodeToString([]byte(`{"alg":"RS256","kid":"push-key","typ":"JWT"}`))
	body, err := json.Marshal(claims)
	if err != nil {
		t.Fatal(err)
	}
	signing := header + "." + base64.RawURLEncoding.EncodeToString(body)
	digest := sha256.Sum256([]byte(signing))
	sig, err := rsa.SignPKCS1v15(rand.Reader, g.pushKey, crypto.SHA256, digest[:])
	if err != nil {
		t.Fatal(err)
	}
	return signing + "." + base64.RawURLEncoding.EncodeToString(sig)
}

// Push is a Pub/Sub push body carrying the notification.
func Push(t testing.TB, notification map[string]any) []byte {
	t.Helper()
	data, err := json.Marshal(notification)
	if err != nil {
		t.Fatal(err)
	}
	body, err := json.Marshal(map[string]any{
		"message":      map[string]any{"data": base64.StdEncoding.EncodeToString(data), "messageId": "136969346945", "publishTime": time.Now().UTC().Format(time.RFC3339)},
		"subscription": "projects/lookly-test/subscriptions/play-rtdn",
	})
	if err != nil {
		t.Fatal(err)
	}
	return body
}
