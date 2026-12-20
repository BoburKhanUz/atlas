package httpapi

import (
	"context"
	"errors"
	"net/http"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
	"lookly/internal/sizepassport"
	"lookly/internal/sizes"
)

type sizePassportBody struct {
	Body        string      `json:"body"`
	HeightCm    *int        `json:"heightCm"`
	ChestCm     *int        `json:"chestCm"`
	WaistCm     *int        `json:"waistCm"`
	HipsCm      *int        `json:"hipsCm"`
	InsideLegCm *int        `json:"insideLegCm"`
	FootCm      *float64    `json:"footCm"`
	Sizes       sizeSetBody `json:"sizes"`
}

type sizeSetBody struct {
	Tops    *sizeTopBody    `json:"tops"`
	Bottoms *sizeBottomBody `json:"bottoms"`
	Jeans   *sizeJeansBody  `json:"jeans"`
	Shoes   *sizeShoesBody  `json:"shoes"`
}

type sizeTopBody struct {
	Letter  *string `json:"letter"`
	RU      int     `json:"ru"`
	EU      int     `json:"eu"`
	Between bool    `json:"between"`
}

type sizeBottomBody struct {
	RU      int  `json:"ru"`
	Between bool `json:"between"`
}

type sizeJeansBody struct {
	W int  `json:"w"`
	L *int `json:"l"`
}

type sizeShoesBody struct {
	EU      float64 `json:"eu"`
	FootCm  float64 `json:"footCm"`
	Between bool    `json:"between"`
}

// sizePassport is the response form of a passport; nil when there is none.
func sizePassport(p *sizepassport.Passport) *sizePassportBody {
	if p == nil {
		return nil
	}
	b := sizePassportBody{
		Body:     string(p.Body),
		HeightCm: p.HeightCm, ChestCm: p.ChestCm, WaistCm: p.WaistCm, HipsCm: p.HipsCm, InsideLegCm: p.InsideLegCm,
	}
	if p.FootMm != nil {
		cm := float64(*p.FootMm) / 10
		b.FootCm = &cm
	}
	s := p.Sizes
	if t := s.Tops; t != nil {
		top := sizeTopBody{RU: t.RU, EU: t.EU, Between: t.Between}
		if t.Letter != "" {
			letter := t.Letter
			top.Letter = &letter
		}
		b.Sizes.Tops = &top
	}
	if t := s.Bottoms; t != nil {
		b.Sizes.Bottoms = &sizeBottomBody{RU: t.RU, Between: t.Between}
	}
	if t := s.Jeans; t != nil {
		b.Sizes.Jeans = &sizeJeansBody{W: t.W, L: t.L}
	}
	if t := s.Shoes; t != nil {
		b.Sizes.Shoes = &sizeShoesBody{EU: t.EU, FootCm: t.FootCm, Between: t.Between}
	}
	return &b
}

// GetSizePassport: the caller's size passport, null when they have none.
func (s *Server) GetSizePassport(ctx context.Context, _ contract.GetSizePassportRequestObject) (contract.GetSizePassportResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	p, err := s.s.Sizes.Get(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	return outfitResponse{http.StatusOK, map[string]any{"passport": sizePassport(p)}}, nil
}

// PutSizePassport: replaces the caller's whole passport. The gate's body
// rule has judged the body.
func (s *Server) PutSizePassport(ctx context.Context, request contract.PutSizePassportRequestObject) (contract.PutSizePassportResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errors.New("size passport: the gate's body rule left no body")
	}
	b := request.Body
	p, err := s.s.Sizes.Put(ctx, id.UserID, sizepassport.Fill{
		Body: sizes.Body(b.Body),
		Measurements: sizes.Measurements{
			HeightCm: measure(b.HeightCm), ChestCm: measure(b.ChestCm), WaistCm: measure(b.WaistCm),
			HipsCm: measure(b.HipsCm), InsideLegCm: measure(b.InsideLegCm), FootMm: givenFoot(b.FootCm),
		},
	})
	if err != nil {
		return nil, err
	}
	return outfitResponse{http.StatusOK, map[string]any{"passport": sizePassport(&p)}}, nil
}

// DeleteSizePassport: clears the caller's passport; clearing none is fine.
func (s *Server) DeleteSizePassport(ctx context.Context, _ contract.DeleteSizePassportRequestObject) (contract.DeleteSizePassportResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if err := s.s.Sizes.Delete(ctx, id.UserID); err != nil {
		return nil, err
	}
	return outfitResponse{http.StatusOK, map[string]any{"ok": true}}, nil
}

// measure is a measurement of the body: nil when absent or null.
func measure(n nullable.Nullable[int]) *int {
	if !n.IsSpecified() || n.IsNull() {
		return nil
	}
	v := n.MustGet()
	return &v
}

func givenFoot(n nullable.Nullable[float64]) *int {
	if !n.IsSpecified() || n.IsNull() {
		return nil
	}
	mm := footMm(n.MustGet())
	return &mm
}

func (r outfitResponse) VisitGetSizePassportResponse(w http.ResponseWriter) error { return r.write(w) }
func (r outfitResponse) VisitPutSizePassportResponse(w http.ResponseWriter) error { return r.write(w) }
func (r outfitResponse) VisitDeleteSizePassportResponse(w http.ResponseWriter) error {
	return r.write(w)
}
