package app_test

import (
	"testing"

	"lookly/internal/ai"
	"lookly/internal/app"
	"lookly/internal/config"
	"lookly/internal/vision"
)

// The purchase checks' analyzer (docs/plan/BA2.md) is the garment
// analysis's, charged to its own part and Strict; the development mock may
// analyse only on a server that is not deployed.
func TestTheCheckAnalyzerIsStrictAndRefusesTheMockWhenDeployed(t *testing.T) {
	t.Parallel()
	base := vision.AnalyzerConfig{Settings: config.AIVision{Provider: config.AIOpenAI, Model: "m"}}
	for env, mock := range map[config.Env]bool{
		config.Development: true, config.Test: true, config.Staging: false, config.Production: false,
	} {
		got := app.CheckAnalyzer(env, base)
		if got.Feature != ai.PurchaseCheck || !got.Strict || got.MockAllowed != mock || got.Settings != base.Settings {
			t.Errorf("%s: %+v", env, got)
		}
	}
}
