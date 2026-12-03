package config_test

import (
	"encoding/json"
	"fmt"
	"reflect"
	"sort"
	"strings"
	"testing"

	"lookly/internal/config"
	"lookly/internal/golden"
)

// shape is the configuration as the golden file writes it.
func shape(c config.AI) map[string]any {
	price := func(p *config.AIPrice) any {
		if p == nil {
			return nil
		}
		return map[string]any{"inputUsdPerMTok": p.InputUSDPerMTok, "outputUsdPerMTok": p.OutputUSDPerMTok}
	}
	route := func(r config.AIRoute, source bool) map[string]any {
		m := map[string]any{
			"provider": r.Provider, "model": r.Model, "hasKey": r.APIKey != "", "timeoutMs": float64(r.Timeout.Milliseconds()), "price": price(r.Price),
		}
		if source {
			m["source"] = r.Source
		}
		return m
	}
	allowlist := []any{}
	for digest := range c.Rollout.Allowlist {
		allowlist = append(allowlist, digest)
	}
	sort.Slice(allowlist, func(i, j int) bool { return allowlist[i].(string) < allowlist[j].(string) })
	approved := []any{}
	for _, id := range c.Approved {
		approved = append(approved, id)
	}
	return map[string]any{
		"llm": route(c.LLM, false),
		"vision": map[string]any{
			"provider": c.Vision.Provider, "model": c.Vision.Model, "hasKey": c.Vision.APIKey != "",
			"timeoutMs": float64(c.Vision.Timeout.Milliseconds()), "maxSide": float64(c.Vision.MaxSide),
			"geminiMediaResolution": c.Vision.GeminiMediaResolution, "geminiThinkingLevel": c.Vision.GeminiThinkingLevel,
			"openaiDetail": c.Vision.OpenAIDetail, "price": price(c.Vision.Price),
		},
		"stylist": route(c.Stylist, true), "outfit": route(c.Outfit, true),
		"approvedProviders": approved, "mockInProduction": c.MockInProduction,
		"rollout": map[string]any{
			"stylist": c.Rollout.Stylist, "vision": c.Rollout.Vision, "outfit": c.Rollout.Outfit,
			"percent": float64(c.Rollout.Percent), "allowlist": allowlist,
		},
	}
}

// The AI settings are read as the Next.js parser reads them: the same
// environments are accepted, with the same result, and the same refused,
// with its message. NODE_ENV=production there is staging here: staging
// keeps the Next.js rules of a deployed server, and production adds one,
// OpenAI only (TestProductionIsStagingWithOpenAIOnly).
func TestTheAISettingsAreReadAsTheNextJSParserReadsThem(t *testing.T) {
	t.Parallel()
	for _, c := range golden.LoadAIConfig(t).Cases {
		vars := with(map[string]string{"AI_LLM_PROVIDER": "<unset>", "AI_VISION_PROVIDER": "<unset>", "AI_ALLOW_MOCK_IN_PRODUCTION": "<unset>", "LOOKLY_ENV": "development"})
		for name, value := range c.Env {
			if name == "NODE_ENV" {
				vars["LOOKLY_ENV"] = value
				if value == "production" {
					vars["LOOKLY_ENV"] = "staging"
				}
				continue
			}
			vars[name] = value
		}
		got, err := config.Load(env(vars))
		switch {
		case c.OK && err != nil:
			t.Errorf("%s: refused: %v", c.Name, err)
		case c.OK:
			var want map[string]any
			if err := json.Unmarshal(c.Config, &want); err != nil {
				t.Fatal(err)
			}
			if have := shape(got.AI); !reflect.DeepEqual(have, want) {
				haveJSON, _ := json.Marshal(have)
				t.Errorf("%s:\n got %s\nwant %s", c.Name, haveJSON, c.Config)
			}
		case err == nil:
			t.Errorf("%s: accepted, the Next.js parser says: %s", c.Name, c.Error)
		case !strings.Contains(err.Error(), c.Variable+": "+c.Error):
			t.Errorf("%s: refused with %q, want %s: %s", c.Name, err, c.Variable, c.Error)
		}
	}
}

// openAIOnlyRefusal is the end of the message of every production refusal
// of a provider other than OpenAI.
const openAIOnlyRefusal = "is not allowed in production: production uses openai only (the privacy policy names OpenAI as the only AI provider)"

// namesAnotherProvider says whether an environment selects or approves a
// real AI provider other than OpenAI.
func namesAnotherProvider(vars map[string]string) bool {
	for name, value := range vars {
		if !strings.HasSuffix(name, "_PROVIDER") && name != "AI_APPROVED_PROVIDERS" {
			continue
		}
		for _, id := range strings.Split(value, ",") {
			if id = strings.ToLower(strings.TrimSpace(id)); id != "" && id != "mock" && id != "openai" {
				return true
			}
		}
	}
	return false
}

// Production is staging with one rule more: OpenAI is the only real
// provider (owner decision 2026-11-27). Of the Next.js parser's production
// cases, what it refused production refuses; what it accepted with another
// provider production refuses as such; and what it accepted with OpenAI or
// an acknowledged mock production accepts, with OpenAI as the only approved
// provider.
func TestProductionIsStagingWithOpenAIOnly(t *testing.T) {
	t.Parallel()
	for _, c := range golden.LoadAIConfig(t).Cases {
		if c.Env["NODE_ENV"] != "production" {
			continue
		}
		vars := with(map[string]string{"AI_LLM_PROVIDER": "<unset>", "AI_VISION_PROVIDER": "<unset>", "AI_ALLOW_MOCK_IN_PRODUCTION": "<unset>", "LOOKLY_ENV": "production"})
		for name, value := range c.Env {
			if name != "NODE_ENV" {
				vars[name] = value
			}
		}
		got, err := config.Load(env(vars))
		// Production words its refusals for OpenAI alone: where the Next.js
		// parser listed the real providers, production names openai.
		refusal := c.Variable + ": " + strings.ReplaceAll(c.Error, "(gemini or openai)", "(openai)")
		switch {
		case !c.OK:
			// A setting with another provider may be refused for that first.
			if err == nil || !strings.Contains(err.Error(), refusal) &&
				!(namesAnotherProvider(c.Env) && strings.Contains(err.Error(), openAIOnlyRefusal)) {
				t.Errorf("%s: production says %v, want %s", c.Name, err, refusal)
			}
		case namesAnotherProvider(c.Env):
			if err == nil || !strings.Contains(err.Error(), openAIOnlyRefusal) {
				t.Errorf("%s: names a provider other than openai, production says %v", c.Name, err)
			}
		case err != nil:
			t.Errorf("%s: refused in production: %v", c.Name, err)
		default:
			var want map[string]any
			if err := json.Unmarshal(c.Config, &want); err != nil {
				t.Fatal(err)
			}
			want["approvedProviders"] = []any{"openai"}
			if have := shape(got.AI); !reflect.DeepEqual(have, want) {
				haveJSON, _ := json.Marshal(have)
				t.Errorf("%s in production:\n got %s\nwant %s with approvedProviders [openai]", c.Name, haveJSON, c.Config)
			}
		}
	}
}

// Production refuses every real AI provider but OpenAI, in every role and
// in the approved list, with a message that names the variable (owner
// decision 2026-11-27: users under 18 may join with a guardian's consent,
// Gemini's terms forbid apps likely to be used by people under 18, and the
// privacy policy names OpenAI as the only AI provider). Staging, development
// and test keep the general rules.
func TestProductionRefusesEveryAIProviderButOpenAI(t *testing.T) {
	t.Parallel()
	openAI := map[string]string{
		"LOOKLY_ENV":      "production",
		"AI_LLM_PROVIDER": "openai", "AI_LLM_MODEL": "gpt-test",
		"AI_VISION_PROVIDER": "openai", "AI_VISION_MODEL": "gpt-vision-test",
		"OPENAI_API_KEY": "fake-openai-key", "GEMINI_API_KEY": "fake-gemini-key",
		"AI_ALLOW_MOCK_IN_PRODUCTION": "<unset>",
	}
	plus := func(changes map[string]string) map[string]string {
		vars := with(openAI)
		for k, v := range changes {
			if v == "<unset>" {
				delete(vars, k)
			} else {
				vars[k] = v
			}
		}
		return vars
	}
	notOpenAI := " " + openAIOnlyRefusal
	approvedOnly := "AI_APPROVED_PROVIDERS: AI_APPROVED_PROVIDERS may list only openai in production (the privacy policy names OpenAI as the only AI provider)"

	for _, c := range []struct {
		name    string
		changes map[string]string
		want    string
		// elsewhere is the refusal outside production; "" when the
		// settings start there.
		elsewhere string
	}{
		{"gemini for text", map[string]string{"AI_LLM_PROVIDER": "gemini", "AI_LLM_MODEL": "gemini-test"}, "AI_LLM_PROVIDER: AI_LLM_PROVIDER=gemini" + notOpenAI, ""},
		{"Gemini for text, in capitals", map[string]string{"AI_LLM_PROVIDER": "Gemini", "AI_LLM_MODEL": "gemini-test"}, "AI_LLM_PROVIDER: AI_LLM_PROVIDER=gemini" + notOpenAI, ""},
		{"gemini for photos", map[string]string{"AI_VISION_PROVIDER": "gemini", "AI_VISION_MODEL": "gemini-vision-test"}, "AI_VISION_PROVIDER: AI_VISION_PROVIDER=gemini" + notOpenAI, ""},
		{"gemini for the stylist", map[string]string{"AI_STYLIST_PROVIDER": "gemini", "AI_STYLIST_MODEL": "gemini-test"}, "AI_STYLIST_PROVIDER: AI_STYLIST_PROVIDER=gemini" + notOpenAI, ""},
		{"gemini for the outfit", map[string]string{"AI_OUTFIT_PROVIDER": "gemini", "AI_OUTFIT_MODEL": "gemini-test"}, "AI_OUTFIT_PROVIDER: AI_OUTFIT_PROVIDER=gemini" + notOpenAI, ""},
		{"gemini for both routes, no text provider", map[string]string{"AI_LLM_PROVIDER": "<unset>", "AI_LLM_MODEL": "<unset>",
			"AI_STYLIST_PROVIDER": "gemini", "AI_STYLIST_MODEL": "gemini-test", "AI_OUTFIT_PROVIDER": "openai", "AI_OUTFIT_MODEL": "gpt-test"}, "AI_STYLIST_PROVIDER: AI_STYLIST_PROVIDER=gemini" + notOpenAI, ""},
		// Production says why before asking for a key or a model it would
		// refuse anyway.
		{"gemini for text, no Gemini key", map[string]string{"AI_LLM_PROVIDER": "gemini", "AI_LLM_MODEL": "gemini-test", "GEMINI_API_KEY": "<unset>"},
			"AI_LLM_PROVIDER: AI_LLM_PROVIDER=gemini" + notOpenAI, "GEMINI_API_KEY: GEMINI_API_KEY must be set when AI_LLM_PROVIDER=gemini"},
		{"gemini for photos, no model", map[string]string{"AI_VISION_PROVIDER": "gemini", "AI_VISION_MODEL": "<unset>"},
			"AI_VISION_PROVIDER: AI_VISION_PROVIDER=gemini" + notOpenAI, "AI_VISION_MODEL: AI_VISION_MODEL must be set when AI_VISION_PROVIDER=gemini"},
		{"gemini for the stylist, no Gemini key", map[string]string{"AI_STYLIST_PROVIDER": "gemini", "AI_STYLIST_MODEL": "gemini-test", "GEMINI_API_KEY": "<unset>"},
			"AI_STYLIST_PROVIDER: AI_STYLIST_PROVIDER=gemini" + notOpenAI, "GEMINI_API_KEY: GEMINI_API_KEY must be set when AI_STYLIST_PROVIDER=gemini"},
		{"gemini for the outfit, no Gemini key", map[string]string{"AI_OUTFIT_PROVIDER": "gemini", "AI_OUTFIT_MODEL": "gemini-test", "GEMINI_API_KEY": "<unset>"},
			"AI_OUTFIT_PROVIDER: AI_OUTFIT_PROVIDER=gemini" + notOpenAI, "GEMINI_API_KEY: GEMINI_API_KEY must be set when AI_OUTFIT_PROVIDER=gemini"},
		// The hints name only what production takes.
		{"an empty approved list", map[string]string{"AI_APPROVED_PROVIDERS": " , "},
			"AI_APPROVED_PROVIDERS: AI_APPROVED_PROVIDERS must list at least one provider (leave it unset for the default: openai)",
			"AI_APPROVED_PROVIDERS: AI_APPROVED_PROVIDERS must list at least one provider (leave it unset for the default: gemini, openai)"},
		{"no text provider", map[string]string{"AI_LLM_PROVIDER": "<unset>"},
			"AI_LLM_PROVIDER: AI_LLM_PROVIDER must be set in production (openai)",
			"AI_LLM_PROVIDER: AI_LLM_PROVIDER must be set in production (gemini or openai)"},
		{"no vision provider", map[string]string{"AI_VISION_PROVIDER": "<unset>"},
			"AI_VISION_PROVIDER: AI_VISION_PROVIDER must be set in production (openai)",
			"AI_VISION_PROVIDER: AI_VISION_PROVIDER must be set in production (gemini or openai)"},
		{"gemini approved beside openai", map[string]string{"AI_APPROVED_PROVIDERS": "gemini,openai"}, approvedOnly, ""},
		{"gemini approved alone, and selected", map[string]string{"AI_APPROVED_PROVIDERS": "gemini",
			"AI_LLM_PROVIDER": "gemini", "AI_LLM_MODEL": "gemini-test", "AI_VISION_PROVIDER": "gemini", "AI_VISION_MODEL": "gemini-vision-test"}, approvedOnly, ""},
		{"gemini approved in capitals", map[string]string{"AI_APPROVED_PROVIDERS": "openai, GEMINI"}, approvedOnly, ""},
	} {
		_, err := config.Load(env(plus(c.changes)))
		if err == nil || !strings.Contains(err.Error(), c.want) {
			t.Errorf("%s: %v, want %q", c.name, err, c.want)
		}
		// The rule is production's: elsewhere the general rules decide.
		for _, other := range []string{"staging", "development", "test"} {
			changes := plus(c.changes)
			changes["LOOKLY_ENV"] = other
			_, err := config.Load(env(changes))
			// Outside a deployed server an unset provider is the mock.
			wantElsewhere := c.elsewhere
			if other != "staging" && strings.Contains(wantElsewhere, "must be set in production") {
				wantElsewhere = ""
			}
			switch {
			case wantElsewhere == "" && err != nil:
				t.Errorf("%s in %s: refused: %v", c.name, other, err)
			case wantElsewhere != "" && (err == nil || !strings.Contains(err.Error(), wantElsewhere)):
				t.Errorf("%s in %s: %v, want %q", c.name, other, err, wantElsewhere)
			}
		}
	}

	for _, c := range []struct {
		name    string
		changes map[string]string
	}{
		{"openai for text and photos", nil},
		{"openai approved", map[string]string{"AI_APPROVED_PROVIDERS": "openai"}},
		{"OpenAI approved and selected in capitals", map[string]string{"AI_APPROVED_PROVIDERS": " OpenAI ", "AI_LLM_PROVIDER": "OPENAI"}},
		{"openai through both routes", map[string]string{"AI_LLM_PROVIDER": "<unset>", "AI_LLM_MODEL": "<unset>",
			"AI_STYLIST_PROVIDER": "openai", "AI_STYLIST_MODEL": "gpt-test", "AI_OUTFIT_PROVIDER": "openai", "AI_OUTFIT_MODEL": "gpt-test"}},
		{"openai for text, the acknowledged mock for photos", map[string]string{"AI_VISION_PROVIDER": "mock", "AI_VISION_MODEL": "<unset>", "AI_ALLOW_MOCK_IN_PRODUCTION": "1"}},
	} {
		got, err := config.Load(env(plus(c.changes)))
		if err != nil {
			t.Errorf("%s: refused: %v", c.name, err)
			continue
		}
		if !reflect.DeepEqual(got.AI.Approved, []string{"openai"}) {
			t.Errorf("%s: approved %v, want [openai]", c.name, got.AI.Approved)
		}
	}

	// Outside production the approved list is unchanged: unset, it is
	// gemini and openai.
	for _, other := range []string{"staging", "development", "test"} {
		vars := plus(nil)
		vars["LOOKLY_ENV"] = other
		got, err := config.Load(env(vars))
		if err != nil || !reflect.DeepEqual(got.AI.Approved, []string{"gemini", "openai"}) {
			t.Errorf("%s: approved %v (%v), want [gemini openai]", other, got.AI.Approved, err)
		}
	}
}

// No key is ever printed: not by the configuration, not by its log form.
func TestTheAIKeysAreNeverPrinted(t *testing.T) {
	t.Parallel()
	c, err := config.Load(env(with(map[string]string{
		"AI_LLM_PROVIDER": "gemini", "AI_LLM_MODEL": "gemini-flash-test", "GEMINI_API_KEY": "fake-gemini-key-do-not-print",
		"AI_VISION_PROVIDER": "openai", "AI_VISION_MODEL": "gpt-vision-test", "OPENAI_API_KEY": "fake-openai-key-do-not-print",
		"AI_ALLOW_MOCK_IN_PRODUCTION": "<unset>", "AI_ROLLOUT_ALLOWLIST": strings.Repeat("a", 64),
		// Staging: production takes OpenAI only, and two providers are two keys.
		"LOOKLY_ENV": "staging",
	})))
	if err != nil {
		t.Fatal(err)
	}
	if c.AI.LLM.APIKey != "fake-gemini-key-do-not-print" || c.AI.Vision.APIKey != "fake-openai-key-do-not-print" {
		t.Fatal("the keys were not read")
	}
	for name, text := range map[string]string{
		"%v": fmt.Sprintf("%v", c), "%+v": fmt.Sprintf("%+v", c), "%#v": fmt.Sprintf("%#v", c), "log": fmt.Sprintf("%+v", c.LogValue()),
		"ai %v": fmt.Sprintf("%v %+v %#v", c.AI, c.AI, c.AI), "route": fmt.Sprintf("%v %+v %#v", c.AI.Stylist, c.AI.Outfit, c.AI.LLM),
		"vision":  fmt.Sprintf("%v %+v %#v", c.AI.Vision, c.AI.Vision, c.AI.Vision),
		"rollout": fmt.Sprintf("%v %+v %#v", c.AI.Rollout, c.AI.Rollout, c.AI.Rollout),
	} {
		if strings.Contains(text, "do-not-print") || strings.Contains(text, strings.Repeat("a", 64)) {
			t.Errorf("%s prints a key or an allowlist digest: %s", name, text)
		}
		if name != "route" && name != "vision" && name != "rollout" && (!strings.Contains(text, "gemini-flash-test") || !strings.Contains(text, "gpt-vision-test")) {
			t.Errorf("%s does not say which models are configured: %s", name, text)
		}
	}
}
