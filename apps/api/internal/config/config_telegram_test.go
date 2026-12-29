package config_test

import (
	"strings"
	"testing"

	"lookly/internal/config"
)

// The bot's token is sent to the Bot API's address, so a deployed server
// takes none but Telegram's own.
func TestTheBotAPIAddressIsForDevelopmentAndTestsOnly(t *testing.T) {
	t.Parallel()
	const name, address = "LOOKLY_TELEGRAM_API_URL", "http://127.0.0.1:8099"
	for _, e := range []string{"production", "staging"} {
		if _, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": e, name: "https://api.telegram.org"}))); err == nil || !strings.Contains(err.Error(), name+": is for development and tests only") {
			t.Errorf("%s: %v", e, err)
		}
		c, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": e})))
		if err != nil || c.TelegramAPI != "" {
			t.Errorf("%s without it: %q, %v; want Telegram's own", e, c.TelegramAPI, err)
		}
	}
	for _, e := range []string{"development", "test"} {
		c, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": e, name: address})))
		if err != nil || c.TelegramAPI != address {
			t.Errorf("%s: %q, %v", e, c.TelegramAPI, err)
		}
	}
	if _, err := config.Load(env(with(map[string]string{"LOOKLY_ENV": "test", name: "not an address"}))); err == nil || !strings.Contains(err.Error(), name) {
		t.Errorf("not an address: %v", err)
	}
}
