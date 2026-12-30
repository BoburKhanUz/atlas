package config

import (
	"fmt"
	"log/slog"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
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
	// SMSOnlineGroup sends through the owner's gateway (sms.onlinegroup.uz).
	SMSOnlineGroup SMSProvider = "onlinegroup"
)

// SMS is the SMS configuration (B9, docs/plan/B9.md).
type SMS struct {
	Provider SMSProvider
	// PerDay is how many codes the whole server sends in a Tashkent day,
	// for every client and purpose together (LOOKLY_SMS_PER_DAY): what the
	// SMS of one day can cost at most.
	PerDay int
	// Fake.
	OutboxDir string
	// Eskiz: the cabinet's e-mail and password, and the approved sender
	// name. They come from the environment only and are never printed.
	EskizEmail    string
	EskizPassword string // secret
	EskizFrom     string
	// onlinegroup: the API key of the app made in the gateway's cabinet
	// (never printed) and the gateway's origin.
	OnlineGroupAPIKey  string // secret
	OnlineGroupBaseURL string
}

// Enabled reports whether codes can be sent at all.
func (s SMS) Enabled() bool {
	return s.Provider == SMSFake || s.Provider == SMSEskiz || s.Provider == SMSOnlineGroup
}

// String keeps the credentials out of fmt output.
func (s SMS) String() string {
	return fmt.Sprintf("SMS{Provider:%s PerDay:%d OutboxDir:%s EskizCredentials:%s EskizFrom:%s OnlineGroupKey:%s OnlineGroupBaseURL:%s}",
		s.provider(), s.PerDay, s.OutboxDir, setOrNot(s.EskizPassword), s.EskizFrom, setOrNot(s.OnlineGroupAPIKey), s.OnlineGroupBaseURL)
}

// GoString keeps the credentials out of %#v.
func (s SMS) GoString() string { return s.String() }

// LogValue keeps the credentials out of logs.
func (s SMS) LogValue() slog.Value {
	return slog.GroupValue(
		slog.String("provider", s.provider()), slog.Int("perDay", s.PerDay), slog.String("outboxDir", s.OutboxDir),
		slog.String("eskizCredentials", setOrNot(s.EskizPassword)), slog.String("eskizFrom", s.EskizFrom),
		slog.String("onlinegroupKey", setOrNot(s.OnlineGroupAPIKey)), slog.String("onlinegroupBaseURL", s.OnlineGroupBaseURL),
	)
}

func (s SMS) provider() string {
	if s.Provider == SMSNone {
		return "[none]"
	}
	return string(s.Provider)
}

// The server's codes by SMS a day: the default, and the most that may be set.
const (
	defaultSMSPerDay = 1000
	// MaxSMSPerDay is the most LOOKLY_SMS_PER_DAY, and the panel's limit, can be.
	MaxSMSPerDay = 1_000_000
)

const defaultSMSOutboxDir = "./storage/sms-outbox"

// smsSender is a sender name as SMS carries one: up to 11 letters, digits
// and the usual separators (an alphanumeric name), or a short number.
var smsSender = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9 ._-]{0,10}$`)

// defaultOnlineGroupBaseURL is the gateway the owner's API description
// names.
const defaultOnlineGroupBaseURL = "https://sms.onlinegroup.uz"

// headerToken is a secret sent as an HTTP header value: visible ASCII
// characters only, so that it can neither break the header nor be changed
// by trimming.
var headerToken = regexp.MustCompile(`^[\x21-\x7e]+$`)

// loadSMS reads the SMS settings. value returns a trimmed variable and
// whether it is set and not empty; raw returns it untouched.
func loadSMS(env Env, value func(string) (string, bool), raw func(string) (string, bool), fail func(variable, format string, args ...any)) SMS {
	s := loadSMSProvider(env, value, raw, fail)
	s.PerDay = defaultSMSPerDay
	if v, ok := value("LOOKLY_SMS_PER_DAY"); ok {
		n, err := strconv.Atoi(v)
		if err != nil || n < 1 || n > MaxSMSPerDay {
			fail("LOOKLY_SMS_PER_DAY", "must be a whole number from 1 to %d", MaxSMSPerDay)
		}
		s.PerDay = n
	}
	// Whatever the provider: the gateway connected in the admin panel is
	// reached here too (docs/plan/SP-sms-panel.md).
	if v, ok := value("LOOKLY_SMS_ONLINEGROUP_BASE_URL"); ok {
		if origin, err := parseServiceOrigin(v, env, defaultOnlineGroupBaseURL); err != nil {
			fail("LOOKLY_SMS_ONLINEGROUP_BASE_URL", "%v", err)
		} else {
			s.OnlineGroupBaseURL = origin
		}
	}
	return s
}

func loadSMSProvider(env Env, value func(string) (string, bool), raw func(string) (string, bool), fail func(variable, format string, args ...any)) SMS {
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
	case string(SMSOnlineGroup):
		s := SMS{Provider: SMSOnlineGroup, OnlineGroupBaseURL: defaultOnlineGroupBaseURL}
		switch v, ok := raw("LOOKLY_SMS_ONLINEGROUP_API_KEY"); {
		case !ok || strings.TrimSpace(v) == "":
			fail("LOOKLY_SMS_ONLINEGROUP_API_KEY", "is not set: the API key of the app made in the onlinegroup cabinet (sk_...)")
		case !headerToken.MatchString(v):
			// It is sent as a header: white space, a line break or a
			// letter outside ASCII would make every request fail.
			fail("LOOKLY_SMS_ONLINEGROUP_API_KEY", "must be the API key exactly as the onlinegroup cabinet showed it (sk_...): no white space, only ASCII characters")
		default:
			s.OnlineGroupAPIKey = v
		}
		return s
	default:
		fail("LOOKLY_SMS_PROVIDER", "must be fake, eskiz or onlinegroup, or unset for none")
		return SMS{}
	}
}
