package admin

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/ai"
	"lookly/internal/apierr"
	"lookly/internal/quota"
	"lookly/internal/store"
)

// UsersPageSize is how many users a page of the list holds.
const UsersPageSize = 25

// MsgUserNotFound: the card of a user who is not there (deleted meanwhile,
// or a wrong link).
const MsgUserNotFound = "Foydalanuvchi topilmadi"

// ActionUserCardOpened: an admin opened a user's card (story 10).
const ActionUserCardOpened = "user.card_opened"

// tashkent is Uzbekistan's time: UTC+5, no daylight saving. The sign-up
// periods count its calendar days, as the AI quotas do.
var tashkent = time.FixedZone("Asia/Tashkent", 5*60*60)

// UserFilter is the list's search and filters, already checked: Search is
// lower case and at least 3 characters (or empty), Status is "all",
// "active" or "blocked", JoinedDays is 0 (any time), 7, 30 or 90, Page
// starts at 1.
type UserFilter struct {
	Search     string
	Status     string
	JoinedDays int
	Page       int
}

// UserRow is one line of the list.
type UserRow struct {
	ID           string
	Email        string
	Name         *string
	CreatedAt    time.Time
	LastActiveAt *time.Time
	Items        int
	SavedOutfits int
	Blocked      bool
}

// UserPage is a page of the list and how many users match in all.
type UserPage struct {
	Users []UserRow
	Page  int
	Total int
}

// AIUse is a user's calls of one AI feature: today, its daily limit and the
// last 30 days.
type AIUse struct {
	Feature    ai.Feature
	Today      int
	DailyLimit int
	Last30Days int
}

// Block is why and when a user was blocked. By is empty when the admin who
// blocked was removed.
type Block struct {
	At     time.Time
	By     string
	Reason string
	Note   *string
}

// UserCard is what an admin may see of one user (story 10): counts and
// dates, never pictures, clothes, messages, the colour profile's result,
// birth date or session details beyond the kind of client last used.
type UserCard struct {
	ID            string
	Email         string
	Name          *string
	CreatedAt     time.Time
	LastActiveAt  *time.Time
	LastClient    string // "mobile", "web" or "" when no session is left
	Items         int
	SavedOutfits  int
	Conversations int
	ColorProfile  bool
	AIUse         []AIUse
	Block         *Block
}

// aiFeatures are the AI features with a daily limit, in the card's order.
var aiFeatures = []ai.Feature{ai.StylistChat, ai.ClothingAnalysis, ai.OutfitExplanation, ai.ColorAnalysis}

// joinedSince is the start, in UTC, of a sign-up period of days Tashkent
// days ending today; nil for any time.
func joinedSince(now time.Time, days int) *time.Time {
	if days <= 0 {
		return nil
	}
	local := now.In(tashkent)
	start := time.Date(local.Year(), local.Month(), local.Day()-(days-1), 0, 0, 0, 0, tashkent).UTC()
	return &start
}

// ListUsers is a page of users, newest first, and how many match.
func (s *Service) ListUsers(ctx context.Context, f UserFilter) (UserPage, error) {
	var search *string
	if f.Search != "" {
		search = &f.Search
	}
	var blocked *bool
	switch f.Status {
	case "active", "blocked":
		b := f.Status == "blocked"
		blocked = &b
	}
	since := joinedSince(s.now(), f.JoinedDays)
	page := max(f.Page, 1)
	q := store.New(s.pool)
	total, err := q.CountAdminUsers(ctx, store.CountAdminUsersParams{Search: search, Blocked: blocked, JoinedSince: since})
	if err != nil {
		return UserPage{}, fmt.Errorf("count users: %w", err)
	}
	out := UserPage{Users: []UserRow{}, Page: page, Total: int(total)}
	if (page-1)*UsersPageSize >= int(total) {
		return out, nil
	}
	rows, err := q.ListAdminUsers(ctx, store.ListAdminUsersParams{
		Search: search, Blocked: blocked, JoinedSince: since,
		PageSize: UsersPageSize, PageOffset: int32((page - 1) * UsersPageSize),
	})
	if err != nil {
		return UserPage{}, fmt.Errorf("list users: %w", err)
	}
	for _, r := range rows {
		out.Users = append(out.Users, UserRow{
			ID: r.ID, Email: r.Email, Name: r.Name, CreatedAt: r.CreatedAt, LastActiveAt: lastActive(r.LastUsedAt, r.LastSessionAt),
			Items: int(r.Items), SavedOutfits: int(r.SavedOutfits), Blocked: r.Blocked,
		})
	}
	return out, nil
}

// UserCard is a user's card, and the audit entry that the admin opened it,
// written in the same transaction: a card is never shown unrecorded.
func (s *Service) UserCard(ctx context.Context, who Identity, userID string) (UserCard, error) {
	var card UserCard
	err := pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		row, err := q.AdminUserCard(ctx, userID)
		if errors.Is(err, pgx.ErrNoRows) {
			return apierr.With(apierr.NotFound, MsgUserNotFound)
		}
		if err != nil {
			return fmt.Errorf("read the user's card: %w", err)
		}
		use, err := q.AdminUserAIUse(ctx, userID)
		if err != nil {
			return fmt.Errorf("read the user's AI use: %w", err)
		}
		card = UserCard{
			ID: row.ID, Email: row.Email, Name: row.Name, CreatedAt: row.CreatedAt, LastActiveAt: lastActive(row.LastUsedAt, row.LastSessionAt),
			Items: int(row.Items), SavedOutfits: int(row.SavedOutfits), Conversations: int(row.Conversations),
			ColorProfile: row.ColorProfile, AIUse: aiUse(use),
		}
		if row.LastClient != nil {
			card.LastClient = *row.LastClient
		}
		if row.BlockedAt != nil && row.BlockedReason != nil {
			b := &Block{At: *row.BlockedAt, Reason: *row.BlockedReason, Note: row.BlockedNote}
			if row.BlockedBy != nil {
				b.By = *row.BlockedBy
			}
			card.Block = b
		}
		return audit(ctx, q, s.now(), Entry{
			AdminID: who.AdminID, AdminEmail: who.Email, Action: ActionUserCardOpened,
			TargetType: "user", TargetID: row.ID, TargetLabel: row.Email, IP: who.IP,
		})
	})
	return card, err
}

// lastActive is the last session's refresh, else its start; nil when the
// user has no session left.
func lastActive(refreshed, started *time.Time) *time.Time {
	if refreshed != nil {
		return refreshed
	}
	return started
}

// aiUse is one entry per limited feature, in the card's order, with zeros
// for a feature the user never called.
func aiUse(rows []store.AdminUserAIUseRow) []AIUse {
	counted := map[string]store.AdminUserAIUseRow{}
	for _, r := range rows {
		counted[r.Feature] = r
	}
	out := make([]AIUse, 0, len(aiFeatures))
	for _, f := range aiFeatures {
		limit, _ := quota.Limit(f)
		r := counted[string(f)]
		out = append(out, AIUse{Feature: f, Today: int(r.Today), DailyLimit: limit, Last30Days: int(r.Last30Days)})
	}
	return out
}
