package admin

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"strconv"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/i18n"
	"lookly/internal/ratelimit"
	"lookly/internal/store"
	"lookly/internal/telegram"
)

// The Telegram bot in Tizim sozlamalari (docs/plan/TG-telegram-bot.md, ADR
// 0026): a Super Admin connects the bot with its username and token, sends
// a test message, replaces the token and disconnects the bot; every admin
// sees its state. The token is never given back, and is in no audit entry.

// TelegramPerAdmin limits everything about the bot that calls Telegram or
// changes something together: a stolen session gets few guesses at the
// authenticator's code. Every attempt that reaches the service counts.
var TelegramPerAdmin = ratelimit.Rule{Name: "admin-telegram:admin", Limit: 30, Window: time.Hour}

// TelegramChecksPerAdmin limits the questions to Telegram about the webhook.
var TelegramChecksPerAdmin = ratelimit.Rule{Name: "admin-telegram-check:admin", Limit: 120, Window: time.Hour}

// The audit log's actions on the bot.
const (
	ActionTelegramConnected    = "telegram.connected"
	ActionTelegramDisconnected = "telegram.disconnected"
	ActionTelegramTestLink     = "telegram.test_link_made"
	ActionTelegramTestSent     = "telegram.test_message_sent"
)

// Messages about the bot.
var (
	MsgTelegramUsername = i18n.T("Bot username’i 5–32 ta lotin harfi, raqam yoki _ dan iborat bo‘lsin",
		"The bot's username must be 5–32 Latin letters, digits or _", "Username бота должен состоять из 5–32 латинских букв, цифр или _")
	MsgTelegramToken = i18n.T("Token noto‘g‘ri. Uni BotFather bergan ko‘rinishda to‘liq kiriting",
		"The token is not valid. Enter it in full, as BotFather gave it", "Неверный токен. Введите его полностью, как его выдал BotFather")
	MsgTelegramOtherBot = i18n.T("Bu token boshqa botniki: @%s",
		"This token belongs to another bot: @%s", "Этот токен принадлежит другому боту: @%s")
	MsgTelegramNoAddress = i18n.T("Serverning ommaviy https manzili sozlanmagan, shuning uchun botni ulab bo‘lmaydi",
		"The server has no public https address, so the bot cannot be connected", "У сервера не настроен публичный https-адрес, поэтому бота нельзя подключить")
	MsgTelegramNotConnected = i18n.T("Bot ulanmagan", "The bot is not connected", "Бот не подключён")
	MsgTelegramNoTestChat   = i18n.T("Avval sinov chatini ulang: havolani oching va botda «Boshlash» tugmasini bosing",
		"First link a test chat: open the link and press Start in the bot", "Сначала подключите тестовый чат: откройте ссылку и нажмите «Запустить» в боте")
	MsgTelegramChatGone = i18n.T("Xabar yetib bormadi: sinov chatida bot bloklangan. Chatni qayta ulang",
		"The message was not delivered: the bot is blocked in the test chat. Link the chat again", "Сообщение не доставлено: бот заблокирован в тестовом чате. Подключите чат заново")
	MsgTelegramReconnect = i18n.T("Bot tokeni endi yaroqsiz. Botni yangi token bilan qayta ulang",
		"The bot's token is no longer valid. Connect the bot again with a new token", "Токен бота больше не действует. Подключите бота заново с новым токеном")
)

// TelegramAPI is what the panel asks of Telegram (*telegram.Client).
type TelegramAPI interface {
	Me(ctx context.Context, token telegram.Token) (telegram.Bot, error)
	Describe(ctx context.Context, token telegram.Token) error
	SetWebhook(ctx context.Context, token telegram.Token, url, secret string) error
	DeleteWebhook(ctx context.Context, token telegram.Token) error
	Webhook(ctx context.Context, token telegram.Token) (telegram.WebhookInfo, error)
	Send(ctx context.Context, token telegram.Token, chatID int64, text string) error
}

// Telegram manages the bot.
type Telegram struct {
	service  *Service
	limiter  Limiter
	codes    Codes
	api      TelegramAPI
	tokens   telegram.Tokens
	webhook  string
	settings *SettingsService
	log      *slog.Logger
}

// TelegramConfig is what a Telegram needs. WebhookURL is the address
// Telegram is to send the updates to (telegram.WebhookURL); "" when the
// server has none Telegram could call: no bot can be connected then.
// Settings saves the switches of signing in through the bot.
type TelegramConfig struct {
	Service    *Service
	Limiter    Limiter
	Codes      Codes
	API        TelegramAPI
	Tokens     telegram.Tokens
	WebhookURL string
	Settings   *SettingsService
	Log        *slog.Logger
}

// NewTelegram is a Telegram.
func NewTelegram(cfg TelegramConfig) *Telegram {
	return &Telegram{service: cfg.Service, limiter: cfg.Limiter, codes: cfg.Codes, api: cfg.API, tokens: cfg.Tokens, webhook: cfg.WebhookURL, settings: cfg.Settings, log: cfg.Log}
}

// TelegramBot is the connected bot as the panel shows it.
type TelegramBot struct {
	Username, Name string
	ConnectedAt    time.Time
	LastUpdateAt   *time.Time
	TestChat       *string
	TestLink       bool // a test link waits to be opened
}

// TelegramState is the bot's state: Available says whether a bot can be
// connected at all; Bot is nil while none is.
type TelegramState struct {
	Available bool
	Bot       *TelegramBot
	SignIn    TelegramSignIn
	// Notifications are the bot's messages to the linked accounts.
	Notifications TelegramNotifications
}

// TelegramNotifications are the switches of the bot's notifications, the
// main one and each kind's own, and how many of the linked accounts blocked
// the bot.
type TelegramNotifications struct {
	Enabled         bool
	Kinds           appsettings.TelegramKinds
	BlockedAccounts int
}

// TelegramSignIn is signing in to the app through the bot: its two switches
// (an iPhone needs both), whether the webhook worked when Telegram was last
// asked, and how many accounts have a Telegram account linked.
type TelegramSignIn struct {
	Enabled, IOS   bool
	Working        bool
	LinkedAccounts int
}

// State reads the bot's state.
func (t *Telegram) State(ctx context.Context) (TelegramState, error) {
	out := TelegramState{Available: t.webhook != ""}
	policy, err := t.settings.settings.Policy(ctx)
	if err != nil {
		return out, err
	}
	out.SignIn.Enabled, out.SignIn.IOS = policy.Features.TelegramSignInOn, policy.Features.TelegramSignInIOSOn
	q := store.New(t.service.pool)
	linked, err := q.CountTelegramAccounts(ctx)
	if err != nil {
		return out, fmt.Errorf("count the linked accounts: %w", err)
	}
	out.SignIn.LinkedAccounts = int(linked)
	blocked, err := q.CountBlockedTelegramAccounts(ctx)
	if err != nil {
		return out, fmt.Errorf("count the accounts that blocked the bot: %w", err)
	}
	out.Notifications = TelegramNotifications{Enabled: policy.Features.TelegramNotificationsOn, Kinds: policy.Features.TelegramNotices, BlockedAccounts: int(blocked)}
	row, err := q.TelegramBot(ctx)
	if errors.Is(err, pgx.ErrNoRows) {
		return out, nil
	}
	if err != nil {
		return out, fmt.Errorf("read the bot: %w", err)
	}
	out.SignIn.Working = row.WebhookWorks
	out.Bot = &TelegramBot{Username: row.Username, Name: row.Name, ConnectedAt: row.ConnectedAt, LastUpdateAt: row.LastUpdateAt, TestChat: row.TestChatName,
		TestLink: row.TestCodeExpiresAt != nil && row.TestCodeExpiresAt.After(t.service.now())}
	return out, nil
}

// SetSignIn saves the switches of signing in through the bot. One can be
// turned on only while a bot is connected; turning off always works.
func (t *Telegram) SetSignIn(ctx context.Context, who Identity, enabled, ios bool) (TelegramState, error) {
	before, err := t.State(ctx)
	if err != nil {
		return TelegramState{}, err
	}
	if before.Bot == nil && ((enabled && !before.SignIn.Enabled) || (ios && !before.SignIn.IOS)) {
		return TelegramState{}, apierr.With(apierr.Conflict, MsgTelegramNotConnected)
	}
	main, iphones := strconv.FormatBool(enabled), strconv.FormatBool(ios)
	if _, err := t.settings.Save(ctx, who, map[string]*string{
		appsettings.KeyFeatureTelegramSignIn: &main, appsettings.KeyFeatureTelegramSignInIOS: &iphones,
	}); err != nil {
		return TelegramState{}, err
	}
	return t.State(ctx)
}

// SetNotifications saves the switches of the bot's notifications, as
// SetSignIn those of the sign-in.
func (t *Telegram) SetNotifications(ctx context.Context, who Identity, enabled bool, kinds appsettings.TelegramKinds) (TelegramState, error) {
	before, err := t.State(ctx)
	if err != nil {
		return TelegramState{}, err
	}
	now := before.Notifications
	turnsOn := (enabled && !now.Enabled) || (kinds.NewSignIn && !now.Kinds.NewSignIn) || (kinds.Premium && !now.Kinds.Premium) ||
		(kinds.MorningOutfit && !now.Kinds.MorningOutfit) || (kinds.GarmentAnalysis && !now.Kinds.GarmentAnalysis)
	if before.Bot == nil && turnsOn {
		return TelegramState{}, apierr.With(apierr.Conflict, MsgTelegramNotConnected)
	}
	values := map[string]*string{}
	for key, on := range map[string]bool{
		appsettings.KeyFeatureTelegramNotifications: enabled,
		appsettings.KeyTelegramNewSignIn:            kinds.NewSignIn, appsettings.KeyTelegramPremium: kinds.Premium,
		appsettings.KeyTelegramMorningOutfit: kinds.MorningOutfit, appsettings.KeyTelegramGarmentAnalysis: kinds.GarmentAnalysis,
	} {
		value := strconv.FormatBool(on)
		values[key] = &value
	}
	if _, err := t.settings.Save(ctx, who, values); err != nil {
		return TelegramState{}, err
	}
	return t.State(ctx)
}

// Connect connects the bot the token belongs to, in place of the one there:
// with a new token of the same bot, or with another bot. Telegram says whose
// the token is; it must be the bot named. Then the Super Admin's
// authenticator code is checked, the bot's menu and description are set,
// and last its webhook. A new token of the same bot keeps the webhook's
// secret, so whatever fails, a lost answer to setWebhook included, the bot
// that was there goes on working. All of it is in one transaction, which
// holds only the admin's own row and the lock of such changes while Telegram
// answers; what fails rolls back and leaves the code unused.
func (t *Telegram) Connect(ctx context.Context, who Identity, username, rawToken, code string) (TelegramState, error) {
	if t.webhook == "" {
		return TelegramState{}, apierr.With(apierr.Conflict, MsgTelegramNoAddress)
	}
	if err := take(ctx, t.limiter, TelegramPerAdmin.For(who.AdminID)); err != nil {
		return TelegramState{}, err
	}
	token, ok := telegram.ParseToken(rawToken)
	if !ok {
		return TelegramState{}, wrongToken()
	}
	bot, err := t.api.Me(ctx, token)
	if errors.Is(err, telegram.ErrToken) {
		return TelegramState{}, wrongToken()
	}
	if err != nil {
		return TelegramState{}, t.unavailable(ctx, err)
	}
	if !strings.EqualFold(bot.Username, username) {
		message := MsgTelegramOtherBot.Format(bot.Username)
		return TelegramState{}, apierr.Validation(message, apierr.Detail{Path: "username", Message: message})
	}
	secret, hash := telegram.NewSecret()
	var before *store.TelegramBot
	err = pgx.BeginTxFunc(ctx, t.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		row, err := t.lock(ctx, tx, q, who, code)
		if err != nil {
			return err
		}
		before = row
		if row != nil && row.BotId == bot.ID {
			if kept, ok := t.tokens.OpenSecret(row.WebhookSecret); ok {
				secret, hash = kept, telegram.HashSecret(kept)
			}
		}
		if err := t.api.Describe(ctx, token); err != nil {
			return t.unavailable(ctx, err)
		}
		if err := t.api.SetWebhook(ctx, token, t.webhook, secret); err != nil {
			return t.unavailable(ctx, err)
		}
		if err := q.PutTelegramBot(ctx, store.PutTelegramBotParams{
			BotID: bot.ID, Username: bot.Username, Name: clipped(bot.Name, 200), Token: t.tokens.Seal(token),
			WebhookSecretHash: hash, WebhookSecret: t.tokens.SealSecret(secret),
		}); err != nil {
			return fmt.Errorf("store the bot: %w", err)
		}
		if row == nil || row.BotId != bot.ID {
			if err := q.ForgetTelegramBlocks(ctx); err != nil {
				return fmt.Errorf("forget who blocked the bot before it: %w", err)
			}
		}
		details := map[string]any{}
		if row != nil {
			details["replaced"] = "@" + row.Username
		}
		return audit(ctx, q, t.service.now(), botEntry(who, ActionTelegramConnected, bot.ID, bot.Username, details))
	})
	if err != nil {
		return TelegramState{}, err
	}
	state, err := t.State(ctx) // before the slower part: the change is made, whatever comes of that
	if before != nil && before.BotId != bot.ID {
		t.silence(ctx, before)
	}
	return state, err
}

// Disconnect removes the bot and its token, once the Super Admin's code is
// right, and then stops its updates. When Telegram does not answer the bot
// is gone from here all the same: its updates are refused.
func (t *Telegram) Disconnect(ctx context.Context, who Identity, code string) (TelegramState, error) {
	if err := take(ctx, t.limiter, TelegramPerAdmin.For(who.AdminID)); err != nil {
		return TelegramState{}, err
	}
	var before *store.TelegramBot
	err := pgx.BeginTxFunc(ctx, t.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		row, err := t.lock(ctx, tx, q, who, code)
		if err != nil {
			return err
		}
		if row == nil {
			return apierr.With(apierr.Conflict, MsgTelegramNotConnected)
		}
		before = row
		if err := q.DeleteTelegramBot(ctx); err != nil {
			return fmt.Errorf("remove the bot: %w", err)
		}
		return audit(ctx, q, t.service.now(), botEntry(who, ActionTelegramDisconnected, row.BotId, row.Username, nil))
	})
	if err != nil {
		return TelegramState{}, err
	}
	state, err := t.State(ctx)
	t.silence(ctx, before)
	return state, err
}

// TelegramWebhook is how Telegram sees the webhook. Ours is false when the
// bot's updates go somewhere else: the same bot was connected to another
// server since. TokenValid is false when the token no longer works.
type TelegramWebhook struct {
	TokenValid bool
	Ours       bool
	Pending    int
	ErrorAt    *time.Time
	ErrorText  *string
}

// Webhook asks Telegram how the bot's webhook is doing; the answer decides
// at once whether the app is offered signing in through the bot.
func (t *Telegram) Webhook(ctx context.Context, who Identity) (TelegramWebhook, error) {
	if err := take(ctx, t.limiter, TelegramChecksPerAdmin.For(who.AdminID)); err != nil {
		return TelegramWebhook{}, err
	}
	q := store.New(t.service.pool)
	bot, err := q.TelegramBot(ctx)
	if errors.Is(err, pgx.ErrNoRows) {
		return TelegramWebhook{}, apierr.With(apierr.Conflict, MsgTelegramNotConnected)
	}
	if err != nil {
		return TelegramWebhook{}, fmt.Errorf("read the bot: %w", err)
	}
	status, err := telegram.AskWebhook(ctx, q, t.api, t.tokens, bot, t.webhook)
	if errors.Is(err, telegram.ErrUnavailable) {
		return TelegramWebhook{}, t.unavailable(ctx, err)
	}
	if err != nil {
		return TelegramWebhook{}, err
	}
	info := status.Info
	out := TelegramWebhook{TokenValid: status.TokenValid, Ours: status.Ours, Pending: info.Pending, ErrorAt: info.ErrorAt}
	if info.ErrorAt != nil && info.ErrorText != "" {
		out.ErrorText = &info.ErrorText
	}
	return out, nil
}

// TestLink makes a link that opens the bot and makes the chat it is opened
// in the test chat; it works once, for ten minutes, and ends the one before.
func (t *Telegram) TestLink(ctx context.Context, who Identity) (string, error) {
	if err := take(ctx, t.limiter, TelegramPerAdmin.For(who.AdminID)); err != nil {
		return "", err
	}
	code, hash := telegram.NewSecret()
	var link string
	err := pgx.BeginTxFunc(ctx, t.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		row, err := q.TelegramBot(ctx)
		if errors.Is(err, pgx.ErrNoRows) {
			return apierr.With(apierr.Conflict, MsgTelegramNotConnected)
		}
		if err != nil {
			return fmt.Errorf("read the bot: %w", err)
		}
		// The entry first: it holds the admin's row, which connecting takes
		// before the bot's. The other way round the two could deadlock.
		if err := audit(ctx, q, t.service.now(), botEntry(who, ActionTelegramTestLink, row.BotId, row.Username, nil)); err != nil {
			return err
		}
		n, err := q.StartTelegramTest(ctx, store.StartTelegramTestParams{CodeHash: hash, BotID: row.BotId})
		if err != nil {
			return fmt.Errorf("store the test link: %w", err)
		}
		if n == 0 {
			return apierr.With(apierr.Conflict, MsgTelegramNotConnected) // disconnected or replaced just now
		}
		link = telegram.TestLink(row.Username, code)
		return nil
	})
	return link, err
}

// TestMessage sends a test message to the test chat.
func (t *Telegram) TestMessage(ctx context.Context, who Identity) error {
	if err := take(ctx, t.limiter, TelegramPerAdmin.For(who.AdminID)); err != nil {
		return err
	}
	row, token, err := t.connected(ctx)
	if errors.Is(err, telegram.ErrSealed) {
		return apierr.With(apierr.Conflict, MsgTelegramReconnect)
	}
	if err != nil {
		return err
	}
	if row.TestChatId == nil {
		return apierr.With(apierr.Conflict, MsgTelegramNoTestChat)
	}
	q := store.New(t.service.pool)
	switch err := t.api.Send(ctx, token, *row.TestChatId, telegram.TextTest.In(i18n.FromContext(ctx))); {
	case errors.Is(err, telegram.ErrToken):
		return apierr.With(apierr.Conflict, MsgTelegramReconnect)
	case errors.Is(err, telegram.ErrChat):
		if _, err := q.ClearTelegramTestChat(ctx, store.ClearTelegramTestChatParams{BotID: row.BotId, ChatID: row.TestChatId}); err != nil {
			return fmt.Errorf("clear the test chat: %w", err)
		}
		return apierr.With(apierr.Conflict, MsgTelegramChatGone)
	case err != nil:
		return t.unavailable(ctx, err)
	}
	return audit(ctx, q, t.service.now(), botEntry(who, ActionTelegramTestSent, row.BotId, row.Username, nil))
}

// lock serializes the changes of the bot, uses the Super Admin's code and
// reads the bot that is there (nil: none).
func (t *Telegram) lock(ctx context.Context, tx pgx.Tx, q *store.Queries, who Identity, code string) (*store.TelegramBot, error) {
	if err := q.LockTelegramChange(ctx); err != nil {
		return nil, fmt.Errorf("lock the bot's changes: %w", err)
	}
	ok, err := t.codes.UseCodeTx(ctx, tx, who.AdminID, code)
	if err != nil {
		return nil, err
	}
	if !ok {
		return nil, apierr.Validation(MsgWrongCode, apierr.Detail{Path: "code", Message: MsgWrongCode})
	}
	row, err := q.TelegramBot(ctx)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("read the bot: %w", err)
	}
	return &row, nil
}

// connected reads the connected bot and opens its token.
func (t *Telegram) connected(ctx context.Context) (store.TelegramBot, telegram.Token, error) {
	q := store.New(t.service.pool)
	row, err := q.TelegramBot(ctx)
	if errors.Is(err, pgx.ErrNoRows) {
		return row, "", apierr.With(apierr.Conflict, MsgTelegramNotConnected)
	}
	if err != nil {
		return row, "", fmt.Errorf("read the bot: %w", err)
	}
	token, err := t.tokens.Open(ctx, q, row)
	return row, token, err
}

// silenceTime is how long silence may take, whatever became of the request
// that disconnected the bot.
const silenceTime = 20 * time.Second

// silence stops the updates of a bot that is no longer connected, unless
// they go to another server (the bot was connected there since) or the bot
// was connected here again meanwhile. What fails is logged: the bot's
// updates are refused here in any case.
func (t *Telegram) silence(ctx context.Context, bot *store.TelegramBot) {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), silenceTime)
	defer cancel()
	err := pgx.BeginTxFunc(ctx, t.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if err := q.LockTelegramChange(ctx); err != nil {
			return fmt.Errorf("lock the bot's changes: %w", err)
		}
		switch now, err := q.TelegramBot(ctx); {
		case err == nil && now.BotId == bot.BotId:
			return nil
		case err != nil && !errors.Is(err, pgx.ErrNoRows):
			return fmt.Errorf("read the bot: %w", err)
		}
		token, err := t.tokens.Open(ctx, q, *bot)
		if err != nil {
			return err
		}
		info, err := t.api.Webhook(ctx, token)
		if err != nil {
			return err
		}
		if info.URL != t.webhook || t.webhook == "" {
			t.log.InfoContext(ctx, "telegram: the bot that was disconnected here has its webhook elsewhere, which is left as it is", "bot", bot.Username)
			return nil
		}
		return t.api.DeleteWebhook(ctx, token)
	})
	if err != nil {
		t.log.WarnContext(ctx, "telegram: the webhook of the bot that was disconnected could not be removed", "bot", bot.Username, "err", err.Error())
	}
}

// unavailable is the refusal when Telegram did not do what was asked; why
// is in the log.
func (t *Telegram) unavailable(ctx context.Context, err error) error {
	t.log.WarnContext(ctx, "telegram: a call from the admin panel failed", "err", err.Error())
	return apierr.New(apierr.TelegramUnavailable)
}

func wrongToken() error {
	return apierr.Validation(MsgTelegramToken, apierr.Detail{Path: "token", Message: MsgTelegramToken})
}

// botEntry is an audit entry about the bot; the token is never in one.
func botEntry(who Identity, action string, botID int64, username string, details map[string]any) Entry {
	return Entry{
		AdminID: who.AdminID, AdminEmail: who.Email, Action: action,
		TargetType: "telegram_bot", TargetID: strconv.FormatInt(botID, 10), TargetLabel: "@" + username, Details: details, IP: who.IP,
	}
}

// clipped is s cut to at most n characters.
func clipped(s string, n int) string {
	if r := []rune(s); len(r) > n {
		return string(r[:n])
	}
	return s
}
