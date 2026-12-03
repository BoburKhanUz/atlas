package config_test

import (
	"encoding/json"
	"fmt"
	"strings"
	"testing"

	"lookly/internal/config"
	"lookly/internal/golden"
)

// The owner's decision since the Next.js answers were recorded (docs/plan
// README, B6 and B9; 2026-11-27): a deployed server (production or staging)
// uses OpenAI only, because Gemini's terms forbid apps likely to be used by
// people under 18. Gemini stays a provider for development and for the
// offline evaluation. The recorded vectors stay as they were recorded; the
// ones this decision changes are restated here, each by name, and the rule
// has vectors of its own. Expected texts are written out, not taken from
// the code.
const (
	wantLLMSetInProduction    = "AI_LLM_PROVIDER must be set in production (openai)"
	wantVisionSetInProduction = "AI_VISION_PROVIDER must be set in production (openai)"
	wantDeployedApproved      = "AI_APPROVED_PROVIDERS may list only openai in production or staging"
	wantDeployedApprovedEmpty = "AI_APPROVED_PROVIDERS must list at least one provider (leave it unset for the default: openai)"
)

// wantNoGemini is the refusal of Gemini in a role on a deployed server.
func wantNoGemini(variable string) string {
	return variable + "=gemini is not allowed in production or staging (openai only)"
}

// aiCase is one vector of testdata/golden/ai-config.json.
type aiCase = struct {
	Name     string            `json:"name"`
	Env      map[string]string `json:"env"`
	OK       bool              `json:"ok"`
	Config   json.RawMessage   `json:"config"`
	Error    string            `json:"error"`
	Variable string            `json:"variable"`
}

// aiRestatement is what the decision makes of a recorded vector: a refusal,
// or the recorded configuration with these fields changed.
type aiRestatement struct {
	variable, error string
	change          func(config map[string]any)
}

func refusedAs(variable, message string) aiRestatement {
	return aiRestatement{variable: variable, error: message}
}

// approvedOpenAIOnly is the recorded configuration with the deployed
// default of the approved providers.
func approvedOpenAIOnly(config map[string]any) { config["approvedProviders"] = []any{"openai"} }

// aiRestated are the recorded production vectors the decision changes.
var aiRestated = map[string]aiRestatement{
	"nothing set, production":                                               refusedAs("AI_LLM_PROVIDER", wantLLMSetInProduction),
	"production, mock acknowledged, nothing else":                           refusedAs("AI_LLM_PROVIDER", wantLLMSetInProduction),
	"production, both mocks named and acknowledged":                         {change: approvedOpenAIOnly},
	"production, real text and vision":                                      refusedAs("AI_LLM_PROVIDER", wantNoGemini("AI_LLM_PROVIDER")),
	"production, real text, mock vision":                                    refusedAs("AI_LLM_PROVIDER", wantNoGemini("AI_LLM_PROVIDER")),
	"production, real text, mock vision acknowledged":                       refusedAs("AI_LLM_PROVIDER", wantNoGemini("AI_LLM_PROVIDER")),
	"production, real text, no vision provider":                             refusedAs("AI_LLM_PROVIDER", wantNoGemini("AI_LLM_PROVIDER")),
	"production, real vision, no text provider":                             refusedAs("AI_LLM_PROVIDER", wantLLMSetInProduction),
	"production, text provider only through both routes":                    refusedAs("AI_STYLIST_PROVIDER", wantNoGemini("AI_STYLIST_PROVIDER")),
	"production, one route only and no legacy provider":                     refusedAs("AI_LLM_PROVIDER", wantLLMSetInProduction),
	"production, real vision and text, one route on the mock":               refusedAs("AI_LLM_PROVIDER", wantNoGemini("AI_LLM_PROVIDER")),
	"production, real vision and text, one route on the mock, acknowledged": refusedAs("AI_LLM_PROVIDER", wantNoGemini("AI_LLM_PROVIDER")),
	"switches on in production":                                             refusedAs("AI_LLM_PROVIDER", wantNoGemini("AI_LLM_PROVIDER")),
	"rollout percent 37 in production":                                      refusedAs("AI_LLM_PROVIDER", wantNoGemini("AI_LLM_PROVIDER")),
}

// openAIProduction is a production environment with OpenAI for text and
// vision, with the given variables set ("<unset>" removes one).
func openAIProduction(extra map[string]string) map[string]string {
	env := map[string]string{
		"NODE_ENV":        "production",
		"AI_LLM_PROVIDER": "openai", "AI_LLM_MODEL": "gpt-text-test",
		"AI_VISION_PROVIDER": "openai", "AI_VISION_MODEL": "gpt-vision-test",
		"OPENAI_API_KEY": "fake-openai-key",
	}
	for k, v := range extra {
		if v == "<unset>" {
			delete(env, k)
		} else {
			env[k] = v
		}
	}
	return env
}

// openAIProductionConfig is the configuration of openAIProduction, worked
// out by hand: the recorded production defaults (timeouts, vision
// settings, a rollout that enables nothing) on OpenAI.
const openAIProductionConfig = `{
	"llm": {"provider": "openai", "model": "gpt-text-test", "hasKey": true, "timeoutMs": 25000, "price": null},
	"vision": {"provider": "openai", "model": "gpt-vision-test", "hasKey": true, "timeoutMs": 15000, "maxSide": 1024,
		"geminiMediaResolution": "high", "geminiThinkingLevel": "low", "openaiDetail": "high", "price": null},
	"stylist": {"provider": "openai", "model": "gpt-text-test", "hasKey": true, "timeoutMs": 25000, "price": null, "source": "AI_LLM"},
	"outfit": {"provider": "openai", "model": "gpt-text-test", "hasKey": true, "timeoutMs": 25000, "price": null, "source": "AI_LLM"},
	"approvedProviders": ["openai"], "mockInProduction": false,
	"rollout": {"stylist": false, "vision": false, "outfit": false, "percent": 0, "allowlist": []}
}`

// openAIProductionWith is openAIProductionConfig with these fields changed.
func openAIProductionWith(t *testing.T, change func(config map[string]any)) json.RawMessage {
	t.Helper()
	var config map[string]any
	if err := json.Unmarshal([]byte(openAIProductionConfig), &config); err != nil {
		t.Fatal(err)
	}
	change(config)
	out, err := json.Marshal(config)
	if err != nil {
		t.Fatal(err)
	}
	return out
}

// aiOwnerCases are the decision's own vectors.
func aiOwnerCases(t *testing.T) []aiCase {
	t.Helper()
	no := func(name string, env map[string]string, variable, message string) aiCase {
		return aiCase{Name: name, Env: env, Variable: variable, Error: message}
	}
	return []aiCase{
		{Name: "production, OpenAI for text and vision", Env: openAIProduction(nil), OK: true, Config: json.RawMessage(openAIProductionConfig)},
		{Name: "production, OpenAI approved by the setting", Env: openAIProduction(map[string]string{"AI_APPROVED_PROVIDERS": " OpenAI ,"}), OK: true,
			Config: json.RawMessage(openAIProductionConfig)},
		{Name: "production, OpenAI, switches on", OK: true,
			Env: openAIProduction(map[string]string{"AI_STYLIST_ENABLED": "true", "AI_VISION_ENABLED": "1", "AI_OUTFIT_AI_ENABLED": "True"}),
			Config: openAIProductionWith(t, func(c map[string]any) {
				c["rollout"] = map[string]any{"stylist": true, "vision": true, "outfit": true, "percent": 0, "allowlist": []any{}}
			})},
		{Name: "production, OpenAI, rollout percent 37", OK: true, Env: openAIProduction(map[string]string{"AI_ROLLOUT_PERCENT": "37"}),
			Config: openAIProductionWith(t, func(c map[string]any) {
				c["rollout"] = map[string]any{"stylist": false, "vision": false, "outfit": false, "percent": 37, "allowlist": []any{}}
			})},
		{Name: "production, OpenAI routes of their own", OK: true,
			Env: openAIProduction(map[string]string{"AI_STYLIST_PROVIDER": "openai", "AI_STYLIST_MODEL": "o-stylist", "AI_OUTFIT_PROVIDER": "openai", "AI_OUTFIT_MODEL": "o-outfit"}),
			Config: openAIProductionWith(t, func(c map[string]any) {
				c["stylist"] = map[string]any{"provider": "openai", "model": "o-stylist", "hasKey": true, "timeoutMs": 25000, "price": nil, "source": "AI_STYLIST"}
				c["outfit"] = map[string]any{"provider": "openai", "model": "o-outfit", "hasKey": true, "timeoutMs": 25000, "price": nil, "source": "AI_OUTFIT"}
			})},
		{Name: "production, OpenAI only through both routes", OK: true,
			Env: openAIProduction(map[string]string{
				"AI_LLM_PROVIDER": "<unset>", "AI_LLM_MODEL": "<unset>",
				"AI_STYLIST_PROVIDER": "openai", "AI_STYLIST_MODEL": "o-stylist", "AI_OUTFIT_PROVIDER": "openai", "AI_OUTFIT_MODEL": "o-outfit",
			}),
			Config: openAIProductionWith(t, func(c map[string]any) {
				c["llm"] = map[string]any{"provider": "mock", "model": "mock", "hasKey": false, "timeoutMs": 25000, "price": nil}
				c["stylist"] = map[string]any{"provider": "openai", "model": "o-stylist", "hasKey": true, "timeoutMs": 25000, "price": nil, "source": "AI_STYLIST"}
				c["outfit"] = map[string]any{"provider": "openai", "model": "o-outfit", "hasKey": true, "timeoutMs": 25000, "price": nil, "source": "AI_OUTFIT"}
			})},
		{Name: "production, OpenAI text, the mock for an acknowledged route", OK: true,
			Env: openAIProduction(map[string]string{"AI_OUTFIT_PROVIDER": "mock", "AI_OUTFIT_MODEL": "mock", "AI_ALLOW_MOCK_IN_PRODUCTION": "1"}),
			Config: openAIProductionWith(t, func(c map[string]any) {
				c["outfit"] = map[string]any{"provider": "mock", "model": "mock", "hasKey": false, "timeoutMs": 25000, "price": nil, "source": "AI_OUTFIT"}
				c["mockInProduction"] = true
			})},
		no("production, Gemini for text without its key", openAIProduction(map[string]string{"AI_LLM_PROVIDER": "gemini", "AI_LLM_MODEL": "<unset>"}),
			"AI_LLM_PROVIDER", wantNoGemini("AI_LLM_PROVIDER")),
		no("production, Gemini for vision without its key or model", openAIProduction(map[string]string{"AI_VISION_PROVIDER": "gemini", "AI_VISION_MODEL": "<unset>"}),
			"AI_VISION_PROVIDER", wantNoGemini("AI_VISION_PROVIDER")),
		no("production, Gemini for the stylist without its key", openAIProduction(map[string]string{"AI_STYLIST_PROVIDER": "gemini", "AI_STYLIST_MODEL": "g"}),
			"AI_STYLIST_PROVIDER", wantNoGemini("AI_STYLIST_PROVIDER")),
		no("production, no vision provider", openAIProduction(map[string]string{"AI_VISION_PROVIDER": "<unset>", "AI_VISION_MODEL": "<unset>"}),
			"AI_VISION_PROVIDER", wantVisionSetInProduction),
		no("production, Gemini for text", openAIProduction(map[string]string{"AI_LLM_PROVIDER": "gemini", "AI_LLM_MODEL": "g", "GEMINI_API_KEY": "fake-gemini-key"}),
			"AI_LLM_PROVIDER", wantNoGemini("AI_LLM_PROVIDER")),
		no("production, Gemini for vision", openAIProduction(map[string]string{"AI_VISION_PROVIDER": "Gemini", "AI_VISION_MODEL": "g", "GEMINI_API_KEY": "fake-gemini-key"}),
			"AI_VISION_PROVIDER", wantNoGemini("AI_VISION_PROVIDER")),
		no("production, Gemini for the stylist", openAIProduction(map[string]string{"AI_STYLIST_PROVIDER": "gemini", "AI_STYLIST_MODEL": "g", "GEMINI_API_KEY": "fake-gemini-key"}),
			"AI_STYLIST_PROVIDER", wantNoGemini("AI_STYLIST_PROVIDER")),
		no("production, Gemini for the outfits", openAIProduction(map[string]string{"AI_OUTFIT_PROVIDER": "gemini", "AI_OUTFIT_MODEL": "g", "GEMINI_API_KEY": "fake-gemini-key"}),
			"AI_OUTFIT_PROVIDER", wantNoGemini("AI_OUTFIT_PROVIDER")),
		no("production, Gemini approved by the setting", openAIProduction(map[string]string{"AI_APPROVED_PROVIDERS": "openai,gemini"}),
			"AI_APPROVED_PROVIDERS", wantDeployedApproved),
		no("production, only Gemini approved", openAIProduction(map[string]string{"AI_APPROVED_PROVIDERS": "gemini"}),
			"AI_APPROVED_PROVIDERS", wantDeployedApproved),
		no("production, nothing but commas approved", openAIProduction(map[string]string{"AI_APPROVED_PROVIDERS": " , ,"}),
			"AI_APPROVED_PROVIDERS", wantDeployedApprovedEmpty),
	}
}

// aiCases are the recorded vectors with the restated ones replaced (name
// and environment kept), then the decision's own. Every restated name must
// be found, so that a renamed vector cannot drop its restatement unnoticed.
func aiCases(t *testing.T) []aiCase {
	t.Helper()
	recorded := golden.LoadAIConfig(t).Cases
	found := map[string]bool{}
	out := make([]aiCase, 0, len(recorded))
	for _, c := range recorded {
		r, ok := aiRestated[c.Name]
		if !ok {
			out = append(out, c)
			continue
		}
		found[c.Name] = true
		if r.change == nil {
			out = append(out, aiCase{Name: c.Name, Env: c.Env, Variable: r.variable, Error: r.error})
			continue
		}
		if !c.OK {
			t.Fatalf("%s: restated as a change of a configuration the recorded vector refuses", c.Name)
		}
		var config map[string]any
		if err := json.Unmarshal(c.Config, &config); err != nil {
			t.Fatal(err)
		}
		r.change(config)
		changed, err := json.Marshal(config)
		if err != nil {
			t.Fatal(err)
		}
		out = append(out, aiCase{Name: c.Name, Env: c.Env, OK: true, Config: changed})
	}
	for name := range aiRestated {
		if !found[name] {
			t.Errorf("no recorded vector %q to restate", name)
		}
	}
	return append(out, aiOwnerCases(t)...)
}

// Outside a deployed server Gemini is still a provider: development and
// the offline evaluation use it.
func TestGeminiStaysAProviderOutsideADeployedServer(t *testing.T) {
	t.Parallel()
	for _, environment := range []string{"development", "test"} {
		vars := with(map[string]string{
			"LOOKLY_ENV": environment, "AI_ALLOW_MOCK_IN_PRODUCTION": "<unset>",
			"AI_LLM_PROVIDER": "gemini", "AI_LLM_MODEL": "g", "GEMINI_API_KEY": "fake-gemini-key",
			"AI_VISION_PROVIDER": "gemini", "AI_VISION_MODEL": "gv",
		})
		c, err := config.Load(env(vars))
		if err != nil {
			t.Fatalf("%s: %v", environment, err)
		}
		got := c.AI
		if got.Stylist.Provider != "gemini" || got.Vision.Provider != "gemini" {
			t.Errorf("%s: stylist %s, vision %s, want gemini", environment, got.Stylist.Provider, got.Vision.Provider)
		}
		if want := []string{"gemini", "openai"}; len(got.Approved) != 2 || got.Approved[0] != want[0] || got.Approved[1] != want[1] {
			t.Errorf("%s: approved %v, want %v", environment, got.Approved, want)
		}
	}
}

// A deployed server's OpenAI key is never printed either (the keys test
// above holds a Gemini key, so it runs in development).
func TestTheDeployedOpenAIKeyIsNeverPrinted(t *testing.T) {
	t.Parallel()
	c, err := config.Load(env(with(map[string]string{
		"AI_ALLOW_MOCK_IN_PRODUCTION": "<unset>",
		"AI_LLM_PROVIDER":             "openai", "AI_LLM_MODEL": "gpt-text-test",
		"AI_VISION_PROVIDER": "openai", "AI_VISION_MODEL": "gpt-vision-test",
		"OPENAI_API_KEY": "fake-openai-key-do-not-print",
	})))
	if err != nil {
		t.Fatal(err)
	}
	if c.Env != config.Production || c.AI.Stylist.APIKey != "fake-openai-key-do-not-print" {
		t.Fatalf("not a production configuration with the key read: %s", c.Env)
	}
	for name, text := range map[string]string{
		"%v": fmt.Sprintf("%v", c), "%+v": fmt.Sprintf("%+v", c), "%#v": fmt.Sprintf("%#v", c), "log": fmt.Sprintf("%+v", c.LogValue()),
		"ai": fmt.Sprintf("%v %+v %#v %v %#v", c.AI, c.AI, c.AI, c.AI.Stylist, c.AI.Vision),
	} {
		if strings.Contains(text, "do-not-print") {
			t.Errorf("%s prints the key: %s", name, text)
		}
	}
}
