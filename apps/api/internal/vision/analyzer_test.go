package vision_test

import (
	"context"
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
	got, err := a.Analyze(context.Background(), vision.Request{UserID: "u1", HintName: "shirt.jpg"})
	if err != nil || got.Provider != vision.MockProvider || provider.asked != 0 {
		t.Fatalf("analysis %+v, err %v, provider asked %d times", got, err, provider.asked)
	}
	if len(monitor.requests) != 1 || monitor.requests[0].Outcome != "disabled" || monitor.requests[0].Reason != ai.AdminDisabled {
		t.Errorf("requests %+v", monitor.requests)
	}
}
