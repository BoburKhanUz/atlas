package accounts

import (
	"context"
	"fmt"

	"github.com/jackc/pgx/v5"

	"lookly/internal/store"
)

// unlinkProfileTelegram ends what a signed-in session could have left as a
// way back into the account: its attempt to link a Telegram account, and a
// linked one that does not stand on the number's proof. For whatever ends
// the account's sessions for safety. The caller holds the user's row. The
// owner is told by mail too.
func (s *Service) unlinkProfileTelegram(ctx context.Context, tx pgx.Tx, userID string) error {
	q := store.New(tx)
	if err := q.DeleteTelegramLinkOfUser(ctx, userID); err != nil {
		return fmt.Errorf("end the user's attempt to link a Telegram account: %w", err)
	}
	gone, err := q.UnlinkTelegramNotByNumber(ctx, userID)
	if err := tellUnlinked(ctx, q)(gone, err); err != nil || len(gone) == 0 {
		return err
	}
	return s.tellByMail(ctx, tx, userID, accountChange{Kind: mailTelegramUnlinked})
}

// tellUnlinked takes what one of the queries that unlink a Telegram account
// did, and leaves its last messages: the sign-ins it was not told of yet, and
// that it is linked no more. Whoever got into the account could else silence
// it by unlinking it. One that blocked the bot is told nothing.
func tellUnlinked(ctx context.Context, q *store.Queries) func(gone []store.TelegramAccount, err error) error {
	return func(gone []store.TelegramAccount, err error) error {
		if err != nil {
			return fmt.Errorf("remove the Telegram account: %w", err)
		}
		for _, t := range gone {
			if t.BlockedAt != nil {
				continue
			}
			if err := keepSignIns(ctx, q, t); err != nil {
				return err
			}
			if err := q.AddUnlinkedNotice(ctx, store.AddUnlinkedNoticeParams{UserID: t.UserId, LinkedAt: t.LinkedAt, TelegramID: t.TelegramId}); err != nil {
				return fmt.Errorf("tell the Telegram account that it is unlinked: %w", err)
			}
		}
		return nil
	}
}

// keepSignIns has the Telegram account told of the sign-ins it was not told
// of yet, if it is told of them now.
func keepSignIns(ctx context.Context, q *store.Queries, t store.TelegramAccount) error {
	if !t.NewSignIn || t.BlockedAt != nil {
		return nil
	}
	if err := q.KeepSignInNotices(ctx, store.KeepSignInNoticesParams{TelegramID: t.TelegramId, UserID: t.UserId, LinkedAt: t.LinkedAt}); err != nil {
		return fmt.Errorf("keep the news of the sign-ins: %w", err)
	}
	return nil
}
