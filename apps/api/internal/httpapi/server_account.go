package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"time"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
	"lookly/internal/i18n"
	"lookly/internal/legal"
	"lookly/internal/profile"
)

// The account operations of stage B3 (docs/plan/B3.md): the legal texts and
// the renewed consent, the profile, the password reset, the deletion of the
// account.

// GetLegalDocuments is the current privacy policy and terms of use. Public.
func (s *Server) GetLegalDocuments(context.Context, contract.GetLegalDocumentsRequestObject) (contract.GetLegalDocumentsResponseObject, error) {
	return legalDocuments{}, nil
}

// legalDocuments writes the embedded texts as they are: they are the
// contract's LegalResponse already (a test holds them to it).
type legalDocuments struct{}

func (legalDocuments) VisitGetLegalDocumentsResponse(w http.ResponseWriter) error {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	_, err := w.Write(legal.Documents())
	return err
}

// AcceptLegalDocuments records the signed-in user's consent to the current
// texts (the gate's body rule refuses any other version). Served although
// the consent is out of date: that is what it is for.
func (s *Server) AcceptLegalDocuments(ctx context.Context, request contract.AcceptLegalDocumentsRequestObject) (contract.AcceptLegalDocumentsResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	accepted := legal.Acceptance{
		Version: request.Body.AcceptedLegalVersion,
		Box:     consentBox(request.Body.AgeConfirmed, request.Body.GuardianConsent),
		Consents: legal.Given{
			AIProcessing: isSet(request.Body.AiProcessingConsent), CrossBorder: isSet(request.Body.CrossBorderConsent),
			Channel: consentChannel(requestFrom(ctx)),
		},
	}
	if text := request.Body.BirthDate; text != nil {
		d, err := parseBirthDate(*text)
		if err != nil {
			return nil, err
		}
		accepted.BirthDate = &d
	}
	// Each consent given counts against the account's limit on giving; over
	// it nothing of the request is recorded, the acceptance included. Without
	// a consent the request is never counted.
	err := s.withGrants(ctx, id.UserID, accepted.Consents.Count(), func() error {
		return s.s.Legal.Accept(ctx, s.held(id), id.UserID, accepted)
	})
	onBirthDate := func(message i18n.Text) error {
		return apierr.Validation(message, apierr.Detail{Path: "birthDate", Message: message})
	}
	switch {
	case errors.Is(err, legal.ErrNoUser):
		// The account was deleted after the gate let the request in.
		return nil, apierr.New(apierr.Unauthorized)
	case errors.Is(err, legal.ErrBirthDateMissing):
		return nil, onBirthDate(msgBirthDateMissing)
	case errors.Is(err, legal.ErrBirthDateDiffers):
		return nil, onBirthDate(msgBirthDateDiffers)
	case errors.Is(err, legal.ErrUnderAge):
		return nil, onBirthDate(msgBirthDateTooYoung)
	case err != nil:
		return nil, err
	}
	return contract.AcceptLegalDocuments200JSONResponse{Ok: true}, nil
}

// GetProfile is the signed-in user's profile and style preferences.
func (s *Server) GetProfile(ctx context.Context, _ contract.GetProfileRequestObject) (contract.GetProfileResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	view, err := s.s.Profile.Get(ctx, id.UserID)
	if errors.Is(err, profile.ErrNoUser) {
		// The account was deleted after the gate let the request in.
		return nil, apierr.New(apierr.NotFound)
	}
	if err != nil {
		return nil, err
	}
	body := profileBody{Profile: profileRow(view.Profile, s.features(ctx).ColorProfileOn), Preferences: preferencesWithLists(view.Preferences)}
	body.User.ID, body.User.Email, body.User.Phone, body.User.Name = view.User.ID, view.User.Email, view.User.Phone, view.User.Name
	body.User.CreatedAt = isoMillis(view.User.CreatedAt)
	body.User.BirthDate = dateText(view.User.BirthDate)
	body.User.EmailVerified = view.User.EmailVerified
	body.User.Language = view.Language
	body.User.Profile, body.User.Preferences = profileRow(view.Profile, s.features(ctx).ColorProfileOn), preferencesRow(view.Preferences)
	return profileResponse{body}, nil
}

// UpdateProfile changes the name, profile fields and preferences that the
// request names (the gate's body rule validated and normalised them), all
// or none, and answers with the user after the change.
func (s *Server) UpdateProfile(ctx context.Context, request contract.UpdateProfileRequestObject) (contract.UpdateProfileResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	change := profile.Change{Name: request.Body.Name}
	if text := request.Body.BirthDate; text != nil {
		d, err := parseBirthDate(*text)
		if err != nil {
			return nil, err
		}
		change.BirthDate = &d
	}
	if p := request.Body.Profile; p != nil {
		if setsColouring(p.SkinTone) || setsColouring(p.SkinUndertone) || setsColouring(p.HairColor) || setsColouring(p.EyeColor) {
			if err := s.colorProfileOn(ctx); err != nil {
				return nil, err
			}
		}
		change.Profile = &profile.ProfileChange{
			Gender: textField(p.Gender), AgeRange: textField(p.AgeRange),
			Height: field(p.Height, same[float64]), Weight: field(p.Weight, same[float64]),
			BodyShape: textField(p.BodyShape), SkinTone: textField(p.SkinTone), SkinUndertone: textField(p.SkinUndertone),
			HairColor: textField(p.HairColor), EyeColor: textField(p.EyeColor), ClothingSize: textField(p.ClothingSize),
			PreferredFit: textField(p.PreferredFit),
			// The body rule holds the budget to 0..1e9: it fits.
			TypicalBudget: field(p.TypicalBudget, func(v int) int32 { return int32(v) }),
		}
	}
	if p := request.Body.Preferences; p != nil {
		change.Preferences = &profile.PreferencesChange{
			PreferredStyles: texts(p.PreferredStyles), DislikedStyles: texts(p.DislikedStyles),
			FavoriteColors: texts(p.FavoriteColors), DislikedColors: texts(p.DislikedColors),
		}
		if p.Language != nil {
			language := string(*p.Language)
			change.Preferences.Language = &language
		}
	}
	// The top-level language is the preferences' (the body rule refused
	// two that differ).
	if l := request.Body.Language; l != nil {
		if change.Preferences == nil {
			change.Preferences = &profile.PreferencesChange{}
		}
		language := string(*l)
		change.Preferences.Language = &language
	}
	view, err := s.s.Profile.Update(ctx, s.held(id), id.UserID, change)
	if errors.Is(err, profile.ErrNoUser) {
		// The account was deleted after the gate let the request in.
		return nil, apierr.New(apierr.Unauthorized)
	}
	if err != nil {
		return nil, err
	}
	var body profilePatchBody
	body.User.ID, body.User.Email, body.User.Phone, body.User.Name = view.User.ID, view.User.Email, view.User.Phone, view.User.Name
	body.User.BirthDate = dateText(view.User.BirthDate)
	body.User.EmailVerified = view.User.EmailVerified
	body.User.Language = view.Language
	body.User.Profile, body.User.Preferences = profileRow(view.Profile, s.features(ctx).ColorProfileOn), preferencesRow(view.Preferences)
	return profilePatchResponse{body}, nil
}

// setsColouring says whether the request gives one of the user's own
// colourings (skin tone, undertone, hair, eyes) a value: not while the
// colour profile is off, though they may always be cleared (null).
func setsColouring[T any](n nullable.Nullable[T]) bool { return n.IsSpecified() && !n.IsNull() }

// field reads one member of the profile section: named or not, and null or
// a value (converted with to).
func field[In, Out any](n nullable.Nullable[In], to func(In) Out) profile.Field[Out] {
	if !n.IsSpecified() {
		return profile.Field[Out]{}
	}
	f := profile.Field[Out]{Set: true}
	if value, err := n.Get(); err == nil { // an error means null
		out := to(value)
		f.Value = &out
	}
	return f
}

func same[T any](v T) T { return v }

// isSet reads an optional boolean: absent is false.
func isSet(b *bool) bool { return b != nil && *b }

// consentBox is the consent a registration or an acceptance carries: each
// box ticked only when it is present and true.
func consentBox[G ~bool](ageConfirmed *bool, guardianConsent *G) legal.Box {
	return legal.Box{AgeConfirmed: isSet(ageConfirmed), GuardianConsent: guardianConsent != nil && bool(*guardianConsent)}
}

// parseBirthDate reads a birth date the body rule has validated
// (YYYY-MM-DD) as midnight UTC. A failure here is the server's own fault.
func parseBirthDate(text string) (time.Time, error) {
	d, err := time.Parse(time.DateOnly, text)
	if err != nil {
		// Not wrapped: time.Parse's error quotes the input, and a birth date
		// is never logged.
		return time.Time{}, errors.New("a birth date the body rule passed does not parse")
	}
	return d, nil
}

// dateText writes a stored date as YYYY-MM-DD, or null.
func dateText(d *time.Time) *string {
	if d == nil {
		return nil
	}
	text := d.UTC().Format(time.DateOnly)
	return &text
}

func textField[T ~string](n nullable.Nullable[T]) profile.Field[string] {
	return field(n, func(v T) string { return string(v) })
}

// texts turns a list of one of the contract's enumerations into strings.
func texts[T ~string](in *[]T) *[]string {
	if in == nil {
		return nil
	}
	out := make([]string, 0, len(*in))
	for _, v := range *in {
		out = append(out, string(v))
	}
	return &out
}

// ─── Profile responses ───────────────────────────────────────────────────
//
// The two shapes the Next.js API has (clients read both): the rows as they
// are stored, with times in milliseconds, and for the read also the
// preferences with their lists as lists.

type profileRowBody struct {
	ID             string   `json:"id"`
	UserID         string   `json:"userId"`
	Gender         *string  `json:"gender"`
	AgeRange       *string  `json:"ageRange"`
	Height         *float64 `json:"height"`
	Weight         *float64 `json:"weight"`
	BodyShape      *string  `json:"bodyShape"`
	SkinTone       *string  `json:"skinTone"`
	SkinUndertone  *string  `json:"skinUndertone"`
	HairColor      *string  `json:"hairColor"`
	EyeColor       *string  `json:"eyeColor"`
	ClothingSize   *string  `json:"clothingSize"`
	PreferredFit   *string  `json:"preferredFit"`
	TypicalBudget  *int32   `json:"typicalBudget"`
	ColorProfileID *string  `json:"colorProfileId"`
	CreatedAt      string   `json:"createdAt"`
	UpdatedAt      string   `json:"updatedAt"`
}

// colouring says whether the colour profile is on: off, the user's own
// colourings and the saved profile's id are answered as null.
func profileRow(p *profile.Profile, colouring bool) *profileRowBody {
	if p == nil {
		return nil
	}
	row := &profileRowBody{
		ID: p.ID, UserID: p.UserID, Gender: p.Gender, AgeRange: p.AgeRange, Height: p.Height, Weight: p.Weight,
		BodyShape: p.BodyShape, ClothingSize: p.ClothingSize, PreferredFit: p.PreferredFit, TypicalBudget: p.TypicalBudget,
		CreatedAt: isoMillis(p.CreatedAt), UpdatedAt: isoMillis(p.UpdatedAt),
	}
	if colouring {
		row.SkinTone, row.SkinUndertone, row.HairColor, row.EyeColor, row.ColorProfileID = p.SkinTone, p.SkinUndertone, p.HairColor, p.EyeColor, p.ColorProfileID
	}
	return row
}

// preferencesRowBody is the stored row: its lists are JSON text.
type preferencesRowBody struct {
	ID              string `json:"id"`
	UserID          string `json:"userId"`
	PreferredStyles string `json:"preferredStyles"`
	DislikedStyles  string `json:"dislikedStyles"`
	FavoriteColors  string `json:"favoriteColors"`
	DislikedColors  string `json:"dislikedColors"`
	Language        string `json:"language"`
	CreatedAt       string `json:"createdAt"`
	UpdatedAt       string `json:"updatedAt"`
}

func preferencesRow(p *profile.Preferences) *preferencesRowBody {
	if p == nil {
		return nil
	}
	return &preferencesRowBody{
		ID: p.ID, UserID: p.UserID,
		PreferredStyles: jsonText(p.Lists.PreferredStyles), DislikedStyles: jsonText(p.Lists.DislikedStyles),
		FavoriteColors: jsonText(p.Lists.FavoriteColors), DislikedColors: jsonText(p.Lists.DislikedColors),
		Language: p.Language, CreatedAt: isoMillis(p.CreatedAt), UpdatedAt: isoMillis(p.UpdatedAt),
	}
}

// jsonText is a list as the row stores it (JSON text), and as
// JSON.stringify writes it: the values are catalog ids, which need no
// escaping.
func jsonText(list []string) string {
	encoded, _ := json.Marshal(list) // a list of strings always encodes
	return string(encoded)
}

func preferencesWithLists(p *profile.Preferences) *preferencesBody {
	if p == nil {
		return nil
	}
	return &preferencesBody{
		ID: p.ID, UserID: p.UserID,
		PreferredStyles: p.Lists.PreferredStyles, DislikedStyles: p.Lists.DislikedStyles,
		FavoriteColors: p.Lists.FavoriteColors, DislikedColors: p.Lists.DislikedColors,
		Language: p.Language, CreatedAt: isoMillis(p.CreatedAt), UpdatedAt: isoMillis(p.UpdatedAt),
	}
}

// preferencesBody is the row with its lists read.
type preferencesBody struct {
	ID              string   `json:"id"`
	UserID          string   `json:"userId"`
	PreferredStyles []string `json:"preferredStyles"`
	DislikedStyles  []string `json:"dislikedStyles"`
	FavoriteColors  []string `json:"favoriteColors"`
	DislikedColors  []string `json:"dislikedColors"`
	Language        string   `json:"language"`
	CreatedAt       string   `json:"createdAt"`
	UpdatedAt       string   `json:"updatedAt"`
}

type profileBody struct {
	User struct {
		ID            string              `json:"id"`
		Email         *string             `json:"email"`
		EmailVerified bool                `json:"emailVerified"`
		Phone         *string             `json:"phone"`
		Name          *string             `json:"name"`
		CreatedAt     string              `json:"createdAt"`
		BirthDate     *string             `json:"birthDate"`
		Language      string              `json:"language"`
		Profile       *profileRowBody     `json:"profile"`
		Preferences   *preferencesRowBody `json:"preferences"`
	} `json:"user"`
	Profile     *profileRowBody  `json:"profile"`
	Preferences *preferencesBody `json:"preferences"`
}

type profilePatchBody struct {
	User struct {
		ID            string              `json:"id"`
		Email         *string             `json:"email"`
		EmailVerified bool                `json:"emailVerified"`
		Phone         *string             `json:"phone"`
		Name          *string             `json:"name"`
		BirthDate     *string             `json:"birthDate"`
		Language      string              `json:"language"`
		Profile       *profileRowBody     `json:"profile"`
		Preferences   *preferencesRowBody `json:"preferences"`
	} `json:"user"`
}

type profileResponse struct{ body profileBody }

func (r profileResponse) VisitGetProfileResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}

type profilePatchResponse struct{ body profilePatchBody }

func (r profilePatchResponse) VisitUpdateProfileResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}

// RequestPasswordReset answers ok whether or not the address has an
// account; the link is made and sent by the worker.
func (s *Server) RequestPasswordReset(ctx context.Context, request contract.RequestPasswordResetRequestObject) (contract.RequestPasswordResetResponseObject, error) {
	if err := s.s.Accounts.RequestPasswordReset(ctx, request.Body.Email, s.client(requestFrom(ctx), nil)); err != nil {
		return nil, err
	}
	return contract.RequestPasswordReset200JSONResponse{Ok: true}, nil
}

// ResetPassword sets the new password with the e-mailed token and signs
// every device out; the user signs in again.
func (s *Server) ResetPassword(ctx context.Context, request contract.ResetPasswordRequestObject) (contract.ResetPasswordResponseObject, error) {
	if err := s.s.Accounts.ResetPassword(ctx, request.Body.Token, request.Body.Password, s.client(requestFrom(ctx), nil)); err != nil {
		return nil, err
	}
	return contract.ResetPassword200JSONResponse{Ok: true}, nil
}

// DeleteAccount deletes the signed-in user's account and all its data;
// the images are removed by a job queued with the deletion. Served although
// the consent is out of date: a user who does not accept can leave.
func (s *Server) DeleteAccount(ctx context.Context, _ contract.DeleteAccountRequestObject) (contract.DeleteAccountResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if err := s.s.Accounts.DeleteAccount(ctx, id.UserID, id.SessionID); err != nil {
		return nil, err
	}
	return contract.DeleteAccount200JSONResponse{Ok: true}, nil
}
