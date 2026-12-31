package stores_test

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"testing"
	"time"

	"lookly/internal/stores"
	"lookly/internal/stores/storestest"
	"lookly/internal/subscriptions"
)

const bundle = "uz.lookly.app"

func TestAnAppleTransactionVerifiesUpToTheRoot(t *testing.T) {
	t.Parallel()
	chain := storestest.NewAppleChain(t, storestest.Options{})
	v := stores.NewAppleVerifier(chain.Root, bundle, "Sandbox", 0)
	now := time.Now()
	jws := chain.Sign(t, storestest.Transaction(bundle, "Sandbox", stores.AppleMonthlyProduct, "2000000123", "6f1d2c4e-1111-4a2b-8c3d-000000000001", now, now.AddDate(0, 1, 0)))
	got, err := v.Transaction(jws)
	if err != nil {
		t.Fatal(err)
	}
	if got.OriginalTransactionID != "2000000123" || got.ProductID != stores.AppleMonthlyProduct || got.AppAccountToken != "6f1d2c4e-1111-4a2b-8c3d-000000000001" {
		t.Fatalf("got %+v", got)
	}
}

func TestWhatIsNotTheAppStoresIsRefused(t *testing.T) {
	t.Parallel()
	chain := storestest.NewAppleChain(t, storestest.Options{})
	now := time.Now()
	good := storestest.Transaction(bundle, "Sandbox", stores.AppleMonthlyProduct, "2000000123", "tok", now, now.AddDate(0, 1, 0))
	with := func(k string, v any) map[string]any {
		out := map[string]any{}
		for key, value := range good {
			out[key] = value
		}
		out[k] = v
		return out
	}
	other := storestest.NewAppleChain(t, storestest.Options{})
	noLeaf := storestest.NewAppleChain(t, storestest.Options{NoLeafMarker: true})
	noInt := storestest.NewAppleChain(t, storestest.Options{NoIntermediateMark: true})
	signed := chain.Sign(t, good)
	parts := strings.Split(signed, ".")
	tampered := parts[0] + "." + strings.Split(chain.Sign(t, with("expiresDate", now.AddDate(5, 0, 0).UnixMilli())), ".")[1] + "." + parts[2]
	for name, jws := range map[string]string{
		"another root":                   other.Sign(t, good),
		"a leaf without Apple's marker":  noLeaf.Sign(t, good),
		"an intermediate without marker": noInt.Sign(t, good),
		"a changed payload":              tampered,
		"another app":                    chain.Sign(t, with("bundleId", "com.example.other")),
		"another environment":            chain.Sign(t, with("environment", "Production")),
		"not a subscription":             chain.Sign(t, with("type", "Consumable")),
		"no signed date":                 chain.Sign(t, with("signedDate", 0)),
		"not a JWS":                      "abc.def",
		"no chain":                       "eyJhbGciOiJFUzI1NiJ9." + parts[1] + "." + parts[2],
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			v := stores.NewAppleVerifier(chain.Root, bundle, "Sandbox", 0)
			if _, err := v.Transaction(jws); !errors.Is(err, stores.ErrInvalid) {
				t.Fatalf("got %v, want ErrInvalid", err)
			}
		})
	}
}

// The Sandbox's transactions are read on every server (the service takes
// them from the test accounts only); production's only where the server is
// set to Production, and no other environment's anywhere.
func TestTheEnvironmentsOfATransaction(t *testing.T) {
	t.Parallel()
	chain := storestest.NewAppleChain(t, storestest.Options{})
	now := time.Now()
	for server, takes := range map[string]map[string]bool{
		"Production": {"Production": true, "Sandbox": true, "Xcode": false, "": false},
		"Sandbox":    {"Production": false, "Sandbox": true, "Xcode": false, "": false},
	} {
		v := stores.NewAppleVerifier(chain.Root, bundle, server, 42)
		for environment, taken := range takes {
			tx, err := v.Transaction(chain.Sign(t, storestest.Transaction(bundle, environment, "uz.lookly.premium.monthly", "1", "acct", now, now.AddDate(0, 1, 0))))
			if taken && (err != nil || tx.Environment != environment) {
				t.Errorf("%s, a transaction of %q: %q, %v", server, environment, tx.Environment, err)
			}
			if !taken && !errors.Is(err, stores.ErrInvalid) {
				t.Errorf("%s, a transaction of %q: %v, want ErrInvalid", server, environment, err)
			}
			_, err = v.Renewal(chain.Sign(t, map[string]any{"originalTransactionId": "1", "environment": environment, "signedDate": now.UnixMilli()}))
			if taken != (err == nil) {
				t.Errorf("%s, renewal information of %q: %v", server, environment, err)
			}
		}
	}
}

func TestANotificationOfAnotherAppIsNotOurs(t *testing.T) {
	t.Parallel()
	chain := storestest.NewAppleChain(t, storestest.Options{})
	v := stores.NewAppleVerifier(chain.Root, bundle, "Production", 42)
	for _, c := range []struct {
		name string
		data map[string]any
		ours bool
	}{
		{"ours", map[string]any{"appAppleId": 42, "bundleId": bundle, "environment": "Production"}, true},
		{"another app id", map[string]any{"appAppleId": 43, "bundleId": bundle, "environment": "Production"}, false},
		{"the sandbox, which names no app id", map[string]any{"bundleId": bundle, "environment": "Sandbox"}, true},
		{"the sandbox of another bundle", map[string]any{"bundleId": "x.y", "environment": "Sandbox"}, false},
		{"Xcode's own environment", map[string]any{"appAppleId": 42, "bundleId": bundle, "environment": "Xcode"}, false},
		{"no environment", map[string]any{"appAppleId": 42, "bundleId": bundle}, false},
		{"another bundle", map[string]any{"appAppleId": 42, "bundleId": "x.y", "environment": "Production"}, false},
	} {
		n := map[string]any{"notificationType": "DID_RENEW", "notificationUUID": "u", "signedDate": time.Now().UnixMilli(), "data": c.data}
		_, ours, err := v.Notification(chain.Sign(t, n))
		if err != nil || ours != c.ours {
			t.Errorf("%s: ours %t err %v, want %t", c.name, ours, err, c.ours)
		}
	}
}

func TestGooglePlayIsAskedAsTheServiceAccount(t *testing.T) {
	t.Parallel()
	g := storestest.NewGoogle(t)
	play, err := stores.NewGooglePlay(g.ClientEmail, g.ServiceAccountKey, g.TokenURL(), bundle, g.APIURL(), http.DefaultClient, true, time.Now)
	if err != nil {
		t.Fatal(err)
	}
	now := time.Now()
	g.SetSubscription(bundle, "tok-1", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", "acct", now, now.AddDate(0, 1, 0), true))
	sub, err := play.Subscription(context.Background(), "tok-1")
	if err != nil {
		t.Fatal(err)
	}
	if sub.SubscriptionState != "SUBSCRIPTION_STATE_ACTIVE" || len(sub.LineItems) != 1 || sub.LineItems[0].OfferDetails.BasePlanID != "monthly" {
		t.Fatalf("got %+v", sub)
	}
	if err := play.Acknowledge(context.Background(), "premium", "tok-1"); err != nil || g.Acknowledged("tok-1") != 1 {
		t.Fatalf("acknowledge: %v, %d", err, g.Acknowledged("tok-1"))
	}
	if _, err := play.Subscription(context.Background(), "unknown"); !errors.Is(err, stores.ErrInvalid) {
		t.Errorf("an unknown token: %v, want ErrInvalid", err)
	}
	g.SetDown(true)
	if _, err := play.Subscription(context.Background(), "tok-1"); !errors.Is(err, stores.ErrUnavailable) {
		t.Errorf("Google down: %v, want ErrUnavailable", err)
	}
}

func TestAPushMustCarryGooglesTokenForUs(t *testing.T) {
	t.Parallel()
	g := storestest.NewGoogle(t)
	const aud, email = "https://lookly.uz/api/v1/payments/google/rtdn", "push@lookly-test.iam.gserviceaccount.com"
	v := stores.NewPushVerifier(aud, email, g.CertsURL(), http.DefaultClient, time.Now)
	if err := v.Verify(context.Background(), "Bearer "+g.PushToken(t, aud, email, nil)); err != nil {
		t.Fatalf("Google's token: %v", err)
	}
	for name, change := range map[string]func(map[string]any){
		"another audience":   func(c map[string]any) { c["aud"] = "https://example.com" },
		"another account":    func(c map[string]any) { c["email"] = "x@y.iam.gserviceaccount.com" },
		"unverified e-mail":  func(c map[string]any) { c["email_verified"] = false },
		"another issuer":     func(c map[string]any) { c["iss"] = "https://example.com" },
		"expired":            func(c map[string]any) { c["exp"] = time.Now().Add(-time.Hour).Unix() },
		"issued in a future": func(c map[string]any) { c["iat"] = time.Now().Add(time.Hour).Unix() },
	} {
		if err := v.Verify(context.Background(), "Bearer "+g.PushToken(t, aud, email, change)); !errors.Is(err, stores.ErrPushUnauthorized) {
			t.Errorf("%s: %v, want ErrPushUnauthorized", name, err)
		}
	}
	token := g.PushToken(t, aud, email, nil)
	for name, header := range map[string]string{
		"none":             "",
		"not bearer":       "Basic " + token,
		"a changed claims": "Bearer " + strings.Split(token, ".")[0] + "." + strings.Split(g.PushToken(t, aud, "other@x.com", nil), ".")[1] + "." + strings.Split(token, ".")[2],
	} {
		if err := v.Verify(context.Background(), header); !errors.Is(err, stores.ErrPushUnauthorized) {
			t.Errorf("%s: %v, want ErrPushUnauthorized", name, err)
		}
	}
}

// failing fails the requests whose URL contains part, as a dropped
// connection does (the client's error then names the URL).
type failing struct{ part string }

func (f failing) RoundTrip(r *http.Request) (*http.Response, error) {
	if strings.Contains(r.URL.String(), f.part) {
		return nil, errors.New("connection reset by peer")
	}
	return http.DefaultTransport.RoundTrip(r)
}

// keeper takes every store word, for a user whose account token is token.
type keeper struct{ token string }

func (k keeper) ApplyStoreWord(context.Context, string, subscriptions.StoreWord, bool) (bool, error) {
	return true, nil
}
func (k keeper) ApplyStoreToKnown(context.Context, subscriptions.StoreWord) (bool, error) {
	return true, nil
}
func (k keeper) StoreTokenOf(context.Context, string) (string, error) { return k.token, nil }
func (k keeper) UserOfStoreToken(context.Context, string) (string, bool, error) {
	return "", false, nil
}
func (k keeper) PaymentsEnabled(context.Context, string) (bool, error) { return true, nil }
func (k keeper) TestAccount(context.Context, string) bool              { return false }

// A purchase token is a credential of the user's purchase: it is never in
// an error or a log line, even when the request carrying it fails.
func TestAPurchaseTokenIsNeverLogged(t *testing.T) {
	t.Parallel()
	const token = "purchase-token-that-must-not-leak"
	g := storestest.NewGoogle(t)
	now := time.Now()
	g.SetSubscription(bundle, token, storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", "acct", now.Add(-time.Minute), now.AddDate(0, 1, 0), true))
	down, err := stores.NewGooglePlay(g.ClientEmail, g.ServiceAccountKey, g.TokenURL(), bundle, g.APIURL(), &http.Client{Transport: failing{"/androidpublisher/"}}, true, time.Now)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := down.Subscription(context.Background(), token); !errors.Is(err, stores.ErrUnavailable) || strings.Contains(err.Error(), token) {
		t.Errorf("the read's error: %v", err)
	}
	if err := down.Acknowledge(context.Background(), "premium", token); !errors.Is(err, stores.ErrUnavailable) || strings.Contains(err.Error(), token) {
		t.Errorf("the acknowledgement's error: %v", err)
	}

	// The acknowledgement fails after the purchase is recorded: the user has
	// Premium, the failure is logged, without the token.
	ackDown, err := stores.NewGooglePlay(g.ClientEmail, g.ServiceAccountKey, g.TokenURL(), bundle, g.APIURL(), &http.Client{Transport: failing{":acknowledge"}}, true, time.Now)
	if err != nil {
		t.Fatal(err)
	}
	var logs bytes.Buffer
	svc := stores.NewService(keeper{token: "acct"}, ackDown, nil, nil, time.Now, slog.New(slog.NewTextHandler(&logs, nil)))
	premium, err := svc.SubmitGoogle(context.Background(), "user-1", stores.GoogleSubscriptionID, token, false)
	if err != nil || !premium {
		t.Fatalf("a purchase whose acknowledgement failed: premium %v, %v", premium, err)
	}
	if !strings.Contains(logs.String(), "acknowledge failed") || strings.Contains(logs.String(), token) {
		t.Errorf("the log: %s", logs.String())
	}
}

// A server takes the kinds of Google purchases it is told to, by Google's own
// answer: production the real ones only, staging the test ones (licence
// testers, paid with test cards) only, as with Apple's Sandbox. A server told
// nothing takes none.
func TestGooglePurchasesAreTakenByTheirKind(t *testing.T) {
	t.Parallel()
	g := storestest.NewGoogle(t)
	now := time.Now()
	sub := func() map[string]any {
		return storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", "acct", now, now.AddDate(0, 1, 0), true)
	}
	test := sub()
	test["testPurchase"] = map[string]any{}
	g.SetSubscription(bundle, "tok-test", test)
	g.SetSubscription(bundle, "tok-real", sub())
	for name, takesReal := range map[string]bool{"production": true, "staging": false} {
		play, err := stores.NewGooglePlay(g.ClientEmail, g.ServiceAccountKey, g.TokenURL(), bundle, g.APIURL(), http.DefaultClient, takesReal, time.Now)
		if err != nil {
			t.Fatal(err)
		}
		for token, taken := range map[string]bool{"tok-test": true, "tok-real": takesReal} {
			_, err := play.Subscription(context.Background(), token)
			if taken && err != nil {
				t.Errorf("%s, %s: %v, want it taken", name, token, err)
			}
			if !taken && !errors.Is(err, stores.ErrInvalid) {
				t.Errorf("%s, %s: %v, want ErrInvalid", name, token, err)
			}
		}
	}
}
