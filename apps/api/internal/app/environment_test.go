package app_test

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"crypto/x509/pkix"
	"math/big"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"lookly/internal/app"
	"lookly/internal/legal"
)

// appleRoot writes a self-signed CA certificate named as Apple's root (DER)
// and returns its path.
func appleRoot(t *testing.T) string {
	t.Helper()
	key, err := ecdsa.GenerateKey(elliptic.P384(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	tpl := &x509.Certificate{
		SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: "Apple Root CA - G3"},
		NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().Add(time.Hour),
		IsCA: true, BasicConstraintsValid: true, KeyUsage: x509.KeyUsageCertSign,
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

// stagingOnly is a setting staging takes and production refuses (P0-E, MR3;
// docs/deploy/production.md): its variables, the legal texts it runs with,
// and the lines production prints, by their beginnings.
type stagingOnly struct {
	name  string
	vars  func(t *testing.T) map[string]string
	texts func(t *testing.T) legal.Texts
	lines []string
}

// Google Play's test purchases are not a setting: they are taken from the
// admin panel's test accounts only (config's TestNoSettingTakesTestPurchases).
func stagingOnlySettings() []stagingOnly {
	final := func(t *testing.T) legal.Texts { return finalLegalTexts(t, "Fixture text.") }
	none := func(*testing.T) map[string]string { return nil }
	return []stagingOnly{
		{"Apple's Sandbox", func(t *testing.T) map[string]string {
			return map[string]string{"LOOKLY_APPLE_ROOT_CA_FILE": appleRoot(t), "LOOKLY_APPLE_ENVIRONMENT": "Sandbox"}
		}, final, []string{"invalid configuration:", "LOOKLY_APPLE_ENVIRONMENT: Sandbox takes test purchases: not in production"}},
		{"the fake SMS sender", func(t *testing.T) map[string]string {
			return map[string]string{"LOOKLY_SMS_PROVIDER": "fake", "LOOKLY_SMS_OUTBOX_DIR": t.TempDir()}
		}, final, []string{"invalid configuration:", "LOOKLY_SMS_PROVIDER: fake only writes files"}},
		{"Payme's test checkout", func(*testing.T) map[string]string {
			return map[string]string{"LOOKLY_PAYME_CHECKOUT_URL": "https://checkout.test.paycom.uz"}
		}, final, []string{"invalid configuration:", "LOOKLY_PAYME_CHECKOUT_URL: must be https://checkout.paycom.uz (Payme's live checkout) in production"}},
		{"a checkout other than Click's live one", func(*testing.T) map[string]string {
			return map[string]string{"LOOKLY_CLICK_CHECKOUT_URL": "https://test.click.uz/services/pay"}
		}, final, []string{"invalid configuration:", "LOOKLY_CLICK_CHECKOUT_URL: must be https://my.click.uz/services/pay (Click's live checkout) in production"}},
		{"draft legal texts", none, func(*testing.T) legal.Texts { return legal.Current() },
			[]string{`LOOKLY_ENV=production refuses to start: the legal texts are not final: the version "` + legal.Version + `" is a draft`}},
	}
}

// Each staging-only setting, alone on an otherwise clean production
// configuration, stops serve and worker at once with exit 2 and its one
// message, before anything listens.
func TestProductionRefusesEachStagingOnlySetting(t *testing.T) {
	t.Parallel()
	for _, s := range stagingOnlySettings() {
		for _, command := range []string{"serve", "worker"} {
			t.Run(s.name+", "+command, func(t *testing.T) {
				t.Parallel()
				vars := productionVars(t)
				for k, v := range s.vars(t) {
					vars[k] = v
				}
				texts := s.texts(t)
				ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
				defer cancel()
				stdout, stderr := &syncBuffer{}, &syncBuffer{}
				code := app.RunWithLegalTexts(ctx, []string{command}, env(vars), texts, stdout, stderr)
				lines := strings.Split(strings.TrimSuffix(stderr.String(), "\n"), "\n")
				ok := code == 2 && len(lines) == len(s.lines) && stdout.String() == ""
				for i := 0; ok && i < len(lines); i++ {
					ok = strings.HasPrefix(lines[i], s.lines[i])
				}
				if !ok {
					t.Errorf("exit %d, stderr %q, stdout %q; want exit 2 and %q", code, stderr.String(), stdout.String(), s.lines)
				}
			})
		}
	}
}

// The same settings start a staging server.
func TestStagingStartsWithEachStagingOnlySetting(t *testing.T) {
	t.Parallel()
	for _, s := range stagingOnlySettings() {
		t.Run(s.name, func(t *testing.T) {
			t.Parallel()
			vars := productionVars(t)
			vars["LOOKLY_ENV"] = "staging"
			for k, v := range s.vars(t) {
				vars[k] = v
			}
			texts := s.texts(t)
			listens(t, vars, func(ctx context.Context, stdout, stderr *syncBuffer) int {
				return app.RunWithLegalTexts(ctx, []string{"serve"}, env(vars), texts, stdout, stderr)
			})
		})
	}
}

// The other way round (owner decision, 2026-12-25): each setting that takes
// real money, alone on a clean staging configuration, stops serve and worker
// at once with exit 2 and its one message.
func TestStagingRefusesEachRealPaymentSetting(t *testing.T) {
	t.Parallel()
	for _, s := range []struct {
		name string
		vars map[string]string
		line string
	}{
		{"Apple's Production", map[string]string{"LOOKLY_APPLE_ROOT_CA_FILE": appleRoot(t), "LOOKLY_APPLE_ENVIRONMENT": "Production", "LOOKLY_APPLE_APP_ID": "1"},
			"LOOKLY_APPLE_ENVIRONMENT: Production takes real purchases: not on staging"},
		{"Payme's live checkout, the default", map[string]string{"LOOKLY_PAYME_MERCHANT_ID": "5e730e8e0b852a417aa49ceb", "LOOKLY_PAYME_KEY": "k"},
			"LOOKLY_PAYME_CHECKOUT_URL: must be Payme's test checkout on staging"},
		{"Click", map[string]string{"LOOKLY_CLICK_SERVICE_ID": "1", "LOOKLY_CLICK_MERCHANT_ID": "2", "LOOKLY_CLICK_SECRET_KEY": "k"},
			"LOOKLY_CLICK_SERVICE_ID: Click has no test checkout: not on staging"},
	} {
		for _, command := range []string{"serve", "worker"} {
			t.Run(s.name+", "+command, func(t *testing.T) {
				t.Parallel()
				vars := productionVars(t)
				vars["LOOKLY_ENV"] = "staging"
				for k, v := range s.vars {
					vars[k] = v
				}
				ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
				defer cancel()
				stdout, stderr := &syncBuffer{}, &syncBuffer{}
				code := app.RunWithLegalTexts(ctx, []string{command}, env(vars), legal.Current(), stdout, stderr)
				lines := strings.Split(strings.TrimSuffix(stderr.String(), "\n"), "\n")
				if code != 2 || len(lines) != 2 || lines[0] != "invalid configuration:" || !strings.HasPrefix(lines[1], s.line) || stdout.String() != "" {
					t.Errorf("exit %d, stderr %q, stdout %q; want exit 2 and %q", code, stderr.String(), stdout.String(), s.line)
				}
			})
		}
	}
}

// Production with none of them, Payme's and Click's live checkouts named, starts.
func TestProductionStartsWithoutStagingOnlySettings(t *testing.T) {
	t.Parallel()
	vars := productionVars(t)
	vars["LOOKLY_PAYME_CHECKOUT_URL"] = "https://checkout.paycom.uz"
	vars["LOOKLY_CLICK_CHECKOUT_URL"] = "https://my.click.uz/services/pay"
	texts := finalLegalTexts(t, "Fixture text.")
	listens(t, vars, func(ctx context.Context, stdout, stderr *syncBuffer) int {
		return app.RunWithLegalTexts(ctx, []string{"serve"}, env(vars), texts, stdout, stderr)
	})
}
