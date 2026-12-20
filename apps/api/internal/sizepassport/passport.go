// Package sizepassport keeps the user's own body measurements, one passport
// per account (docs/plan/BA1.md). Sizes are worked out on read by package
// sizes.
package sizepassport

import (
	"context"
	"errors"
	"fmt"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/sizes"
	"lookly/internal/store"
)

// Passport is the user's body and measurements with the sizes they give.
type Passport struct {
	Body sizes.Body
	sizes.Measurements
	Sizes sizes.Sizes
}

// Fill is a whole passport to save. The request rules have judged every
// value; a nil measurement is unknown.
type Fill struct {
	Body sizes.Body
	sizes.Measurements
}

// Service reads and changes passports.
type Service struct{ pool *pgxpool.Pool }

// NewService returns the passport service on the pool.
func NewService(pool *pgxpool.Pool) *Service { return &Service{pool: pool} }

// Get returns the user's passport, or nil when the user has none.
func (s *Service) Get(ctx context.Context, userID string) (*Passport, error) {
	row, err := store.New(s.pool).SizePassportOfUser(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("read size passport of %s: %w", userID, err)
	}
	p := passport(row)
	return &p, nil
}

// Put replaces the user's passport with f, creating it when there is none.
func (s *Service) Put(ctx context.Context, userID string, f Fill) (Passport, error) {
	row, err := store.New(s.pool).UpsertSizePassport(ctx, store.UpsertSizePassportParams{
		UserID: userID, Body: string(f.Body),
		HeightCm: db(f.HeightCm), ChestCm: db(f.ChestCm), WaistCm: db(f.WaistCm), HipsCm: db(f.HipsCm),
		InsideLegCm: db(f.InsideLegCm), FootMm: db(f.FootMm),
	})
	if err != nil {
		return Passport{}, fmt.Errorf("save size passport of %s: %w", userID, err)
	}
	return passport(row), nil
}

// Delete removes the user's passport; removing none is not an error.
func (s *Service) Delete(ctx context.Context, userID string) error {
	if err := store.New(s.pool).DeleteSizePassport(ctx, userID); err != nil {
		return fmt.Errorf("delete size passport of %s: %w", userID, err)
	}
	return nil
}

func passport(row store.SizePassport) Passport {
	m := sizes.Measurements{
		HeightCm: value(row.HeightCm), ChestCm: value(row.ChestCm), WaistCm: value(row.WaistCm),
		HipsCm: value(row.HipsCm), InsideLegCm: value(row.InsideLegCm), FootMm: value(row.FootMm),
	}
	body := sizes.Body(row.Body)
	return Passport{Body: body, Measurements: m, Sizes: sizes.Of(body, m)}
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
