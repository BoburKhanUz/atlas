package vision_test

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"testing"

	"lookly/internal/ai"
	"lookly/internal/config"
	"lookly/internal/vision"
)

// realVision is a provider that must not be asked.
type realVision struct{ asked int }

func (v *realVision) VisionProvider() (string, string) { return config.AIOpenAI, "gpt-test" }
func (v *realVision) AnalyzeImage(context.Context, ai.Feature, ai.VisionRequest) (ai.VisionResult, error) {
	v.asked++
	return ai.VisionResult{}, context.Canceled
}

type seen struct {
	requests []ai.RequestRecord
}

func (s *seen) RecordCall(context.Context, ai.CallRecord) {}
func (s *seen) RecordRequest(_ context.Context, r ai.RequestRecord) {
	s.requests = append(s.requests, r)
}

// The owner's switch (P1.4): off, the clothing is still analysed, without
// AI (the mock analysis), and the monitoring says why; the provider is not
// asked, even with the server's own switch on.
func TestTheOwnersSwitchAnalysesWithoutAI(t *testing.T) {
	t.Parallel()
	provider, monitor := &realVision{}, &seen{}
	a := vision.NewAnalyzer(vision.AnalyzerConfig{
		Client: provider, Monitor: monitor,
		Rollout: config.AIRollout{Vision: true, Percent: 100},
		Allowed: func(context.Context) bool { return false },
		Log:     slog.New(slog.NewTextHandler(io.Discard, nil)),
	})
	admission, err := a.Admit(context.Background(), "u1", nil)
	if err != nil || !admission.Mock || admission.Disabled != ai.AdminDisabled || admission.Charge.Allowed {
		t.Fatalf("admission %+v, err %v", admission, err)
	}
	got, err := a.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", HintName: "shirt.jpg", Mock: admission.Mock})
	if err != nil || got.Provider != vision.MockProvider || got.Used || provider.asked != 0 {
		t.Fatalf("analysis %+v, err %v, provider asked %d times", got, err, provider.asked)
	}
	if len(monitor.requests) != 1 || monitor.requests[0].Outcome != "disabled" || monitor.requests[0].Reason != ai.AdminDisabled {
		t.Errorf("requests %+v", monitor.requests)
	}
}

// mockVision is the development mock provider.
type mockVision struct{ realVision }

func (v *mockVision) VisionProvider() (string, string) { return config.AIMock, "mock" }

// Strict (the buying advisor's checks, docs/plan/BA2.md): an analysis is
// the provider's or none. The owner's switch, the rollout, and the mock
// where it may not analyse refuse it (AI_UNAVAILABLE, Final, nothing held),
// told to the monitoring under the analyzer's part; the mock analyses where
// it may.
func TestAStrictAnalysisIsTheProvidersOrNone(t *testing.T) {
	t.Parallel()
	discard := slog.New(slog.NewTextHandler(io.Discard, nil))
	open := config.AIRollout{Vision: true, Percent: 100}
	on := func(context.Context) bool { return true }
	off := func(context.Context) bool { return false }
	for _, c := range []struct {
		name        string
		client      vision.VisionClient
		rollout     config.AIRollout
		allowed     func(context.Context) bool
		mockAllowed bool
		refund      string // "" when admitted for the mock
	}{
		{"the owner's switch off", &realVision{}, open, off, true, ai.AdminDisabled},
		{"the rollout leaves the user out", &realVision{}, config.AIRollout{Vision: false, Percent: 100}, on, true, ai.FeatureDisabled},
		{"the mock on a deployed server", &mockVision{}, open, on, false, vision.MockProviderRefused},
		{"the mock in development", &mockVision{}, open, on, true, ""},
	} {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			monitor := &seen{}
			a := vision.NewAnalyzer(vision.AnalyzerConfig{
				Client: c.client, Monitor: monitor, Rollout: c.rollout, Allowed: c.allowed, Log: discard,
				Feature: ai.PurchaseCheck, Strict: true, MockAllowed: c.mockAllowed,
			})
			for what, admit := range map[string]func() (vision.Admission, error){
				"admit":       func() (vision.Admission, error) { return a.Admit(context.Background(), "u1", nil) },
				"admit again": func() (vision.Admission, error) { return a.AdmitAgain(context.Background(), "u1") },
			} {
				admission, err := admit()
				if c.refund == "" {
					if err != nil || !admission.Mock {
						t.Errorf("%s: %+v, %v", what, admission, err)
					}
					continue
				}
				var f *vision.Failure
				if !errors.As(err, &f) || f.Kind != vision.AIUnavailable || !f.Final || f.Refund != c.refund || admission.Charge.Allowed {
					t.Errorf("%s: %+v, %v", what, admission, err)
				}
			}
			if c.refund == "" {
				if len(monitor.requests) != 0 {
					t.Errorf("requests %+v", monitor.requests)
				}
			} else {
				if len(monitor.requests) != 2 {
					t.Fatalf("requests %+v", monitor.requests)
				}
				for _, r := range monitor.requests {
					if r.Feature != ai.PurchaseCheck || r.Outcome != "disabled" || r.Reason != c.refund {
						t.Errorf("request %+v", r)
					}
				}
			}

			// A check admitted for the mock (it holds no unit) is analysed
			// by the mock only where the mock may analyse: a deployed
			// server refuses it, whatever the admission said.
			monitor.requests = nil
			stored, err := a.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", HintName: "shirt.jpg", Mock: true})
			if c.mockAllowed {
				if err != nil || stored.Used || stored.Provider != config.AIMock {
					t.Errorf("a check stored for the mock where it may analyse: %+v, %v", stored, err)
				}
				return
			}
			var f *vision.Failure
			if !errors.As(err, &f) || f.Kind != vision.AIUnavailable || !f.Final || f.Refund != vision.MockProviderRefused {
				t.Errorf("a check stored for the mock on a deployed server: %+v, %v", stored, err)
			}
			if len(monitor.requests) != 1 || monitor.requests[0].Outcome != "disabled" || monitor.requests[0].Reason != vision.MockProviderRefused {
				t.Errorf("requests %+v", monitor.requests)
			}
		})
	}
}

// A check admitted for the provider whose user the owner's switch leaves
// out by the time it is analysed is refused, its unit to be given back
// (the provider is not asked, the mock does not analyse it).
func TestAStrictAnalysisSwitchedOffAfterItsAdmissionIsRefused(t *testing.T) {
	t.Parallel()
	provider, monitor := &realVision{}, &seen{}
	a := vision.NewAnalyzer(vision.AnalyzerConfig{
		Client: provider, Monitor: monitor, Rollout: config.AIRollout{Vision: true, Percent: 100},
		Allowed: func(context.Context) bool { return false }, Log: slog.New(slog.NewTextHandler(io.Discard, nil)),
		Feature: ai.PurchaseCheck, Strict: true, MockAllowed: true,
	})
	_, err := a.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", HintName: "shirt.jpg"})
	var f *vision.Failure
	if !errors.As(err, &f) || f.Kind != vision.AIUnavailable || !f.Final || f.Billable || provider.asked != 0 {
		t.Fatalf("analysis: %v, asked %d", err, provider.asked)
	}
	// Not Strict: the mock analyses it, the unit not used.
	plain := vision.NewAnalyzer(vision.AnalyzerConfig{
		Client: provider, Monitor: monitor, Rollout: config.AIRollout{Vision: true, Percent: 100},
		Allowed: func(context.Context) bool { return false }, Log: slog.New(slog.NewTextHandler(io.Discard, nil)),
	})
	got, err := plain.AnalyzeStored(context.Background(), vision.Stored{UserID: "u1", HintName: "shirt.jpg"})
	if err != nil || got.Provider != vision.MockProvider || got.Used {
		t.Errorf("not strict: %+v, %v", got, err)
	}
}
