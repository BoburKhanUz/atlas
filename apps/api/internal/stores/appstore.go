// Package stores verifies the app stores' subscriptions (B11,
// docs/plan/B11.md): Google Play through the Play Developer API and its
// real-time notifications, the App Store through the transactions and
// notifications Apple signs. It turns what a store says into a
// subscriptions.StoreWord; the grants are kept by package subscriptions.
//
// Everything is the standard library: the App Store's JWS (ES256 with an
// x5c chain to Apple's root) and Google's tokens (RS256) need nothing more.
package stores

import (
	"bytes"
	"crypto/ecdsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/asn1"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"math/big"
	"strings"
	"time"
)

// ErrInvalid: not a purchase of ours the store confirms (a bad signature,
// another app, environment or product, a pending payment).
var ErrInvalid = errors.New("stores: not a valid purchase")

// ErrUnavailable: the store is not configured here or did not answer.
var ErrUnavailable = errors.New("stores: the store is unavailable")

// ErrPaymentsOff: payments are off for the user, so no purchase is taken (a
// store's notification of a purchase already recorded is still applied).
var ErrPaymentsOff = errors.New("stores: payments are off")

func invalid(format string, args ...any) error {
	return fmt.Errorf("%w: %s", ErrInvalid, fmt.Sprintf(format, args...))
}

// The extensions Apple marks its signing certificates with (the App Store
// Server Library checks the same two).
var (
	oidAppleLeaf         = asn1.ObjectIdentifier{1, 2, 840, 113635, 100, 6, 11, 1}
	oidAppleIntermediate = asn1.ObjectIdentifier{1, 2, 840, 113635, 100, 6, 2, 1}
)

// AppleVerifier verifies what the App Store signs: a JWS whose header's x5c
// holds the signing certificate, Apple's intermediate and the root, checked
// up to the root the operator installed (Apple Root CA - G3).
type AppleVerifier struct {
	root        *x509.Certificate
	bundleID    string
	environment string
	appID       int64
}

// NewAppleVerifier returns a verifier for the app's bundle id that accepts
// what Apple signed in the environment (Production or Sandbox) and, always,
// in its Sandbox: Apple's reviewers and testers buy there with the app of
// the store, and the service takes such a purchase from a test account
// only. appID is checked on production notifications when set.
func NewAppleVerifier(root *x509.Certificate, bundleID, environment string, appID int64) *AppleVerifier {
	return &AppleVerifier{root: root, bundleID: bundleID, environment: environment, appID: appID}
}

// appleSandbox is Apple's name of its test environment.
const appleSandbox = "Sandbox"

// accepts says whether the server reads what Apple signed in environment.
func (v *AppleVerifier) accepts(environment string) bool {
	return environment == v.environment || environment == appleSandbox
}

// AppleTransaction is the part of a JWSTransactionDecodedPayload the server
// reads.
type AppleTransaction struct {
	TransactionID         string `json:"transactionId"`
	OriginalTransactionID string `json:"originalTransactionId"`
	BundleID              string `json:"bundleId"`
	ProductID             string `json:"productId"`
	PurchaseDate          int64  `json:"purchaseDate"`
	OriginalPurchaseDate  int64  `json:"originalPurchaseDate"`
	ExpiresDate           int64  `json:"expiresDate"`
	Type                  string `json:"type"`
	AppAccountToken       string `json:"appAccountToken"`
	Environment           string `json:"environment"`
	RevocationDate        int64  `json:"revocationDate"`
	SignedDate            int64  `json:"signedDate"`
	// IsUpgraded: the user moved to another plan at once, so another
	// transaction took this one's place.
	IsUpgraded bool `json:"isUpgraded"`
}

// AppleRenewal is the part of a JWSRenewalInfoDecodedPayload the server
// reads.
type AppleRenewal struct {
	OriginalTransactionID  string `json:"originalTransactionId"`
	AutoRenewStatus        int    `json:"autoRenewStatus"`
	Environment            string `json:"environment"`
	GracePeriodExpiresDate int64  `json:"gracePeriodExpiresDate"`
	IsInBillingRetryPeriod bool   `json:"isInBillingRetryPeriod"`
	SignedDate             int64  `json:"signedDate"`
}

// AppleNotification is the part of a ResponseBodyV2DecodedPayload the
// server reads.
type AppleNotification struct {
	NotificationType string `json:"notificationType"`
	Subtype          string `json:"subtype"`
	NotificationUUID string `json:"notificationUUID"`
	SignedDate       int64  `json:"signedDate"`
	Data             *struct {
		AppAppleID            int64  `json:"appAppleId"`
		BundleID              string `json:"bundleId"`
		Environment           string `json:"environment"`
		SignedTransactionInfo string `json:"signedTransactionInfo"`
		SignedRenewalInfo     string `json:"signedRenewalInfo"`
	} `json:"data"`
}

// appleSubscriptionType is the transaction type of an auto-renewable
// subscription.
const appleSubscriptionType = "Auto-Renewable Subscription"

// Transaction verifies a signed transaction of an environment the server
// accepts and of the app's bundle, and returns it.
func (v *AppleVerifier) Transaction(jws string) (AppleTransaction, error) {
	var t AppleTransaction
	if err := v.verify(jws, &t, func() int64 { return t.SignedDate }); err != nil {
		return AppleTransaction{}, err
	}
	switch {
	case t.BundleID != v.bundleID:
		return AppleTransaction{}, invalid("the transaction is of another app")
	case !v.accepts(t.Environment):
		return AppleTransaction{}, invalid("the transaction is of the %s environment", t.Environment)
	case t.Type != appleSubscriptionType:
		return AppleTransaction{}, invalid("the transaction is not a subscription")
	case t.OriginalTransactionID == "" || len(t.OriginalTransactionID) > 512 || t.PurchaseDate <= 0 || t.ExpiresDate <= 0:
		return AppleTransaction{}, invalid("the transaction misses its ids or dates")
	}
	return t, nil
}

// Renewal verifies signed renewal information.
func (v *AppleVerifier) Renewal(jws string) (AppleRenewal, error) {
	var r AppleRenewal
	if err := v.verify(jws, &r, func() int64 { return r.SignedDate }); err != nil {
		return AppleRenewal{}, err
	}
	if !v.accepts(r.Environment) {
		return AppleRenewal{}, invalid("the renewal information is of the %s environment", r.Environment)
	}
	return r, nil
}

// Notification verifies a signed notification. ours is false for a
// notification of another environment or app, which is not an error: Apple
// is answered and stops sending it.
func (v *AppleVerifier) Notification(jws string) (n AppleNotification, ours bool, err error) {
	if err := v.verify(jws, &n, func() int64 { return n.SignedDate }); err != nil {
		return AppleNotification{}, false, err
	}
	if n.Data == nil {
		return n, n.NotificationType != "", nil // e.g. a summary: nothing of a transaction
	}
	if n.Data.BundleID != v.bundleID || !v.accepts(n.Data.Environment) {
		return n, false, nil
	}
	if n.Data.Environment != appleSandbox && v.appID != 0 && n.Data.AppAppleID != v.appID {
		return n, false, nil
	}
	return n, true, nil
}

// verify checks the JWS's certificate chain up to the root, at the time it
// says it was signed (signedAt, read from the payload before it is trusted
// for that only, as the App Store Server Library does offline), and its
// signature, then decodes the payload into out.
func (v *AppleVerifier) verify(jws string, out any, signedAt func() int64) error {
	if v == nil || v.root == nil {
		return ErrUnavailable
	}
	parts := strings.Split(jws, ".")
	if len(parts) != 3 {
		return invalid("not a compact JWS")
	}
	rawHeader, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return invalid("the header is not base64url")
	}
	var header struct {
		Alg string   `json:"alg"`
		X5c []string `json:"x5c"`
	}
	if json.Unmarshal(rawHeader, &header) != nil || header.Alg != "ES256" || len(header.X5c) != 3 {
		return invalid("the header is not ES256 with a chain of three certificates")
	}
	certs := make([]*x509.Certificate, 3)
	for i, c := range header.X5c {
		der, err := base64.StdEncoding.DecodeString(c)
		if err != nil {
			return invalid("certificate %d is not base64", i)
		}
		if certs[i], err = x509.ParseCertificate(der); err != nil {
			return invalid("certificate %d does not parse", i)
		}
	}
	leaf, intermediate, root := certs[0], certs[1], certs[2]
	if !bytes.Equal(root.Raw, v.root.Raw) {
		return invalid("the chain does not end at Apple's root")
	}
	if !hasExtension(leaf, oidAppleLeaf) || !hasExtension(intermediate, oidAppleIntermediate) {
		return invalid("the chain's certificates are not Apple's signing certificates")
	}
	payload, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return invalid("the payload is not base64url")
	}
	dec := json.NewDecoder(bytes.NewReader(payload))
	if err := dec.Decode(out); err != nil {
		return invalid("the payload is not JSON")
	}
	when := time.UnixMilli(signedAt())
	if signedAt() <= 0 {
		return invalid("the payload has no signedDate")
	}
	roots := x509.NewCertPool()
	roots.AddCert(v.root)
	intermediates := x509.NewCertPool()
	intermediates.AddCert(intermediate)
	if _, err := leaf.Verify(x509.VerifyOptions{
		Roots: roots, Intermediates: intermediates, CurrentTime: when,
		KeyUsages: []x509.ExtKeyUsage{x509.ExtKeyUsageAny},
	}); err != nil {
		return invalid("the certificate chain does not verify: %v", err)
	}
	key, ok := leaf.PublicKey.(*ecdsa.PublicKey)
	if !ok {
		return invalid("the signing key is not ECDSA")
	}
	sig, err := base64.RawURLEncoding.DecodeString(parts[2])
	if err != nil || len(sig) != 64 {
		return invalid("the signature is not ES256")
	}
	digest := sha256.Sum256([]byte(parts[0] + "." + parts[1]))
	r, s := new(big.Int).SetBytes(sig[:32]), new(big.Int).SetBytes(sig[32:])
	if !ecdsa.Verify(key, digest[:], r, s) {
		return invalid("the signature does not verify")
	}
	return nil
}

func hasExtension(c *x509.Certificate, oid asn1.ObjectIdentifier) bool {
	for _, e := range c.Extensions {
		if e.Id.Equal(oid) {
			return true
		}
	}
	return false
}
