package vision

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"lookly/internal/ai"
	"lookly/internal/config"
	"lookly/internal/imaging"
	"lookly/internal/quota"
)

// Garment analysis of an upload, as the Next.js server does it
// (apps/web/src/lib/ai/vision-service.ts): the development mock for a user
// the rollout leaves out or when the vision provider is the mock; else the
// prepared picture, the blur check, the day's quota, the provider, the
// validation of its answer and the colour check. A failure never invents
// attributes: it is a *Failure, and the upload stores nothing.

// The kinds of Failure.
const (
	// AIUnavailable: the provider failed or broke the contract; the quota
	// unit was given back. Try again later.
	AIUnavailable = "ai_unavailable"
	// QuotaExceeded: today's analyses are used up.
	QuotaExceeded = "quota_exceeded"
	// NotAGarment: the photo is not one clearly visible garment (Subject
	// says what it is).
	NotAGarment = "not_a_garment"
	// ImageRejected: the picture could not be prepared, or the provider
	// refused it.
	ImageRejected = "image_rejected"
)

// Failure is an analysis that gave no attributes.
type Failure struct {
	Kind string
	// Subject: for NotAGarment, multiple_garments, no_garment or unclear.
	Subject string
	// RetryAfter: for QuotaExceeded, the time until the next day.
	RetryAfter time.Duration
	// Billable: the provider looked at the photo, so the day's unit stays
	// used (a model's "not a garment", a refused photo). Read by the
	// stored-picture analysis's caller, which gives the unit back
	// otherwise.
	Billable bool
	// refund names, for the monitoring, why a unit is given back.
	refund string
}

func (f *Failure) Error() string {
	if f.Subject != "" {
		return "vision: garment analysis failed: " + f.Kind + " (" + f.Subject + ")"
	}
	return "vision: garment analysis failed: " + f.Kind
}

// VisionClient asks the vision provider (*ai.Client).
type VisionClient interface {
	VisionProvider() (provider, model string)
	AnalyzeImage(ctx context.Context, feature ai.Feature, request ai.VisionRequest) (ai.VisionResult, error)
}

// Quotas charge and refund the day's analyses (*quota.Service).
type Quotas interface {
	Charge(ctx context.Context, userID string, feature ai.Feature, provider string) (quota.Charge, error)
	Refund(ctx context.Context, charge quota.Charge, reason string)
}

// Pictures prepares a picture for a model (*imaging.Processor).
type Pictures interface {
	PrepareVision(ctx context.Context, data []byte, maxSide int) (imaging.VisionInput, error)
}

// Monitor is told every call and every request (*ai.Monitor).
type Monitor interface {
	RecordCall(ctx context.Context, record ai.CallRecord)
	RecordRequest(ctx context.Context, record ai.RequestRecord)
}

// AnalyzerConfig is what an Analyzer works with.
type AnalyzerConfig struct {
	Client   VisionClient
	Quotas   Quotas
	Pictures Pictures
	Monitor  Monitor
	Settings config.AIVision
	Rollout  config.AIRollout
	// Allowed is the admin panel's switch for the AI in clothing analysis
	// (P1.4); off analyses without AI, as the server's own switch does.
	Allowed ai.Allowed
	Log     *slog.Logger
}

// Analyzer analyses uploaded garments.
type Analyzer struct {
	c AnalyzerConfig
}

// NewAnalyzer returns the analyzer.
func NewAnalyzer(c AnalyzerConfig) *Analyzer { return &Analyzer{c: c} }

// Request is one picture to analyse.
type Request struct {
	UserID string
	// File is the upload as it was sent.
	File []byte
	// Sample and HintName are what the mock reads (imaging.Variants.Sample,
	// the file's name). A provider is never sent the name.
	Sample   []byte
	HintName string
}

// Analysis is what is stored with the item.
type Analysis struct {
	Detection                Detection
	Provider, Model, Version string
	// RawConfidences are the model's own confidences, unchanged (nil for
	// the mock).
	RawConfidences map[string]float64
	// GiveBack returns the day's unit the analysis was charged, when what
	// it was made for fails after it (the item could not be stored); nil
	// when nothing was charged. Called at most once.
	GiveBack func(ctx context.Context, reason string)
	// Used: for AnalyzeStored, the provider analysed it, so the unit the
	// admission took stays used.
	Used bool
}

// Analyze analyses a picture. The refusals are *Failure; imaging.ErrBusy
// when no processing slot came free in time; any other error is the
// server's (a quota that could not be counted, an unexpected failure).
func (a *Analyzer) Analyze(ctx context.Context, r Request) (Analysis, error) {
	provider, disabled, mock := a.route(ctx, r.UserID)
	if mock {
		return a.mock(ctx, r.Sample, r.HintName, disabled), nil
	}
	return a.withProvider(ctx, r, provider)
}

// route is who analyses the user's garments now: the provider, or the
// mock (mock true; disabled says why the owner's switch or the rollout
// left the user out, "" for the mock provider).
func (a *Analyzer) route(ctx context.Context, userID string) (provider, disabled string, mock bool) {
	if a.c.Allowed != nil && !a.c.Allowed(ctx) {
		return "", ai.AdminDisabled, true
	}
	provider, _ = a.c.Client.VisionProvider()
	if eligible, reason := ai.Eligible(ai.ClothingAnalysis, userID, a.c.Rollout); !eligible {
		return "", reason, true
	}
	if provider == config.AIMock {
		return "", "", true
	}
	return provider, "", false
}

// Admission is an upload admitted for an analysis in the worker: who will
// analyse it, and the day's unit it holds.
type Admission struct {
	// Mock: the mock analyses it (no provider, no unit); Disabled says why
	// the owner's switch or the rollout left the user out ("" for the mock
	// provider).
	Mock     bool
	Disabled string
	// Charge is the day's unit taken for the provider (its zero value when
	// Mock). It is the caller's to keep with the upload and to give back,
	// at most once, when the analysis does not use it.
	Charge quota.Charge
}

// Admit is the part of an upload's analysis that needs only the photo as
// sent, done in the request so that its refusals stay immediate: the route,
// the blur check and the day's quota. The refusals are *Failure (an
// unprocessable picture, a blurred photo, the day's analyses used up);
// imaging.ErrBusy when no processing slot came free in time; any other
// error is the server's.
func (a *Analyzer) Admit(ctx context.Context, userID string, file []byte) (Admission, error) {
	provider, disabled, mock := a.route(ctx, userID)
	if mock {
		return Admission{Mock: true, Disabled: disabled}, nil
	}
	started := time.Now()
	picture, err := a.prepare(ctx, file, provider, started)
	if err != nil {
		return Admission{}, err
	}
	if err := a.blurred(ctx, picture, provider, started); err != nil {
		return Admission{}, err
	}
	charge, err := a.charge(ctx, userID, provider, started)
	if err != nil {
		return Admission{}, err
	}
	return Admission{Charge: charge}, nil
}

// Stored is an accepted upload's picture, analysed in the worker.
type Stored struct {
	UserID string
	// Master is the stored master picture (ADR 0009): upright, without
	// metadata.
	Master []byte
	// Sample and HintName are what the mock reads, kept with the upload.
	Sample   []byte
	HintName string
	// Mock: the admission's route was the mock (the upload holds no unit).
	Mock bool
}

// AnalyzeStored analyses an accepted upload's stored picture. The day's
// unit was taken at the admission; this never charges or refunds. Used on
// the answer says whether the unit was used: when it is false (the owner's
// switch or the rollout now leaves the user out, so the mock analysed it),
// the caller gives it back. A *Failure says the same with Billable. The
// refusals are *Failure: AIUnavailable (the provider failed or broke the
// contract: worth trying again later), NotAGarment and ImageRejected;
// imaging.ErrBusy when no processing slot came free in time; any other
// error is the server's (worth trying again).
func (a *Analyzer) AnalyzeStored(ctx context.Context, s Stored) (Analysis, error) {
	// An upload admitted for the mock stays with it, even if the provider
	// would take the user now: it holds no unit.
	provider, disabled, mock := a.route(ctx, s.UserID)
	if s.Mock || mock {
		return a.mock(ctx, s.Sample, s.HintName, disabled), nil
	}
	started := time.Now()
	picture, err := a.prepare(ctx, s.Master, provider, started)
	if err != nil {
		return Analysis{}, err
	}
	analysis, err := a.ask(ctx, picture, provider, started)
	if err != nil {
		return Analysis{}, err
	}
	analysis.Used = true
	return analysis, nil
}

// Replayed tells the monitoring that a request was answered from an
// earlier one: no analysis, no charge.
func (a *Analyzer) Replayed(ctx context.Context) {
	provider, _ := a.c.Client.VisionProvider()
	a.c.Monitor.RecordRequest(ctx, ai.RequestRecord{Feature: ai.ClothingAnalysis, Provider: provider, Outcome: "replay"})
}

// mock is the development mock's analysis; disabled is why the rollout
// left the user out ("" when it did not).
func (a *Analyzer) mock(ctx context.Context, sample []byte, hintName, disabled string) Analysis {
	started := time.Now()
	detection := Mock(sample, hintName)
	latency := time.Since(started)
	a.c.Monitor.RecordCall(ctx, ai.CallRecord{
		Feature: ai.ClothingAnalysis, Provider: MockProvider, Model: MockModel, Outcome: "ok", Latency: latency, Attempts: 1,
	})
	outcome := "ok"
	if disabled != "" {
		outcome = "disabled"
	}
	a.c.Monitor.RecordRequest(ctx, ai.RequestRecord{
		Feature: ai.ClothingAnalysis, Provider: MockProvider, Model: MockModel, Outcome: outcome, Reason: disabled, Latency: &latency,
	})
	return Analysis{Detection: detection, Provider: MockProvider, Model: MockModel, Version: MockVersion}
}

func (a *Analyzer) withProvider(ctx context.Context, r Request, provider string) (Analysis, error) {
	started := time.Now()
	picture, err := a.prepare(ctx, r.File, provider, started)
	if err != nil {
		return Analysis{}, err
	}
	if err := a.blurred(ctx, picture, provider, started); err != nil {
		return Analysis{}, err
	}
	charge, err := a.charge(ctx, r.UserID, provider, started)
	if err != nil {
		return Analysis{}, err
	}
	analysis, err := a.ask(ctx, picture, provider, started)
	var failure *Failure
	switch {
	case err == nil:
		analysis.GiveBack = func(ctx context.Context, reason string) { a.c.Quotas.Refund(ctx, charge, reason) }
		return analysis, nil
	case errors.As(err, &failure) && failure.Billable:
	case errors.As(err, &failure):
		a.c.Quotas.Refund(ctx, charge, failure.refund)
	default:
		a.c.Quotas.Refund(ctx, charge, "internal_error")
	}
	return Analysis{}, err
}

// request tells the monitoring how a request to the provider's route ended.
func (a *Analyzer) request(ctx context.Context, provider string, started time.Time, outcome, reason string, billable bool) {
	latency := time.Since(started)
	a.c.Monitor.RecordRequest(ctx, ai.RequestRecord{
		Feature: ai.ClothingAnalysis, Provider: provider, Model: a.c.Settings.Model, Outcome: outcome, Reason: reason,
		Billable: billable, Latency: &latency,
	})
}

// prepare makes what leaves the server: the picture upright, without
// metadata, bounded.
func (a *Analyzer) prepare(ctx context.Context, data []byte, provider string, started time.Time) (imaging.VisionInput, error) {
	picture, err := a.c.Pictures.PrepareVision(ctx, data, a.c.Settings.MaxSide)
	if errors.Is(err, imaging.ErrBusy) {
		return imaging.VisionInput{}, err
	}
	if err != nil {
		a.request(ctx, provider, started, ImageRejected, "unprocessable_image", false)
		return imaging.VisionInput{}, &Failure{Kind: ImageRejected, refund: "unprocessable_image"}
	}
	return picture, nil
}

// blurred refuses a strongly blurred photo as unclear without asking the
// model.
func (a *Analyzer) blurred(ctx context.Context, picture imaging.VisionInput, provider string, started time.Time) error {
	if Sharpness(Canvas{Width: picture.CanvasWidth, Height: picture.CanvasHeight, RGB: picture.Canvas}) < MinSharpness {
		a.request(ctx, provider, started, NotAGarment, "blurry_precheck", false)
		return &Failure{Kind: NotAGarment, Subject: Unclear}
	}
	return nil
}

// charge takes the day's unit, just before the provider. A refund goes to
// the day that was charged.
func (a *Analyzer) charge(ctx context.Context, userID, provider string, started time.Time) (quota.Charge, error) {
	charge, err := a.c.Quotas.Charge(ctx, userID, ai.ClothingAnalysis, provider)
	if err != nil {
		return quota.Charge{}, err
	}
	if !charge.Allowed {
		a.request(ctx, provider, started, QuotaExceeded, "", false)
		return quota.Charge{}, &Failure{Kind: QuotaExceeded, RetryAfter: charge.RetryAfter}
	}
	return charge, nil
}

// ask asks the provider about a prepared picture (its time limit and the
// one safe retry are the client's), validates the answer and checks its
// colour. A failure the provider is billed for is Billable; for any other,
// refund names why for the monitoring.
func (a *Analyzer) ask(ctx context.Context, picture imaging.VisionInput, provider string, started time.Time) (Analysis, error) {
	settings := a.c.Settings
	result, err := a.c.Client.AnalyzeImage(ctx, ai.ClothingAnalysis, GarmentRequest(picture, settings.MaxSide, ai.VisionOptions{
		GeminiMediaResolution: settings.GeminiMediaResolution, GeminiThinkingLevel: settings.GeminiThinkingLevel,
		OpenAIDetail: settings.OpenAIDetail,
	}))
	if err != nil {
		var providerErr *ai.Error
		if !errors.As(err, &providerErr) {
			a.request(ctx, provider, started, "internal_error", "internal_error", false)
			return Analysis{}, fmt.Errorf("vision: analyse the picture: %w", err)
		}
		if providerErr.Kind == ai.ContentFiltered {
			// The provider looked at the photo and refused it: charged, as
			// a rejection is.
			a.request(ctx, provider, started, ImageRejected, "content_filtered", true)
			return Analysis{}, &Failure{Kind: ImageRejected, Billable: true}
		}
		reason := "provider_" + string(providerErr.Kind)
		a.request(ctx, provider, started, AIUnavailable, reason, false)
		return Analysis{}, &Failure{Kind: AIUnavailable, refund: reason}
	}
	model := result.Metadata.Model

	// The validation: the only way a model's answer reaches the database.
	interpretation, err := Interpret(result.Output)
	if err != nil {
		a.request(ctx, provider, started, AIUnavailable, "invalid_output", false)
		a.c.Log.WarnContext(ctx, "ai.vision.invalid_output", "provider", provider, "model", model, "version", AnalysisVersion, "reason", err.Error())
		return Analysis{}, &Failure{Kind: AIUnavailable, refund: "invalid_output"}
	}
	if !interpretation.Garment {
		a.request(ctx, provider, started, NotAGarment, interpretation.Subject, true)
		return Analysis{}, &Failure{Kind: NotAGarment, Subject: interpretation.Subject, Billable: true}
	}

	// The colour check: the pixels may only lower the colour's confidence.
	attributes := interpretation.Attributes
	check := CheckColor(picture, attributes.Colors)
	a.c.Log.InfoContext(ctx, "ai.vision.result", "provider", provider, "model", model, "version", AnalysisVersion, "colorVerdict", check.Verdict)
	a.request(ctx, provider, started, "ok", "", true)

	return Analysis{
		Detection: Detection{
			Category: attributes.Category, Subcategory: attributes.Subcategory, Colors: attributes.Colors, Pattern: attributes.Pattern,
			Material: attributes.Material, SleeveLength: attributes.SleeveLength, Fit: attributes.Fit, Style: attributes.Style,
			Season: attributes.Season, Gender: attributes.Gender, Formality: attributes.Formality,
			Confidence: PresentConfidences(interpretation.RawConfidence, check.ConfidenceCap),
		},
		Provider: provider, Model: model, Version: AnalysisVersion, RawConfidences: interpretation.RawConfidence,
	}, nil
}

// GarmentRequest is what the model is asked about a prepared picture: the
// versioned instruction, the strict schema, the token limit and the
// provider's picture settings. The time limit is the client's (the
// evaluation sets its own).
func GarmentRequest(picture imaging.VisionInput, maxSide int, options ai.VisionOptions) ai.VisionRequest {
	tokens := MaxOutputTokens
	return ai.VisionRequest{
		Image: picture.JPEG, MimeType: "image/jpeg", MaxSide: maxSide, Instruction: Instruction,
		JSONSchema: &ai.Schema{Name: "garment_analysis", Schema: Schema}, MaxOutputTokens: &tokens, Options: options,
	}
}

// CheckColor is the colour check of a prepared picture: the primary colour
// against the picture's centre (the Next.js crossCheckPrimaryColor).
func CheckColor(picture imaging.VisionInput, colors []string) ColorCheck {
	if len(colors) == 0 {
		return JudgeColor("", nil)
	}
	sample, err := imaging.CentreSample(picture.JPEG, CentreOf(picture.Width, picture.Height), CentreSampleSide, CentreSampleSide)
	if err != nil {
		limit := weakMaxConfidence
		return ColorCheck{Verdict: ColorWeak, ConfidenceCap: &limit}
	}
	return JudgeColor(colors[0], ColorShares(sample))
}
