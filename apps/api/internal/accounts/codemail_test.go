package accounts_test

import (
	"testing"
	"time"

	"lookly/internal/accounts"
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
				m := accounts.RegisterCodeEmail("ali@test.local", "012345")
				return m.To, m.Subject, m.Text, m.HTML
			},
			subject: "Lookly: tasdiqlash kodi",
			text:    "Salom!\n\nLookly\u2019da ro\u2018yxatdan o\u2018tish uchun kodingiz: 012345\n\nKod 10 daqiqa amal qiladi. Agar siz ro\u2018yxatdan o\u2018tmagan bo\u2018lsangiz, bu xatni e\u2019tiborsiz qoldiring.",
			html:    "<p>Salom!</p>\n<p>Lookly\u2019da ro\u2018yxatdan o\u2018tish uchun kodingiz: 012345</p>\n<p>Kod 10 daqiqa amal qiladi. Agar siz ro\u2018yxatdan o\u2018tmagan bo\u2018lsangiz, bu xatni e\u2019tiborsiz qoldiring.</p>",
		},
		{
			name: "reset",
			got: func() (string, string, string, string) {
				m := accounts.ResetCodeEmail("ali@test.local", "987650")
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
