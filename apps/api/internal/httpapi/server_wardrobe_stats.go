package httpapi

import (
	"context"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/httpapi/contract"
	"lookly/internal/wardrobestats"
)

// GetWardrobeStats: the caller's wardrobe statistics (docs/plan/G1.md).
func (s *Server) GetWardrobeStats(ctx context.Context, _ contract.GetWardrobeStatsRequestObject) (contract.GetWardrobeStatsResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	stats, err := s.s.Wardrobe.Stats(ctx, id.UserID, s.now())
	if err != nil {
		return nil, err
	}
	access, err := s.access(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	body := wardrobeStatsBody(stats)
	// The balance and its tips may be Premium's (B11); the counts stay free.
	locked := access.Locked(appsettings.PremiumWardrobeInsights)
	body.BalanceLocked = &locked
	if locked {
		body.Balance = nullable.NewNullNullable[contract.WardrobeStatsBalance]()
	}
	return contract.GetWardrobeStats200JSONResponse{Stats: body}, nil
}

func wardrobeStatsBody(st wardrobestats.Stats) contract.WardrobeStats {
	body := contract.WardrobeStats{
		ItemCount:        st.ItemCount,
		SavedOutfitCount: st.SavedOutfitCount,
		BalanceMinItems:  wardrobestats.MinItems,
		Categories:       make([]contract.WardrobeStatsCategory, 0, len(st.Categories)),
		Colors:           make([]contract.WardrobeStatsColor, 0, len(st.Colors)),
		Season: contract.WardrobeStatsSeason{
			Current:      contract.WardrobeStatsSeasonCurrent(st.Season.Current),
			FittingItems: st.Season.FittingItems,
			Missing:      kindsBody(st.Season.Missing),
		},
	}
	for _, c := range st.Categories {
		body.Categories = append(body.Categories, contract.WardrobeStatsCategory{Category: contract.WardrobeStatsCategoryCategory(c.Category), Items: c.Items})
	}
	for _, c := range st.Colors {
		body.Colors = append(body.Colors, contract.WardrobeStatsColor{Color: c.Color, Items: c.Items})
	}
	if b := st.Balance; b == nil {
		body.Balance = nullable.NewNullNullable[contract.WardrobeStatsBalance]()
	} else {
		balance := contract.WardrobeStatsBalance{
			Score: b.Score,
			Level: contract.WardrobeStatsBalanceLevel(b.Level),
			Parts: contract.WardrobeStatsBalanceParts{
				KeyKinds: b.Parts.KeyKinds, Seasons: b.Parts.Seasons, BaseColors: b.Parts.BaseColors, TopsAndBottoms: b.Parts.TopsAndBottoms,
			},
			Tips: make([]contract.WardrobeStatsTip, 0, len(b.Tips)),
		}
		for _, tip := range b.Tips {
			balance.Tips = append(balance.Tips, contract.WardrobeStatsTip{Code: contract.WardrobeStatsTipCode(tip.Code), Kinds: kindsBody(tip.Kinds)})
		}
		body.Balance = nullable.NewNullableWithValue(balance)
	}
	return body
}

func kindsBody(kinds []string) []contract.WardrobeStatsKind {
	out := make([]contract.WardrobeStatsKind, 0, len(kinds))
	for _, k := range kinds {
		out = append(out, contract.WardrobeStatsKind(k))
	}
	return out
}
