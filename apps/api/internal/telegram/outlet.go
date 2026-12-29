package telegram

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/store"
)

// Outlet sends the bot's notifications (internal/notices).
type Outlet struct {
	messenger *Messenger
	bot       store.TelegramBot
	token     Token
}

// Outlet is the bot's way to its users now; nil while no bot is connected,
// it does not work, or Telegram asked to wait.
func (s *Messenger) Outlet(ctx context.Context) (*Outlet, error) {
	q := store.New(s.pool)
	if may, err := q.TelegramMayBeSent(ctx); errors.Is(err, pgx.ErrNoRows) || (err == nil && !may) {
		return nil, nil
	} else if err != nil {
		return nil, fmt.Errorf("read whether the bot may send: %w", err)
	}
	bot, err := q.TelegramBot(ctx)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	} else if err != nil {
		return nil, fmt.Errorf("read the bot: %w", err)
	}
	token, err := s.tokens.Open(ctx, q, bot)
	if errors.Is(err, ErrSealed) {
		return nil, errors.Join(err, record(ctx, q, bot, false))
	} else if err != nil {
		return nil, err
	}
	return &Outlet{messenger: s, bot: bot, token: token}, nil
}

// Send sends a plain text to a chat. Telegram's wish to wait is kept for the
// runs to come, and a token it does not know turns off what the bot offers.
func (o *Outlet) Send(ctx context.Context, chatID int64, text string) error {
	err := o.messenger.client.Send(ctx, o.token, chatID, text)
	q := store.New(o.messenger.pool)
	if later := (*LaterError)(nil); errors.As(err, &later) {
		if herr := q.HoldTelegramNotices(ctx, store.HoldTelegramNoticesParams{BotID: o.bot.BotId, Seconds: later.After.Seconds()}); herr != nil {
			o.messenger.log.WarnContext(ctx, "telegram: how long to wait could not be kept", "for", later.After.Round(time.Second).String())
		}
	}
	if errors.Is(err, ErrToken) {
		if rerr := record(ctx, q, o.bot, false); rerr != nil {
			o.messenger.log.WarnContext(ctx, "telegram: that the token is not valid could not be kept")
		}
	}
	return err
}
