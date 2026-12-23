package accounts_test

import (
	"testing"
	"time"

	"lookly/internal/accounts"
	"lookly/internal/i18n"
)

// The code messages are the texts of docs/plan/B9-email.md, written out
// here by hand; the HTML part carries the same paragraphs.
func TestTheCodeMessagesAreTheSpecsTexts(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		name          string
		got           func() (to, subject, text, html string)
		subject, text string
		html          string
	}{
		{
			name: "register",
			got: func() (string, string, string, string) {
				m := accounts.RegisterCodeEmail("ali@test.local", "012345", i18n.Uzbek)
				return m.To, m.Subject, m.Text, m.HTML
			},
			subject: "Lookly: tasdiqlash kodi",
			text:    "Salom!\n\nLookly\u2019da ro\u2018yxatdan o\u2018tish uchun kodingiz: 012345\n\nKod 10 daqiqa amal qiladi. Agar siz ro\u2018yxatdan o\u2018tmagan bo\u2018lsangiz, bu xatni e\u2019tiborsiz qoldiring.",
			html:    "<p>Salom!</p>\n<p>Lookly\u2019da ro\u2018yxatdan o\u2018tish uchun kodingiz: 012345</p>\n<p>Kod 10 daqiqa amal qiladi. Agar siz ro\u2018yxatdan o\u2018tmagan bo\u2018lsangiz, bu xatni e\u2019tiborsiz qoldiring.</p>",
		},
		{
			name: "reset",
			got: func() (string, string, string, string) {
				m := accounts.ResetCodeEmail("ali@test.local", "987650", i18n.Uzbek)
				return m.To, m.Subject, m.Text, m.HTML
			},
			subject: "Lookly: parolni tiklash kodi",
			text:    "Salom!\n\nParolingizni tiklash uchun kod: 987650\n\nKod 10 daqiqa amal qiladi. Agar siz so\u2018ramagan bo\u2018lsangiz, bu xatni e\u2019tiborsiz qoldiring: parolingiz o\u2018zgarmaydi.",
			html:    "<p>Salom!</p>\n<p>Parolingizni tiklash uchun kod: 987650</p>\n<p>Kod 10 daqiqa amal qiladi. Agar siz so\u2018ramagan bo\u2018lsangiz, bu xatni e\u2019tiborsiz qoldiring: parolingiz o\u2018zgarmaydi.</p>",
		},
	} {
		to, subject, text, html := c.got()
		if to != "ali@test.local" || subject != c.subject || text != c.text || html != c.html {
			t.Errorf("%s:\nto %q\nsubject %q\ntext %q\nhtml %q", c.name, to, subject, text, html)
		}
	}
}

// The texts say "10 daqiqa": the code's life must be that, and a request
// older than a code's life is not worth answering.
func TestACodeWorksTenMinutesAndFiveTries(t *testing.T) {
	t.Parallel()
	if accounts.EmailCodeTTL != 10*time.Minute || accounts.EmailCodeResend != time.Minute || accounts.EmailCodeMaxTries != 5 {
		t.Errorf("ttl %s, resend %s, tries %d", accounts.EmailCodeTTL, accounts.EmailCodeResend, accounts.EmailCodeMaxTries)
	}
	if accounts.EmailCodeRequestMaxAge > accounts.EmailCodeTTL {
		t.Errorf("a request %s old is still answered, a code works %s", accounts.EmailCodeRequestMaxAge, accounts.EmailCodeTTL)
	}
}

// The code messages in English and Russian (B10); a language the server
// does not speak is Uzbek.
func TestTheCodeMessagesInEachLanguage(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		lang                    i18n.Lang
		register, reset         string
		registerText, resetText string
	}{
		{i18n.English, "Lookly: your confirmation code", "Lookly: password reset code",
			"Hello!\n\nYour code to sign up for Lookly: 012345\n\nThe code is valid for 10 minutes. If you did not sign up, please ignore this email.",
			"Hello!\n\nYour password reset code: 987650\n\nThe code is valid for 10 minutes. If you did not ask for it, please ignore this email: your password will not change."},
		{i18n.Russian, "Lookly: код подтверждения", "Lookly: код для сброса пароля",
			"Здравствуйте!\n\nВаш код для регистрации в Lookly: 012345\n\nКод действует 10 минут. Если вы не регистрировались, просто проигнорируйте это письмо.",
			"Здравствуйте!\n\nКод для сброса пароля: 987650\n\nКод действует 10 минут. Если вы его не запрашивали, проигнорируйте это письмо: ваш пароль не изменится."},
		{"", "Lookly: tasdiqlash kodi", "Lookly: parolni tiklash kodi",
			accounts.RegisterCodeEmail("x", "012345", i18n.Uzbek).Text, accounts.ResetCodeEmail("x", "987650", i18n.Uzbek).Text},
	} {
		register := accounts.RegisterCodeEmail("ali@test.local", "012345", c.lang)
		reset := accounts.ResetCodeEmail("ali@test.local", "987650", c.lang)
		if register.Subject != c.register || register.Text != c.registerText || reset.Subject != c.reset || reset.Text != c.resetText {
			t.Errorf("%q:\n%+v\n%+v", c.lang, register, reset)
		}
	}
}
