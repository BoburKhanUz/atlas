package subscriptions

import (
	"context"
	"errors"
	"fmt"

	"github.com/jackc/pgx/v5"

	"lookly/internal/store"
)

// AdminPageSize is how many grants a page of the admin panel's list holds.
const AdminPageSize = 25

// AdminRow is one grant in the admin panel's list.
type AdminRow = store.AdminSubscriptionsRow

// AdminList is a page of the grants, newest change first; source and state
// narrow it when set.
func (s *Service) AdminList(ctx context.Context, source, state *string, page int) ([]AdminRow, int, error) {
	rows, err := s.q.AdminSubscriptions(ctx, store.AdminSubscriptionsParams{
		Source: source, ShownState: state, RowLimit: AdminPageSize, RowOffset: int32((page - 1) * AdminPageSize),
	})
	if err != nil {
		return nil, 0, fmt.Errorf("subscriptions: the admin list: %w", err)
	}
	total, err := s.q.CountAdminSubscriptions(ctx, store.CountAdminSubscriptionsParams{Source: source, ShownState: state})
	if err != nil {
		return nil, 0, fmt.Errorf("subscriptions: count the admin list: %w", err)
	}
	return rows, int(total), nil
}

// Counts are the admin panel's Premium counts.
type Counts = store.AdminPremiumCountsRow

// AdminCounts counts the users Premium holds now, those in a trial, and the
// grants taken back.
func (s *Service) AdminCounts(ctx context.Context) (Counts, error) {
	c, err := s.q.AdminPremiumCounts(ctx)
	if err != nil {
		return Counts{}, fmt.Errorf("subscriptions: the counts: %w", err)
	}
	return c, nil
}

// ErrNoUser: no user has the id.
var ErrNoUser = errors.New("subscriptions: no such user")

// AdminUser is a user's status and latest events for the user card.
func (s *Service) AdminUser(ctx context.Context, userID string) (Status, []Event, error) {
	if _, err := s.q.UserByID(ctx, userID); errors.Is(err, pgx.ErrNoRows) {
		return Status{}, nil, ErrNoUser
	} else if err != nil {
		return Status{}, nil, fmt.Errorf("subscriptions: the user: %w", err)
	}
	st, err := s.StatusOfUser(ctx, userID)
	if err != nil {
		return Status{}, nil, err
	}
	events, err := s.History(ctx, userID, 50)
	if err != nil {
		return Status{}, nil, err
	}
	return st, events, nil
}
