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

// The size passport's refusals, as the user reads them (docs/plan/BA1.md).
var (
	refusalPassportFull = apierr.With(apierr.Conflict, "O‘lcham pasportiga ko‘pi bilan 8 kishi qo‘shiladi")
	refusalSelfTaken    = apierr.With(apierr.Conflict, "Pasportda siz allaqachon borsiz")
)

type sizePersonBody struct {
	ID          string      `json:"id"`
	Name        string      `json:"name"`
	Relation    string      `json:"relation"`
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
	Kids    *sizeKidsBody   `json:"kids"`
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

type sizeKidsBody struct {
	Height  int  `json:"height"`
	Between bool `json:"between"`
}

func sizePerson(p sizepassport.Person) sizePersonBody {
	b := sizePersonBody{
		ID: p.ID, Name: p.Name, Relation: p.Relation, Body: string(p.Body),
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
	if t := s.Kids; t != nil {
		b.Sizes.Kids = &sizeKidsBody{Height: t.Height, Between: t.Between}
	}
	return b
}

// ListSizePeople: the caller's size passport.
func (s *Server) ListSizePeople(ctx context.Context, _ contract.ListSizePeopleRequestObject) (contract.ListSizePeopleResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	people, err := s.s.Sizes.List(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	body := make([]sizePersonBody, 0, len(people))
	for _, p := range people {
		body = append(body, sizePerson(p))
	}
	return outfitResponse{http.StatusOK, map[string]any{"people": body}}, nil
}

// AddSizePerson: adds a person to the caller's passport. The gate's body
// rule has judged the body.
func (s *Server) AddSizePerson(ctx context.Context, request contract.AddSizePersonRequestObject) (contract.AddSizePersonResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errors.New("size person: the gate's body rule left no body")
	}
	b := request.Body
	n := sizepassport.New{
		Name: b.Name, Relation: string(b.Relation), Body: sizes.Body(b.Body),
		Measurements: sizes.Measurements{
			HeightCm: measure(b.HeightCm), ChestCm: measure(b.ChestCm), WaistCm: measure(b.WaistCm),
			HipsCm: measure(b.HipsCm), InsideLegCm: measure(b.InsideLegCm), FootMm: givenFoot(b.FootCm),
		},
	}
	person, err := s.s.Sizes.Add(ctx, id.UserID, n)
	if refusal := sizeRefusal(err); refusal != nil {
		return nil, refusal
	}
	return outfitResponse{http.StatusCreated, map[string]any{"person": sizePerson(person)}}, nil
}

// UpdateSizePerson: changes a person of the caller's passport.
func (s *Server) UpdateSizePerson(ctx context.Context, request contract.UpdateSizePersonRequestObject) (contract.UpdateSizePersonResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errors.New("size person change: the gate's body rule left no body")
	}
	b := request.Body
	var c sizepassport.Change
	if b.Name != nil {
		c.Name = sizepassport.Field[string]{Set: true, Value: b.Name}
	}
	if b.Relation != nil {
		r := string(*b.Relation)
		c.Relation = sizepassport.Field[string]{Set: true, Value: &r}
	}
	if b.Body != nil {
		body := sizes.Body(*b.Body)
		c.Body = sizepassport.Field[sizes.Body]{Set: true, Value: &body}
	}
	c.HeightCm, c.ChestCm, c.WaistCm = change(b.HeightCm), change(b.ChestCm), change(b.WaistCm)
	c.HipsCm, c.InsideLegCm = change(b.HipsCm), change(b.InsideLegCm)
	if b.FootCm.IsSpecified() {
		c.FootMm = sizepassport.Field[int]{Set: true, Value: givenFoot(b.FootCm)}
	}
	person, err := s.s.Sizes.Update(ctx, id.UserID, request.Id, c)
	if refusal := sizeRefusal(err); refusal != nil {
		return nil, refusal
	}
	return outfitResponse{http.StatusOK, map[string]any{"person": sizePerson(person)}}, nil
}

// DeleteSizePerson: removes a person from the caller's passport.
func (s *Server) DeleteSizePerson(ctx context.Context, request contract.DeleteSizePersonRequestObject) (contract.DeleteSizePersonResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if refusal := sizeRefusal(s.s.Sizes.Delete(ctx, id.UserID, request.Id)); refusal != nil {
		return nil, refusal
	}
	return outfitResponse{http.StatusOK, map[string]any{"ok": true}}, nil
}

// sizeRefusal maps the passport's errors to the contract's; nil when err is.
func sizeRefusal(err error) error {
	switch {
	case err == nil:
		return nil
	case errors.Is(err, sizepassport.ErrFull):
		return refusalPassportFull
	case errors.Is(err, sizepassport.ErrSelfTaken):
		return refusalSelfTaken
	case errors.Is(err, sizepassport.ErrNotFound):
		return apierr.New(apierr.NotFound)
	default:
		return err
	}
}

// measure is a measurement of a create body: nil when absent or null.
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

// change is a measurement of a change: set when named, cleared by null.
func change(n nullable.Nullable[int]) sizepassport.Field[int] {
	if !n.IsSpecified() {
		return sizepassport.Field[int]{}
	}
	return sizepassport.Field[int]{Set: true, Value: measure(n)}
}

func (r outfitResponse) VisitListSizePeopleResponse(w http.ResponseWriter) error   { return r.write(w) }
func (r outfitResponse) VisitAddSizePersonResponse(w http.ResponseWriter) error    { return r.write(w) }
func (r outfitResponse) VisitUpdateSizePersonResponse(w http.ResponseWriter) error { return r.write(w) }
func (r outfitResponse) VisitDeleteSizePersonResponse(w http.ResponseWriter) error { return r.write(w) }
