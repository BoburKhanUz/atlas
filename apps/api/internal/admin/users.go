package admin

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/ai"
	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/quota"
	"lookly/internal/store"
)

// UsersPageSize is how many users a page of the list holds.
const UsersPageSize = 25

// MsgUserNotFound: the card of a user who is not there (deleted meanwhile,
// or a wrong link).
var MsgUserNotFound = i18n.T("Foydalanuvchi topilmadi", "User not found", "Пользователь не найден")

// ActionUserCardOpened: an admin opened a user's card (story 10).
const ActionUserCardOpened = "user.card_opened"

// UserFilter is the list's search and filters, already checked: Search is
// at least 3 characters (or empty; matched in any case), Status is "all",
// "active" or "blocked", JoinedDays is 0 (any time), 7, 30 or 90 Tashkent
// days with today included, Page starts at 1.
type UserFilter struct {
	Search     string
	Status     string
	JoinedDays int
	Page       int
}

// UserRow is one line of the list.
type UserRow struct {
	ID string
	// Email is nil for an account made by phone sign-in; Phone is nil when
	// no number is linked (B9). One of them is always there.
	Email        *string
	Phone        *string
	Name         *string
	CreatedAt    time.Time
	LastActiveAt *time.Time
	Items        int
	SavedOutfits int
	Blocked      bool
	// Demo: a store reviewers' demo account.
	Demo bool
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
	ID           string
	Email        *string
	Phone        *string
	Name         *string
	CreatedAt    time.Time
	LastActiveAt *time.Time
	LastClient   string // "mobile", "web" or "" when no session is left
	Items        int
	SavedOutfits int
	// CandidatesShown are the candidates the user's outfit generations
	// answered with (the records start with B8.5).
	CandidatesShown int
	Conversations   int
	ColorProfile    bool
	AIUse           []AIUse
	Block           *Block
}

// ListUsers is a page of users, newest first, and how many match, read in
// one snapshot so the total agrees with the page. The sign-up periods are
// counted on the database clock, which stamped the users' "createdAt".
func (s *Service) ListUsers(ctx context.Context, f UserFilter) (UserPage, error) {
	// The search matches part of the e-mail, in lower case, or of the phone
	// number as stored ("+998901234567"; the spaces, dashes and parentheses
	// people type in a number are left out of that comparison).
	var search, phoneSearch *string
	if f.Search != "" {
		lower := strings.ToLower(f.Search)
		search = &lower
		digits := strings.Map(func(r rune) rune {
			if r == ' ' || r == '-' || r == '(' || r == ')' {
				return -1
			}
			return r
		}, f.Search)
		if digits != "" {
			phoneSearch = &digits
		}
	}
	var blocked *bool
	switch f.Status {
	case "active", "blocked":
		b := f.Status == "blocked"
		blocked = &b
	}
	days := int32(f.JoinedDays)
	page := max(f.Page, 1)
	out := UserPage{Users: []UserRow{}, Page: page}
	err := pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}, func(tx pgx.Tx) error {
		q := store.New(tx)
		total, err := q.CountAdminUsers(ctx, store.CountAdminUsersParams{Search: search, PhoneSearch: phoneSearch, Blocked: blocked, JoinedDays: days})
		if err != nil {
			return fmt.Errorf("count users: %w", err)
		}
		out.Total = int(total)
		if (page-1)*UsersPageSize >= out.Total {
			return nil
		}
		rows, err := q.ListAdminUsers(ctx, store.ListAdminUsersParams{
			Search: search, PhoneSearch: phoneSearch, Blocked: blocked, JoinedDays: days,
			PageSize: UsersPageSize, PageOffset: int32((page - 1) * UsersPageSize),
		})
		if err != nil {
			return fmt.Errorf("list users: %w", err)
		}
		for _, r := range rows {
			out.Users = append(out.Users, UserRow{
				ID: r.ID, Email: r.Email, Phone: r.Phone, Name: r.Name, CreatedAt: r.CreatedAt, LastActiveAt: lastActive(r.LastUsedAt, r.LastSessionAt),
				Items: int(r.Items), SavedOutfits: int(r.SavedOutfits), Blocked: r.Blocked, Demo: r.Demo,
			})
		}
		return nil
	})
	if err != nil {
		return UserPage{}, err
	}
	return out, nil
}

// UserCard is a user's card, and the audit entry that the admin opened it,
// written in the same transaction: a card is never shown unrecorded.
func (s *Service) UserCard(ctx context.Context, who Identity, userID string) (UserCard, error) {
	limits, err := s.dailyLimits(ctx, userID)
	if err != nil {
		return UserCard{}, err
	}
	var card UserCard
	err = pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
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
			ID: row.ID, Email: row.Email, Phone: row.Phone, Name: row.Name, CreatedAt: row.CreatedAt, LastActiveAt: lastActive(row.LastUsedAt, row.LastSessionAt),
			Items: int(row.Items), SavedOutfits: int(row.SavedOutfits), CandidatesShown: int(row.CandidatesShown), Conversations: int(row.Conversations),
			ColorProfile: row.ColorProfile, AIUse: aiUse(use, limits),
		}
		if row.LastClient != nil && (*row.LastClient == "mobile" || *row.LastClient == "web") {
			card.LastClient = *row.LastClient // the column has no CHECK: anything else is shown as unknown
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
			TargetType: "user", TargetID: row.ID, TargetLabel: userLabel(row.Email, row.Phone), IP: who.IP,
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

// dailyLimits are the user's daily limits per limited feature: their
// tier's while payments are on (B11), else quota's.
func (s *Service) dailyLimits(ctx context.Context, userID string) (map[ai.Feature]int, error) {
	out := map[ai.Feature]int{}
	for _, f := range quota.Limited() {
		limit, ok := quota.Limit(f)
		if !ok {
			continue // cannot happen: quota's test keeps Limited and the limits together
		}
		if s.tiers != nil {
			tierLimit, tiered, err := s.tiers.DailyLimit(ctx, userID, f)
			if err != nil {
				return nil, fmt.Errorf("read the user's tier: %w", err)
			}
			if tiered {
				limit = tierLimit
			}
		}
		out[f] = limit
	}
	return out, nil
}

// aiUse is one entry per limited feature (quota.Limited, in its order),
// with zeros for a feature the user never called. The days are the
// database clock's, which charged the calls.
func aiUse(rows []store.AdminUserAIUseRow, limits map[ai.Feature]int) []AIUse {
	counted := map[string]store.AdminUserAIUseRow{}
	for _, r := range rows {
		counted[r.Feature] = r
	}
	features := quota.Limited()
	out := make([]AIUse, 0, len(features))
	for _, f := range features {
		limit, ok := limits[f]
		if !ok {
			continue
		}
		r := counted[string(f)]
		out = append(out, AIUse{Feature: f, Today: int(r.Today), DailyLimit: limit, Last30Days: int(r.Last30Days)})
	}
	return out
}
