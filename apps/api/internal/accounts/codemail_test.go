package accounts_test

import (
	"strings"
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

// The sign-in and link code messages are the texts of
// docs/plan/AU-one-sign-in.md, written out here by hand; the HTML part
// carries the same paragraphs, and an unknown language is Uzbek.
func TestTheSignInCodeMessagesInEachLanguage(t *testing.T) {
	t.Parallel()
	const (
		uzSignIn = "Salom!\n\nLookly\u2019ga kirish uchun kodingiz: 012345\n\nKod 10 daqiqa amal qiladi. Uni hech kimga bermang. Agar siz so\u2018ramagan bo\u2018lsangiz, bu xatni e\u2019tiborsiz qoldiring."
		uzLink   = "Salom!\n\nBu emailni Lookly hisobiga bog\u2018lash uchun kod: 987650\n\nKod 10 daqiqa amal qiladi. Uni hech kimga bermang. Agar siz so\u2018ramagan bo\u2018lsangiz, bu xatni e\u2019tiborsiz qoldiring: email bog\u2018lanmaydi."
	)
	for _, c := range []struct {
		lang               i18n.Lang
		signIn, signInText string
		link, linkText     string
	}{
		{i18n.Uzbek, "Lookly: kirish kodi", uzSignIn, "Lookly: emailni bog\u2018lash kodi", uzLink},
		{"", "Lookly: kirish kodi", uzSignIn, "Lookly: emailni bog\u2018lash kodi", uzLink},
		{i18n.English,
			"Lookly: your sign-in code",
			"Hello!\n\nYour code to sign in to Lookly: 012345\n\nThe code is valid for 10 minutes. Do not share it with anyone. If you did not ask for it, please ignore this email.",
			"Lookly: code to link your email",
			"Hello!\n\nYour code to link this email to a Lookly account: 987650\n\nThe code is valid for 10 minutes. Do not share it with anyone. If you did not ask for it, please ignore this email: your address will not be linked."},
		{i18n.Russian,
			"Lookly: код для входа",
			"Здравствуйте!\n\nВаш код для входа в Lookly: 012345\n\nКод действует 10 минут. Никому его не сообщайте. Если вы его не запрашивали, просто проигнорируйте это письмо.",
			"Lookly: код для привязки email",
			"Здравствуйте!\n\nКод для привязки этого email к аккаунту Lookly: 987650\n\nКод действует 10 минут. Никому его не сообщайте. Если вы его не запрашивали, проигнорируйте это письмо: ваш email не будет привязан."},
	} {
		signIn := accounts.SignInCodeEmail("ali@test.local", "012345", c.lang)
		link := accounts.LinkCodeEmail("ali@test.local", "987650", c.lang)
		if signIn.To != "ali@test.local" || signIn.Subject != c.signIn || signIn.Text != c.signInText || link.To != "ali@test.local" || link.Subject != c.link || link.Text != c.linkText {
			t.Errorf("%q:\n%+v\n%+v", c.lang, signIn, link)
		}
		for _, m := range []struct{ text, html string }{{signIn.Text, signIn.HTML}, {link.Text, link.HTML}} {
			if want := "<p>" + strings.ReplaceAll(m.text, "\n\n", "</p>\n<p>") + "</p>"; m.html != want {
				t.Errorf("%q: html %q, want %q", c.lang, m.html, want)
			}
		}
	}
}
