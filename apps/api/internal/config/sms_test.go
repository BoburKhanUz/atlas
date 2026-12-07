package config_test

import (
	"fmt"
	"log/slog"
	"path/filepath"
	"strings"
	"testing"

	"lookly/internal/config"
)

// eskiz is a production configuration that sends SMS through Eskiz.
func eskiz(changes map[string]string) map[string]string {
	vars := with(map[string]string{
		"LOOKLY_SMS_PROVIDER":       "eskiz",
		"LOOKLY_SMS_ESKIZ_EMAIL":    "cabinet@example.uz",
		"LOOKLY_SMS_ESKIZ_PASSWORD": " eskiz-s3cret key",
		"LOOKLY_SMS_ESKIZ_FROM":     "4546",
	})
	for k, v := range changes {
		if v == "<unset>" {
			delete(vars, k)
		} else {
			vars[k] = v
		}
	}
	return vars
}

func TestSMSIsOffUnlessAProviderIsNamed(t *testing.T) {
	t.Parallel()
	if (config.SMS{}).Enabled() {
		t.Error("an SMS that names no provider is enabled")
	}
	for _, e := range []string{"production", "staging", "development", "test"} {
		c, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": e, "LOOKLY_SMS_ESKIZ_FROM": "x y z"})))
		if err != nil {
			t.Fatalf("%s: %v", e, err)
		}
		if c.SMS.Provider != config.SMSNone || c.SMS.Enabled() {
			t.Errorf("%s: provider %q by default, want none", e, c.SMS.Provider)
		}
	}
}

func TestTheFakeProviderWritesFilesOutsideProduction(t *testing.T) {
	t.Parallel()
	for _, e := range []string{"staging", "development", "test"} {
		c, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": e, "LOOKLY_SMS_PROVIDER": "fake", "PUBLIC_BASE_URL": "https://lookly.example.uz"})))
		if err != nil {
			t.Fatalf("%s: %v", e, err)
		}
		want, _ := filepath.Abs("./storage/sms-outbox")
		if c.SMS.Provider != config.SMSFake || !c.SMS.Enabled() || c.SMS.OutboxDir != want {
			t.Errorf("%s: %+v", e, c.SMS)
		}
	}
	c, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": "test", "LOOKLY_SMS_PROVIDER": "fake", "LOOKLY_SMS_OUTBOX_DIR": "/var/tmp/sms"})))
	if err != nil || c.SMS.OutboxDir != "/var/tmp/sms" {
		t.Errorf("outbox directory: %v, %q", err, c.SMS.OutboxDir)
	}
	// Production: refused, fail closed (owner decision of 2026-12-07).
	_, err = config.Load(env(with(map[string]string{"LOOKLY_SMS_PROVIDER": "fake"})))
	if err == nil || !strings.Contains(err.Error(), "LOOKLY_SMS_PROVIDER: fake only writes files") {
		t.Errorf("production fake: %v", err)
	}
}

func TestEskizSettings(t *testing.T) {
	t.Parallel()
	c, err := config.Load(env(eskiz(nil)))
	if err != nil {
		t.Fatal(err)
	}
	// The password is used exactly as given; the rest is trimmed.
	if c.SMS != (config.SMS{Provider: config.SMSEskiz, EskizEmail: "cabinet@example.uz", EskizPassword: " eskiz-s3cret key", EskizFrom: "4546"}) || !c.SMS.Enabled() {
		t.Errorf("%v", c.SMS)
	}
	c, err = config.Load(env(eskiz(map[string]string{"LOOKLY_SMS_ESKIZ_FROM": "Lookly"})))
	if err != nil || c.SMS.EskizFrom != "Lookly" {
		t.Errorf("a named sender: %v", err)
	}
}

func TestSMSRefusals(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		name    string
		vars    map[string]string
		message string
	}{
		{"unknown provider", with(map[string]string{"LOOKLY_SMS_PROVIDER": "twilio"}), "LOOKLY_SMS_PROVIDER: must be fake or eskiz"},
		{"onlinegroup", with(map[string]string{"LOOKLY_SMS_PROVIDER": "onlinegroup"}), "LOOKLY_SMS_PROVIDER: onlinegroup is not supported yet"},
		{"no e-mail", eskiz(map[string]string{"LOOKLY_SMS_ESKIZ_EMAIL": "<unset>"}), "LOOKLY_SMS_ESKIZ_EMAIL: is not set"},
		{"no password", eskiz(map[string]string{"LOOKLY_SMS_ESKIZ_PASSWORD": "<unset>"}), "LOOKLY_SMS_ESKIZ_PASSWORD: is not set"},
		{"empty password", eskiz(map[string]string{"LOOKLY_SMS_ESKIZ_PASSWORD": ""}), "LOOKLY_SMS_ESKIZ_PASSWORD: is not set"},
		{"no sender", eskiz(map[string]string{"LOOKLY_SMS_ESKIZ_FROM": "<unset>"}), "LOOKLY_SMS_ESKIZ_FROM: must be"},
		{"long sender", eskiz(map[string]string{"LOOKLY_SMS_ESKIZ_FROM": "LooklyStylist"}), "LOOKLY_SMS_ESKIZ_FROM: must be"},
		{"odd sender", eskiz(map[string]string{"LOOKLY_SMS_ESKIZ_FROM": "Lookly!"}), "LOOKLY_SMS_ESKIZ_FROM: must be"},
	} {
		_, err := config.Load(env(c.vars))
		if err == nil || !strings.Contains(err.Error(), c.message) {
			t.Errorf("%s: %v", c.name, err)
		}
		if err != nil && strings.Contains(err.Error(), "s3cret") {
			t.Errorf("%s: the error shows the password", c.name)
		}
	}
}

func TestPrintingTheConfigNeverShowsTheEskizCredentials(t *testing.T) {
	t.Parallel()
	c, err := config.Load(env(eskiz(nil)))
	if err != nil {
		t.Fatal(err)
	}
	var b strings.Builder
	slog.New(slog.NewJSONHandler(&b, nil)).Info("config", "config", c, "sms", c.SMS)
	for _, s := range []string{fmt.Sprint(c), fmt.Sprintf("%+v", c), fmt.Sprintf("%#v", c), fmt.Sprintf("%+v", c.SMS), fmt.Sprintf("%#v", c.SMS), b.String()} {
		if strings.Contains(s, "s3cret") || strings.Contains(s, "cabinet@") {
			t.Errorf("printed config shows the Eskiz credentials: %s", s)
		}
	}
	for _, want := range []string{`"provider":"eskiz"`, `"eskizCredentials":"[set]"`, `"eskizFrom":"4546"`} {
		if !strings.Contains(b.String(), want) {
			t.Errorf("log value lacks %s: %s", want, b.String())
		}
	}
}
