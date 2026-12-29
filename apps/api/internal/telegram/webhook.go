package telegram

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"strconv"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/store"
)

// SecretHeader carries the webhook's secret in each update Telegram sends.
const SecretHeader = "X-Telegram-Bot-Api-Secret-Token"

// ErrNotTelegram: the update does not carry the secret of the connected
// bot's webhook, or no bot is connected.
var ErrNotTelegram = errors.New("telegram: the update is not from the connected bot's webhook")

// AnswersPerChat bounds how often the bot answers one chat, so nobody makes
// it write without end; what is over it is read and not answered.
var AnswersPerChat = ratelimit.Rule{Name: "telegram-answer:chat", Limit: 20, Window: 10 * time.Minute}

// NewSecret is a random secret (a webhook's, or a test link's code), in
// characters Telegram takes, and what the database keeps of it.
func NewSecret() (secret string, hash []byte) {
	raw := make([]byte, 32)
	rand.Read(raw) // never fails (crypto/rand aborts the program instead)
	secret = base64.RawURLEncoding.EncodeToString(raw)
	return secret, HashSecret(secret)
}

// secretLength is the length of a NewSecret.
const secretLength = 43

// HashSecret is what the database keeps of a secret. It has 256 random
// bits, so a plain hash of it cannot be turned back by guessing.
func HashSecret(secret string) []byte {
	sum := sha256.Sum256([]byte(secret))
	return sum[:]
}

// testPrefix begins the start parameter of a test link.
const testPrefix = "test_"

// TestLink is the address that opens the chat with the bot and starts it
// with a test code.
func TestLink(username, code string) string {
	return BotLink(username) + "?start=" + testPrefix + code
}

// Limiter counts attempts (ratelimit.Limiter).
type Limiter interface {
	Take(ctx context.Context, hits ...ratelimit.Hit) (ratelimit.Decision, error)
	Refund(ctx context.Context, hits ...ratelimit.Hit) error
}

// Webhook handles the bot's updates.
type Webhook struct {
	pool    *pgxpool.Pool
	limiter Limiter
	site    string
	support func(context.Context) (string, error)
	// signInOn: signing in to the app through the bot is switched on.
	signInOn func(context.Context) bool
	// noticesOn: the notifications, and linking for them, are.
	noticesOn func(context.Context) bool
	queue     SignInQueue
	log       *slog.Logger
}

// WebhookConfig is what a Webhook needs. Site is the site's public origin
// and Support the support contact the bot names ("" for none). SignInOn says
// whether signing in through the bot is switched on, NoticesOn whether its
// notifications are, and Queue takes the messages that hold a code.
type WebhookConfig struct {
	Pool      *pgxpool.Pool
	Limiter   Limiter
	Site      string
	Support   func(context.Context) (string, error)
	SignInOn  func(context.Context) bool
	NoticesOn func(context.Context) bool
	Queue     SignInQueue
	Log       *slog.Logger
}

// NewWebhook is a Webhook.
func NewWebhook(cfg WebhookConfig) *Webhook {
	return &Webhook{pool: cfg.Pool, limiter: cfg.Limiter, site: cfg.Site, support: cfg.Support, signInOn: cfg.SignInOn, noticesOn: cfg.NoticesOn, queue: cfg.Queue, log: cfg.Log}
}

// The parts of an update the bot reads.
type (
	update struct {
		ID      int64         `json:"update_id"`
		Message *incoming     `json:"message"`
		Member  *memberChange `json:"my_chat_member"`
	}
	incoming struct {
		From    *user    `json:"from"`
		Chat    chat     `json:"chat"`
		Text    string   `json:"text"`
		Contact *contact `json:"contact"`
		passedOn
	}
	memberChange struct {
		Chat chat `json:"chat"`
		New  struct {
			Status string `json:"status"`
		} `json:"new_chat_member"`
	}
	user struct {
		ID       int64  `json:"id"`
		IsBot    bool   `json:"is_bot"`
		Name     string `json:"first_name"`
		Username string `json:"username"`
		Language string `json:"language_code"`
	}
	chat struct {
		ID   int64  `json:"id"`
		Type string `json:"type"`
	}
)

// Check is the bot the secret belongs to; ErrNotTelegram for any other
// secret. It reads nothing of the update.
func (w *Webhook) Check(ctx context.Context, secret string) (botID int64, err error) {
	if len(secret) != secretLength {
		return 0, ErrNotTelegram // no question to the database for what is not a secret at all
	}
	bot, err := store.New(w.pool).TelegramBot(ctx)
	if errors.Is(err, pgx.ErrNoRows) {
		return 0, ErrNotTelegram
	}
	if err != nil {
		return 0, fmt.Errorf("read the bot: %w", err)
	}
	if subtle.ConstantTimeCompare(HashSecret(secret), bot.WebhookSecretHash) != 1 {
		return 0, ErrNotTelegram
	}
	return bot.BotId, nil
}

// Works says whether a bot is connected whose webhook worked when Telegram
// was last asked (AskWebhook).
func (w *Webhook) Works(ctx context.Context) (bool, error) {
	bot, err := store.New(w.pool).TelegramBot(ctx)
	if errors.Is(err, pgx.ErrNoRows) {
		return false, nil
	}
	if err != nil {
		return false, fmt.Errorf("read the bot: %w", err)
	}
	return bot.WebhookWorks, nil
}

// Handle handles one update of the bot (Check). reply is the call Telegram
// is to make in answer, written in the webhook's own answer (so nothing
// here needs the token), or nil. An update handled before gives nothing;
// one that cannot be read is logged and dropped, as Telegram would only
// send it again. After an error Telegram tries again later.
func (w *Webhook) Handle(ctx context.Context, botID int64, body []byte) (reply any, err error) {
	var u update
	if err := json.Unmarshal(body, &u); err != nil || u.ID <= 0 {
		w.log.WarnContext(ctx, "telegram: an update that cannot be read was dropped", "bytes", len(body))
		return nil, nil
	}
	written := u.Message != nil && private(u.Message)
	answer := written
	if answer {
		// Counted before the transaction: the limiter has its own.
		decision, err := w.limiter.Take(ctx, AnswersPerChat.For(strconv.FormatInt(u.Message.Chat.ID, 10)))
		if err != nil {
			return nil, fmt.Errorf("count the answer: %w", err)
		}
		answer = decision.Allowed
	}
	var (
		text   i18n.Text
		signIn *signInMessage
		said   answered
	)
	if answer {
		// Read before the transaction, on a connection of its own.
		if text, err = w.hello(ctx); err != nil {
			return nil, err
		}
		if signIn, err = w.signIn(ctx, u.Message); err != nil {
			return nil, err
		}
		// What was counted for a code is given back unless the code is sent.
		defer func() { w.giveBack(ctx, signIn, err) }()
	}
	err = pgx.BeginTxFunc(ctx, w.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		n, err := q.RecordTelegramUpdate(ctx, store.RecordTelegramUpdateParams{BotID: botID, UpdateID: u.ID})
		if err != nil {
			return fmt.Errorf("record the update: %w", err)
		}
		if n == 0 {
			answer = false
			return nil
		}
		if err := q.TouchTelegramBot(ctx, botID); err != nil {
			return fmt.Errorf("note the update's time: %w", err)
		}
		if err := func() error {
			switch {
			case answer:
				if code, ok := testCode(u.Message.Text); ok {
					text, err = linkTestChat(ctx, q, botID, u.Message, code)
					return err
				}
				if signIn != nil {
					var known bool
					if said, known, err = w.take(ctx, tx, signIn); err != nil || !known {
						return err
					}
					// Nothing said here: a job says it.
					text, answer = said.text, said.text != i18n.Text{}
				}
			case u.Member != nil && (u.Member.New.Status == "kicked" || u.Member.New.Status == "left"):
				// The user blocked the bot: a test message would not arrive.
				if _, err := q.ClearTelegramTestChat(ctx, store.ClearTelegramTestChatParams{BotID: botID, ChatID: &u.Member.Chat.ID}); err != nil {
					return fmt.Errorf("clear the test chat: %w", err)
				}
				if err := q.MarkTelegramBlocked(ctx, store.MarkTelegramBlockedParams{TelegramID: u.Member.Chat.ID}); err != nil {
					return fmt.Errorf("note that the bot is blocked: %w", err)
				}
			case u.Member != nil && u.Member.New.Status == "member":
				if err := q.UnmarkTelegramBlocked(ctx, u.Member.Chat.ID); err != nil {
					return fmt.Errorf("note that the bot is not blocked: %w", err)
				}
			}
			return nil
		}(); err != nil || !written {
			return err
		}
		// Whoever writes to the bot has not blocked it. Last: the attempt's
		// row is taken before the Telegram account's, as in the profile.
		if err := q.UnmarkTelegramBlocked(ctx, u.Message.From.ID); err != nil {
			return fmt.Errorf("note that the bot is not blocked: %w", err)
		}
		return nil
	})
	if err != nil || !answer {
		return nil, err
	}
	lang := said.lang
	if lang == "" {
		lang = languageOf(u.Message.From.Language)
	}
	call := message(u.Message.Chat.ID, text.In(lang))
	if said.keyboard != nil {
		call["reply_markup"] = said.keyboard(lang)
	}
	call["method"] = "sendMessage"
	return call, nil
}

// private: the message is a person's, in their own chat with the bot. In a
// group the bot says nothing.
func private(m *incoming) bool {
	return m.From != nil && !m.From.IsBot && m.Chat.Type == "private" && m.Chat.ID == m.From.ID && m.Chat.ID > 0
}

// testCode is the code of a test link, when the message is its start.
func testCode(text string) (code string, ok bool) {
	return strings.CutPrefix(strings.TrimSpace(text), "/start "+testPrefix)
}

// linkTestChat makes the chat that opened a test link the one the test
// messages go to.
func linkTestChat(ctx context.Context, q *store.Queries, botID int64, m *incoming, code string) (i18n.Text, error) {
	name := chatName(m.From)
	n, err := q.UseTelegramTestCode(ctx, store.UseTelegramTestCodeParams{
		BotID: botID, ChatID: &m.Chat.ID, ChatName: &name, CodeHash: HashSecret(code),
	})
	if err != nil {
		return i18n.Text{}, fmt.Errorf("use the test link: %w", err)
	}
	if n == 0 {
		return textTestExpired, nil
	}
	return textTestLinked, nil
}

// hello is what the bot says to anything else: what it is, the site and
// the support contact.
func (w *Webhook) hello(ctx context.Context) (i18n.Text, error) {
	format, parts := "%s", []any{textHello}
	if w.site != "" {
		format += "\n\n%s"
		parts = append(parts, textSite.Format(w.site))
	}
	contact, err := w.support(ctx)
	if err != nil {
		return i18n.Text{}, fmt.Errorf("read the support contact: %w", err)
	}
	if contact != "" {
		format += "\n%s"
		parts = append(parts, textSupport.Format(contact))
	}
	return i18n.Same(format).Format(parts...), nil
}

// chatName names the chat for the admin panel: the person's name and their
// username, cut to what the database keeps.
func chatName(u *user) string {
	name := strings.TrimSpace(platform.StripNUL(u.Name))
	if u.Username != "" {
		name = strings.TrimSpace(name + " @" + platform.StripNUL(u.Username))
	}
	if r := []rune(name); len(r) > 200 {
		name = string(r[:200])
	}
	return name
}
