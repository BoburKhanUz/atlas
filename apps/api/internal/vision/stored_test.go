package vision_test

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"image"
	"image/color"
	"image/png"
	"io"
	"log/slog"
	"math/rand/v2"
	"slices"
	"testing"
	"time"

	"lookly/internal/ai"
	"lookly/internal/config"
	"lookly/internal/imaging"
	"lookly/internal/quota"
	"lookly/internal/vision"
)

// The upload's analysis in two parts (docs/plan/B12.md): the admission in
// the request (route, blur check, the day's unit) and the analysis of the
// stored picture in the worker, which never charges or refunds.

// answering is a provider that gives its answers in turn.
type answering struct {
	answers []func() (ai.VisionResult, error)
	asked   int
}

func (v *answering) VisionProvider() (string, string) { return config.AIOpenAI, "gpt-test" }
func (v *answering) AnalyzeImage(ctx context.Context, _ ai.Feature, r ai.VisionRequest) (ai.VisionResult, error) {
	if err := r.Permit.Check(ctx); err != nil {
		return ai.VisionResult{}, err
	}
	v.asked++
	if len(v.answers) == 0 {
		return ai.VisionResult{}, errors.New("not asked for")
	}
	answer := v.answers[0]
	v.answers = v.answers[1:]
	return answer()
}

func output(t *testing.T, v map[string]any) func() (ai.VisionResult, error) {
	t.Helper()
	text, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	return func() (ai.VisionResult, error) {
		return ai.VisionResult{Output: text, Metadata: ai.Metadata{Provider: config.AIOpenAI, Model: "gpt-test"}}, nil
	}
}

func fails(kind ai.Kind) func() (ai.VisionResult, error) {
	return func() (ai.VisionResult, error) {
		return ai.VisionResult{}, &ai.Error{Kind: kind, Provider: config.AIOpenAI}
	}
}

// counting is the day's quota, counted.
type counting struct {
	used, limit, refunds int
}

func (q *counting) Charge(context.Context, string, ai.Feature, string) (quota.Charge, error) {
	if q.used >= q.limit {
		return quota.Charge{Used: q.used, Limit: q.limit, RetryAfter: 90 * time.Second}, nil
	}
	q.used++
	return quota.Charge{Allowed: true, Used: q.used, Limit: q.limit}, nil
}
func (q *counting) Refund(context.Context, quota.Charge, string) { q.refunds++ }

type parts struct {
	provider *answering
	quotas   *counting
	monitor  *seen
	allowed  bool
	// consented is what the consent check answers.
	consented func(user string) (bool, error)
	analyzer  *vision.Analyzer
}

func newParts(t *testing.T, rollout config.AIRollout, answers ...func() (ai.VisionResult, error)) *parts {
	t.Helper()
	p := &parts{provider: &answering{answers: answers}, quotas: &counting{limit: 50}, monitor: &seen{}, allowed: true}
	p.consented = func(string) (bool, error) { return true, nil }
	p.analyzer = vision.NewAnalyzer(vision.AnalyzerConfig{
		Client: p.provider, Quotas: p.quotas, Pictures: imaging.NewProcessor(1), Monitor: p.monitor,
		Settings: config.AIVision{Provider: config.AIOpenAI, Model: "gpt-test", MaxSide: 1024},
		Rollout:  rollout, Allowed: func(context.Context) bool { return p.allowed },
		Consented: func(_ context.Context, user string) (bool, error) { return p.consented(user) },
		Log:       slog.New(slog.NewTextHandler(io.Discard, nil)),
	})
	return p
}

var everyone = config.AIRollout{Vision: true, Percent: 100}

// sharp is a 600×800 photo with detail (it passes the blur check), blue.
func sharp(t *testing.T) []byte {
	t.Helper()
	random := rand.New(rand.NewPCG(1, 2))
	img := image.NewNRGBA(image.Rect(0, 0, 600, 800))
	for y := range 800 {
		for x := range 600 {
			d := random.IntN(41) - 20
			img.Set(x, y, color.NRGBA{uint8(37 + d/2), uint8(99 + d), uint8(235 + d/2), 255})
		}
	}
	return encoded(t, img)
}

// flat has no detail at all: too blurry to analyse.
func flat(t *testing.T) []byte {
	t.Helper()
	img := image.NewNRGBA(image.Rect(0, 0, 600, 800))
	for i := range img.Pix {
		img.Pix[i] = 200
	}
	return encoded(t, img)
}

func encoded(t *testing.T, img image.Image) []byte {
	t.Helper()
	var b bytes.Buffer
	if err := png.Encode(&b, img); err != nil {
		t.Fatal(err)
	}
	return b.Bytes()
}

func confidence(v float64) map[string]float64 {
	out := map[string]float64{}
	for _, k := range vision.ConfidenceKeys {
		out[k] = v
	}
	return out
}

func jeansAnswer() map[string]any {
	return map[string]any{
		"subject": "single_garment", "category": "pants", "subcategory": "jeans", "colors": []string{"blue"}, "pattern": "denim",
		"material": "denim", "sleeveLength": nil, "fit": "slim", "style": "casual", "season": []string{"spring"}, "gender": "unisex",
		"formality": "casual", "confidence": confidence(0.91),
	}
}

func notOneAnswer(subject string) map[string]any {
	return map[string]any{
		"subject": subject, "category": nil, "subcategory": nil, "colors": []string{}, "pattern": nil, "material": nil,
		"sleeveLength": nil, "fit": nil, "style": nil, "season": []string{}, "gender": nil, "formality": nil, "confidence": confidence(0),
	}
}

func failureOf(t *testing.T, err error) *vision.Failure {
	t.Helper()
	var failure *vision.Failure
	if !errors.As(err, &failure) {
		t.Fatalf("not a refusal: %v", err)
	}
	return failure
}

// A photo admitted for the provider holds one of the day's units; the
// provider is not asked in the request.
func TestAnAdmittedPhotoHoldsTheDaysUnit(t *testing.T) {
	t.Parallel()
	p := newParts(t, everyone)
	admission, err := p.analyzer.Admit(context.Background(), "u1", sharp(t))
	if err != nil || admission.Mock || !admission.Charge.Allowed || admission.Charge.Used != 1 {
		t.Fatalf("admission %+v, %v", admission, err)
	}
	if p.quotas.used != 1 || p.quotas.refunds != 0 || p.provider.asked != 0 || len(p.monitor.requests) != 0 {
		t.Errorf("used %d, refunds %d, asked %d, requests %+v", p.quotas.used, p.quotas.refunds, p.provider.asked, p.monitor.requests)
	}
}

// What needs only the photo is refused in the request, as before: an
// unreadable picture, a blurred photo, the day's analyses used up. None
// of them holds a unit.
func TestTheAdmissionRefusesWhatThePhotoAloneShows(t *testing.T) {
	t.Parallel()
	p := newParts(t, everyone)
	_, err := p.analyzer.Admit(context.Background(), "u1", []byte("not a picture"))
	if f := failureOf(t, err); f.Kind != vision.ImageRejected || f.Billable {
		t.Errorf("unreadable: %+v", f)
	}
	_, err = p.analyzer.Admit(context.Background(), "u1", flat(t))
	if f := failureOf(t, err); f.Kind != vision.NotAGarment || f.Subject != vision.Unclear || f.Billable {
		t.Errorf("blurred: %+v", f)
	}
	if p.quotas.used != 0 {
		t.Errorf("%d units taken", p.quotas.used)
	}
	p.quotas.used = p.quotas.limit
	_, err = p.analyzer.Admit(context.Background(), "u1", sharp(t))
	if f := failureOf(t, err); f.Kind != vision.QuotaExceeded || f.RetryAfter != 90*time.Second {
		t.Errorf("used up: %+v", f)
	}
	var outcomes []string
	for _, r := range p.monitor.requests {
		outcomes = append(outcomes, r.Outcome+"/"+r.Reason)
	}
	if want := []string{"image_rejected/unprocessable_image", "not_a_garment/blurry_precheck", "quota_exceeded/"}; !slices.Equal(outcomes, want) {
		t.Errorf("requests %v, want %v", outcomes, want)
	}
	if p.provider.asked != 0 {
		t.Errorf("the provider was asked %d times", p.provider.asked)
	}
}

// A user the owner's switch, the rollout or the mock provider leaves out
// is admitted for the mock: no unit, no blur check.
func TestTheMockIsAdmittedWithoutAUnit(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		rollout  config.AIRollout
		allowed  bool
		disabled string
	}{
		"the owner's switch off": {everyone, false, ai.AdminDisabled},
		"the feature off":        {config.AIRollout{Percent: 100}, true, ai.FeatureDisabled},
		"outside the rollout":    {config.AIRollout{Vision: true, Percent: 0}, true, ai.RolloutNotSelected},
	} {
		p := newParts(t, c.rollout)
		p.allowed = c.allowed
		admission, err := p.analyzer.Admit(context.Background(), "u1", flat(t))
		if err != nil || !admission.Mock || admission.Disabled != c.disabled || admission.Charge.Allowed || p.quotas.used != 0 {
			t.Errorf("%s: admission %+v, %v, used %d", name, admission, err, p.quotas.used)
		}
	}
}

// The stored picture analysed by the provider: the attributes, and the
// unit the admission took stays used. Nothing is charged or refunded here.
func TestAStoredPictureIsAnalysedWithTheAdmissionsUnit(t *testing.T) {
	t.Parallel()
	p := newParts(t, everyone, output(t, jeansAnswer()))
	got, err := p.analyzer.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", Master: sharp(t), HintName: "shirt.jpg"})
	if err != nil || !got.Used || got.Provider != config.AIOpenAI || got.Model != "gpt-test" || got.Version != vision.AnalysisVersion {
		t.Fatalf("analysis %+v, %v", got, err)
	}
	if got.Detection.Category != "pants" || got.Detection.Subcategory == nil || *got.Detection.Subcategory != "jeans" || !slices.Equal(got.Detection.Colors, []string{"blue"}) {
		t.Errorf("detection %+v", got.Detection)
	}
	if p.quotas.used != 0 || p.quotas.refunds != 0 || p.provider.asked != 1 {
		t.Errorf("used %d, refunds %d, asked %d", p.quotas.used, p.quotas.refunds, p.provider.asked)
	}
	if len(p.monitor.requests) != 1 || p.monitor.requests[0].Outcome != "ok" || !p.monitor.requests[0].Billable {
		t.Errorf("requests %+v", p.monitor.requests)
	}
}

// A refusal of the stored picture says whether the provider looked at it
// (the unit stays used) or not (the caller gives it back), and whether the
// provider answered, so that asking again is no free retry (final,
// answered); it never charges or refunds by itself.
func TestAStoredPicturesRefusalSaysWhetherItsUnitWasUsed(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		answer   func() (ai.VisionResult, error)
		kind     string
		subject  string
		billable bool
		reason   string
		final    bool
	}{
		"several garments":   {output(t, notOneAnswer(vision.MultipleGarments)), vision.NotAGarment, vision.MultipleGarments, true, vision.MultipleGarments, false},
		"no garment":         {output(t, notOneAnswer(vision.NoGarment)), vision.NotAGarment, vision.NoGarment, true, vision.NoGarment, false},
		"filtered":           {fails(ai.ContentFiltered), vision.ImageRejected, "", true, "content_filtered", false},
		"the provider down":  {fails(ai.Unavailable), vision.AIUnavailable, "", false, "provider_unavailable", false},
		"a broken contract":  {output(t, map[string]any{"subject": "single_garment"}), vision.AIUnavailable, "", false, "invalid_output", true},
		"a malformed answer": {fails(ai.MalformedResponse), vision.AIUnavailable, "", false, "provider_malformed_response", true},
		"a timed-out answer": {fails(ai.Timeout), vision.AIUnavailable, "", false, "provider_timeout", false},
	} {
		p := newParts(t, everyone, c.answer)
		_, err := p.analyzer.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", Master: sharp(t)})
		f := failureOf(t, err)
		// A unit the provider was not billed for goes back with a reason.
		refund := c.reason
		if c.billable {
			refund = ""
		}
		if f.Kind != c.kind || f.Subject != c.subject || f.Billable != c.billable || f.Refund != refund || f.Final != c.final || f.Answered != c.final {
			t.Errorf("%s: %+v", name, f)
		}
		if p.quotas.used != 0 || p.quotas.refunds != 0 {
			t.Errorf("%s: used %d, refunds %d", name, p.quotas.used, p.quotas.refunds)
		}
		if len(p.monitor.requests) != 1 || p.monitor.requests[0].Reason != c.reason || p.monitor.requests[0].Billable != c.billable {
			t.Errorf("%s: requests %+v", name, p.monitor.requests)
		}
	}
}

// An unexpected failure is the server's (worth trying again), not a
// refusal; a stored picture that cannot be read is refused without
// asking the provider, and its unit was not used.
func TestAStoredPictureThatCannotBeAnalysed(t *testing.T) {
	t.Parallel()
	p := newParts(t, everyone, func() (ai.VisionResult, error) { return ai.VisionResult{}, errors.New("a bug") })
	_, err := p.analyzer.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", Master: sharp(t)})
	var failure *vision.Failure
	if err == nil || errors.As(err, &failure) {
		t.Errorf("an unexpected failure: %v", err)
	}
	p = newParts(t, everyone)
	_, err = p.analyzer.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", Master: []byte("not a picture")})
	if f := failureOf(t, err); f.Kind != vision.ImageRejected || f.Billable || p.provider.asked != 0 {
		t.Errorf("unreadable: %+v, asked %d", f, p.provider.asked)
	}
	if p.quotas.used != 0 || p.quotas.refunds != 0 {
		t.Errorf("used %d, refunds %d", p.quotas.used, p.quotas.refunds)
	}
}

// The mock analyses an upload admitted for it from what the upload kept,
// as it would have in the request. One admitted for the provider is
// analysed by the mock when the owner's switch is off by then; its unit
// was not used.
func TestTheMockAnalysesAStoredUploadFromWhatItKept(t *testing.T) {
	t.Parallel()
	sample := bytes.Repeat([]byte{40, 90, 230}, imaging.SampleSide*imaging.SampleSide)
	want := vision.Mock(sample, "blue-jeans.jpg")

	p := newParts(t, config.AIRollout{Vision: true, Percent: 0})
	got, err := p.analyzer.AnalyzeStored(context.Background(), vision.Stored{
		UserID: "u1", Master: []byte("never read"), Sample: sample, HintName: "blue-jeans.jpg", Mock: true,
	})
	if err != nil || got.Used || got.Provider != vision.MockProvider || got.Detection.Category != want.Category || !slices.Equal(got.Detection.Colors, want.Colors) {
		t.Fatalf("mock analysis %+v, %v; want %+v", got, err, want)
	}
	if len(p.monitor.requests) != 1 || p.monitor.requests[0].Outcome != "disabled" || p.monitor.requests[0].Reason != ai.RolloutNotSelected {
		t.Errorf("requests %+v", p.monitor.requests)
	}

	// Admitted for the mock, it stays with the mock when the rollout takes
	// the user by now: it holds no unit.
	p = newParts(t, everyone)
	got, err = p.analyzer.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", Master: sharp(t), Sample: sample, HintName: "blue-jeans.jpg", Mock: true})
	if err != nil || got.Used || got.Provider != vision.MockProvider || p.provider.asked != 0 {
		t.Fatalf("admitted for the mock: %+v, %v, asked %d", got, err, p.provider.asked)
	}
	if len(p.monitor.requests) != 1 || p.monitor.requests[0].Outcome != "ok" {
		t.Errorf("requests %+v", p.monitor.requests)
	}

	p = newParts(t, everyone)
	p.allowed = false
	got, err = p.analyzer.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", Master: sharp(t), Sample: sample, HintName: "blue-jeans.jpg"})
	if err != nil || got.Used || got.Provider != vision.MockProvider || p.provider.asked != 0 {
		t.Fatalf("switched off since: %+v, %v, asked %d", got, err, p.provider.asked)
	}
	if p.quotas.used != 0 || p.quotas.refunds != 0 {
		t.Errorf("used %d, refunds %d", p.quotas.used, p.quotas.refunds)
	}
}

// A failed upload is admitted again for the provider with a new unit of
// the day, without its photo (it passed the blur check when it was sent);
// the day's analyses used up refuse it; the mock takes it without a unit.
func TestAFailedUploadIsAdmittedAgain(t *testing.T) {
	t.Parallel()
	p := newParts(t, everyone)
	admission, err := p.analyzer.AdmitAgain(context.Background(), "u1")
	if err != nil || admission.Mock || !admission.Charge.Allowed || p.quotas.used != 1 || p.provider.asked != 0 {
		t.Fatalf("admission %+v, %v, used %d, asked %d", admission, err, p.quotas.used, p.provider.asked)
	}
	p.quotas.used = p.quotas.limit
	_, err = p.analyzer.AdmitAgain(context.Background(), "u1")
	if f := failureOf(t, err); f.Kind != vision.QuotaExceeded || f.RetryAfter != 90*time.Second {
		t.Errorf("used up: %+v", f)
	}

	p = newParts(t, everyone)
	p.allowed = false
	admission, err = p.analyzer.AdmitAgain(context.Background(), "u1")
	if err != nil || !admission.Mock || admission.Disabled != ai.AdminDisabled || admission.Charge.Allowed || p.quotas.used != 0 {
		t.Errorf("the owner's switch off: %+v, %v, used %d", admission, err, p.quotas.used)
	}
}

// An admission whose upload was not kept gives its unit back; the mock's
// holds none.
func TestAReleasedAdmissionGivesItsUnitBack(t *testing.T) {
	t.Parallel()
	p := newParts(t, everyone)
	admission, err := p.analyzer.Admit(context.Background(), "u1", sharp(t))
	if err != nil {
		t.Fatal(err)
	}
	p.analyzer.Release(context.Background(), admission, "upload_failed")
	if p.quotas.refunds != 1 {
		t.Errorf("%d refunds", p.quotas.refunds)
	}
	p.analyzer.Release(context.Background(), vision.Admission{Mock: true}, "upload_failed")
	if p.quotas.refunds != 1 {
		t.Errorf("the mock's admission: %d refunds", p.quotas.refunds)
	}
}

// A user who withdrew a consent (or was blocked) after the upload: nothing
// is sent, the unit goes back and the job does not try again. When the
// consent cannot be read nothing is sent either, and the job tries again.
func TestAStoredPictureIsNotSentWithoutTheUsersConsent(t *testing.T) {
	t.Parallel()
	p := newParts(t, everyone, output(t, jeansAnswer()))
	p.consented = func(user string) (bool, error) { return user != "u1", nil }
	_, err := p.analyzer.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", Master: sharp(t)})
	if f := failureOf(t, err); f.Kind != vision.AIUnavailable || f.Billable || !f.Final || f.Refund != ai.ConsentMissing || f.Answered {
		t.Errorf("without the consent: %+v", f)
	}
	if len(p.monitor.requests) != 1 || p.monitor.requests[0].Outcome != "disabled" || p.monitor.requests[0].Reason != ai.ConsentMissing || p.monitor.requests[0].Billable {
		t.Errorf("requests %+v", p.monitor.requests)
	}

	down := errors.New("the database is down")
	p.consented = func(string) (bool, error) { return true, down }
	_, err = p.analyzer.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", Master: sharp(t)})
	var failure *vision.Failure
	if !errors.Is(err, down) || errors.As(err, &failure) {
		t.Errorf("the consent not read: %v, want an error worth trying again", err)
	}
	if p.provider.asked != 0 {
		t.Fatalf("the provider was asked %d times", p.provider.asked)
	}

	// Another user's work is not touched.
	p.consented = func(user string) (bool, error) { return user != "u1", nil }
	if _, err := p.analyzer.AnalyzeStored(context.Background(), vision.Stored{UserID: "u2", Master: sharp(t)}); err != nil || p.provider.asked != 1 {
		t.Errorf("a consenting user: %v, asked %d", err, p.provider.asked)
	}
}
