package httpapi

import (
	"context"
	"errors"
	"net/http"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/color"
	"lookly/internal/httpapi/contract"
	"lookly/internal/i18n"
	"lookly/internal/imaging"
)

// The Next.js routes' messages of the colour profile.
var (
	msgNotAnImageType = i18n.T("Faqat JPG, PNG yoki WEBP qo‘llab-quvvatlanadi",
		"Only JPG, PNG or WEBP is supported", "Поддерживаются только JPG, PNG или WEBP")
	msgSelfieTooLarge   = i18n.T("Rasm 8 MB dan oshmasligi kerak", "The photo must not exceed 8 MB", "Фото не должно превышать 8 МБ")
	msgColorNotAnalyzed = i18n.T("Rang tahlilisi hali amalga oshirilmadi. Selfie yuklang.",
		"No colour analysis has been done yet. Upload a selfie.", "Анализ цвета ещё не проводился. Загрузите селфи.")
	// The day's analyses (a Go-only answer: the Next.js route had no limit).
	msgColorQuota = i18n.T("Bugungi rang tahlili limiti tugadi. Limit Toshkent vaqti bilan yarim tunda yangilanadi.",
		"Today's colour analysis limit has been reached. It resets at midnight Tashkent time.",
		"Дневной лимит анализа цвета исчерпан. Он обновится в полночь по ташкентскому времени.")
)

const (
	colorStatusAnalyzed = "analyzed"
	colorStatusNotYet   = "not_analyzed"
)

// qualityMessages say how to take a better selfie.
var qualityMessages = map[color.QualityProblem]i18n.Text{
	color.TooDark: i18n.T("Rasm juda qorong‘i. Yorug‘roq joyda, yuzingizga yorug‘lik tushadigan selfi oling.",
		"The photo is too dark. Take a selfie somewhere brighter, with light on your face.",
		"Фото слишком тёмное. Сделайте селфи в более светлом месте, чтобы свет падал на лицо."),
	color.Overexposed: i18n.T("Rasm juda yorug‘ (oqarib ketgan). To‘g‘ridan-to‘g‘ri quyosh yoki chiroqqa qaramasdan qayta oling.",
		"The photo is too bright (washed out). Take it again without facing direct sunlight or a lamp.",
		"Фото слишком светлое (засвечено). Переснимите, не глядя прямо на солнце или лампу."),
	color.Blurry: i18n.T("Rasm xira chiqdi. Telefonni qimirlatmasdan, aniq selfi oling.",
		"The photo came out blurry. Hold the phone still and take a sharp selfie.",
		"Фото получилось размытым. Держите телефон неподвижно и сделайте чёткое селфи."),
	color.LowDetail: i18n.T("Rasmda tahlil uchun yetarli tafsilot yo‘q. Yuzingiz aniq ko‘rinadigan selfi oling.",
		"The photo does not have enough detail to analyse. Take a selfie where your face is clearly visible.",
		"На фото недостаточно деталей для анализа. Сделайте селфи, на котором лицо хорошо видно."),
	color.Background: i18n.T("Yuz va fonni ajratib bo‘lmadi. Teriga o‘xshamagan, oddiy fon oldida suratga oling.",
		"Your face could not be told apart from the background. Take the photo against a plain background that does not look like skin.",
		"Не удалось отделить лицо от фона. Сфотографируйтесь на простом фоне, не похожем по цвету на кожу."),
}

// colorProfileBody is a colour profile as the Next.js routes answer it.
type colorProfileBody struct {
	ID                  string   `json:"id"`
	Undertone           *string  `json:"undertone"`
	UndertoneConfidence *float64 `json:"undertoneConfidence"`
	Season              *string  `json:"season"`
	SecondarySeason     *string  `json:"secondarySeason"`
	SecondaryConfidence *float64 `json:"secondaryConfidence"`
	Confidence          *float64 `json:"confidence"`
	ContrastLevel       *string  `json:"contrastLevel"`
	RecommendedColors   []string `json:"recommendedColors"`
	NeutralColors       []string `json:"neutralColors"`
	CautionColors       []string `json:"cautionColors"`
	SkinTone            *string  `json:"skinTone"`
	HairColor           *string  `json:"hairColor"`
	EyeColor            *string  `json:"eyeColor"`
	AnalyzedAt          string   `json:"analyzedAt"`
	// Reported: the user reported this analysis (docs/plan/R4.md).
	Reported bool `json:"reported"`
}

func colorProfileBodyOf(p color.Profile) colorProfileBody {
	return colorProfileBody{
		ID: p.ID, Undertone: p.Undertone, UndertoneConfidence: p.UndertoneConfidence, Season: p.Season, SecondarySeason: p.SecondarySeason,
		SecondaryConfidence: p.Secondary, Confidence: p.Confidence, ContrastLevel: p.ContrastLevel, RecommendedColors: p.RecommendedColors,
		NeutralColors: p.NeutralColors, CautionColors: p.Caution, SkinTone: p.SkinTone, HairColor: p.HairColor, EyeColor: p.EyeColor,
		AnalyzedAt: isoMillis(p.AnalyzedAt), Reported: p.Reported,
	}
}

// colorProfileOn refuses a request for the colour profile while it is off:
// it is on only when the server's flag and the admin panel's switch both say
// so (apppolicy.Cache.ColorProfileAllowed), whatever the app shows.
func (s *Server) colorProfileOn(ctx context.Context) error {
	if !s.features(ctx).ColorProfileOn {
		return apierr.New(apierr.FeatureDisabled)
	}
	return nil
}

// AnalyzeColorProfile: a selfie (the form's "file") analysed in process and
// dropped; the result replaces the caller's colour profile. The gate's
// header rule has judged the length and the form's type.
func (s *Server) AnalyzeColorProfile(ctx context.Context, request contract.AnalyzeColorProfileRequestObject) (contract.AnalyzeColorProfileResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	// Refused before a byte of the body is read.
	if err := s.colorProfileOn(ctx); err != nil {
		return nil, err
	}
	if err := s.premiumOnly(ctx, id.UserID, appsettings.PremiumColorProfile); err != nil {
		return nil, err
	}
	// Before a byte of the body is read: a user's pictures one at a time.
	leave, ok := s.uploads.enter(id.UserID)
	if !ok {
		return nil, apierr.New(apierr.AnalysisUnavailable)
	}
	defer leave()
	form, refusal := readUploadForm(request.Body)
	if refusal != nil {
		return nil, refusal
	}
	switch {
	case form.file == nil:
		return nil, apierr.With(apierr.BadRequest, msgNoFile)
	case !isDeclaredImage(form.file.contentType):
		return nil, apierr.With(apierr.InvalidImage, msgNotAnImageType)
	case form.file.tooLarge:
		return nil, apierr.With(apierr.InvalidImage, msgSelfieTooLarge)
	}
	profile, err := s.s.Colors.Analyze(ctx, id.UserID, form.file.data)
	if err != nil {
		return nil, colorError(err)
	}
	return colorAnalyzedResponse{colorAnalyzedBody{ColorProfile: colorProfileBodyOf(profile), Disclaimer: color.Disclaimer.In(i18n.FromContext(ctx))}}, nil
}

func colorError(err error) error {
	var quality *color.PhotoQualityError
	var used *color.QuotaError
	switch {
	case errors.As(err, &used):
		e := apierr.With(apierr.AiQuotaExceeded, msgColorQuota)
		e.RetryAfter = used.RetryAfter
		return e
	case errors.As(err, &quality):
		e := apierr.With(apierr.PhotoQualityTooLow, qualityMessages[quality.Reason])
		e.Details = []apierr.Detail{{Path: "reason", Message: i18n.Same(string(quality.Reason))}}
		return e
	case errors.Is(err, color.ErrSkinNotVisible):
		return apierr.New(apierr.SkinNotVisible)
	case errors.Is(err, imaging.ErrDimensions):
		return apierr.New(apierr.ImageDimensions)
	case errors.Is(err, imaging.ErrInvalid), errors.Is(err, imaging.ErrUnsupported):
		return apierr.New(apierr.InvalidImage)
	case errors.Is(err, imaging.ErrBusy):
		// No processing slot came free in time.
		return apierr.New(apierr.AnalysisUnavailable)
	case errors.Is(err, color.ErrNoUser):
		// The account was deleted after the gate let the request in.
		return apierr.New(apierr.Unauthorized)
	}
	return err
}

type colorAnalyzedBody struct {
	ColorProfile colorProfileBody `json:"colorProfile"`
	Disclaimer   string           `json:"disclaimer"`
}

type colorAnalyzedResponse struct{ body colorAnalyzedBody }

func (r colorAnalyzedResponse) VisitAnalyzeColorProfileResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}

// GetColorProfile: the caller's current colour profile, or that there is
// none yet. A saved one is not shown while the feature is off.
func (s *Server) GetColorProfile(ctx context.Context, _ contract.GetColorProfileRequestObject) (contract.GetColorProfileResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if err := s.colorProfileOn(ctx); err != nil {
		return nil, err
	}
	if err := s.premiumOnly(ctx, id.UserID, appsettings.PremiumColorProfile); err != nil {
		return nil, err
	}
	profile, err := s.s.Colors.Current(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	if profile == nil {
		return colorCurrentResponse{colorNotYetBody{ColorProfile: nil, Status: colorStatusNotYet, Message: msgColorNotAnalyzed.In(i18n.FromContext(ctx))}}, nil
	}
	return colorCurrentResponse{colorCurrentBody{ColorProfile: colorProfileBodyOf(*profile), Status: colorStatusAnalyzed, Disclaimer: color.Disclaimer.In(i18n.FromContext(ctx))}}, nil
}

type colorNotYetBody struct {
	ColorProfile *colorProfileBody `json:"colorProfile"`
	Status       string            `json:"status"`
	Message      string            `json:"message"`
}

type colorCurrentBody struct {
	ColorProfile colorProfileBody `json:"colorProfile"`
	Status       string           `json:"status"`
	Disclaimer   string           `json:"disclaimer"`
}

type colorCurrentResponse struct{ body any }

func (r colorCurrentResponse) VisitGetColorProfileResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}

// DeleteColorProfile: the caller's colour profile and what the selfie gave
// the profile, gone. Idempotent, and possible while the feature is off.
func (s *Server) DeleteColorProfile(ctx context.Context, _ contract.DeleteColorProfileRequestObject) (contract.DeleteColorProfileResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if err := s.s.Colors.Delete(ctx, id.UserID); err != nil {
		return nil, err
	}
	return contract.DeleteColorProfile200JSONResponse{Ok: true}, nil
}

// SelfieTimeout bounds a selfie's analysis request: time for a phone on a
// slow connection, as for an upload.
const SelfieTimeout = UploadTimeout
