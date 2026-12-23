package accounts_test

import (
	"strings"
	"testing"
	"time"

	"lookly/internal/accounts"
	"lookly/internal/config"
	"lookly/internal/config/configtest"
	"lookly/internal/golden"
	"lookly/internal/i18n"
)

// The link and the message are the Next.js server's, byte for byte.
func TestTheResetLinkAndMessageAreTheNextJSOnes(t *testing.T) {
	t.Parallel()
	g := golden.LoadPasswordReset(t)
	if accounts.ResetTokenTTL != time.Duration(g.TTLMinutes)*time.Minute {
		t.Fatalf("links live %s here and %d minutes in the Next.js server", accounts.ResetTokenTTL, g.TTLMinutes)
	}
	for _, l := range g.Links {
		changes := map[string]string{}
		if l.PublicBaseURL != nil {
			changes["PUBLIC_BASE_URL"] = *l.PublicBaseURL
		}
		cfg, err := config.Load(configtest.Getenv(changes))
		if err != nil {
			t.Fatal(err)
		}
		if got := accounts.ResetLink(cfg.LinkOrigin(), l.Token); got != l.Link {
			t.Errorf("link %q, want %q", got, l.Link)
		}
	}
	for _, m := range g.Messages {
		got := accounts.ResetEmail(m.To, m.Link, i18n.Uzbek)
		if got.To != m.To || got.Subject != m.Subject || got.Text != m.Text || got.HTML != m.HTML {
			t.Errorf("message for link %q:\n%+v\nwant\n%+v", m.Link, got, m)
		}
	}
}

// The reset message in English and Russian (B10): the same lines and link.
func TestTheResetMessageInEachLanguage(t *testing.T) {
	t.Parallel()
	const link = "https://lookly.uz/reset-password?token=a%26b"
	for _, c := range []struct {
		lang          i18n.Lang
		subject, text string
		html          string
	}{
		{i18n.English, "Lookly: reset your password",
			"Hello!\n\nA password reset was requested for your Lookly account. Open the link to set a new password:\n\n" + link +
				"\n\nThe link is valid for 60 minutes and works only once. Once the new password is set, you will be signed out on every device.\n\nIf you did not ask for this, please ignore this email: your password will not change.\n\nLookly",
			`<p><a href="https://lookly.uz/reset-password?token=a%26b">Set a new password</a></p>`},
		{i18n.Russian, "Lookly: сброс пароля",
			"Здравствуйте!\n\nДля вашего аккаунта Lookly запрошен сброс пароля. Чтобы задать новый пароль, откройте ссылку:\n\n" + link +
				"\n\nСсылка действует 60 минут и срабатывает только один раз. После установки нового пароля вы выйдете из аккаунта на всех устройствах.\n\nЕсли вы этого не запрашивали, проигнорируйте письмо: ваш пароль не изменится.\n\nLookly",
			`<p><a href="https://lookly.uz/reset-password?token=a%26b">Задать новый пароль</a></p>`},
	} {
		got := accounts.ResetEmail("ali@test.local", link, c.lang)
		if got.To != "ali@test.local" || got.Subject != c.subject || got.Text != c.text || !strings.Contains(got.HTML, c.html) {
			t.Errorf("%s:\n%+v", c.lang, got)
		}
	}
}
