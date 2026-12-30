// Package clienterrors is the apps' error reports (POST
// /api/v1/client-errors): our own crash monitoring, no third party. Each
// report becomes one "client error" line in the server log and is stored
// without its stack for the admin panel for 90 days (Records). The apps
// scrub reports before sending; the same rules run again here, then the
// Next.js log's redaction, as the Next.js server does
// (apps/web/src/server/client-errors.ts, src/lib/error-scrub.ts,
// src/server/log.ts), held to it by testdata/golden/client-errors.json.
package clienterrors

import (
	"context"
	"fmt"
	"log/slog"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"

	"lookly/internal/ratelimit"
)

// Message is the log line's message.
const Message = "client error"

// Report is one error report, as the request rules left it.
type Report struct {
	Platform, AppVersion string
	OSVersion            *string
	Kind                 string
	Fatal                bool
	ErrorType, Message   string
	Stack, Route         *string
	OccurredAt           *time.Time
}

// jsSpace is what JavaScript's \s matches (Go's \s is ASCII only).
const jsSpace = `\t\n\v\f\r \x{a0}\x{1680}\x{2000}-\x{200a}\x{2028}\x{2029}\x{202f}\x{205f}\x{3000}\x{feff}`

// What stands between the digits of a phone number.
const (
	phoneSpace = `[ \x{a0}().\x{2010}-\x{2015}-]`
	areaCode   = `(?:20|33|50|55|6[1-9]|7[0-9]|8[78]|9[0-9])`
	shortSpace = `[ \x{a0}\x{2010}-\x{2015}-]?`
)

// The scrubbing rules (error-scrub.ts): e-mail addresses, Bearer values,
// JWTs, URL query strings and long opaque values; and, the server's own,
// phone numbers.
var (
	scrubEmail  = regexp.MustCompile(`[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}`)
	scrubBearer = regexp.MustCompile(`(?i)Bearer[` + jsSpace + `]+[A-Za-z0-9._~+/=-]+`)
	jwt         = regexp.MustCompile(`eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}`)
	urlQuery    = regexp.MustCompile(`(https?://[^` + jsSpace + `?#"'<>]+)\?[^` + jsSpace + `#"'<>]*`)
	opaque      = regexp.MustCompile(`[A-Za-z0-9_+=-]{32,}`)
	idSegment   = regexp.MustCompile(`^[A-Za-z0-9_-]{16,}$`)

	// phone is an Uzbek number: +998 (the plus also as a URL writes it) and
	// nine digits, however they are spaced; or the nine digits alone, spaced
	// as people write them ("90 123-45-67"), behind a code in use in the
	// country, so that fewer other numbers look like one.
	phone = regexp.MustCompile(`((?:\+|%2[Bb])?998)(?:` + phoneSpace + `{0,3}[0-9]){9}|` +
		`(?:\(` + areaCode + `\)|` + areaCode + `)` + shortSpace + `[0-9]{3}` + shortSpace + `[0-9]{2}` + shortSpace + `[0-9]{2}`)

	// The log's own redaction (log.ts).
	logBearer      = regexp.MustCompile(`(?i)Bearer[` + jsSpace + `]+[A-Za-z0-9._-]+`)
	signedURLQuery = regexp.MustCompile(`([?&](?:sig|exp)=)[^&` + jsSpace + `"]+`)
)

// Scrub drops what an error text may quote of a request.
func Scrub(s string) string {
	s = scrubBearer.ReplaceAllLiteralString(s, "Bearer [REDACTED]")
	s = jwt.ReplaceAllLiteralString(s, "[REDACTED_JWT]")
	s = scrubEmail.ReplaceAllLiteralString(s, "[REDACTED_EMAIL]")
	s = urlQuery.ReplaceAllString(s, "${1}?[REDACTED]")
	return scrubPhones(opaque.ReplaceAllLiteralString(s, "[REDACTED]"))
}

// scrubPhones drops Uzbek phone numbers. What stands around a match decides
// whether it is a number of its own or a part of something else: a longer
// number, a fraction, an id (Go's regexp has no look-around).
func scrubPhones(s string) string {
	var out strings.Builder
	done := 0 // written to out up to here
	for from := 0; from < len(s); {
		m := phone.FindStringSubmatchIndex(s[from:])
		if m == nil {
			break
		}
		start, end := from+m[0], from+m[1]
		if !standsAlone(s[:start], s[start:end], s[end:], m[2] >= 0) {
			_, size := utf8.DecodeRuneInString(s[start:])
			from = start + size
			continue
		}
		out.WriteString(s[done:start])
		out.WriteString("[REDACTED_PHONE]")
		done, from = end, end
	}
	return out.String() + s[done:]
}

// standsAlone reports whether number, found between before and after, is a
// phone number of its own. With the country code (coded) almost any
// neighbour may touch it; the nine digits alone need more care.
func standsAlone(before, number, after string, coded bool) bool {
	if after != "" && isDigit(after[0]) {
		return false
	}
	if number[0] == '+' || number[0] == '%' {
		return true
	}
	if n := len(before); n > 0 {
		last := before[n-1]
		if isWord(last) || (last == '.' && n > 1 && isDigit(before[n-2])) {
			return false
		}
		if !coded && strings.IndexByte("#+-", last) >= 0 {
			return false
		}
	}
	return coded || after == "" || !isWord(after[0])
}

func isDigit(b byte) bool { return '0' <= b && b <= '9' }

func isWord(b byte) bool {
	return isDigit(b) || b == '_' || ('a' <= b && b <= 'z') || ('A' <= b && b <= 'Z')
}

// NormalizeRoute is a screen path without its query or fragment, each id
// (16 or more of A-Z, a-z, 0-9, _ and -) as :id.
func NormalizeRoute(route string) string {
	route, _, _ = strings.Cut(route, "?")
	route, _, _ = strings.Cut(route, "#")
	segments := strings.Split(route, "/")
	for i, s := range segments {
		if idSegment.MatchString(s) {
			segments[i] = ":id"
		}
	}
	return strings.Join(segments, "/")
}

// redact is the Next.js log's redaction of every text it writes.
func redact(s string) string {
	s = logBearer.ReplaceAllLiteralString(s, "Bearer [REDACTED]")
	s = jwt.ReplaceAllLiteralString(s, "[REDACTED_JWT]")
	s = signedURLQuery.ReplaceAllString(s, "${1}[REDACTED]")
	return scrubPhones(scrubEmail.ReplaceAllLiteralString(s, "[REDACTED_EMAIL]"))
}

// clean is a report as it is logged and stored: every text redacted, the
// error texts scrubbed, the route normalised; an absent or empty stack and
// route are nil. The log line (Fields) and the stored copy (stored) both
// take it, so a rule added here reaches both.
func clean(r Report) Report {
	out := Report{
		Platform: redact(r.Platform), AppVersion: redact(r.AppVersion), Kind: redact(r.Kind), Fatal: r.Fatal,
		ErrorType: redact(Scrub(r.ErrorType)), Message: redact(Scrub(r.Message)),
	}
	if r.OSVersion != nil {
		v := redact(*r.OSVersion)
		out.OSVersion = &v
	}
	if r.Stack != nil && *r.Stack != "" {
		v := redact(Scrub(*r.Stack))
		out.Stack = &v
	}
	if r.Route != nil && *r.Route != "" {
		v := redact(NormalizeRoute(*r.Route))
		out.Route = &v
	}
	if r.OccurredAt != nil {
		v := r.OccurredAt.UTC()
		out.OccurredAt = &v
	}
	return out
}

// Fields are a report's log fields, in the Next.js order; an absent member
// is not written.
func Fields(r Report) []slog.Attr {
	c := clean(r)
	attrs := []slog.Attr{slog.String("platform", c.Platform), slog.String("appVersion", c.AppVersion)}
	if c.OSVersion != nil {
		attrs = append(attrs, slog.String("osVersion", *c.OSVersion))
	}
	attrs = append(attrs, slog.String("kind", c.Kind), slog.Bool("fatal", c.Fatal),
		slog.String("errorType", c.ErrorType), slog.String("message", c.Message))
	if c.Stack != nil {
		attrs = append(attrs, slog.String("stack", *c.Stack))
	}
	if c.Route != nil {
		attrs = append(attrs, slog.String("route", *c.Route))
	}
	if c.OccurredAt != nil {
		attrs = append(attrs, slog.String("occurredAt", c.OccurredAt.Format(time.RFC3339Nano)))
	}
	return attrs
}

// Log writes one error line per report.
func Log(ctx context.Context, log *slog.Logger, reports []Report) {
	for _, r := range reports {
		log.LogAttrs(ctx, slog.LevelError, Message, Fields(r)...)
	}
}

// The limits (the Next.js route's): an app run sends at most 3 requests, a
// page load at most 10; the limit for everyone keeps a crash loop on many
// devices, or a flood, from pushing everything else out of the log.
var (
	PerAddress = ratelimit.Rule{Name: "client-errors:ip", Limit: 30, Window: 10 * time.Minute}
	ForAll     = ratelimit.Rule{Name: "client-errors:global", Limit: 300, Window: 10 * time.Minute}
)

// LimitedError: too many reports; RetryAfter says how long to wait.
type LimitedError struct{ RetryAfter time.Duration }

func (e *LimitedError) Error() string { return "client errors: too many reports" }

// Limiter counts the reports (*ratelimit.Limiter).
type Limiter interface {
	Take(ctx context.Context, hits ...ratelimit.Hit) (ratelimit.Decision, error)
}

// Store keeps the reports (*Records).
type Store interface {
	StoreReports(ctx context.Context, reports []Report)
}

// Service takes the reports.
type Service struct {
	limiter Limiter
	log     *slog.Logger
	store   Store
}

// NewService returns the service.
func NewService(limiter Limiter, log *slog.Logger, store Store) *Service {
	return &Service{limiter: limiter, log: log, store: store}
}

// Report logs and stores the reports of a request from addr (the client's
// address as ratelimit.AddressSubject gives it, when it is known), within the
// limits.
func (s *Service) Report(ctx context.Context, addr string, reports []Report) error {
	hits := []ratelimit.Hit{ForAll.For("all")}
	if addr != "" {
		hits = append(hits, PerAddress.For(addr))
	}
	decision, err := s.limiter.Take(ctx, hits...)
	if err != nil {
		return fmt.Errorf("client errors: count: %w", err)
	}
	if !decision.Allowed {
		return &LimitedError{RetryAfter: decision.RetryAfter}
	}
	Log(ctx, s.log, reports)
	s.store.StoreReports(ctx, reports)
	return nil
}
