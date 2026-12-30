package config

import (
	"crypto/sha256"
	"crypto/x509"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"fmt"
	"log/slog"
	"os"
	"regexp"
	"slices"
	"strconv"
	"strings"
)

// Payments are the keys of the payment ways (B11, docs/plan/B11.md): Click
// and Payme on the website, Google Play and the App Store in the apps.
// Each way is optional: a way whose variables are all unset is not
// configured, and the server neither offers it nor accepts its calls. A way
// set only in part stops the server: a half-set key is a mistake, never a
// way to run without it. The keys are never printed. Click's and Payme's
// are used while the admin panel has none of its own, and PayX's are
// connected there only (docs/plan/PX-payment-keys.md).
type Payments struct {
	// Click (SHOP API): the service and merchant ids of the cabinet and
	// the secret key that signs Click's callbacks.
	ClickServiceID   string
	ClickMerchantID  string
	ClickSecretKey   string // secret
	ClickCheckoutURL string

	// Payme (Merchant API): the merchant id and the key Payme sends in
	// its Basic authorization (the cabinet's test key on a test server).
	PaymeMerchantID  string
	PaymeKey         string // secret
	PaymeCheckoutURL string

	// PayXOrigin is where PayX's API is reached (LOOKLY_PAYX_API_URL): "" is
	// PayX's own. A stand-in for the tests; refused on a deployed server,
	// whose token would go there.
	PayXOrigin string

	// Google Play: the app's package, the service account the server asks
	// the Play Developer API as (its key file), and what the Pub/Sub push
	// of the real-time notifications must carry: the OIDC token's audience
	// and its service account.
	GooglePlayPackage        string
	GooglePlayServiceAccount *GoogleServiceAccount // secret: holds a private key
	GoogleRTDNAudience       string
	GoogleRTDNServiceAccount string
	// GoogleRealPurchases: Google Play's real purchases are taken; never
	// on staging, as Apple's Production. No variable sets it: LOOKLY_ENV
	// alone does. Test purchases (licence testers) are taken on every
	// server from the admin panel's test accounts only, as Apple's Sandbox
	// (ADR 0023).
	GoogleRealPurchases bool

	// App Store: the app's bundle id, Apple's root certificate (Apple Root
	// CA - G3, the file from apple.com/certificateauthority, whose SHA-256
	// the operator copies from that page into LOOKLY_APPLE_ROOT_CA_SHA256:
	// required in production, checked whenever set), the environment the
	// server takes purchases from (test accounts' Sandbox purchases are
	// taken besides), and the app's Apple id (checked on
	// production notifications).
	AppleBundleID    string
	AppleRootCA      *x509.Certificate
	AppleEnvironment string
	AppleAppID       int64
}

// GoogleServiceAccount is what the server reads of a service account's key
// file.
type GoogleServiceAccount struct {
	ClientEmail string
	PrivateKey  string // secret: a PEM PKCS #8 key
	TokenURI    string
}

// The ways' configured states.
func (p Payments) ClickConfigured() bool      { return p.ClickSecretKey != "" }
func (p Payments) PaymeConfigured() bool      { return p.PaymeKey != "" }
func (p Payments) GooglePlayConfigured() bool { return p.GooglePlayServiceAccount != nil }
func (p Payments) AppStoreConfigured() bool   { return p.AppleRootCA != nil }

// The providers' own checkout addresses (their documentation's).
const (
	defaultClickCheckoutURL = "https://my.click.uz/services/pay"
	defaultPaymeCheckoutURL = "https://checkout.paycom.uz"
	// DefaultGooglePlayPackage is the app's id on Google Play (apps/mobile's
	// applicationId).
	DefaultGooglePlayPackage = "uz.lookly.app"
	// DefaultAppleBundleID is the app's bundle id (apps/mobile's iOS
	// PRODUCT_BUNDLE_IDENTIFIER).
	DefaultAppleBundleID = "uz.lookly.app"
	// The App Store's environments.
	AppleProduction = "Production"
	AppleSandbox    = "Sandbox"
)

// String keeps the keys out of fmt output.
func (p Payments) String() string {
	return fmt.Sprintf("Payments{Click:%s Payme:%s GooglePlay:%s AppStore:%s}",
		setOrNot(p.ClickSecretKey), setOrNot(p.PaymeKey), configured(p.GooglePlayConfigured()), configured(p.AppStoreConfigured()))
}

// GoString keeps the keys out of %#v.
func (p Payments) GoString() string { return p.String() }

// LogValue keeps the keys out of logs.
func (p Payments) LogValue() slog.Value {
	attrs := []slog.Attr{
		slog.String("click", setOrNot(p.ClickSecretKey)), slog.String("payme", setOrNot(p.PaymeKey)),
		slog.String("googlePlay", configured(p.GooglePlayConfigured())), slog.String("appStore", configured(p.AppStoreConfigured())),
	}
	if p.AppleRootCA != nil {
		// Compare with the fingerprint apple.com shows for Apple Root CA - G3.
		sum := sha256.Sum256(p.AppleRootCA.Raw)
		attrs = append(attrs, slog.String("appleRootSHA256", hex.EncodeToString(sum[:])), slog.String("appleEnvironment", p.AppleEnvironment))
	}
	return slog.GroupValue(attrs...)
}

func configured(ok bool) string {
	if ok {
		return "[set]"
	}
	return "[none]"
}

var (
	clickID     = regexp.MustCompile(`^[0-9]{1,12}$`)
	paymeID     = regexp.MustCompile(`^[0-9a-f]{24}$`)
	packageName = regexp.MustCompile(`^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$`)
	emailLike   = regexp.MustCompile(`^[^@\s]+@[^@\s]+$`)
)

// paymeTestCheckouts are Payme's test checkouts, the only ones staging sends
// a buyer to (owner decision, 2026-12-25: staging takes no real money). A
// list, not "anything but the live one": an address not known to be a test
// checkout is refused.
var paymeTestCheckouts = []string{"https://checkout.test.paycom.uz", "https://test.paycom.uz"}

// PaymeTestCheckout says whether url is one of Payme's test checkouts.
func PaymeTestCheckout(url string) bool { return slices.Contains(paymeTestCheckouts, url) }

// ValidClickID and ValidPaymeID say whether v can be an id of the Click
// cabinet (a service's or a merchant's) or a merchant id of the Payme one.
func ValidClickID(v string) bool { return clickID.MatchString(v) }
func ValidPaymeID(v string) bool { return paymeID.MatchString(v) }

const paymeStagingRefusal = "must be Payme's test checkout on staging (https://checkout.test.paycom.uz or https://test.paycom.uz): staging takes no real money, and empty means the live checkout"

// loadPayments reads the payment ways. readFile reads a key file (os.ReadFile
// outside tests).
func loadPayments(env Env, value func(string) (string, bool), raw func(string) (string, bool), readFile func(string) ([]byte, error), fail func(variable, format string, args ...any)) Payments {
	p := Payments{ClickCheckoutURL: defaultClickCheckoutURL, PaymeCheckoutURL: defaultPaymeCheckoutURL,
		GooglePlayPackage: DefaultGooglePlayPackage, AppleBundleID: DefaultAppleBundleID}

	// Click: the three together or none.
	serviceID, hasService := value("LOOKLY_CLICK_SERVICE_ID")
	merchantID, hasMerchant := value("LOOKLY_CLICK_MERCHANT_ID")
	secret, hasSecret := raw("LOOKLY_CLICK_SECRET_KEY")
	hasSecret = hasSecret && secret != ""
	if hasService || hasMerchant || hasSecret {
		switch {
		case env == Staging:
			// Staging takes no real money (owner decision, 2026-12-25), and
			// Click offers no test checkout: its keys always mean real money.
			fail("LOOKLY_CLICK_SERVICE_ID", "Click has no test checkout: not on staging, which takes no real money (leave LOOKLY_CLICK_SERVICE_ID, LOOKLY_CLICK_MERCHANT_ID and LOOKLY_CLICK_SECRET_KEY empty)")
		case !hasService || !clickID.MatchString(serviceID):
			fail("LOOKLY_CLICK_SERVICE_ID", "must be the service id of the Click cabinet (digits); Click is set only in part")
		case !hasMerchant || !clickID.MatchString(merchantID):
			fail("LOOKLY_CLICK_MERCHANT_ID", "must be the merchant id of the Click cabinet (digits); Click is set only in part")
		case !hasSecret || !headerToken.MatchString(secret):
			fail("LOOKLY_CLICK_SECRET_KEY", "must be the secret key of the Click cabinet exactly (no white space); Click is set only in part")
		default:
			p.ClickServiceID, p.ClickMerchantID, p.ClickSecretKey = serviceID, merchantID, secret
		}
	}
	if v, ok := value("LOOKLY_CLICK_CHECKOUT_URL"); ok {
		// Production takes Click's live checkout only, like Payme's below (P0-E).
		if origin, err := parseServiceOrigin(strings.TrimSuffix(v, "/services/pay"), env, "https://my.click.uz"); err != nil {
			fail("LOOKLY_CLICK_CHECKOUT_URL", "%v", err)
		} else if env == Production && origin+"/services/pay" != defaultClickCheckoutURL {
			fail("LOOKLY_CLICK_CHECKOUT_URL", "must be %s (Click's live checkout) in production; another page takes no real money or is not Click's (leave it empty for the live one)", defaultClickCheckoutURL)
		} else {
			p.ClickCheckoutURL = origin + "/services/pay"
		}
	}

	// Payme: the merchant id and the key together or none.
	merchant, hasPaymeMerchant := value("LOOKLY_PAYME_MERCHANT_ID")
	key, hasKey := raw("LOOKLY_PAYME_KEY")
	hasKey = hasKey && key != ""
	if hasPaymeMerchant || hasKey {
		switch {
		case !hasPaymeMerchant || !paymeID.MatchString(merchant):
			fail("LOOKLY_PAYME_MERCHANT_ID", "must be the merchant id of the Payme cabinet (24 hexadecimal characters); Payme is set only in part")
		case !hasKey || !headerToken.MatchString(key):
			fail("LOOKLY_PAYME_KEY", "must be the key of the Payme cabinet exactly (no white space); Payme is set only in part")
		default:
			p.PaymeMerchantID, p.PaymeKey = merchant, key
		}
	}
	if v, ok := value("LOOKLY_PAYME_CHECKOUT_URL"); ok {
		// Production takes Payme's live checkout only: a test checkout
		// (checkout.test.paycom.uz, test.paycom.uz) takes no real money,
		// and its payments, sent with the test cabinet's key, would grant
		// real Premium (P0-E). Staging takes the test checkouts only.
		if origin, err := parseServiceOrigin(v, env, defaultPaymeCheckoutURL); err != nil {
			fail("LOOKLY_PAYME_CHECKOUT_URL", "%v", err)
		} else if env == Staging && !PaymeTestCheckout(origin) {
			fail("LOOKLY_PAYME_CHECKOUT_URL", "%s", paymeStagingRefusal)
		} else if env == Production && origin != defaultPaymeCheckoutURL {
			fail("LOOKLY_PAYME_CHECKOUT_URL", "must be %s (Payme's live checkout) in production; a test checkout takes no real money (leave it empty for the live one)", defaultPaymeCheckoutURL)
		} else {
			p.PaymeCheckoutURL = origin
		}
	} else if env == Staging {
		if hasPaymeMerchant || hasKey {
			fail("LOOKLY_PAYME_CHECKOUT_URL", "%s", paymeStagingRefusal)
		}
		// The keys may be connected in the admin panel: staging never
		// sends a buyer to the live checkout.
		p.PaymeCheckoutURL = paymeTestCheckouts[0]
	}
	if v, ok := value("LOOKLY_PAYX_API_URL"); ok {
		origin, err := parsePublicBaseURL(v, env)
		switch {
		case env == Production || env == Staging:
			fail("LOOKLY_PAYX_API_URL", "is for development and tests only: PayX's token is sent to it")
		case err != nil:
			fail("LOOKLY_PAYX_API_URL", "%v", err)
		}
		p.PayXOrigin = origin
	}

	// Google Play.
	if v, ok := value("LOOKLY_GOOGLE_PLAY_PACKAGE"); ok {
		if !packageName.MatchString(v) {
			fail("LOOKLY_GOOGLE_PLAY_PACKAGE", "must be an application id such as %s", DefaultGooglePlayPackage)
		} else {
			p.GooglePlayPackage = v
		}
	}
	file, hasFile := value("LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE")
	audience, hasAudience := value("LOOKLY_GOOGLE_RTDN_AUDIENCE")
	pusher, hasPusher := value("LOOKLY_GOOGLE_RTDN_SERVICE_ACCOUNT")
	if hasFile || hasAudience || hasPusher {
		switch {
		case !hasFile:
			fail("LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE", "must name the service account's key file; Google Play is set only in part")
		case !hasAudience:
			fail("LOOKLY_GOOGLE_RTDN_AUDIENCE", "must be the audience the Pub/Sub push subscription puts in its token (the push address); Google Play is set only in part")
		case !hasPusher || !emailLike.MatchString(pusher):
			fail("LOOKLY_GOOGLE_RTDN_SERVICE_ACCOUNT", "must be the e-mail of the service account the Pub/Sub push signs as; Google Play is set only in part")
		default:
			account, err := readServiceAccount(readFile, file)
			if err != nil {
				fail("LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE", "%v", err)
				break
			}
			p.GooglePlayServiceAccount, p.GoogleRTDNAudience, p.GoogleRTDNServiceAccount = account, audience, pusher
			p.GoogleRealPurchases = env != Staging
		}
	}

	// App Store.
	if v, ok := value("LOOKLY_APPLE_BUNDLE_ID"); ok {
		if !packageName.MatchString(v) {
			fail("LOOKLY_APPLE_BUNDLE_ID", "must be a bundle id such as %s", DefaultAppleBundleID)
		} else {
			p.AppleBundleID = v
		}
	}
	root, hasRoot := value("LOOKLY_APPLE_ROOT_CA_FILE")
	environment, hasEnvironment := value("LOOKLY_APPLE_ENVIRONMENT")
	appID, hasAppID := value("LOOKLY_APPLE_APP_ID")
	fingerprint, hasFingerprint := value("LOOKLY_APPLE_ROOT_CA_SHA256")
	wantRoot, fingerprintOK := sha256Hex(fingerprint)
	if hasRoot || hasEnvironment || hasAppID || hasFingerprint {
		switch {
		case !hasRoot:
			fail("LOOKLY_APPLE_ROOT_CA_FILE", "must name the file of Apple Root CA - G3; the App Store is set only in part")
		case environment != AppleProduction && environment != AppleSandbox:
			fail("LOOKLY_APPLE_ENVIRONMENT", "must be Production or Sandbox")
		case environment == AppleSandbox && env == Production:
			fail("LOOKLY_APPLE_ENVIRONMENT", "Sandbox takes test purchases: not in production")
		case environment == AppleProduction && env == Staging:
			fail("LOOKLY_APPLE_ENVIRONMENT", "Production takes real purchases: not on staging")
		case environment == AppleProduction && !hasAppID:
			fail("LOOKLY_APPLE_APP_ID", "must be the app's Apple id (digits) in Production")
		case hasFingerprint && !fingerprintOK:
			fail("LOOKLY_APPLE_ROOT_CA_SHA256", "must be the SHA-256 fingerprint of Apple Root CA - G3 (64 hex digits, colons allowed)")
		case env == Production && !hasFingerprint:
			fail("LOOKLY_APPLE_ROOT_CA_SHA256", "must be the SHA-256 fingerprint apple.com/certificateauthority shows for Apple Root CA - G3 in production")
		default:
			cert, err := readAppleRoot(readFile, root)
			if err != nil {
				fail("LOOKLY_APPLE_ROOT_CA_FILE", "%v", err)
				break
			}
			if sum := sha256.Sum256(cert.Raw); hasFingerprint && sum != wantRoot {
				fail("LOOKLY_APPLE_ROOT_CA_FILE", "is not the certificate whose SHA-256 is LOOKLY_APPLE_ROOT_CA_SHA256")
				break
			}
			if hasAppID {
				n, err := strconv.ParseInt(appID, 10, 64)
				if err != nil || n <= 0 {
					fail("LOOKLY_APPLE_APP_ID", "must be the app's Apple id (digits)")
					break
				}
				p.AppleAppID = n
			}
			p.AppleRootCA, p.AppleEnvironment = cert, environment
		}
	}
	return p
}

// readServiceAccount reads a Google service account key file (JSON). Errors
// never include the file's contents.
func readServiceAccount(readFile func(string) ([]byte, error), path string) (*GoogleServiceAccount, error) {
	raw, err := readFile(path)
	if err != nil {
		return nil, fmt.Errorf("cannot be read: %w", unwrapPath(err))
	}
	var f struct {
		Type        string `json:"type"`
		ClientEmail string `json:"client_email"`
		PrivateKey  string `json:"private_key"`
		TokenURI    string `json:"token_uri"`
	}
	if json.Unmarshal(raw, &f) != nil || f.Type != "service_account" || !emailLike.MatchString(f.ClientEmail) {
		return nil, fmt.Errorf("is not a service account key file (JSON with type service_account)")
	}
	block, _ := pem.Decode([]byte(f.PrivateKey))
	if block == nil {
		return nil, fmt.Errorf("holds no PEM private key")
	}
	if _, err := x509.ParsePKCS8PrivateKey(block.Bytes); err != nil {
		return nil, fmt.Errorf("holds a private key that is not PKCS #8")
	}
	if f.TokenURI == "" {
		f.TokenURI = "https://oauth2.googleapis.com/token"
	}
	if !strings.HasPrefix(f.TokenURI, "https://") {
		return nil, fmt.Errorf("names a token address that is not https")
	}
	return &GoogleServiceAccount{ClientEmail: f.ClientEmail, PrivateKey: f.PrivateKey, TokenURI: f.TokenURI}, nil
}

// readAppleRoot reads Apple's root certificate (DER, as Apple serves it, or
// PEM): a self-signed CA named Apple Root CA - G3.
func readAppleRoot(readFile func(string) ([]byte, error), path string) (*x509.Certificate, error) {
	raw, err := readFile(path)
	if err != nil {
		return nil, fmt.Errorf("cannot be read: %w", unwrapPath(err))
	}
	if block, _ := pem.Decode(raw); block != nil {
		raw = block.Bytes
	}
	cert, err := x509.ParseCertificate(raw)
	if err != nil {
		return nil, fmt.Errorf("is not a certificate")
	}
	if !cert.IsCA || cert.Subject.CommonName != "Apple Root CA - G3" || cert.CheckSignatureFrom(cert) != nil {
		return nil, fmt.Errorf("is not Apple Root CA - G3 (a self-signed CA certificate of that name)")
	}
	return cert, nil
}

// sha256Hex reads a SHA-256 fingerprint: 64 hex digits, colons and spaces
// between them allowed, any case.
func sha256Hex(v string) (sum [sha256.Size]byte, ok bool) {
	clean := strings.NewReplacer(":", "", " ", "").Replace(v)
	raw, err := hex.DecodeString(clean)
	if err != nil || len(raw) != sha256.Size {
		return sum, false
	}
	copy(sum[:], raw)
	return sum, true
}

// unwrapPath drops the path from a file error (it is in the variable).
func unwrapPath(err error) error {
	if pe, ok := err.(*os.PathError); ok {
		return pe.Err
	}
	return err
}
