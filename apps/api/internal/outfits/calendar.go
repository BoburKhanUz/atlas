package outfits

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/platform"
	"lookly/internal/store"
)

// The outfit calendar's windows (docs/plan/G3.md; owner decisions of
// 2026-12-10), counted from the Tashkent date.
const (
	// PlanAhead: an outfit is planned from today to this many days ahead.
	PlanAhead = 60
	// WornBack: an outfit is marked worn from this many days back to today.
	WornBack = 30
	// CalendarSpan: the most days one calendar read covers.
	CalendarSpan = 62
)

// DayRefusal says why a day cannot take the change asked for.
type DayRefusal string

const (
	// PlanOutsideWindow: a plan for a day after today + PlanAhead.
	PlanOutsideWindow DayRefusal = "plan_outside_window"
	// PlanInThePast: a plan (not worn) for a day before today.
	PlanInThePast DayRefusal = "plan_in_the_past"
	// WornOutsideWindow: worn on a day after today or before today − WornBack.
	WornOutsideWindow DayRefusal = "worn_outside_window"
	// NotSaved: the outfit is the user's but not a saved one, and not
	// already on that day.
	NotSaved DayRefusal = "not_saved"
)

func (r DayRefusal) Error() string { return "outfits: calendar: " + string(r) }

// Day is a calendar day with its outfit.
type Day struct {
	// Date is the day at midnight UTC.
	Date   time.Time
	Worn   bool
	Outfit Stored
}

// Today is the Tashkent date of now, at midnight UTC.
func Today(now time.Time) time.Time {
	return platform.TashkentWall(now).Truncate(24 * time.Hour)
}

// judgeDay refuses a change to date that its window does not allow.
func judgeDay(date, today time.Time, worn bool) error {
	switch {
	case worn && (date.After(today) || date.Before(today.AddDate(0, 0, -WornBack))):
		return WornOutsideWindow
	case !worn && date.Before(today):
		return PlanInThePast
	case !worn && date.After(today.AddDate(0, 0, PlanAhead)):
		return PlanOutsideWindow
	}
	return nil
}

// Calendar is the user's days from first to last (both midnight UTC) that
// have an outfit, oldest first. The caller keeps the span within
// CalendarSpan.
func (s *Service) Calendar(ctx context.Context, userID string, first, last time.Time) ([]Day, error) {
	var days []Day
	err := pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}, func(tx pgx.Tx) error {
		q := store.New(tx)
		rows, err := q.CalendarDaysOfUser(ctx, store.CalendarDaysOfUserParams{UserID: userID, First: first, Last: last})
		if err != nil {
			return err
		}
		days, err = daysWithOutfits(ctx, q, userID, rows)
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("outfits: calendar: %w", err)
	}
	return days, nil
}

// daysWithOutfits joins the days to their outfits, with their items.
func daysWithOutfits(ctx context.Context, q *store.Queries, userID string, rows []store.CalendarDaysOfUserRow) ([]Day, error) {
	days := make([]Day, 0, len(rows))
	if len(rows) == 0 {
		return days, nil
	}
	ids := make([]string, 0, len(rows))
	for _, row := range rows {
		ids = append(ids, row.OutfitId)
	}
	outfitRows, err := q.OutfitsOfUserByID(ctx, store.OutfitsOfUserByIDParams{UserID: userID, Ids: ids})
	if err != nil {
		return nil, fmt.Errorf("the outfits: %w", err)
	}
	stored, err := withGarments(ctx, q, userID, outfitRows)
	if err != nil {
		return nil, err
	}
	byID := make(map[string]Stored, len(stored))
	for _, o := range stored {
		byID[o.ID] = o
	}
	for _, row := range rows {
		outfit, found := byID[row.OutfitId]
		if !found { // the row's foreign key and user make this impossible
			return nil, fmt.Errorf("day %s: outfit %s is not the user's", row.Day.Format(time.DateOnly), row.OutfitId)
		}
		days = append(days, Day{Date: row.Day, Worn: row.Worn, Outfit: outfit})
	}
	return days, nil
}

// SetDay puts a saved outfit of the user's on date (midnight UTC), worn or
// planned, replacing the day's outfit. An outfit taken out of the saved
// ones may still be marked worn or not on a day it is already on (owner
// decision, 2026-12-11). It returns ErrNotFound when the outfit is not the
// user's, and a DayRefusal when the day's window or the outfit does not
// allow it.
func (s *Service) SetDay(ctx context.Context, userID string, date time.Time, outfitID string, worn bool, now time.Time) (Day, error) {
	if err := judgeDay(date, Today(now), worn); err != nil {
		return Day{}, err
	}
	var day Day
	err := pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		// Locked so that a delete of the outfit waits for the day (or the
		// day sees it gone), never breaking the day's foreign key.
		outfit, err := q.LockOutfitOfUser(ctx, store.LockOutfitOfUserParams{ID: outfitID, UserId: userID})
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		if !outfit.IsSaved {
			onDay, err := q.LockCalendarDayOutfit(ctx, store.LockCalendarDayOutfitParams{UserID: userID, Day: date})
			if errors.Is(err, pgx.ErrNoRows) || err == nil && onDay != outfitID {
				return NotSaved
			}
			if err != nil {
				return err
			}
		}
		if err := q.SetCalendarDay(ctx, store.SetCalendarDayParams{UserID: userID, Day: date, OutfitID: outfitID, Worn: worn}); err != nil {
			return err
		}
		days, err := daysWithOutfits(ctx, q, userID, []store.CalendarDaysOfUserRow{{Day: date, OutfitId: outfitID, Worn: worn}})
		if err != nil {
			return err
		}
		day = days[0]
		return nil
	})
	if err != nil {
		return Day{}, fmt.Errorf("outfits: calendar %s: %w", date.Format(time.DateOnly), err)
	}
	return day, nil
}

// ClearDay takes the outfit off the user's day (midnight UTC); a day
// without one stays so.
func (s *Service) ClearDay(ctx context.Context, userID string, date time.Time) error {
	if err := store.New(s.pool).DeleteCalendarDay(ctx, store.DeleteCalendarDayParams{UserID: userID, Day: date}); err != nil {
		return fmt.Errorf("outfits: clear calendar %s: %w", date.Format(time.DateOnly), err)
	}
	return nil
}
