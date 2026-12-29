package accounts

import (
	"context"
	"fmt"

	"lookly/internal/store"
)

// unlinkProfileTelegram ends what a signed-in session could have left as a
// way back into the account: its attempt to link a Telegram account, and a
// linked one that does not stand on the number's proof. For whatever ends
// the account's sessions for safety. The caller holds the user's row.
func unlinkProfileTelegram(ctx context.Context, q *store.Queries, userID string) error {
	if err := q.DeleteTelegramLinkOfUser(ctx, userID); err != nil {
		return fmt.Errorf("end the user's attempt to link a Telegram account: %w", err)
	}
	if err := q.UnlinkTelegramNotByNumber(ctx, userID); err != nil {
		return fmt.Errorf("remove the Telegram account linked in the profile: %w", err)
	}
	return nil
}
