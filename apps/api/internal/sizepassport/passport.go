// Package sizepassport keeps the people whose sizes a user stores and their
// body measurements (docs/plan/BA1.md). Sizes are worked out on read by
// package sizes.
package sizepassport

import (
	"context"
	"errors"
	"fmt"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/platform"
	"lookly/internal/sizes"
	"lookly/internal/store"
)

// MaxPeople is the most people one passport holds: the user and seven
// others (docs/plan/BA1.md, "Decisions").
const MaxPeople = 8

// Self is the relation of the user themself; a passport has at most one.
const Self = "self"

var (
	// ErrFull: the passport already holds MaxPeople people.
	ErrFull = errors.New("size passport: full")
	// ErrSelfTaken: the passport already has its "self".
	ErrSelfTaken = errors.New("size passport: self already present")
	// ErrNotFound: no such person in the user's passport.
	ErrNotFound = errors.New("size passport: person not found")
)

// Person is one person of a passport with the sizes their measurements give.
type Person struct {
	ID       string
	Name     string
	Relation string
	Body     sizes.Body
	sizes.Measurements
	Sizes sizes.Sizes
}

// New is a person to add. The request rules have judged every value.
type New struct {
	Name     string
	Relation string
	Body     sizes.Body
	sizes.Measurements
}

// Field is a member of a change: Set when the request named it; a nil Value
// clears a measurement.
type Field[T any] struct {
	Set   bool
	Value *T
}

// Change is a partial change of a person.
type Change struct {
	Name, Relation                                          Field[string]
	Body                                                    Field[sizes.Body]
	HeightCm, ChestCm, WaistCm, HipsCm, InsideLegCm, FootMm Field[int]
}

// Service reads and changes passports.
type Service struct{ pool *pgxpool.Pool }

// NewService returns the passport service on the pool.
func NewService(pool *pgxpool.Pool) *Service { return &Service{pool: pool} }

// List returns the user's people: self first, then oldest first.
func (s *Service) List(ctx context.Context, userID string) ([]Person, error) {
	rows, err := store.New(s.pool).SizePeopleOfUser(ctx, store.SizePeopleOfUserParams{UserID: userID, MaxPeople: MaxPeople})
	if err != nil {
		return nil, fmt.Errorf("list size passport of %s: %w", userID, err)
	}
	people := make([]Person, 0, len(rows))
	for _, row := range rows {
		people = append(people, person(row))
	}
	return people, nil
}

// Add puts a person in the user's passport. ErrFull and ErrSelfTaken refuse
// it. The user's row is locked while the passport is counted, so two adds
// at once cannot pass the limit together.
func (s *Service) Add(ctx context.Context, userID string, n New) (Person, error) {
	var added Person
	err := pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		state, err := lockPassport(ctx, q, userID)
		if err != nil {
			return err
		}
		switch {
		case state.People >= MaxPeople:
			return ErrFull
		case n.Relation == Self && state.HasSelf:
			return ErrSelfTaken
		}
		row, err := q.InsertSizePerson(ctx, store.InsertSizePersonParams{
			ID: platform.NewID(), UserID: userID, Name: n.Name, Relation: n.Relation, Body: string(n.Body),
			HeightCm: db(n.HeightCm), ChestCm: db(n.ChestCm), WaistCm: db(n.WaistCm), HipsCm: db(n.HipsCm),
			InsideLegCm: db(n.InsideLegCm), FootMm: db(n.FootMm),
		})
		if err != nil {
			return fmt.Errorf("add size person for %s: %w", userID, err)
		}
		added = person(row)
		return nil
	})
	return added, err
}

// Update applies the change to the user's person. ErrNotFound when the
// person is not the user's; ErrSelfTaken when it would be a second self.
func (s *Service) Update(ctx context.Context, userID, id string, c Change) (Person, error) {
	var changed Person
	err := pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		// The user's row first, as Add locks it, then the person.
		state, err := lockPassport(ctx, q, userID)
		if err != nil {
			return err
		}
		row, err := q.LockSizePerson(ctx, store.LockSizePersonParams{ID: id, UserID: userID})
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return fmt.Errorf("lock size person %s: %w", id, err)
		}
		if c.Relation.Set && *c.Relation.Value == Self && row.Relation != Self && state.HasSelf {
			return ErrSelfTaken
		}
		p := store.UpdateSizePersonParams{
			ID: id, UserID: userID, Name: row.Name, Relation: row.Relation, Body: row.Body,
			HeightCm: row.HeightCm, ChestCm: row.ChestCm, WaistCm: row.WaistCm, HipsCm: row.HipsCm,
			InsideLegCm: row.InsideLegCm, FootMm: row.FootMm,
		}
		if c.Name.Set {
			p.Name = *c.Name.Value
		}
		if c.Relation.Set {
			p.Relation = *c.Relation.Value
		}
		if c.Body.Set {
			p.Body = string(*c.Body.Value)
		}
		for _, m := range []struct {
			field Field[int]
			to    **int32
		}{
			{c.HeightCm, &p.HeightCm}, {c.ChestCm, &p.ChestCm}, {c.WaistCm, &p.WaistCm},
			{c.HipsCm, &p.HipsCm}, {c.InsideLegCm, &p.InsideLegCm}, {c.FootMm, &p.FootMm},
		} {
			if m.field.Set {
				*m.to = db(m.field.Value)
			}
		}
		updated, err := q.UpdateSizePerson(ctx, p)
		if err != nil {
			return fmt.Errorf("update size person %s: %w", id, err)
		}
		changed = person(updated)
		return nil
	})
	return changed, err
}

// Delete removes the user's person. ErrNotFound when it is not the user's.
func (s *Service) Delete(ctx context.Context, userID, id string) error {
	n, err := store.New(s.pool).DeleteSizePerson(ctx, store.DeleteSizePersonParams{ID: id, UserID: userID})
	if err != nil {
		return fmt.Errorf("delete size person %s: %w", id, err)
	}
	if n == 0 {
		return ErrNotFound
	}
	return nil
}

// lockPassport locks the user's row, so that changes of one passport run
// one at a time, and then reads the passport's state. The state is read in
// a statement after the lock: a statement that waited for the lock still
// sees only what was committed when it began.
func lockPassport(ctx context.Context, q *store.Queries, userID string) (store.SizePassportStateRow, error) {
	if _, err := q.LockUser(ctx, userID); err != nil {
		return store.SizePassportStateRow{}, fmt.Errorf("lock user %s for the size passport: %w", userID, err)
	}
	state, err := q.SizePassportState(ctx, userID)
	if err != nil {
		return store.SizePassportStateRow{}, fmt.Errorf("read size passport of %s: %w", userID, err)
	}
	return state, nil
}

func person(row store.SizePerson) Person {
	m := sizes.Measurements{
		HeightCm: value(row.HeightCm), ChestCm: value(row.ChestCm), WaistCm: value(row.WaistCm),
		HipsCm: value(row.HipsCm), InsideLegCm: value(row.InsideLegCm), FootMm: value(row.FootMm),
	}
	body := sizes.Body(row.Body)
	return Person{ID: row.ID, Name: row.Name, Relation: row.Relation, Body: body, Measurements: m, Sizes: sizes.Of(body, m)}
}

// The measurements are small (the table's CHECKs bound them), so the
// conversions cannot overflow.
func db(v *int) *int32 {
	if v == nil {
		return nil
	}
	n := int32(*v)
	return &n
}

func value(v *int32) *int {
	if v == nil {
		return nil
	}
	n := int(*v)
	return &n
}
