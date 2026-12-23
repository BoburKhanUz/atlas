package stores_test

import (
	"context"
	"errors"
	"net/http"
	"strings"
	"testing"
	"time"

	"lookly/internal/stores"
	"lookly/internal/stores/storestest"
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
		{"the sandbox", map[string]any{"appAppleId": 42, "bundleId": bundle, "environment": "Sandbox"}, false},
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
	play, err := stores.NewGooglePlay(g.ClientEmail, g.ServiceAccountKey, g.TokenURL(), bundle, g.APIURL(), http.DefaultClient, time.Now)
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
