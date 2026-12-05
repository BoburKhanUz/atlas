package httpapi

import (
	"context"
	"errors"
	"time"

	"lookly/internal/admin"
	"lookly/internal/httpapi/contract"
)

// GetAdminWardrobeStatistics is the wardrobe statistics of a period (story
// 16). The gate has already put the query in canonical form
// (AdminPeriodQuery).
func (s *Server) GetAdminWardrobeStatistics(ctx context.Context, request contract.GetAdminWardrobeStatisticsRequestObject) (contract.GetAdminWardrobeStatisticsResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	period := request.Params.Period
	if period == nil {
		return nil, errors.New("wardrobe statistics: the gate gave no period")
	}
	st, err := s.s.AdminStatistics.Wardrobe(ctx, string(*period))
	if err != nil {
		return nil, err
	}
	out := contract.AdminWardrobeStatistics{
		Period:      adminPeriod(st.Period, st.From, st.To),
		Categories:  []contract.AdminWardrobeCategory{},
		Corrections: []contract.AdminWardrobeCorrection{},
		Colors: contract.AdminWardrobeColors{
			ItemsWithColor: st.Colors.ItemsWithColor, Top: []contract.AdminWardrobeColor{},
		},
	}
	out.Items.Total, out.Items.Owners, out.Items.AveragePerOwner = st.Total, st.Owners, optionalNumber(st.AveragePerOwner)
	out.Items.Added = periodCount(st.Added)
	for _, c := range st.Categories {
		out.Categories = append(out.Categories, contract.AdminWardrobeCategory{Category: contract.AdminWardrobeCategoryCategory(c.Category), Items: c.Items, Share: optionalNumber(c.Share)})
	}
	for _, c := range st.Colors.Top {
		out.Colors.Top = append(out.Colors.Top, contract.AdminWardrobeColor{Color: contract.AdminWardrobeColorColor(c.Color), Items: c.Items, Share: optionalNumber(c.Share)})
	}
	out.Colors.Other.Items, out.Colors.Other.Share = st.Colors.Other.Items, optionalNumber(st.Colors.Other.Share)
	for _, c := range st.Corrections {
		out.Corrections = append(out.Corrections, contract.AdminWardrobeCorrection{
			Category: contract.AdminWardrobeCorrectionCategory(c.Category), AnalysedItems: c.Analysed, CorrectedItems: c.Corrected, CorrectedShare: optionalNumber(c.Share),
		})
	}
	out.Series.Unit, out.Series.Buckets = contract.AdminWardrobeStatisticsSeriesUnit(st.Unit), []contract.AdminWardrobeBucket{}
	for _, b := range st.Series {
		out.Series.Buckets = append(out.Series.Buckets, contract.AdminWardrobeBucket{Start: b.Start.UTC(), ItemsAdded: b.ItemsAdded})
	}
	return contract.GetAdminWardrobeStatistics200JSONResponse(out), nil
}

// GetAdminOutfitStatistics is the outfit statistics of a period (story
// 17). The gate has already put the query in canonical form
// (AdminPeriodQuery).
func (s *Server) GetAdminOutfitStatistics(ctx context.Context, request contract.GetAdminOutfitStatisticsRequestObject) (contract.GetAdminOutfitStatisticsResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	period := request.Params.Period
	if period == nil {
		return nil, errors.New("outfit statistics: the gate gave no period")
	}
	st, err := s.s.AdminStatistics.Outfits(ctx, string(*period))
	if err != nil {
		return nil, err
	}
	out := contract.AdminOutfitStatistics{
		Period:       adminPeriod(st.Period, st.From, st.To),
		Candidates:   periodCount(st.Candidates),
		SavedOutfits: periodCount(st.Saved),
		SavedShare:   optionalNumber(st.SavedShare),
		LikedShare:   optionalNumber(st.LikedShare),
	}
	out.Feedback.Liked, out.Feedback.Disliked = st.Feedback.Liked, st.Feedback.Disliked
	out.Feedback.Saved, out.Feedback.Rejected = st.Feedback.Saved, st.Feedback.Rejected
	out.Occasions.ByOccasion, out.Occasions.WithoutOccasion = []contract.AdminOutfitOccasion{}, st.WithoutOccasion
	for _, o := range st.Occasions {
		out.Occasions.ByOccasion = append(out.Occasions.ByOccasion, contract.AdminOutfitOccasion{Occasion: contract.AdminOutfitOccasionOccasion(o.Occasion), Candidates: o.Candidates})
	}
	out.Series.Unit, out.Series.Buckets = contract.AdminOutfitStatisticsSeriesUnit(st.Unit), []contract.AdminOutfitBucket{}
	for _, b := range st.Series {
		out.Series.Buckets = append(out.Series.Buckets, contract.AdminOutfitBucket{Start: b.Start.UTC(), Candidates: b.Candidates, SavedOutfits: b.SavedOutfits})
	}
	return contract.GetAdminOutfitStatistics200JSONResponse(out), nil
}

// adminPeriod is a period's key and bounds as the pages show them.
func adminPeriod(key string, from, to time.Time) contract.AdminAiPeriod {
	return contract.AdminAiPeriod{Key: contract.AdminAiPeriodKey(key), From: from.UTC(), To: to.UTC()}
}

func periodCount(c admin.Count) contract.AdminPeriodCount {
	return contract.AdminPeriodCount{Current: c.Current, Previous: c.Previous}
}
