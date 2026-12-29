// Package httpapi is the HTTP edge of the server: the router generated from
// the contract, the middleware every request passes through, and the error
// envelope. Handlers decode, call one service method and encode; errors are
// turned into the envelope here and nowhere else.
package httpapi

import (
	"context"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"regexp"
	"runtime/debug"
	"strconv"
	"strings"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
	"lookly/internal/i18n"
	"lookly/internal/media"
)

// DefaultBodyLimit caps every request body (64 KB, the Next.js API's JSON
// limit). It is enforced while reading, so a body without Content-Length
// cannot get past it. A route with a larger body (the upload) says so in
// the gate's table (bodyLimit).
const DefaultBodyLimit = 64 << 10

// New builds the server's handler: the routes generated from the contract
// over server, and the media route and the payment callbacks served by hand
// (when server is the Server), each behind the gate, all wrapped in the
// middleware (Wrap).
func New(server contract.StrictServerInterface, log *slog.Logger, gate *Gate) http.Handler {
	mux := http.NewServeMux()
	strict := contract.NewStrictHandlerWithOptions(server, nil, contract.StrictHTTPServerOptions{
		RequestErrorHandlerFunc:  RequestError,
		ResponseErrorHandlerFunc: WriteError,
	})
	contract.HandlerWithOptions(strict, contract.StdHTTPServerOptions{
		BaseRouter:       mux,
		ErrorHandlerFunc: RequestError,
	})
	var mediaHandler http.Handler
	hand := http.NewServeMux()
	if s, ok := server.(*Server); ok {
		mediaHandler = http.HandlerFunc(s.serveMedia)
		s.handPayments(hand)
		s.handTelegram(hand)
	}
	return wrap(routed(mux, mediaHandler, hand, gate), log, func(r *http.Request) budget {
		if _, pattern := hand.Handler(r); pattern != "" {
			return budgetOf(pattern)
		}
		_, pattern := mux.Handler(r)
		return budgetOf(pattern)
	})
}

// budget is what a request may use: the size of its body and its time.
type budget struct {
	body    int64
	timeout time.Duration
}

// budgetOf is the budget of a route: the defaults, or what its rule in the
// gate's table gives it (the upload).
func budgetOf(pattern string) budget {
	b := budget{body: DefaultBodyLimit, timeout: RequestTimeout}
	rule := routes[pattern]
	if rule.bodyLimit > 0 {
		b.body = rule.bodyLimit
	}
	if rule.timeout > 0 {
		b.timeout = rule.timeout
	}
	return b
}

// routed finds the route, records its pattern for the access log and the
// gate, and sends the request through the gate to it; an unknown path or
// method is 404 in the envelope (the contract has no method-not-allowed
// code). The gate runs before the generated code reads path or query
// parameters, so a caller without a session learns nothing about them.
func routed(mux *http.ServeMux, mediaHandler http.Handler, hand *http.ServeMux, gate *Gate) http.Handler {
	gatedMux := gate.middleware(mux)
	gatedHand := gate.middleware(hand)
	var gatedMedia http.Handler
	if mediaHandler != nil {
		gatedMedia = gate.middleware(mediaHandler)
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		next, pattern := gatedMux, ""
		if gatedMedia != nil && isMedia(r) {
			next, pattern = gatedMedia, mediaRoute
		} else if _, handPattern := hand.Handler(r); handPattern != "" {
			next, pattern = gatedHand, handPattern
		} else {
			_, pattern = mux.Handler(r)
		}
		if pattern == "" {
			WriteError(w, r, apierr.New(apierr.NotFound))
			return
		}
		if info := infoFrom(r.Context()); info != nil {
			info.route = pattern
		}
		next.ServeHTTP(w, r)
	})
}

// RequestTimeout bounds every request: its context ends then, which cancels
// its database calls and its wait for a pooled connection. Without it a
// stalled database would hold each request's goroutine until the client
// gave up. A route that needs longer (the upload) says so in the gate's
// table (timeout).
const RequestTimeout = 30 * time.Second

// Wrap adds, outermost first: the request id, the request timeout, the
// access log, panic recovery and the default body limit.
func Wrap(next http.Handler, log *slog.Logger) http.Handler {
	return wrap(next, log, func(*http.Request) budget { return budget{body: DefaultBodyLimit, timeout: RequestTimeout} })
}

// securityHeaders sets what the Next.js server sent with every response
// (and the website's pages still do, apps/web/next.config.ts): no type
// sniffing, no framing, a restrained referrer. A media path gets no content security policy here: an image
// sets its own, stricter one (and "frame-ancestors" must not replace it).
// Strict-Transport-Security is the reverse proxy's, where HTTPS ends.
func securityHeaders(h http.Header, r *http.Request) {
	h.Set("X-Content-Type-Options", "nosniff")
	h.Set("Referrer-Policy", "strict-origin-when-cross-origin")
	h.Set("X-Frame-Options", "DENY")
	if !strings.HasPrefix(r.URL.Path, media.PathPrefix) {
		h.Set("Content-Security-Policy", "frame-ancestors 'none'")
	}
}

// deadlineGrace is how long after a request's own time limit the server
// still lets its answer be written.
const deadlineGrace = 10 * time.Second

func wrap(next http.Handler, log *slog.Logger, budgetFor func(*http.Request) budget) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		started := time.Now()
		info := &requestInfo{id: requestID(r), route: "unmatched", log: log, lang: requestLang(r)}
		w.Header().Set("X-Request-Id", info.id)
		securityHeaders(w.Header(), r)
		rec := &recorder{ResponseWriter: w, status: http.StatusOK}
		b := budgetFor(r)
		if b.timeout > RequestTimeout {
			// A route with more time than the others (an upload on a slow
			// connection): the server's own read and write time limits,
			// set for the usual request, move with it. A writer that has
			// no deadlines (tests) is left as it is.
			rc := http.NewResponseController(w)
			for _, err := range []error{rc.SetReadDeadline(started.Add(b.timeout)), rc.SetWriteDeadline(started.Add(b.timeout + deadlineGrace))} {
				if err != nil && !errors.Is(err, http.ErrNotSupported) {
					log.Warn("a request's longer time limit could not be set on its connection", "requestId", info.id, "err", err.Error())
				}
			}
		}
		ctx, cancel := context.WithTimeout(i18n.WithLang(context.WithValue(r.Context(), infoKey{}, info), info.lang), b.timeout)
		defer cancel()
		r = r.WithContext(ctx)
		// The real writer, not the recorder: net/http must learn that the
		// limit was hit, so it closes the connection instead of draining it.
		r.Body = http.MaxBytesReader(w, r.Body, b.body)

		defer func() {
			v := recover()
			if v != nil && v != http.ErrAbortHandler { // a sentinel, compared by identity as net/http does
				// The value may hold request data: log its type and the stack only.
				kind, stack := fmt.Sprintf("%T", v), string(debug.Stack())
				// A panic raised again away from where it happened (the image
				// package's steps run at once) brings that place's stack.
				if raised, ok := v.(interface{ Origin() (any, []byte) }); ok {
					value, at := raised.Origin()
					kind, stack = fmt.Sprintf("%T", value), string(at)+"\nraised again in:\n"+stack
				}
				log.Error("panic", "requestId", info.id, "type", kind, "stack", stack)
				if !rec.wrote {
					WriteError(rec, r, apierr.New(apierr.Internal))
				}
			}
			// Never the query string, headers or body: they can hold tokens,
			// signed URLs and personal data. The route is the pattern, not the path.
			attrs := []any{
				"requestId", info.id,
				"method", r.Method,
				"route", info.route,
				"status", rec.status,
				"bytes", rec.bytes,
				"durationMs", float64(time.Since(started).Microseconds()) / 1000,
			}
			if info.userID != "" {
				attrs = append(attrs, "userId", info.userID) // the id, never the email
			}
			log.Info("request", attrs...)
			if v == http.ErrAbortHandler {
				panic(v) // the client went away: net/http closes the connection quietly
			}
		}()
		next.ServeHTTP(rec, r)
	})
}

// WriteError answers with the contract's error envelope. A *apierr.Error
// keeps its code; a body over the limit is PAYLOAD_TOO_LARGE; anything else
// is INTERNAL, and its cause is logged (never sent).
func WriteError(w http.ResponseWriter, r *http.Request, err error) {
	info := infoFrom(r.Context())
	if s, ok := w.(interface{ started() bool }); ok && s.started() {
		// Part of the answer is already sent (writing it failed, usually
		// because the client left): an envelope cannot follow it.
		if info != nil {
			info.log.Warn("response not completed", "requestId", info.id, "route", info.route, "err", err.Error())
		}
		return
	}
	var e *apierr.Error
	var tooLarge *http.MaxBytesError
	switch {
	case errors.As(err, &e):
	case errors.As(err, &tooLarge):
		e = apierr.New(apierr.PayloadTooLarge)
	default:
		if info != nil {
			info.log.Error("internal error", "requestId", info.id, "route", info.route, "err", err.Error())
		}
		e = apierr.New(apierr.Internal)
	}
	if e.Status() >= 500 && e.Code != apierr.Internal && info != nil {
		info.log.Warn("service unavailable", "requestId", info.id, "route", info.route, "code", string(e.Code))
	}
	writeEnvelope(w, info, e)
}

// RequestError answers a request the generated decoder rejected: a
// parameter or header of the wrong form is VALIDATION_ERROR naming it, a
// body over the limit is PAYLOAD_TOO_LARGE, anything else (malformed JSON)
// is BAD_REQUEST. The decoder's own text is never sent.
func RequestError(w http.ResponseWriter, r *http.Request, err error) {
	var tooLarge *http.MaxBytesError
	if errors.As(err, &tooLarge) {
		writeEnvelope(w, infoFrom(r.Context()), apierr.New(apierr.PayloadTooLarge))
		return
	}
	msg := apierr.ValidationError.Message()
	if name, ok := parameterOf(err); ok {
		writeEnvelope(w, infoFrom(r.Context()), apierr.Validation(msg, apierr.Detail{Path: name, Message: msg}))
		return
	}
	// As the Next.js API (JSON parsed, then validated): a value of the wrong
	// type names its field, and an empty body is read as {} and fails
	// validation. Malformed JSON stays BAD_REQUEST.
	var wrongType *json.UnmarshalTypeError
	if errors.As(err, &wrongType) {
		e := apierr.Validation(msg)
		if wrongType.Field != "" {
			e.Details = []apierr.Detail{{Path: wrongType.Field, Message: msg}}
		}
		writeEnvelope(w, infoFrom(r.Context()), e)
		return
	}
	if errors.Is(err, io.EOF) {
		writeEnvelope(w, infoFrom(r.Context()), apierr.Validation(msg))
		return
	}
	writeEnvelope(w, infoFrom(r.Context()), apierr.New(apierr.BadRequest))
}

func parameterOf(err error) (string, bool) {
	var (
		format   *contract.InvalidParamFormatError
		required *contract.RequiredParamError
		header   *contract.RequiredHeaderError
		unmarsh  *contract.UnmarshalingParamError
		tooMany  *contract.TooManyValuesForParamError
		cookie   *contract.UnescapedCookieParamError
	)
	switch {
	case errors.As(err, &format):
		return format.ParamName, true
	case errors.As(err, &required):
		return required.ParamName, true
	case errors.As(err, &header):
		return header.ParamName, true
	case errors.As(err, &unmarsh):
		return unmarsh.ParamName, true
	case errors.As(err, &tooMany):
		return tooMany.ParamName, true
	case errors.As(err, &cookie):
		return cookie.ParamName, true
	}
	return "", false
}

type envelopeDetail struct {
	Path    string `json:"path"`
	Message string `json:"message"`
}

type envelope struct {
	Error     string           `json:"error"`
	Code      apierr.Code      `json:"code"`
	Details   []envelopeDetail `json:"details,omitempty"`
	RequestID string           `json:"requestId,omitempty"`
}

// writeEnvelope writes the error in the request's language (Uzbek when the
// request is not known).
func writeEnvelope(w http.ResponseWriter, info *requestInfo, e *apierr.Error) {
	lang := i18n.Uzbek
	if info != nil {
		lang = info.lang
	}
	body := envelope{Error: e.Message.In(lang), Code: e.Code}
	if info != nil {
		body.RequestID = info.id
	}
	for _, d := range e.Details {
		body.Details = append(body.Details, envelopeDetail{Path: d.Path, Message: d.Message.In(lang)})
	}
	w.Header().Set("Content-Type", "application/json")
	if seconds := e.RetryAfterSeconds(); seconds > 0 {
		w.Header().Set("Retry-After", strconv.Itoa(seconds))
	}
	w.WriteHeader(e.Status())
	// Writing can only fail when the client is gone; there is nobody to tell.
	if err := json.NewEncoder(w).Encode(body); err != nil && info != nil {
		info.log.Debug("error response not delivered", "requestId", info.id, "err", err.Error())
	}
}

// requestInfo travels in the request context.
type requestInfo struct {
	id     string
	route  string
	userID string // set by the gate once it knows the caller
	log    *slog.Logger
	lang   i18n.Lang // of the answer's texts (requestLang)
}

// requestLang is the language of a request's answer (B10): the admin API's
// is always Uzbek, as the panel is a Uzbek page and a browser sends its own
// language with every request; anything else's, the best of the three that
// Accept-Language accepts, Uzbek when none.
func requestLang(r *http.Request) i18n.Lang {
	if strings.HasPrefix(r.URL.Path, "/api/admin/") {
		return i18n.Uzbek
	}
	return i18n.Negotiate(r.Header.Values("Accept-Language")...)
}

type infoKey struct{}

func infoFrom(ctx context.Context) *requestInfo {
	info, _ := ctx.Value(infoKey{}).(*requestInfo)
	return info
}

var clientRequestID = regexp.MustCompile(`^[A-Za-z0-9-]{8,64}$`)

// requestID accepts the client's X-Request-Id when it is well-formed (the
// Next.js API's rule), else generates a random UUID.
func requestID(r *http.Request) string {
	// Several X-Request-Id headers: the Next.js API joins them ("a, b"),
	// which fails the pattern, so a new id is used there too.
	if ids := r.Header.Values("X-Request-Id"); len(ids) == 1 && clientRequestID.MatchString(ids[0]) {
		return ids[0]
	}
	return newUUID()
}

// newUUID returns a random (version 4) UUID.
func newUUID() string {
	var b [16]byte
	_, _ = rand.Read(b[:]) // crypto/rand.Read never fails (it panics instead)
	b[6] = b[6]&0x0f | 0x40
	b[8] = b[8]&0x3f | 0x80
	return fmt.Sprintf("%x-%x-%x-%x-%x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}

// recorder captures the status and size for the access log.
type recorder struct {
	http.ResponseWriter
	status int
	bytes  int
	wrote  bool
}

func (r *recorder) WriteHeader(status int) {
	if !r.wrote {
		r.status = status
		r.wrote = true
	}
	r.ResponseWriter.WriteHeader(status)
}

func (r *recorder) Write(b []byte) (int, error) {
	r.wrote = true
	n, err := r.ResponseWriter.Write(b)
	r.bytes += n
	return n, err
}

func (r *recorder) started() bool { return r.wrote }

// Unwrap lets http.ResponseController reach the underlying writer.
func (r *recorder) Unwrap() http.ResponseWriter { return r.ResponseWriter }
