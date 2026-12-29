package telegram

import (
	"context"
	"errors"
	"fmt"

	"github.com/jackc/pgx/v5"

	"lookly/internal/i18n"
	"lookly/internal/store"
)

// The bot's side of linking a Telegram account in the profile
// (docs/plan/TG-telegram-bot.md, "TG3 design"): the link opens the user's
// attempt, and the bot sends the code the app then asks for, in the session
// that began (internal/accounts). The link says nothing of whose it is, and
// neither does the bot.

// linkPrefix begins the start parameter of a link from the profile.
const linkPrefix = "ln_"

// NewLinkID is the random name of an attempt to link, as it is in the link.
func NewLinkID() string {
	id, _ := NewSecret()
	return linkPrefix + id
}

// StepLink is the message with the code of an attempt to link.
const StepLink Step = "link"

// LinkCode is the six digits of the attempt to link whose row is id, never
// those of a sign-in.
func (k SignInKey) LinkCode(id string) string { return k.Code("link:" + id) }

var profileLinkOver = answered{text: textProfileLinkOver, keyboard: noKeyboard}

// openLink opens an attempt to link: the first Telegram account to do so has
// it, and gets its code.
func (w *Webhook) openLink(ctx context.Context, tx pgx.Tx, s *signInMessage) (answered, error) {
	q := store.New(tx)
	row, err := q.LockTelegramLinkToOpen(ctx, HashSecret(s.link))
	if errors.Is(err, pgx.ErrNoRows) {
		return profileLinkOver, nil
	} else if err != nil {
		return answered{}, fmt.Errorf("lock the attempt to link: %w", err)
	}
	switch {
	case row.Expired || (row.TelegramId != nil && *row.TelegramId != s.from):
		return profileLinkOver, nil // whose it is, or was, is not said
	case row.TelegramId != nil:
		return answered{text: textLinkCodeSent, lang: i18n.Lang(row.Language), keyboard: noKeyboard}, nil
	case s.limited:
		return answered{text: textTooManyLinkCodes, lang: i18n.Lang(row.Language), keyboard: noKeyboard}, nil
	}
	if err := q.OpenTelegramLink(ctx, store.OpenTelegramLinkParams{ID: row.ID, TelegramID: s.from, TtlSeconds: CodeTTL.Seconds()}); err != nil {
		return answered{}, fmt.Errorf("open the attempt to link: %w", err)
	}
	if err := w.queue.TelegramSignInTx(ctx, tx, row.ID, StepLink); err != nil {
		return answered{}, fmt.Errorf("queue the code: %w", err)
	}
	s.coded = true
	return answered{}, nil
}
