package ai

import (
	"context"
	"errors"
	"fmt"
	"math"
	"time"

	"lookly/internal/config"
	"lookly/internal/platform"
)

// CallRecord is one provider call as the monitoring is told of it: who was
// asked for which feature, how it ended, how long it took. No content.
type CallRecord struct {
	Feature  Feature
	Provider string
	Model    string
	// Outcome is "ok", an error Kind, or "error" for a failure that is not
	// a provider's.
	Outcome  string
	Latency  time.Duration
	Attempts int
	Usage    Usage
	Price    *config.AIPrice
	// HTTPStatus is the status of the failure (0: none).
	HTTPStatus int
	// AttemptOutcomes are each attempt's outcome, in order: "ok", an error
	// Kind, or "error" (the evaluation's accounting; not in the monitoring).
	AttemptOutcomes []string
}

// CallFields are the fields of the monitoring's "ai.call" event.
type CallFields struct {
	Feature   Feature  `json:"feature"`
	Provider  string   `json:"provider"`
	Model     string   `json:"model"`
	Outcome   string   `json:"outcome"`
	LatencyMs int64    `json:"latencyMs"`
	Attempts  int      `json:"attempts"`
	Retried   bool     `json:"retried"`
	Retry     string   `json:"retry"` // none | succeeded | failed
	Success   bool     `json:"success"`
	ErrorCode string   `json:"errorCode,omitempty"`
	Status    int      `json:"httpStatus,omitempty"`
	Input     *float64 `json:"usageInput,omitempty"`
	Output    *float64 `json:"usageOutput,omitempty"`
	Total     *float64 `json:"usageTotal,omitempty"`
	CostUSD   *float64 `json:"costUsd,omitempty"`
}

// EstimateCostUSD is what a call cost, to a millionth of a dollar; nil
// when the price or either count is not known (never guessed).
func EstimateCostUSD(usage Usage, price *config.AIPrice) *float64 {
	if price == nil || usage.InputTokens == nil || usage.OutputTokens == nil {
		return nil
	}
	// Each product is rounded as a double before the sum, as in JavaScript.
	usd := (float64(*usage.InputTokens*price.InputUSDPerMTok) + float64(*usage.OutputTokens*price.OutputUSDPerMTok)) / 1_000_000
	cost := platform.RoundHalfUp(usd*1e6) / 1e6
	return &cost
}

// Fields are the event's fields for a call.
func (r CallRecord) Fields() CallFields {
	fields := CallFields{
		Feature: r.Feature, Provider: r.Provider, Model: r.Model, Outcome: r.Outcome,
		LatencyMs: int64(math.Max(0, platform.RoundHalfUp(float64(r.Latency)/float64(time.Millisecond)))),
		Attempts:  r.Attempts, Retried: r.Attempts > 1, Retry: "none", Success: r.Outcome == "ok",
		Status: r.HTTPStatus, Input: r.Usage.InputTokens, Output: r.Usage.OutputTokens, Total: r.Usage.TotalTokens,
		CostUSD: EstimateCostUSD(r.Usage, r.Price),
	}
	if r.Attempts > 1 {
		fields.Retry = "failed"
		if fields.Success {
			fields.Retry = "succeeded"
		}
	}
	if !fields.Success {
		fields.ErrorCode = r.Outcome
	}
	return fields
}

// Recorder is told of every provider call (the monitoring).
type Recorder interface {
	RecordCall(ctx context.Context, record CallRecord)
}

// Recorders tells each of its recorders of a call (the server's monitoring
// and its call records).
type Recorders []Recorder

// RecordCall tells every recorder.
func (rs Recorders) RecordCall(ctx context.Context, record CallRecord) {
	for _, r := range rs {
		r.RecordCall(ctx, record)
	}
}

// AttemptGate is asked before each provider attempt and told how each one
// it let through ended: the evaluation's own accounting (`lookly eval
// --gate`: its call budget, cost reservation and circuit breaker). The
// server has none.
type AttemptGate interface {
	// Admit lets the attempt go to the provider, or refuses it (an error):
	// a refused attempt is not made, not counted and not retried, and the
	// call ends as Cancelled.
	Admit(ctx context.Context, attempt Attempt) error
	// Attempted is told an admitted attempt's outcome ("ok" or an error
	// Kind) and the usage it reported.
	Attempted(ctx context.Context, outcome string, usage Usage)
}

// Attempt is what an attempt sends: a text request or a picture's.
type Attempt struct {
	Feature         Feature
	Provider, Model string
	Text            *TextRequest
	Vision          *VisionRequest
}

// Client asks the configured providers: the route of each text feature,
// the vision provider. Every call has its attempt's time limit, at most one
// retry, and is told to the recorder.
type Client struct {
	text     map[Feature]TextProvider
	routes   map[Feature]config.AIRoute
	vision   VisionProvider
	settings config.AIVision
	recorder Recorder
	retrier  retrier
	now      func() time.Time
	gate     AttemptGate
}

// WithGate is the client with every attempt passed through a gate.
func (c *Client) WithGate(gate AttemptGate) *Client {
	gated := *c
	gated.gate = gate
	return &gated
}

// Addresses are where the providers are reached.
type Addresses struct{ Gemini, OpenAI string }

// DefaultAddresses are the providers' own.
var DefaultAddresses = Addresses{Gemini: GeminiURL, OpenAI: OpenAIURL}

// NewClient builds the providers the configuration names. It never
// substitutes one provider for another.
func NewClient(cfg config.AI, addresses Addresses, recorder Recorder) (*Client, error) {
	text := func(role string, route config.AIRoute) (TextProvider, error) {
		switch route.Provider {
		case config.AIMock:
			return Mock{}, nil
		case config.AIGemini:
			return NewGemini(route.APIKey, route.Model, addresses.Gemini)
		case config.AIOpenAI:
			return NewOpenAI(route.APIKey, route.Model, addresses.OpenAI)
		}
		return nil, fmt.Errorf("ai: %s: unknown provider %q", role, route.Provider)
	}
	stylist, err := text("the stylist", cfg.Stylist)
	if err != nil {
		return nil, err
	}
	outfit, err := text("the outfit explanation", cfg.Outfit)
	if err != nil {
		return nil, err
	}
	var vision VisionProvider
	switch cfg.Vision.Provider {
	case config.AIMock:
		vision = Mock{}
	case config.AIGemini:
		vision, err = NewGemini(cfg.Vision.APIKey, cfg.Vision.Model, addresses.Gemini)
	case config.AIOpenAI:
		vision, err = NewOpenAI(cfg.Vision.APIKey, cfg.Vision.Model, addresses.OpenAI)
	default:
		err = fmt.Errorf("ai: the garment analysis: unknown provider %q", cfg.Vision.Provider)
	}
	if err != nil {
		return nil, err
	}
	return &Client{
		text:   map[Feature]TextProvider{StylistChat: stylist, OutfitExplanation: outfit},
		routes: map[Feature]config.AIRoute{StylistChat: cfg.Stylist, OutfitExplanation: cfg.Outfit},
		vision: vision, settings: cfg.Vision, recorder: recorder, retrier: defaultRetrier(), now: time.Now,
	}, nil
}

// TextProviderOf says who answers a text feature (its name and model).
func (c *Client) TextProviderOf(feature Feature) (provider, model string) {
	p := c.text[feature]
	return p.Name(), p.Model()
}

// VisionProvider says who analyses pictures (its name and model).
func (c *Client) VisionProvider() (provider, model string) { return c.vision.Name(), c.vision.Model() }

// GenerateText asks the provider of a text feature (StylistChat or
// OutfitExplanation). The error is an *Error, the last attempt's, or the
// Permit's (ErrNotPermitted, ErrPermitUnread).
func (c *Client) GenerateText(ctx context.Context, feature Feature, request TextRequest) (TextResult, error) {
	provider, ok := c.text[feature]
	if !ok {
		return TextResult{}, fmt.Errorf("ai: %s is not a text feature", feature)
	}
	route := c.routes[feature]
	if request.Timeout == 0 {
		request.Timeout = route.Timeout
	}
	var result TextResult
	err := c.run(ctx, Attempt{Feature: feature, Provider: provider.Name(), Model: provider.Model(), Text: &request}, request.Permit, route.Price, func() (Usage, error) {
		var err error
		result, err = provider.Generate(ctx, request)
		return result.Metadata.Usage, err
	})
	return result, err
}

// AnalyzeImage asks the vision provider for a feature; its errors are
// GenerateText's.
func (c *Client) AnalyzeImage(ctx context.Context, feature Feature, request VisionRequest) (VisionResult, error) {
	if request.Timeout == 0 {
		request.Timeout = c.settings.Timeout
	}
	var result VisionResult
	err := c.run(ctx, Attempt{Feature: feature, Provider: c.vision.Name(), Model: c.vision.Model(), Vision: &request}, request.Permit, c.settings.Price, func() (Usage, error) {
		var err error
		result, err = c.vision.AnalyzeImage(ctx, request)
		return result.Metadata.Usage, err
	})
	return result, err
}

// run makes the attempts, each one permitted (and through the gate, when
// there is one), and records the call: what the provider was asked, so
// nothing when the permit stopped the first attempt.
func (c *Client) run(ctx context.Context, call Attempt, permit Permit, price *config.AIPrice, attempt func() (Usage, error)) error {
	feature, provider, model := call.Feature, call.Provider, call.Model
	started := c.now()
	var usage Usage
	var outcomes []string
	refused := 0
	var stopped, answered error
	attempts, err := c.retrier.do(ctx, func() (err error) {
		if stopped = permit.Check(ctx); stopped != nil {
			refused++
			return stopped
		}
		if c.gate != nil {
			if refusal := c.gate.Admit(ctx, call); refusal != nil {
				refused++
				return &Error{Kind: Cancelled, Provider: provider, Detail: "refused before the request: " + refusal.Error()}
			}
		}
		usage, err = attempt()
		answered = err
		outcomes = append(outcomes, outcomeOf(err))
		if c.gate != nil {
			c.gate.Attempted(ctx, outcomeOf(err), usage)
		}
		return err
	})
	// A refused attempt never reached the provider.
	attempts -= refused
	if stopped != nil && attempts == 0 {
		return stopped
	}
	record := CallRecord{Feature: feature, Provider: provider, Model: model, Outcome: "ok", Latency: c.now().Sub(started), Attempts: attempts, AttemptOutcomes: outcomes}
	if stopped != nil {
		err = answered // the call ended with its last attempt's failure
	}
	if err != nil {
		record.Outcome = "error"
		var failure *Error
		if errors.As(err, &failure) {
			record.Outcome, record.HTTPStatus = string(failure.Kind), failure.Status
		}
	} else {
		record.Usage, record.Price = usage, price
	}
	c.recorder.RecordCall(ctx, record)
	if stopped != nil {
		return stopped
	}
	return err
}

// outcomeOf is an attempt's outcome: "ok", the error's Kind, or "error".
func outcomeOf(err error) string {
	if err == nil {
		return "ok"
	}
	var failure *Error
	if errors.As(err, &failure) {
		return string(failure.Kind)
	}
	return "error"
}
