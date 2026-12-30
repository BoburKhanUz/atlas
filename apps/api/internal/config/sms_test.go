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

// onlinegroup is a production configuration that sends SMS through the
// onlinegroup gateway.
func onlinegroup(changes map[string]string) map[string]string {
	vars := with(map[string]string{
		"LOOKLY_SMS_PROVIDER":            "onlinegroup",
		"LOOKLY_SMS_ONLINEGROUP_API_KEY": "sk_s3cret",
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
	if c.SMS != (config.SMS{Provider: config.SMSEskiz, EskizEmail: "cabinet@example.uz", EskizPassword: " eskiz-s3cret key", EskizFrom: "4546", PerDay: 1000}) || !c.SMS.Enabled() {
		t.Errorf("%v", c.SMS)
	}
	c, err = config.Load(env(eskiz(map[string]string{"LOOKLY_SMS_ESKIZ_FROM": "Lookly"})))
	if err != nil || c.SMS.EskizFrom != "Lookly" {
		t.Errorf("a named sender: %v", err)
	}
}

func TestTheDaysSMSCeiling(t *testing.T) {
	t.Parallel()
	for raw, want := range map[string]int{"": 1000, "1": 1, " 250 ": 250, "1000000": 1000000} {
		c, err := config.Load(env(eskiz(map[string]string{"LOOKLY_SMS_PER_DAY": raw})))
		if err != nil || c.SMS.PerDay != want {
			t.Errorf("%q: %d, %v; want %d", raw, c.SMS.PerDay, err, want)
		}
	}
}

func TestOnlineGroupSettings(t *testing.T) {
	t.Parallel()
	c, err := config.Load(env(onlinegroup(nil)))
	if err != nil {
		t.Fatal(err)
	}
	want := config.SMS{Provider: config.SMSOnlineGroup, OnlineGroupAPIKey: "sk_s3cret", OnlineGroupBaseURL: "https://sms.onlinegroup.uz", PerDay: 1000}
	if c.SMS != want || !c.SMS.Enabled() {
		t.Errorf("%v", c.SMS)
	}
	// docker-compose.yml passes an unset base URL as empty: the default.
	c, err = config.Load(env(onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_BASE_URL": ""})))
	if err != nil || c.SMS != want {
		t.Errorf("empty base URL: %v, %v", c.SMS, err)
	}
	// The base URL is an origin: a trailing slash and the host's case go.
	c, err = config.Load(env(onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_BASE_URL": "https://SMS-Staging.OnlineGroup.uz/"})))
	if err != nil || c.SMS.OnlineGroupBaseURL != "https://sms-staging.onlinegroup.uz" {
		t.Errorf("another gateway: %q, %v", c.SMS.OnlineGroupBaseURL, err)
	}
	// Plain http only for a test server on this machine, outside production
	// and staging.
	for _, u := range []string{"http://127.0.0.1:8080", "http://localhost:8080", "http://[::1]:8080"} {
		c, err = config.Load(env(onlinegroup(map[string]string{"LOOKLY_ENV": "test", "LOOKLY_SMS_ONLINEGROUP_BASE_URL": u})))
		if err != nil || c.SMS.OnlineGroupBaseURL != u {
			t.Errorf("%s in test: %q, %v", u, c.SMS.OnlineGroupBaseURL, err)
		}
	}
}

func TestSMSRefusals(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		name    string
		vars    map[string]string
		message string
	}{
		{"no SMS a day", with(map[string]string{"LOOKLY_SMS_PER_DAY": "0"}), "LOOKLY_SMS_PER_DAY: must be a whole number from 1 to 1000000"},
		{"a daily ceiling that is no number", eskiz(map[string]string{"LOOKLY_SMS_PER_DAY": "many"}), "LOOKLY_SMS_PER_DAY: must be"},
		{"a daily ceiling past the bound", eskiz(map[string]string{"LOOKLY_SMS_PER_DAY": "1000001"}), "LOOKLY_SMS_PER_DAY: must be"},
		{"unknown provider", with(map[string]string{"LOOKLY_SMS_PROVIDER": "twilio"}), "LOOKLY_SMS_PROVIDER: must be fake, eskiz or onlinegroup"},
		{"onlinegroup without a key", with(map[string]string{"LOOKLY_SMS_PROVIDER": "onlinegroup"}), "LOOKLY_SMS_ONLINEGROUP_API_KEY: is not set"},
		{"onlinegroup with an empty key", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_API_KEY": ""}), "LOOKLY_SMS_ONLINEGROUP_API_KEY: is not set"},
		{"onlinegroup with a blank key", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_API_KEY": "   "}), "LOOKLY_SMS_ONLINEGROUP_API_KEY: is not set"},
		{"onlinegroup key with white space around", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_API_KEY": " sk_s3cret"}), "LOOKLY_SMS_ONLINEGROUP_API_KEY: must be"},
		{"onlinegroup key with a space inside", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_API_KEY": "sk_ s3cret"}), "LOOKLY_SMS_ONLINEGROUP_API_KEY: must be"},
		{"onlinegroup key with a non-ASCII letter", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_API_KEY": "sk_s3cretş"}), "LOOKLY_SMS_ONLINEGROUP_API_KEY: must be"},
		{"onlinegroup key with a line break", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_API_KEY": "sk_s3cret\nX-Other: 1"}), "LOOKLY_SMS_ONLINEGROUP_API_KEY: must be"},
		{"onlinegroup over plain http", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_BASE_URL": "http://sms.onlinegroup.uz"}), "LOOKLY_SMS_ONLINEGROUP_BASE_URL: must use https"},
		{"onlinegroup over plain http on another machine in test", onlinegroup(map[string]string{"LOOKLY_ENV": "test", "LOOKLY_SMS_ONLINEGROUP_BASE_URL": "http://gateway.local:8080"}), "LOOKLY_SMS_ONLINEGROUP_BASE_URL: must use https"},
		{"onlinegroup over plain http on this machine in production", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_BASE_URL": "http://127.0.0.1:8080"}), "LOOKLY_SMS_ONLINEGROUP_BASE_URL: must use https"},
		{"onlinegroup over plain http on this machine in staging", onlinegroup(map[string]string{"LOOKLY_ENV": "staging", "PUBLIC_BASE_URL": "https://lookly.example.uz", "LOOKLY_SMS_ONLINEGROUP_BASE_URL": "http://localhost:8080"}), "LOOKLY_SMS_ONLINEGROUP_BASE_URL: must use https"},
		{"onlinegroup base URL of another scheme", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_BASE_URL": "ftp://sms.onlinegroup.uz"}), "LOOKLY_SMS_ONLINEGROUP_BASE_URL: must use https"},
		{"onlinegroup base URL with a path", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_BASE_URL": "https://sms.onlinegroup.uz/v1"}), "LOOKLY_SMS_ONLINEGROUP_BASE_URL: must be an origin only"},
		{"onlinegroup base URL with credentials", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_BASE_URL": "https://user:s3cret@sms.onlinegroup.uz"}), "LOOKLY_SMS_ONLINEGROUP_BASE_URL: must be an origin only"},
		{"onlinegroup base URL without a scheme", onlinegroup(map[string]string{"LOOKLY_SMS_ONLINEGROUP_BASE_URL": "sms.onlinegroup.uz"}), "LOOKLY_SMS_ONLINEGROUP_BASE_URL: must be an absolute URL"},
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

func TestPrintingTheConfigNeverShowsTheOnlineGroupKey(t *testing.T) {
	t.Parallel()
	c, err := config.Load(env(onlinegroup(nil)))
	if err != nil {
		t.Fatal(err)
	}
	var b strings.Builder
	slog.New(slog.NewJSONHandler(&b, nil)).Info("config", "config", c, "sms", c.SMS)
	for _, s := range []string{fmt.Sprint(c), fmt.Sprintf("%+v", c), fmt.Sprintf("%#v", c), fmt.Sprintf("%+v", c.SMS), fmt.Sprintf("%#v", c.SMS), b.String()} {
		if strings.Contains(s, "s3cret") {
			t.Errorf("printed config shows the onlinegroup key: %s", s)
		}
	}
	for _, want := range []string{`"provider":"onlinegroup"`, `"onlinegroupKey":"[set]"`, `"onlinegroupBaseURL":"https://sms.onlinegroup.uz"`} {
		if !strings.Contains(b.String(), want) {
			t.Errorf("log value lacks %s: %s", want, b.String())
		}
	}
	// Another provider: the key is shown as absent.
	c, err = config.Load(env(eskiz(nil)))
	if err != nil {
		t.Fatal(err)
	}
	if s := fmt.Sprint(c.SMS); !strings.Contains(s, "OnlineGroupKey:[none]") {
		t.Errorf("eskiz config: %s", s)
	}
}

// The gateway connected in the admin panel is reached at the same address
// setting, whatever provider the server names.
func TestTheGatewaysAddressIsReadWithoutAProvider(t *testing.T) {
	t.Parallel()
	c, err := config.Load(env(with(map[string]string{"LOOKLY_SMS_ONLINEGROUP_BASE_URL": "https://sms-staging.onlinegroup.uz"})))
	if err != nil || c.SMS.Enabled() || c.SMS.OnlineGroupBaseURL != "https://sms-staging.onlinegroup.uz" {
		t.Errorf("%v, %v", c.SMS, err)
	}
	if _, err := config.Load(env(with(map[string]string{"LOOKLY_SMS_ONLINEGROUP_BASE_URL": "http://sms.onlinegroup.uz"}))); err == nil || !strings.Contains(err.Error(), "LOOKLY_SMS_ONLINEGROUP_BASE_URL: must use https") {
		t.Errorf("plain http: %v", err)
	}
}
