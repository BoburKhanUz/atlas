package config

import (
	"fmt"
	"log/slog"
	"path/filepath"
	"regexp"
)

// SMSProvider is who sends the sign-in codes of B9 (LOOKLY_SMS_PROVIDER).
type SMSProvider string

const (
	// SMSNone: no provider (the variable is unset). Phone sign-in is then
	// unavailable whatever the admin switch says.
	SMSNone SMSProvider = ""
	// SMSFake writes each message to a file: development and tests only,
	// refused in production (each file holds a code that signs in).
	SMSFake SMSProvider = "fake"
	// SMSEskiz sends through Eskiz (notify.eskiz.uz).
	SMSEskiz SMSProvider = "eskiz"
	// smsOnlineGroup is the second provider the owner named. Its API
	// description has not been received, so it is refused rather than
	// guessed at (docs/plan/B9.md).
	smsOnlineGroup = "onlinegroup"
)

// SMS is the SMS configuration (B9, docs/plan/B9.md).
type SMS struct {
	Provider SMSProvider
	// Fake.
	OutboxDir string
	// Eskiz: the cabinet's e-mail and password, and the approved sender
	// name. They come from the environment only and are never printed.
	EskizEmail    string
	EskizPassword string // secret
	EskizFrom     string
}

// Enabled reports whether codes can be sent at all.
func (s SMS) Enabled() bool { return s.Provider == SMSFake || s.Provider == SMSEskiz }

// String keeps the credentials out of fmt output.
func (s SMS) String() string {
	return fmt.Sprintf("SMS{Provider:%s OutboxDir:%s EskizCredentials:%s EskizFrom:%s}",
		s.provider(), s.OutboxDir, setOrNot(s.EskizPassword), s.EskizFrom)
}

// GoString keeps the credentials out of %#v.
func (s SMS) GoString() string { return s.String() }

// LogValue keeps the credentials out of logs.
func (s SMS) LogValue() slog.Value {
	return slog.GroupValue(
		slog.String("provider", s.provider()), slog.String("outboxDir", s.OutboxDir),
		slog.String("eskizCredentials", setOrNot(s.EskizPassword)), slog.String("eskizFrom", s.EskizFrom),
	)
}

func (s SMS) provider() string {
	if s.Provider == SMSNone {
		return "[none]"
	}
	return string(s.Provider)
}

const defaultSMSOutboxDir = "./storage/sms-outbox"

// smsSender is a sender name as SMS carries one: up to 11 letters, digits
// and the usual separators (an alphanumeric name), or a short number.
var smsSender = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9 ._-]{0,10}$`)

// loadSMS reads the SMS settings. value returns a trimmed variable and
// whether it is set and not empty; raw returns it untouched.
func loadSMS(env Env, value func(string) (string, bool), raw func(string) (string, bool), fail func(variable, format string, args ...any)) SMS {
	provider, set := value("LOOKLY_SMS_PROVIDER")
	if !set {
		return SMS{}
	}
	switch provider {
	case string(SMSFake):
		if env == Production {
			fail("LOOKLY_SMS_PROVIDER", "fake only writes files: it is for development, test and staging, not for production")
			return SMS{}
		}
		dir, ok := value("LOOKLY_SMS_OUTBOX_DIR")
		if !ok {
			dir = defaultSMSOutboxDir
		}
		abs, err := filepath.Abs(dir)
		if err != nil {
			fail("LOOKLY_SMS_OUTBOX_DIR", "cannot be resolved to a directory")
			return SMS{}
		}
		return SMS{Provider: SMSFake, OutboxDir: abs}
	case string(SMSEskiz):
		s := SMS{Provider: SMSEskiz}
		if v, ok := value("LOOKLY_SMS_ESKIZ_EMAIL"); !ok {
			fail("LOOKLY_SMS_ESKIZ_EMAIL", "is not set: the e-mail of the Eskiz cabinet")
		} else {
			s.EskizEmail = v
		}
		if v, ok := raw("LOOKLY_SMS_ESKIZ_PASSWORD"); !ok || v == "" {
			fail("LOOKLY_SMS_ESKIZ_PASSWORD", "is not set: the secret key of the Eskiz cabinet")
		} else {
			s.EskizPassword = v
		}
		if v, ok := value("LOOKLY_SMS_ESKIZ_FROM"); !ok || !smsSender.MatchString(v) {
			fail("LOOKLY_SMS_ESKIZ_FROM", "must be the sender name approved in the Eskiz cabinet (up to 11 letters or digits, such as 4546)")
		} else {
			s.EskizFrom = v
		}
		return s
	case smsOnlineGroup:
		fail("LOOKLY_SMS_PROVIDER", "onlinegroup is not supported yet: its API description is awaited (docs/plan/B9.md)")
		return SMS{}
	default:
		fail("LOOKLY_SMS_PROVIDER", "must be fake or eskiz, or unset for none")
		return SMS{}
	}
}
