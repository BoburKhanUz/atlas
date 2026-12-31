package telegram

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"strconv"
	"strings"
	"time"
	"unicode/utf16"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/store"
)

// The bot's side of a sign-in to the app (docs/plan/TG-telegram-bot.md, "TG2
// design"): the link opens an attempt, the person shares their own number,
// and the bot sends the code the app then asks for (internal/accounts).
// Nothing here looks at whether the number has an account, so the bot says
// the same to everybody.

// CodeTTL is how long the bot's code works.
const CodeTTL = 5 * time.Minute

// The codes the bot sends in a Tashkent day: to one Telegram account, and
// for one number, however many Telegram accounts it had.
var (
	CodesPerAccount = ratelimit.Rule{Name: "telegram-code:account:day", Limit: 10}
	CodesPerNumber  = ratelimit.Rule{Name: "telegram-code:number:day", Limit: 10}
)

// signInPrefix begins the start parameter of a sign-in link, which names
// the attempt.
const signInPrefix = "in_"

// NewSignInID is the random name of an attempt, as it is in the link.
func NewSignInID() string {
	id, _ := NewSecret()
	return signInPrefix + id
}

// BotLink is the bot's address.
func BotLink(username string) string { return "https://t.me/" + username }

// SignInLink is the address that opens the attempt in the bot.
func SignInLink(username, id string) string { return BotLink(username) + "?start=" + id }

// SignInKey is the key the bot's codes are derived with, from the server's
// signing secret, for this use only.
type SignInKey []byte

// NewSignInKey derives a SignInKey.
func NewSignInKey(secret []byte) SignInKey {
	derive := hmac.New(sha256.New, secret)
	derive.Write([]byte("lookly telegram sign-in codes v1"))
	return derive.Sum(nil)
}

// Code is the six digits of the attempt whose row is id. It is derived, not
// stored: a message sent twice holds the same code, and a copy of the
// database holds none.
func (k SignInKey) Code(id string) string {
	mac := hmac.New(sha256.New, k)
	mac.Write([]byte(id))
	return fmt.Sprintf("%06d", binary.BigEndian.Uint64(mac.Sum(nil))%1_000_000)
}

// Step is which message of an attempt a job sends.
type Step string

// The messages of an attempt.
const (
	StepNumber Step = "number" // asks for the number
	StepCode   Step = "code"   // holds the code
)

// SignInQueue takes the messages of the attempts (the job queue).
type SignInQueue interface {
	// TelegramSignInTx queues, inside tx, a message of the attempt whose row
	// is id: the job exists if and only if tx commits.
	TelegramSignInTx(ctx context.Context, tx pgx.Tx, id string, step Step) error
}

// The keyboards under a message, in the Bot API's shape.
func numberKeyboard(lang i18n.Lang) any {
	return map[string]any{
		"keyboard":        [][]map[string]any{{{"text": textShareNumber.In(lang), "request_contact": true}}},
		"resize_keyboard": true, "one_time_keyboard": true,
	}
}

func noKeyboard(i18n.Lang) any { return map[string]any{"remove_keyboard": true} }

// copyButton copies the code on the person's own device: Telegram tells the
// bot nothing about the tap.
func copyButton(lang i18n.Lang, code string) any {
	return map[string]any{"inline_keyboard": [][]map[string]any{{
		{"text": textCopyCode.In(lang), "copy_text": map[string]any{"text": code}},
	}}}
}

// answered is what the bot says at once to a message of a sign-in; the zero
// value is nothing (a job says it, or nothing is to be said).
type answered struct {
	text     i18n.Text
	lang     i18n.Lang // of the attempt; "" is the user's Telegram's
	keyboard func(i18n.Lang) any
}

// signInMessage is a message that belongs to a sign-in, with what was found
// out about it before the update's transaction.
type signInMessage struct {
	from int64
	// start is the name of the attempt of a link that was opened.
	start string
	// link is the name of the attempt of a link from the profile (link.go).
	link string
	// contact: a contact was shared; phone is the number when it is the
	// sender's own and Uzbek, and refused why it is not taken.
	contact bool
	phone   string
	refused answered
	// linked: the Telegram account signs an account in already, so no number
	// is asked for.
	linked bool
	// hits are the limits counted for the code this message may bring; they
	// are given back unless it does (coded). limited: they were reached, so
	// it brings none.
	hits    []ratelimit.Hit
	limited bool
	coded   bool
	// off is all the bot says when nobody signs in through it now, or links
	// a Telegram account.
	off i18n.Text
}

// signIn reads whether m belongs to a sign-in; nil when it does not. It
// counts the code m may bring, so it runs before the update's transaction:
// the limiter has its own.
func (w *Webhook) signIn(ctx context.Context, m *incoming) (*signInMessage, error) {
	s := &signInMessage{from: m.From.ID}
	command, start, _ := strings.Cut(strings.TrimSpace(m.Text), " ")
	switch {
	case m.Contact != nil:
		s.contact = true
		s.phone, s.refused = ownNumber(m)
	case command == "/start" && strings.HasPrefix(start, signInPrefix):
		s.start = start
	case command == "/start" && strings.HasPrefix(start, linkPrefix):
		s.link = start
		if !w.noticesOn(ctx) {
			s.off = textLinkingOff
			return s, nil
		}
		return s, w.countCode(ctx, s)
	case strings.HasPrefix(command, "/"):
		return nil, nil
	default:
		// Anything else is read as an answer to the question for the number,
		// when there is one (a number typed by hand, most likely).
		s.refused = pressTheButton
	}
	if !w.signInOn(ctx) {
		if s.start == "" && !s.contact {
			return nil, nil
		}
		return &signInMessage{off: textSignInOff}, nil
	}
	switch {
	case s.start != "":
		switch _, err := store.New(w.pool).TelegramAccountUser(ctx, s.from); {
		case errors.Is(err, pgx.ErrNoRows):
			return s, nil // the number is asked for first
		case err != nil:
			return nil, fmt.Errorf("look up the Telegram account: %w", err)
		}
		s.linked = true
	case s.phone == "":
		return s, nil
	}
	return s, w.countCode(ctx, s)
}

// countCode counts the code s may bring, against its Telegram account and
// the number shared.
func (w *Webhook) countCode(ctx context.Context, s *signInMessage) error {
	now, err := store.New(w.pool).PhoneClock(ctx)
	if err != nil {
		return fmt.Errorf("read the database clock: %w", err)
	}
	hits := []ratelimit.Hit{CodesPerAccount.ForDay(now, strconv.FormatInt(s.from, 10))}
	if s.phone != "" {
		hits = append(hits, CodesPerNumber.ForDay(now, s.phone))
	}
	decision, err := w.limiter.Take(ctx, hits...)
	if err != nil {
		return fmt.Errorf("count the code: %w", err)
	}
	if s.limited = !decision.Allowed; !s.limited {
		s.hits = hits
	}
	return nil
}

// giveBack returns what was counted for a code that was not sent.
func (w *Webhook) giveBack(ctx context.Context, s *signInMessage, failed error) {
	if s == nil || (s.coded && failed == nil) || len(s.hits) == 0 {
		return
	}
	if err := w.limiter.Refund(context.WithoutCancel(ctx), s.hits...); err != nil {
		w.log.WarnContext(ctx, "telegram: a code that was not sent stays counted", "err", err.Error())
	}
}

// ownNumber is the number of a contact that is the sender's own: not
// somebody else's, which carries another user id or none, and not a message
// passed on. Telegram fills the user id in from the number itself. A number
// always comes with its country code, so nine digits alone are no Uzbek
// number here, though a person may type one so in the app.
func ownNumber(m *incoming) (phone string, refused answered) {
	if m.Contact.UserID != m.From.ID || len(m.ForwardOrigin) > 0 || m.ForwardDate != 0 || m.ViaBot != nil {
		return "", pressTheButton
	}
	phone = "+" + strings.TrimPrefix(m.Contact.Phone, "+")
	if !platform.ValidUzPhone(phone) {
		return "", answered{text: textForeignNumber, keyboard: noKeyboard}
	}
	return phone, answered{}
}

var (
	pressTheButton = answered{text: textPressTheButton, keyboard: numberKeyboard}
	linkOver       = answered{text: textLinkOver, keyboard: noKeyboard}
)

func codeSent(lang string) answered {
	return answered{text: textCodeSent, lang: i18n.Lang(lang), keyboard: noKeyboard}
}

func tooManyCodes(lang string) answered {
	return answered{text: textTooManyCodes, lang: i18n.Lang(lang), keyboard: noKeyboard}
}

// take takes the message inside the update's transaction. known is false
// when it turns out to belong to no sign-in.
func (w *Webhook) take(ctx context.Context, tx pgx.Tx, s *signInMessage) (out answered, known bool, err error) {
	switch {
	case s.off != i18n.Text{}:
		return answered{text: s.off, keyboard: noKeyboard}, true, nil
	case s.link != "":
		out, err = w.openLink(ctx, tx, s)
		return out, true, err
	case s.start != "":
		out, err = w.open(ctx, tx, s)
		return out, true, err
	}
	q := store.New(tx)
	waiting, err := q.LockWaitingTelegramSignIn(ctx, s.from)
	if errors.Is(err, pgx.ErrNoRows) {
		if !s.contact {
			return answered{}, false, nil
		}
		// Shared once more while its code is on its way, or waits to be
		// typed: as the link pressed again.
		lang, err := q.CodedTelegramSignIn(ctx, s.from)
		if errors.Is(err, pgx.ErrNoRows) {
			return linkOver, true, nil
		} else if err != nil {
			return answered{}, false, fmt.Errorf("look up the attempt with a code: %w", err)
		}
		return codeSent(lang), true, nil
	}
	if err != nil {
		return answered{}, false, fmt.Errorf("look up the attempt: %w", err)
	}
	if s.phone == "" {
		s.refused.lang = i18n.Lang(waiting.Language)
		return s.refused, true, nil
	}
	if s.limited {
		return tooManyCodes(waiting.Language), true, nil
	}
	return answered{}, true, w.sendCode(ctx, tx, s, waiting.ID, &s.phone)
}

// open opens the attempt of a link. The first Telegram account to do so has
// it, and its earlier attempts end: a number it then shares belongs to one.
// (Two updates never get here at once: each holds the bot's row by now.)
func (w *Webhook) open(ctx context.Context, tx pgx.Tx, s *signInMessage) (answered, error) {
	q := store.New(tx)
	rows, err := q.LockTelegramSignInsToOpen(ctx, store.LockTelegramSignInsToOpenParams{StartHash: HashSecret(s.start), TelegramID: s.from})
	if err != nil {
		return answered{}, fmt.Errorf("lock the attempts: %w", err)
	}
	var (
		opened  *store.LockTelegramSignInsToOpenRow
		earlier []string
	)
	for i := range rows {
		if rows[i].Opened {
			opened = &rows[i]
		} else {
			earlier = append(earlier, rows[i].ID)
		}
	}
	lang := i18n.Lang("")
	if opened != nil {
		lang = i18n.Lang(opened.Language)
	}
	switch {
	case opened == nil || opened.Expired || (opened.TelegramId != nil && *opened.TelegramId != s.from):
		return linkOver, nil // whose it is, or was, is not said
	case opened.Coded:
		return codeSent(opened.Language), nil
	case opened.TelegramId != nil:
		return answered{text: textAskNumber, lang: lang, keyboard: numberKeyboard}, nil
	case s.limited:
		return tooManyCodes(opened.Language), nil
	}
	if err := q.DeleteTelegramSignIns(ctx, earlier); err != nil {
		return answered{}, fmt.Errorf("end the earlier attempts: %w", err)
	}
	if err := q.OpenTelegramSignIn(ctx, store.OpenTelegramSignInParams{ID: opened.ID, TelegramID: s.from}); err != nil {
		return answered{}, fmt.Errorf("open the attempt: %w", err)
	}
	if s.linked {
		return answered{}, w.sendCode(ctx, tx, s, opened.ID, nil)
	}
	if err := w.queue.TelegramSignInTx(ctx, tx, opened.ID, StepNumber); err != nil {
		return answered{}, fmt.Errorf("queue the question: %w", err)
	}
	return answered{}, nil
}

// sendCode gives the attempt its code and queues the message that holds it.
func (w *Webhook) sendCode(ctx context.Context, tx pgx.Tx, s *signInMessage, id string, phone *string) error {
	if err := store.New(tx).GiveTelegramSignInCode(ctx, store.GiveTelegramSignInCodeParams{ID: id, Phone: phone, TtlSeconds: CodeTTL.Seconds()}); err != nil {
		return fmt.Errorf("give the attempt its code: %w", err)
	}
	if err := w.queue.TelegramSignInTx(ctx, tx, id, StepCode); err != nil {
		return fmt.Errorf("queue the code: %w", err)
	}
	s.coded = true
	return nil
}

// Messenger sends the messages of the attempts and watches the webhook (the
// worker's side).
type Messenger struct {
	pool    *pgxpool.Pool
	client  *Client
	tokens  Tokens
	key     SignInKey
	webhook string
	log     *slog.Logger
}

// MessengerConfig is what a Messenger needs. WebhookURL is the webhook's
// address (WebhookURL); "" when the server has none.
type MessengerConfig struct {
	Pool       *pgxpool.Pool
	Client     *Client
	Tokens     Tokens
	Key        SignInKey
	WebhookURL string
	Log        *slog.Logger
}

// NewMessenger is a Messenger.
func NewMessenger(c MessengerConfig) *Messenger {
	return &Messenger{pool: c.Pool, client: c.Client, tokens: c.Tokens, key: c.Key, webhook: c.WebhookURL, log: c.Log}
}

// ErrTooLate: Telegram asks to wait for longer than the attempt lasts.
var ErrTooLate = errors.New("telegram: the attempt is over before Telegram takes its message")

// Final reports whether an error of SendSignIn cannot be helped by trying
// again: the chat takes no messages, the token no longer works, or the
// attempt would be over by then.
func Final(err error) bool {
	return errors.Is(err, ErrChat) || errors.Is(err, ErrToken) || errors.Is(err, ErrSealed) || errors.Is(err, ErrTooLate)
}

// SendSignIn sends a message of the attempt whose row is id, unless the
// attempt has moved on or is over, or no bot is connected. Tried again, it
// says the same: a second code is never made. A LaterError says how long
// Telegram asks to wait, when the attempt lasts longer.
func (s *Messenger) SendSignIn(ctx context.Context, id string, step Step) error {
	if step == StepLink {
		return s.sendLinkCode(ctx, id)
	}
	q := store.New(s.pool)
	attempt, err := q.TelegramSignInMessage(ctx, id)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("read the attempt: %w", err)
	}
	lang := i18n.Lang(attempt.Language)
	var body map[string]any
	switch {
	case attempt.TelegramId == nil:
		return nil
	case step == StepNumber && attempt.Waiting:
		body = message(*attempt.TelegramId, textAskNumber.In(lang))
		body["reply_markup"] = numberKeyboard(lang)
	case step == StepCode && attempt.Coded:
		body = codeMessage(*attempt.TelegramId, lang, textCode, s.key.Code(id))
	default:
		return nil
	}
	return s.send(ctx, q, body, func() (float64, error) { return q.TelegramSignInSecondsLeft(ctx, id) })
}

// sendLinkCode sends the code of the attempt to link whose row is id, as
// SendSignIn does.
func (s *Messenger) sendLinkCode(ctx context.Context, id string) error {
	q := store.New(s.pool)
	attempt, err := q.TelegramLinkMessage(ctx, id)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("read the attempt to link: %w", err)
	}
	body := codeMessage(attempt.TelegramId, i18n.Lang(attempt.Language), textLinkCode, s.key.LinkCode(id))
	return s.send(ctx, q, body, func() (float64, error) { return attempt.SecondsLeft, nil })
}

// send sends a message of an attempt, unless no bot is connected.
// secondsLeft says how long the attempt lasts.
func (s *Messenger) send(ctx context.Context, q *store.Queries, body map[string]any, secondsLeft func() (float64, error)) error {
	bot, err := q.TelegramBot(ctx)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("read the bot: %w", err)
	}
	token, err := s.tokens.Open(ctx, q, bot)
	if err == nil {
		err = s.client.call(ctx, token, "sendMessage", body, nil)
	}
	if errors.Is(err, ErrToken) || errors.Is(err, ErrSealed) {
		// Nobody is offered a sign-in that cannot arrive.
		if rerr := record(ctx, q, bot, false); rerr != nil {
			return rerr
		}
	}
	if later := (*LaterError)(nil); errors.As(err, &later) {
		left, lerr := secondsLeft()
		if errors.Is(lerr, pgx.ErrNoRows) || (lerr == nil && later.After.Seconds() >= left) {
			return fmt.Errorf("%w (asked to wait %s)", ErrTooLate, later.After)
		}
		if lerr != nil {
			return fmt.Errorf("read how long the attempt lasts: %w", lerr)
		}
	}
	return err
}

// codeMessage is a message with a code: the warning before it, the code
// written so that a tap copies it, and a button that copies it too. A message
// has one set of buttons, so this one cannot also take the button "Share my
// number" away: that one folds itself up when it is used (one_time_keyboard), and the
// answer to a later press removes it.
func codeMessage(chatID int64, lang i18n.Lang, words i18n.Text, code string) map[string]any {
	text := words.Format(code).In(lang)
	before, _, _ := strings.Cut(text, code)
	body := message(chatID, text)
	// Telegram counts in UTF-16 units.
	body["entities"] = []map[string]any{{"type": "code", "offset": len(utf16.Encode([]rune(before))), "length": len(code)}}
	body["reply_markup"] = copyButton(lang, code)
	return body
}

// CheckWebhook asks Telegram how the webhook of the connected bot is doing
// and keeps the answer: the app is offered the sign-in only while it works.
// When Telegram does not answer, what it said last stands.
func (s *Messenger) CheckWebhook(ctx context.Context) error {
	q := store.New(s.pool)
	bot, err := q.TelegramBot(ctx)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("read the bot: %w", err)
	}
	status, err := AskWebhook(ctx, q, s.client, s.tokens, bot, s.webhook)
	if errors.Is(err, ErrUnavailable) {
		s.log.WarnContext(ctx, "telegram: the webhook could not be checked", "err", err.Error())
		return nil
	}
	if err != nil {
		return err
	}
	if !status.Works() {
		s.log.WarnContext(ctx, "telegram: the bot does not work, and sign-in through it is not offered", "tokenValid", status.TokenValid, "ours", status.Ours)
	}
	return nil
}

// WebhookAPI is what AskWebhook asks of Telegram (*Client).
type WebhookAPI interface {
	Webhook(ctx context.Context, token Token) (WebhookInfo, error)
}

// WebhookStatus is how the webhook of a connected bot is doing. TokenValid is
// false when the token no longer works, Ours when the updates go to another
// server, or nowhere.
type WebhookStatus struct {
	TokenValid, Ours bool
	Info             WebhookInfo
}

// Works: the bot's updates reach this server and it can answer them.
func (s WebhookStatus) Works() bool { return s.TokenValid && s.Ours }

// AskWebhook asks Telegram about the webhook of bot, which should be at
// address, and keeps whether it works.
func AskWebhook(ctx context.Context, q *store.Queries, api WebhookAPI, tokens Tokens, bot store.TelegramBot, address string) (WebhookStatus, error) {
	var status WebhookStatus
	token, err := tokens.Open(ctx, q, bot)
	if err == nil {
		status.Info, err = api.Webhook(ctx, token)
	}
	switch {
	case errors.Is(err, ErrToken), errors.Is(err, ErrSealed):
		status = WebhookStatus{}
	case err != nil:
		return WebhookStatus{}, err
	default:
		status.TokenValid, status.Ours = true, address != "" && status.Info.URL == address
	}
	return status, record(ctx, q, bot, status.Works())
}

// record keeps whether the webhook of bot works. A bot, or a token, that
// replaced it meanwhile is left alone.
func record(ctx context.Context, q *store.Queries, bot store.TelegramBot, works bool) error {
	if err := q.RecordTelegramWebhook(ctx, store.RecordTelegramWebhookParams{BotID: bot.BotId, ConnectedAt: bot.ConnectedAt, Works: works}); err != nil {
		return fmt.Errorf("keep the webhook's state: %w", err)
	}
	return nil
}

// contact is a contact shared in a chat.
type contact struct {
	Phone  string `json:"phone_number"`
	UserID int64  `json:"user_id"`
}

// passedOn are the marks of a message that is not the sender's own.
type passedOn struct {
	ForwardOrigin json.RawMessage `json:"forward_origin"`
	ForwardDate   int64           `json:"forward_date"`
	ViaBot        *user           `json:"via_bot"`
}
