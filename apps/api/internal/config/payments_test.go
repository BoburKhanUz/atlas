package config_test

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"fmt"
	"log/slog"
	"math/big"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"lookly/internal/config"
)

const (
	clickSecret = "Cl1ck-s3cret-KEY"
	paymeKey    = "PaYme#s3cret&key"
)

// writeServiceAccount writes a service account key file as Google's console
// makes it and returns its path.
func writeServiceAccount(t *testing.T) string {
	t.Helper()
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	der, err := x509.MarshalPKCS8PrivateKey(key)
	if err != nil {
		t.Fatal(err)
	}
	raw, err := json.Marshal(map[string]string{
		"type": "service_account", "client_email": "billing@lookly-test.iam.gserviceaccount.com",
		"private_key": string(pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: der})), "token_uri": "https://oauth2.googleapis.com/token",
	})
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(t.TempDir(), "play.json")
	if err := os.WriteFile(path, raw, 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

// writeRoot writes a self-signed CA certificate with the name as DER (as
// Apple serves its root) and returns its path.
func writeRoot(t *testing.T, name string, ca bool) string {
	t.Helper()
	key, err := ecdsa.GenerateKey(elliptic.P384(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	tpl := &x509.Certificate{
		SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: name}, NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().Add(time.Hour),
		IsCA: ca, BasicConstraintsValid: true, KeyUsage: x509.KeyUsageCertSign,
	}
	der, err := x509.CreateCertificate(rand.Reader, tpl, tpl, &key.PublicKey, key)
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(t.TempDir(), "root.cer")
	if err := os.WriteFile(path, der, 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

// fingerprint is the SHA-256 of a root file, as Apple's page shows it
// (upper case, colons between the bytes).
func fingerprint(t *testing.T, path string) string {
	t.Helper()
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	sum := sha256.Sum256(raw)
	pairs := []string{}
	for _, b := range sum {
		pairs = append(pairs, strings.ToUpper(hex.EncodeToString([]byte{b})))
	}
	return strings.Join(pairs, ":")
}

func TestNoPaymentWayIsConfiguredByDefault(t *testing.T) {
	t.Parallel()
	c, err := config.Load(env(valid()))
	if err != nil {
		t.Fatal(err)
	}
	p := c.Payments
	if p.ClickConfigured() || p.PaymeConfigured() || p.GooglePlayConfigured() || p.AppStoreConfigured() {
		t.Fatalf("a payment way is configured by default: %s", p)
	}
	if p.GooglePlayPackage != "uz.lookly.app" || p.AppleBundleID != "uz.lookly.app" || p.PaymeCheckoutURL != "https://checkout.paycom.uz" || p.ClickCheckoutURL != "https://my.click.uz/services/pay" {
		t.Errorf("defaults: %+v", p)
	}
}

func TestEveryPaymentWayLoadsAndItsKeysStayHidden(t *testing.T) {
	t.Parallel()
	root := writeRoot(t, "Apple Root CA - G3", true)
	c, err := config.Load(env(with(map[string]string{
		"LOOKLY_CLICK_SERVICE_ID": "12345", "LOOKLY_CLICK_MERCHANT_ID": "6789", "LOOKLY_CLICK_SECRET_KEY": clickSecret,
		"LOOKLY_PAYME_MERCHANT_ID": "5e730e8e0b852a417aa49ceb", "LOOKLY_PAYME_KEY": paymeKey,
		"LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE": writeServiceAccount(t), "LOOKLY_GOOGLE_RTDN_AUDIENCE": "https://lookly.uz/api/v1/payments/google/rtdn",
		"LOOKLY_GOOGLE_RTDN_SERVICE_ACCOUNT": "pubsub-push@lookly-test.iam.gserviceaccount.com",
		"LOOKLY_APPLE_ROOT_CA_FILE":          root, "LOOKLY_APPLE_ROOT_CA_SHA256": fingerprint(t, root), "LOOKLY_APPLE_ENVIRONMENT": "Production", "LOOKLY_APPLE_APP_ID": "1234567890",
	})))
	if err != nil {
		t.Fatal(err)
	}
	p := c.Payments
	if !p.ClickConfigured() || !p.PaymeConfigured() || !p.GooglePlayConfigured() || !p.AppStoreConfigured() {
		t.Fatalf("not every way is configured: %s", p)
	}
	if p.ClickServiceID != "12345" || p.ClickMerchantID != "6789" || p.PaymeMerchantID != "5e730e8e0b852a417aa49ceb" || p.AppleAppID != 1234567890 || p.AppleEnvironment != "Production" {
		t.Errorf("loaded %+v", p)
	}
	var logged strings.Builder
	slog.New(slog.NewJSONHandler(&logged, nil)).Info("config", "config", c)
	for _, shown := range []string{c.String(), fmt.Sprintf("%v %+v %#v", c, c, p), logged.String()} {
		for _, secret := range []string{clickSecret, paymeKey, "PRIVATE KEY", p.GooglePlayServiceAccount.PrivateKey[40:80]} {
			if strings.Contains(shown, secret) {
				t.Fatalf("a payment key is shown: %q in %s", secret, shown)
			}
		}
	}
	if !strings.Contains(logged.String(), "appleRootSHA256") {
		t.Error("the log does not show the Apple root's fingerprint for the operator to compare")
	}
}

func TestAPaymentWaySetInPartStopsTheServer(t *testing.T) {
	t.Parallel()
	account := writeServiceAccount(t)
	root := writeRoot(t, "Apple Root CA - G3", true)
	notApple := writeRoot(t, "Apple Root CA - G2", true)
	notCA := writeRoot(t, "Apple Root CA - G3", false)
	notJSON := filepath.Join(t.TempDir(), "x.json")
	if err := os.WriteFile(notJSON, []byte("{\"type\":\"authorized_user\"}"), 0o600); err != nil {
		t.Fatal(err)
	}
	google := map[string]string{"LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE": account, "LOOKLY_GOOGLE_RTDN_AUDIENCE": "https://lookly.uz/x", "LOOKLY_GOOGLE_RTDN_SERVICE_ACCOUNT": "push@x.iam.gserviceaccount.com"}
	apple := map[string]string{"LOOKLY_APPLE_ROOT_CA_FILE": root, "LOOKLY_APPLE_ROOT_CA_SHA256": fingerprint(t, root), "LOOKLY_APPLE_ENVIRONMENT": "Production", "LOOKLY_APPLE_APP_ID": "1"}
	merge := func(base map[string]string, changes map[string]string) map[string]string {
		out := map[string]string{}
		for k, v := range base {
			out[k] = v
		}
		for k, v := range changes {
			if v == "<unset>" {
				delete(out, k)
			} else {
				out[k] = v
			}
		}
		return out
	}
	for _, c := range []struct {
		name     string
		vars     map[string]string
		variable string
	}{
		{"click without its secret", map[string]string{"LOOKLY_CLICK_SERVICE_ID": "1", "LOOKLY_CLICK_MERCHANT_ID": "2"}, "LOOKLY_CLICK_SECRET_KEY"},
		{"click with only its secret", map[string]string{"LOOKLY_CLICK_SECRET_KEY": clickSecret}, "LOOKLY_CLICK_SERVICE_ID"},
		{"a click id that is not digits", map[string]string{"LOOKLY_CLICK_SERVICE_ID": "abc", "LOOKLY_CLICK_MERCHANT_ID": "2", "LOOKLY_CLICK_SECRET_KEY": clickSecret}, "LOOKLY_CLICK_SERVICE_ID"},
		{"a click secret with a space", map[string]string{"LOOKLY_CLICK_SERVICE_ID": "1", "LOOKLY_CLICK_MERCHANT_ID": "2", "LOOKLY_CLICK_SECRET_KEY": "a b"}, "LOOKLY_CLICK_SECRET_KEY"},
		{"payme without its key", map[string]string{"LOOKLY_PAYME_MERCHANT_ID": "5e730e8e0b852a417aa49ceb"}, "LOOKLY_PAYME_KEY"},
		{"a payme id of another shape", map[string]string{"LOOKLY_PAYME_MERCHANT_ID": "123", "LOOKLY_PAYME_KEY": paymeKey}, "LOOKLY_PAYME_MERCHANT_ID"},
		{"a plain-http payme checkout", map[string]string{"LOOKLY_PAYME_CHECKOUT_URL": "http://checkout.test.paycom.uz"}, "LOOKLY_PAYME_CHECKOUT_URL"},
		{"google without the push audience", merge(google, map[string]string{"LOOKLY_GOOGLE_RTDN_AUDIENCE": "<unset>"}), "LOOKLY_GOOGLE_RTDN_AUDIENCE"},
		{"google without the key file", merge(google, map[string]string{"LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE": "<unset>"}), "LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE"},
		{"a key file that is missing", merge(google, map[string]string{"LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE": "/nonexistent/play.json"}), "LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE"},
		{"a key file of another kind", merge(google, map[string]string{"LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE": notJSON}), "LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE"},
		{"apple without its root", merge(apple, map[string]string{"LOOKLY_APPLE_ROOT_CA_FILE": "<unset>"}), "LOOKLY_APPLE_ROOT_CA_FILE"},
		{"another root than G3", merge(apple, map[string]string{"LOOKLY_APPLE_ROOT_CA_FILE": notApple}), "LOOKLY_APPLE_ROOT_CA_FILE"},
		{"a root that is not a CA", merge(apple, map[string]string{"LOOKLY_APPLE_ROOT_CA_FILE": notCA}), "LOOKLY_APPLE_ROOT_CA_FILE"},
		{"the sandbox in production", merge(apple, map[string]string{"LOOKLY_APPLE_ENVIRONMENT": "Sandbox"}), "LOOKLY_APPLE_ENVIRONMENT"},
		{"production without the app id", merge(apple, map[string]string{"LOOKLY_APPLE_APP_ID": "<unset>"}), "LOOKLY_APPLE_APP_ID"},
		{"an unknown environment", merge(apple, map[string]string{"LOOKLY_APPLE_ENVIRONMENT": "Xcode"}), "LOOKLY_APPLE_ENVIRONMENT"},
		{"production without the root's fingerprint", merge(apple, map[string]string{"LOOKLY_APPLE_ROOT_CA_SHA256": "<unset>"}), "LOOKLY_APPLE_ROOT_CA_SHA256"},
		{"a fingerprint that is not one", merge(apple, map[string]string{"LOOKLY_APPLE_ROOT_CA_SHA256": "63:34:3A"}), "LOOKLY_APPLE_ROOT_CA_SHA256"},
		{"a root file of another fingerprint", merge(apple, map[string]string{"LOOKLY_APPLE_ROOT_CA_FILE": writeRoot(t, "Apple Root CA - G3", true)}), "LOOKLY_APPLE_ROOT_CA_FILE"},
	} {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			_, err := config.Load(env(with(c.vars)))
			if err == nil || !strings.Contains(err.Error(), c.variable) {
				t.Fatalf("got %v, want a refusal naming %s", err, c.variable)
			}
			for _, secret := range []string{clickSecret, paymeKey} {
				if strings.Contains(err.Error(), secret) {
					t.Fatalf("the refusal shows a key: %v", err)
				}
			}
		})
	}
}

func TestTheSandboxAndATestCheckoutOutsideProduction(t *testing.T) {
	t.Parallel()
	c, err := config.Load(env(with(map[string]string{
		"LOOKLY_ENV":                "staging",
		"LOOKLY_APPLE_ROOT_CA_FILE": writeRoot(t, "Apple Root CA - G3", true), "LOOKLY_APPLE_ENVIRONMENT": "Sandbox",
		"LOOKLY_PAYME_CHECKOUT_URL": "https://checkout.test.paycom.uz",
	})))
	if err != nil {
		t.Fatal(err)
	}
	if c.Payments.AppleEnvironment != "Sandbox" || c.Payments.PaymeCheckoutURL != "https://checkout.test.paycom.uz" {
		t.Fatalf("got %+v", c.Payments)
	}
	vars := map[string]string{"LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE": writeServiceAccount(t), "LOOKLY_GOOGLE_RTDN_AUDIENCE": "https://staging.lookly.uz/x", "LOOKLY_GOOGLE_RTDN_SERVICE_ACCOUNT": "push@x.iam.gserviceaccount.com"}
	// Google Play's real purchases are never taken on staging.
	for envName, want := range map[string]bool{"staging": false, "production": true, "development": true} {
		vars["LOOKLY_ENV"] = envName
		c, err := config.Load(env(with(vars)))
		if err != nil {
			t.Fatalf("%s: %v", envName, err)
		}
		if p := c.Payments; p.GoogleRealPurchases != want {
			t.Errorf("Google's real purchases on %s: %v, want %v", envName, p.GoogleRealPurchases, want)
		}
	}
}

// Staging takes no real money (owner decision, 2026-12-25): each payment way
// that would is refused at startup, naming the variable and never the key.
func TestStagingRefusesRealPayments(t *testing.T) {
	t.Parallel()
	payme := map[string]string{"LOOKLY_PAYME_MERCHANT_ID": "5e730e8e0b852a417aa49ceb", "LOOKLY_PAYME_KEY": paymeKey}
	paymeAt := func(checkout string) map[string]string {
		return map[string]string{"LOOKLY_PAYME_MERCHANT_ID": payme["LOOKLY_PAYME_MERCHANT_ID"], "LOOKLY_PAYME_KEY": paymeKey, "LOOKLY_PAYME_CHECKOUT_URL": checkout}
	}
	const paymeRefusal = "LOOKLY_PAYME_CHECKOUT_URL: must be Payme's test checkout on staging (https://checkout.test.paycom.uz or https://test.paycom.uz)"
	for _, c := range []struct {
		name, want string
		vars       map[string]string
	}{
		{"Payme with no checkout named (the default is the live one)", paymeRefusal, payme},
		{"Payme's live checkout", paymeRefusal, paymeAt("https://checkout.paycom.uz")},
		{"Payme's live checkout in capitals", paymeRefusal, paymeAt("HTTPS://Checkout.Paycom.UZ/")},
		{"Payme's live checkout with its port", paymeRefusal, paymeAt("https://checkout.paycom.uz:443")},
		{"Payme's live checkout with a trailing dot", paymeRefusal, paymeAt("https://checkout.paycom.uz.")},
		{"a checkout that is not known to be a test one", paymeRefusal, paymeAt("https://pay.example.com")},
		{"a lookalike of the test checkout", paymeRefusal, paymeAt("https://test.paycom.uz.example.com")},
		{"Payme's live checkout named without its keys", paymeRefusal, map[string]string{"LOOKLY_PAYME_CHECKOUT_URL": "https://checkout.paycom.uz"}},
		{"Click", "LOOKLY_CLICK_SERVICE_ID: Click has no test checkout: not on staging",
			map[string]string{"LOOKLY_CLICK_SERVICE_ID": "12345", "LOOKLY_CLICK_MERCHANT_ID": "6789", "LOOKLY_CLICK_SECRET_KEY": clickSecret}},
		{"Click with another checkout", "LOOKLY_CLICK_SERVICE_ID: Click has no test checkout: not on staging",
			map[string]string{"LOOKLY_CLICK_SERVICE_ID": "12345", "LOOKLY_CLICK_MERCHANT_ID": "6789", "LOOKLY_CLICK_SECRET_KEY": clickSecret, "LOOKLY_CLICK_CHECKOUT_URL": "https://test.click.uz"}},
		{"Apple's Production", "LOOKLY_APPLE_ENVIRONMENT: Production takes real purchases: not on staging",
			map[string]string{"LOOKLY_APPLE_ROOT_CA_FILE": writeRoot(t, "Apple Root CA - G3", true), "LOOKLY_APPLE_ENVIRONMENT": "Production", "LOOKLY_APPLE_APP_ID": "1"}},
	} {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			vars := with(c.vars)
			vars["LOOKLY_ENV"] = "staging"
			_, err := config.Load(env(vars))
			if err == nil || !strings.Contains(err.Error(), c.want) {
				t.Fatalf("got %v, want %q", err, c.want)
			}
			if strings.Contains(err.Error(), paymeKey) || strings.Contains(err.Error(), clickSecret) {
				t.Fatalf("the refusal shows a key: %v", err)
			}
		})
	}
	// Payme's two test checkouts are taken with the test cabinet's keys.
	for _, checkout := range []string{"https://checkout.test.paycom.uz", "https://test.paycom.uz", "HTTPS://Test.Paycom.UZ/"} {
		vars := with(paymeAt(checkout))
		vars["LOOKLY_ENV"] = "staging"
		c, err := config.Load(env(vars))
		if want := strings.TrimSuffix(strings.ToLower(checkout), "/"); err != nil || !c.Payments.PaymeConfigured() || c.Payments.PaymeCheckoutURL != want {
			t.Errorf("%s on staging: %v, configured %v, %q", checkout, err, c.Payments.PaymeConfigured(), c.Payments.PaymeCheckoutURL)
		}
	}
	// A staging server with no payment way starts, as today.
	vars := with(nil)
	vars["LOOKLY_ENV"] = "staging"
	c, err := config.Load(env(vars))
	if err != nil {
		t.Errorf("staging without payments: %v", err)
	}
	// Payme's keys may be connected in the admin panel: the buyer is then
	// sent to the test checkout, never to the live one.
	if c.Payments.PaymeCheckoutURL != "https://checkout.test.paycom.uz" {
		t.Errorf("Payme's checkout on staging, not named: %q", c.Payments.PaymeCheckoutURL)
	}
}

// Production takes Payme's live checkout only (P0-E): a test checkout
// (checkout.test.paycom.uz, test.paycom.uz) takes no real money, and with
// the test cabinet's key its payments would grant real Premium. Staging keeps
// the test checkout.
func TestProductionRefusesAPaymeCheckoutOtherThanTheLiveOne(t *testing.T) {
	t.Parallel()
	for _, checkout := range []string{"https://checkout.test.paycom.uz", "https://test.paycom.uz", "https://pay.example.com", "https://checkout.paycom.uz:8443"} {
		_, err := config.Load(env(with(map[string]string{"LOOKLY_PAYME_CHECKOUT_URL": checkout})))
		if err == nil || !strings.Contains(err.Error(), "LOOKLY_PAYME_CHECKOUT_URL: must be https://checkout.paycom.uz (Payme's live checkout) in production") {
			t.Errorf("%s in production: got %v, want the refusal", checkout, err)
		}
	}
	for _, checkout := range []string{"https://checkout.paycom.uz", "https://checkout.paycom.uz/", "HTTPS://Checkout.Paycom.UZ"} {
		c, err := config.Load(env(with(map[string]string{"LOOKLY_PAYME_CHECKOUT_URL": checkout})))
		if err != nil || c.Payments.PaymeCheckoutURL != "https://checkout.paycom.uz" {
			t.Errorf("%s in production: %v, %q", checkout, err, c.Payments.PaymeCheckoutURL)
		}
	}
	c, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": "staging", "LOOKLY_PAYME_CHECKOUT_URL": "https://test.paycom.uz"})))
	if err != nil || c.Payments.PaymeCheckoutURL != "https://test.paycom.uz" {
		t.Errorf("Payme's test checkout on staging: %v, %q", err, c.Payments.PaymeCheckoutURL)
	}
}

// The stores' test purchases are taken from the admin panel's test accounts
// only (ADR 0023): no variable the configuration reads can take them from
// anybody else, so there is no setting for production to refuse.
func TestNoSettingTakesTestPurchases(t *testing.T) {
	t.Parallel()
	vars := with(map[string]string{"LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE": writeServiceAccount(t), "LOOKLY_GOOGLE_RTDN_AUDIENCE": "https://lookly.uz/x", "LOOKLY_GOOGLE_RTDN_SERVICE_ACCOUNT": "push@x.iam.gserviceaccount.com"})
	read := map[string]bool{}
	c, err := config.Load(func(name string) (string, bool) {
		read[name] = true
		v, ok := vars[name]
		return v, ok
	})
	if err != nil {
		t.Fatal(err)
	}
	if !c.Payments.GooglePlayConfigured() {
		t.Fatal("Google Play is not configured")
	}
	for name := range read {
		if strings.Contains(name, "TEST") || strings.Contains(name, "SANDBOX") || strings.Contains(name, "LICENSE") {
			t.Errorf("the configuration reads %s, which looks like a test purchase switch", name)
		}
	}
}

// Each checkout takes its provider's live origin only in production (P0-E):
// a lookalike host, plain http, a user part, another path or port is refused;
// a trailing slash and the case of the scheme and host change nothing.
func TestProductionPinsEachCheckoutToTheLiveOrigin(t *testing.T) {
	t.Parallel()
	for _, tc := range []struct {
		name, live string
		refused    []string
		accepted   []string
		staging    string
		read       func(config.Payments) string
	}{
		{
			name: "LOOKLY_PAYME_CHECKOUT_URL", live: "https://checkout.paycom.uz",
			refused: []string{"https://checkout.paycom.uz.example.com", "https://checkout-paycom.uz", "https://checkout.test.paycom.uz",
				"http://checkout.paycom.uz", "https://user@checkout.paycom.uz", "https://checkout.paycom.uz/pay", "https://checkout.paycom.uz:8443"},
			accepted: []string{"https://checkout.paycom.uz", "https://checkout.paycom.uz/", "HTTPS://CHECKOUT.Paycom.UZ"},
			staging:  "https://test.paycom.uz",
			read:     func(p config.Payments) string { return p.PaymeCheckoutURL },
		},
		{
			name: "LOOKLY_CLICK_CHECKOUT_URL", live: "https://my.click.uz/services/pay",
			refused: []string{"https://my.click.uz.example.com", "https://my-click.uz", "https://test.click.uz", "https://pay.example.com/services/pay",
				"http://my.click.uz", "https://user@my.click.uz/services/pay", "https://my.click.uz/other", "https://my.click.uz/Services/Pay",
				"https://my.click.uz:8443/services/pay"},
			accepted: []string{"https://my.click.uz", "https://my.click.uz/", "https://my.click.uz/services/pay", "HTTPS://MY.Click.UZ/services/pay"},
			staging:  "https://test.click.uz/services/pay",
			read:     func(p config.Payments) string { return p.ClickCheckoutURL },
		},
	} {
		for _, v := range tc.refused {
			c, err := config.Load(env(with(map[string]string{tc.name: v})))
			if err == nil || !strings.Contains(err.Error(), tc.name+": ") {
				t.Errorf("%s=%s in production: got %v (%q), want a refusal", tc.name, v, err, tc.read(c.Payments))
			}
		}
		for _, v := range tc.accepted {
			c, err := config.Load(env(with(map[string]string{tc.name: v})))
			if err != nil || tc.read(c.Payments) != tc.live {
				t.Errorf("%s=%s in production: %v, %q; want %s", tc.name, v, err, tc.read(c.Payments), tc.live)
			}
		}
		_, err := config.Load(env(with(map[string]string{tc.name: tc.staging})))
		if want := tc.name + ": must be " + tc.live; err == nil || !strings.Contains(err.Error(), want) {
			t.Errorf("%s=%s in production: got %v, want %q", tc.name, tc.staging, err, want)
		}
		c, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": "staging", tc.name: tc.staging})))
		if err != nil || tc.read(c.Payments) != tc.staging {
			t.Errorf("%s=%s on staging: %v, %q", tc.name, tc.staging, err, tc.read(c.Payments))
		}
	}
}

// PayX's token goes to PayX alone on a deployed server: only a test may name
// a stand-in.
func TestPayXsAddressIsForTestsOnly(t *testing.T) {
	t.Parallel()
	const name, address = "LOOKLY_PAYX_API_URL", "http://127.0.0.1:8099"
	for _, where := range []string{"production", "staging"} {
		if _, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": where, name: "https://payx.example.com"}))); err == nil || !strings.Contains(err.Error(), name+": is for development and tests only") {
			t.Errorf("%s: %v", where, err)
		}
	}
	c, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": "test", name: address})))
	if err != nil || c.Payments.PayXOrigin != address {
		t.Errorf("test: %v, %q", err, c.Payments.PayXOrigin)
	}
	if _, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": "test", name: "payx"}))); err == nil {
		t.Error("took an address that is none")
	}
}
