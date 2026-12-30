package outfits

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/config"
	"lookly/internal/database"
	"lookly/internal/engine"
	"lookly/internal/platform"
	"lookly/internal/quota"
	"lookly/internal/store"
)

// The stylist's choice among a generation's outfits (docs/plan/B12-2.md).
// The generation answers at once, in the engine's order and with its
// explanations. When the stylist may be asked (the owner's switch, the
// rollout, a real provider, the day's unit taken in the request), the
// generation's record keeps what the stylist is asked, with the choice
// pending, and a job asks it: in one transaction with the job, so a choice
// never waits for a job that does not exist. The engine's candidates are the
// only outfits the stylist can choose; it explains the one it chooses. The
// choice is done (the chosen outfit's tempId, and the stylist's explanation
// when its wording follows the Uzbek output policy), or none when it failed:
// then the unit is given back, once, in the transaction that ends it. The
// prompts are the ranking's own (engine.Ranking*), unchanged.

// The states of a choice ("OutfitGeneration"."pickState").
const (
	PickPending = "pending"
	PickDone    = "done"
	PickNone    = "none"
)

// The reasons a choice ended none ("OutfitGeneration"."pickReason").
const (
	// PickReasonAIUnavailable: the AI failed after the job's attempts, its
	// answer broke the contract, or the job was gone.
	PickReasonAIUnavailable = "ai_unavailable"
	// PickReasonOutfitDisabled: the owner switched the AI in outfit
	// explanations off before the stylist was asked.
	PickReasonOutfitDisabled = "outfit_disabled"
)

// AbandonedPickAfter is how long after its generation a choice still pending
// is taken for abandoned: far longer than its job can last (two attempts of
// at most the job's bound, about 35 seconds each, and River's wait of a
// second between them) plus a wait in a busy queue. Its job is gone: the
// worker stopped during an attempt, or the last attempt could not write the
// end. A job marked running for longer than this has stopped too.
const AbandonedPickAfter = 10 * time.Minute

// ErrPickNotFound: no choice of the user's by that id, or one of a
// generation more than a day old.
var ErrPickNotFound = errors.New("outfits: no such choice")

// TextClient asks a text model (*ai.Client).
type TextClient interface {
	TextProviderOf(feature ai.Feature) (provider, model string)
	GenerateText(ctx context.Context, feature ai.Feature, request ai.TextRequest) (ai.TextResult, error)
}

// Quotas charge and refund the day's choices (*quota.Service).
type Quotas interface {
	Charge(ctx context.Context, userID string, feature ai.Feature, provider string) (quota.Charge, error)
	Refund(ctx context.Context, charge quota.Charge, reason string)
}

// RequestMonitor is told what each choice gave (*ai.Monitor).
type RequestMonitor interface {
	RecordRequest(ctx context.Context, record ai.RequestRecord)
}

// PickQueue queues the job that asks for a choice (*jobs.Queue): inside tx,
// so the job exists if and only if tx commits.
type PickQueue interface {
	PickOutfitTx(ctx context.Context, tx pgx.Tx, pickID string) error
}

// PickerConfig is what a Picker works with. The API asks for choices (Quotas
// and Queue); the worker makes them (Events).
type PickerConfig struct {
	Pool    *pgxpool.Pool
	Client  TextClient
	Quotas  Quotas
	Monitor RequestMonitor
	// Route is the outfit explanation's settings (its time limit).
	Route   config.AIRoute
	Rollout config.AIRollout
	// Allowed is the admin panel's switch for the AI in outfit explanations
	// (P1.4), read when a choice is asked for and again before the stylist
	// is asked.
	Allowed ai.Allowed
	// Consented says whether the user's data may go to the AI service: read
	// when a choice is asked for (without it none is, and the outfits stay
	// the engine's) and again right before the stylist is asked.
	Consented ai.Consented
	Queue     PickQueue
	// Events is told of the units given back by the worker.
	Events quota.Recorder
	Log    *slog.Logger
	// Budget bounds both calls of an attempt together (the call and its
	// correction), and Attempt one call (zero: the ranking's 25 s and 15 s).
	Budget, Attempt time.Duration
	// Now is the clock (nil: the real one).
	Now func() time.Time
}

// Picker asks for and makes the stylist's choices.
type Picker struct{ c PickerConfig }

// NewPicker returns the picker.
func NewPicker(c PickerConfig) *Picker {
	if c.Budget == 0 {
		c.Budget = engine.RankingBudgetMs * time.Millisecond
	}
	if c.Attempt == 0 {
		c.Attempt = engine.RankingTimeoutMs * time.Millisecond
	}
	if c.Now == nil {
		c.Now = time.Now
	}
	return &Picker{c: c}
}

// Budget is one attempt's bound on the stylist's calls (the jobs' timeout is
// built on it).
func (p *Picker) Budget() time.Duration { return p.c.Budget }

// minimumAttempt: a call with less time left is not made.
const minimumAttempt = time.Second

// storeTimeout bounds the transaction that stores a generation's record with
// its choice and job, and endTimeout the one that ends a choice: neither
// stops with its request or attempt, since a unit is held.
const (
	storeTimeout = 10 * time.Second
	endTimeout   = 10 * time.Second
)

// pickAsk is what the stylist is asked, kept with the pending choice: the
// ranking's context of the candidates, their tempIds in the order of its
// references, and the ranking's version the context was written for.
type pickAsk struct {
	Version string   `json:"version"`
	Context string   `json:"context"`
	TempIDs []string `json:"tempIds"`
}

// Pick is a choice as its user reads it.
type Pick struct {
	State string
	// TempID is the chosen outfit's (done only); Explanation the stylist's
	// own, when its wording may be shown (done only).
	TempID, Explanation *string
}

// admit says whether the stylist may be asked for a choice for the user,
// and takes the day's unit for it: nil when it may not (the owner's switch,
// the rollout, the development mock, the user's consent, the day's limit, a
// consent or a quota that cannot be read). Generation never fails because of it.
func (p *Picker) admit(ctx context.Context, userID string) *quota.Charge {
	provider, model := p.c.Client.TextProviderOf(ai.OutfitExplanation)
	request := func(outcome, reason string) {
		p.c.Monitor.RecordRequest(ctx, ai.RequestRecord{Feature: ai.OutfitExplanation, Provider: provider, Model: model, Outcome: outcome, Reason: reason})
	}
	if p.c.Allowed != nil && !p.c.Allowed(ctx) {
		request("disabled", ai.AdminDisabled)
		return nil
	}
	if eligible, reason := ai.Eligible(ai.OutfitExplanation, userID, p.c.Rollout); !eligible {
		request("disabled", reason)
		return nil
	}
	if provider == config.AIMock {
		request("fallback", "mock_provider")
		return nil
	}
	allowed, err := p.c.Consented.Ask(ctx, userID)
	if err != nil {
		p.c.Log.ErrorContext(ctx, "outfit consent check failed", "err", err.Error())
		request("fallback", ai.ConsentUnread)
		return nil
	}
	if !allowed {
		request("disabled", ai.ConsentMissing)
		return nil
	}
	charge, err := p.c.Quotas.Charge(ctx, userID, ai.OutfitExplanation, provider)
	if err != nil || !charge.Allowed {
		reason := "quota_exceeded"
		if err != nil {
			reason = "quota_error"
			p.c.Log.ErrorContext(ctx, "outfit quota check failed", "err", err.Error())
		}
		p.c.Log.InfoContext(ctx, "ai.outfit.fallback", "reason", reason)
		request("fallback", reason)
		return nil
	}
	return &charge
}

// MaxPendingPicksPerUser is how many of one user's choices may wait for the
// stylist at once: every user's choices share the queue's few workers, so a
// burst of generations from one account must not hold everyone else's back.
// Two cover a user's request and a "Boshqa variant" right after it (Home's
// automatic request asks for no choice); a generation past them answers
// with no choice (pickId null) and costs no unit.
const MaxPendingPicksPerUser = 2

// errTooManyPicks: MaxPendingPicksPerUser of the user's choices wait.
var errTooManyPicks = errors.New("outfits: too many choices waiting")

// ask asks for the stylist's choice among the candidates (at least one) of
// a generation that answered, and writes the generation's record with it.
// pickID is nil when no choice will come; recorded says the record was
// written, or may have been (a commit whose outcome is not known): the
// caller writes the plain record otherwise.
func (p *Picker) ask(ctx context.Context, userID string, occasion *string, candidates []engine.Candidate, engineOccasion string, wx *engine.WeatherContext) (pickID *string, recorded bool) {
	charge := p.admit(ctx, userID)
	if charge == nil {
		return nil, false
	}
	ask := pickAsk{Version: engine.RankingVersion, Context: engine.RankingContext(candidates, engineOccasion, wx), TempIDs: make([]string, len(candidates))}
	for i, c := range candidates {
		ask.TempIDs[i] = c.TempID
	}
	raw, err := json.Marshal(ask)
	if err != nil {
		p.c.Quotas.Refund(ctx, *charge, "ask_failed")
		p.c.Log.ErrorContext(ctx, "outfits: what the stylist is asked could not be written", "err", err.Error())
		return nil, false
	}
	id := platform.NewID()
	written := false
	storeCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), storeTimeout)
	defer cancel()
	err = pgx.BeginTxFunc(storeCtx, p.c.Pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) (err error) {
		defer func() { written = err == nil }()
		q := store.New(tx)
		// One generation of the user's at a time counts and stores.
		if _, err := q.LockUser(storeCtx, userID); err != nil {
			return err
		}
		waiting, err := q.CountPendingPicksOfUser(storeCtx, userID)
		if err != nil {
			return err
		}
		if waiting >= MaxPendingPicksPerUser {
			return errTooManyPicks
		}
		if err := q.InsertOutfitPick(storeCtx, store.InsertOutfitPickParams{
			UserID: userID, Occasion: occasion, Outfits: int32(len(candidates)), PickID: &id, PickAsk: raw, ChargedDay: charge.Day(),
		}); err != nil {
			return err
		}
		return p.c.Queue.PickOutfitTx(storeCtx, tx, id)
	})
	switch {
	case err == nil:
		return &id, true
	case errors.Is(err, errTooManyPicks):
		p.c.Quotas.Refund(ctx, *charge, "too_many_pending")
		provider, model := p.c.Client.TextProviderOf(ai.OutfitExplanation)
		p.c.Monitor.RecordRequest(ctx, ai.RequestRecord{Feature: ai.OutfitExplanation, Provider: provider, Model: model, Outcome: "fallback", Reason: "too_many_pending"})
		p.c.Log.InfoContext(ctx, "ai.outfit.fallback", "reason", "too_many_pending")
		return nil, false
	case written:
		// If the commit landed, the choice holds the unit and its job gives
		// it back if unused; if not, the unit is lost to the user's day.
		// Neither can be told here, nor whether the record exists.
		p.c.Log.ErrorContext(ctx, "outfits: whether a choice was stored is not known", "userId", userID, "err", database.Describe(err))
		return nil, true
	}
	p.c.Quotas.Refund(ctx, *charge, "store_failed")
	p.c.Log.ErrorContext(ctx, "outfits: a choice could not be stored; the outfits stay the engine's", "userId", userID, "err", database.Describe(err))
	return nil, false
}

// PickOf is a choice of the user's, of a generation of the last day;
// ErrPickNotFound when there is none.
func (p *Picker) PickOf(ctx context.Context, userID, id string) (Pick, error) {
	row, err := store.New(p.c.Pool).PickOfUser(ctx, store.PickOfUserParams{PickID: &id, UserID: userID})
	if errors.Is(err, pgx.ErrNoRows) || (err == nil && row.PickState == nil) {
		return Pick{}, ErrPickNotFound
	}
	if err != nil {
		return Pick{}, fmt.Errorf("outfits: read the choice: %w", err)
	}
	return Pick{State: *row.PickState, TempID: row.PickTempId, Explanation: row.PickExplanation}, nil
}

// Pick is the stylist's choice among the outfits of a generation of the
// user's (Generated.PickID); ErrPickNotFound when there is none.
func (s *Service) Pick(ctx context.Context, userID, id string) (Pick, error) {
	return s.picker.PickOf(ctx, userID, id)
}

// unchosen is a choice the stylist did not make: reason is the monitoring's;
// again says whether asking again may give one (a provider that answered,
// with output that breaks the contract or refused for its content, may have
// billed it: asking it again is no free retry). answered says the provider
// gave an answer the server refused: the unit goes back within
// quota.RefusedRefunds.
type unchosen struct {
	reason          string
	again, answered bool
}

func (u *unchosen) Error() string { return "outfits: no choice: " + u.reason }

// refund is how the unit a choice holds goes back: reason is the
// monitoring's ("": it stays used); refused, that the provider gave an
// answer the server refused (quota.GiveBack).
type refund struct {
	reason  string
	refused bool
}

// chosen is the stylist's choice: the index of the chosen candidate, and its
// explanation when its wording may be shown.
type chosen struct {
	index       int
	explanation *string
}

// Pick makes the choice pickID, if it is still pending (a choice whose
// account is gone, or ended meanwhile, is no error: nothing is written).
// last says this is the job's last attempt: a failure worth trying again then
// ends the choice none instead of being returned. Any error returned is worth
// trying again.
func (p *Picker) Pick(ctx context.Context, pickID string, last bool) error {
	row, err := store.New(p.c.Pool).PickToMake(ctx, &pickID)
	if errors.Is(err, pgx.ErrNoRows) {
		p.c.Log.InfoContext(ctx, "outfits: a choice to make is gone or ended", "pick", pickID)
		return nil
	}
	if err != nil {
		return fmt.Errorf("outfits: read the choice: %w", err)
	}
	provider, model := p.c.Client.TextProviderOf(ai.OutfitExplanation)
	if p.c.Allowed != nil && !p.c.Allowed(ctx) {
		p.c.Monitor.RecordRequest(ctx, ai.RequestRecord{Feature: ai.OutfitExplanation, Provider: provider, Model: model, Outcome: "disabled", Reason: ai.AdminDisabled})
		return p.none(ctx, row, PickReasonOutfitDisabled, refund{reason: ai.AdminDisabled})
	}
	var ask pickAsk
	if err := json.Unmarshal(row.PickAsk, &ask); err != nil || len(ask.TempIDs) == 0 {
		p.c.Log.ErrorContext(ctx, "outfits: what the stylist is asked is not readable; the choice ends none", "pick", pickID)
		return p.none(ctx, row, PickReasonAIUnavailable, refund{reason: "ask_unreadable"})
	}
	if ask.Version != engine.RankingVersion {
		// Asked before an update of the server. Its context may hold what is
		// no longer sent (before v3, the user's colour profile): it is never
		// sent, and the user keeps the engine's outfits.
		p.c.Monitor.RecordRequest(ctx, ai.RequestRecord{Feature: ai.OutfitExplanation, Provider: provider, Model: model, Outcome: "fallback", Reason: "outdated_ask"})
		return p.none(ctx, row, PickReasonAIUnavailable, refund{reason: "outdated_ask"})
	}
	if provider == config.AIMock {
		// The development mock makes no choice: the API asks for none with
		// it; the worker's configuration differs from the API's.
		p.c.Monitor.RecordRequest(ctx, ai.RequestRecord{Feature: ai.OutfitExplanation, Provider: provider, Model: model, Outcome: "fallback", Reason: "mock_provider"})
		return p.none(ctx, row, PickReasonAIUnavailable, refund{reason: "mock_provider"})
	}
	choice, err := p.choose(ctx, ask, provider, model, p.c.Consented.Permit(row.UserId))
	var u *unchosen
	switch {
	case errors.As(err, &u) && !u.again:
		return p.none(ctx, row, PickReasonAIUnavailable, refund{reason: u.reason, refused: u.answered})
	case err != nil:
		return p.retry(ctx, row, last, err)
	}
	// A failed write here is tried again with the next attempt, which asks
	// the model again; on the last attempt the choice ends none with its unit
	// back, though the model's answer was paid for. Rare (the database failing
	// after the model answered), and simpler than keeping the answer between
	// attempts.
	state, tempID := PickDone, ask.TempIDs[choice.index]
	return p.retry(ctx, row, last, p.end(ctx, row, refund{}, func(ctx context.Context, q *store.Queries) error {
		return q.EndPick(ctx, store.EndPickParams{State: state, TempID: &tempID, Explanation: choice.explanation, PickID: &pickID})
	}))
}

// retry returns a failure worth trying again (nil: none), or, on the last
// attempt, ends the choice none with its unit back.
func (p *Picker) retry(ctx context.Context, row store.PickToMakeRow, last bool, cause error) error {
	if cause == nil {
		return nil
	}
	back := refund{reason: "internal_error"}
	var u *unchosen
	if errors.As(cause, &u) {
		back = refund{reason: u.reason, refused: u.answered}
	}
	if !last {
		if back.refused {
			p.markRefused(ctx, row.PickId)
		}
		return cause
	}
	p.c.Log.WarnContext(ctx, "outfits: a choice failed for the last time", "pick", *row.PickId, "err", cause.Error())
	return p.none(ctx, row, PickReasonAIUnavailable, back)
}

// markRefused keeps with the choice that an attempt got an answer the server
// refused, for the end of a job that goes on (endIn). A mark that could not
// be written is logged: the unit then goes back as if no answer had come.
func (p *Picker) markRefused(ctx context.Context, pickID *string) {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), endTimeout)
	defer cancel()
	if err := store.New(p.c.Pool).MarkPickAnswerRefused(ctx, pickID); err != nil {
		p.c.Log.ErrorContext(ctx, "outfits: a refused answer could not be marked", "pick", *pickID, "err", database.Describe(err))
	}
}

// none ends the choice none for reason, giving its unit back.
func (p *Picker) none(ctx context.Context, row store.PickToMakeRow, reason string, back refund) error {
	_, err := p.endIn(ctx, row, back, func(ctx context.Context, q *store.Queries) error {
		return q.EndPick(ctx, store.EndPickParams{State: PickNone, Reason: &reason, PickID: row.PickId})
	})
	return err
}

// end runs write in a transaction that holds the user and the choice, still
// pending, in that order (the order of an account's deletion), giving the
// unit the choice holds back in it, as back says; an earlier attempt's
// refused answer makes it a refused one's. An account or a choice
// gone, or ended, meanwhile ends it without writing.
func (p *Picker) end(ctx context.Context, row store.PickToMakeRow, back refund, write func(ctx context.Context, q *store.Queries) error) error {
	_, err := p.endIn(ctx, row, back, write)
	return err
}

// endIn is end that also says whether write ran.
func (p *Picker) endIn(ctx context.Context, row store.PickToMakeRow, back refund, write func(ctx context.Context, q *store.Queries) error) (bool, error) {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), endTimeout)
	defer cancel()
	refunded := false
	err := pgx.BeginTxFunc(ctx, p.c.Pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if _, err := q.LockUser(ctx, row.UserId); err != nil {
			return err
		}
		held, err := q.LockPickToMake(ctx, row.PickId)
		if err != nil {
			return err
		}
		if err := write(ctx, q); err != nil {
			return err
		}
		if back.reason == "" || !held.ChargedDay.Valid {
			return nil
		}
		refunded, err = quota.GiveBack(ctx, q, row.UserId, ai.OutfitExplanation, held.ChargedDay, back.refused || held.RefusedAnswer)
		return err
	})
	if errors.Is(err, pgx.ErrNoRows) {
		p.c.Log.InfoContext(ctx, "outfits: a choice was removed or ended while it was made", "pick", *row.PickId)
		return false, nil
	}
	if err != nil {
		return false, fmt.Errorf("outfits: end the choice: %w", err)
	}
	if refunded && p.c.Events != nil {
		p.c.Events.RecordQuota(ctx, ai.OutfitExplanation, "", "refunded", back.reason)
	}
	return true, nil
}

// choose asks the model which candidate it chooses, with one correction of
// an invalid answer, all within the budget (and the attempt's own time).
// The permit is asked before every request: the user may have withdrawn a
// consent, or been blocked, since the choice was asked for or since the
// request before. A failure is *unchosen.
func (p *Picker) choose(ctx context.Context, ask pickAsk, provider, model string, permit ai.Permit) (chosen, error) {
	started := p.c.Now()
	corrected := false
	request := func(outcome, reason string, billable bool) {
		latency := p.c.Now().Sub(started)
		p.c.Monitor.RecordRequest(context.WithoutCancel(ctx), ai.RequestRecord{
			Feature: ai.OutfitExplanation, Provider: provider, Model: model, Outcome: outcome, Reason: reason,
			Corrected: &corrected, Billable: billable, Latency: &latency,
		})
	}
	fail := func(reason string, again bool) (chosen, error) {
		p.c.Log.WarnContext(ctx, "ai.outfit.fallback", "reason", reason, "provider", provider, "model", model, "version", engine.RankingVersion)
		request("fallback", reason, false)
		return chosen{}, &unchosen{reason: reason, again: again, answered: corrected || !again}
	}

	refs := engine.RankingRefs(len(ask.TempIDs))
	schema := &ai.Schema{Name: "outfit_ranking", Schema: engine.RankingSchema(len(ask.TempIDs))}
	deadline := started.Add(p.c.Budget)
	budget, cancel := context.WithTimeout(ctx, p.c.Budget)
	defer cancel()
	attempt := min(p.c.Attempt, p.c.Route.Timeout)
	temperature, tokens := 0.3, 400
	messages := []ai.Message{
		{Role: "system", Content: engine.RankingSystemPrompt},
		{Role: "system", Content: ask.Context},
		{Role: "user", Content: engine.RankingUserMessage},
	}
	// call asks the model; ok is false when too little time is left, of the
	// budget or of the attempt, whichever ends first.
	call := func(msgs []ai.Message) (text string, ok bool, err error) {
		end := deadline
		if d, set := ctx.Deadline(); set && d.Before(end) {
			end = d
		}
		remaining := end.Sub(p.c.Now()).Truncate(time.Millisecond)
		if remaining < minimumAttempt {
			return "", false, nil
		}
		result, err := p.c.Client.GenerateText(budget, ai.OutfitExplanation, ai.TextRequest{
			Messages: msgs, Temperature: &temperature, MaxOutputTokens: &tokens, JSONSchema: schema, Timeout: min(attempt, remaining), Permit: permit,
		})
		return result.Text, true, err
	}
	failure := func(err error) (chosen, error) {
		if errors.Is(err, ai.ErrNotPermitted) {
			request("disabled", ai.ConsentMissing, false)
			return chosen{}, &unchosen{reason: ai.ConsentMissing, again: false, answered: corrected}
		}
		// The budget or the attempt's time ran out during the call: that is
		// the reason, whatever the interrupted call reports.
		if errors.Is(budget.Err(), context.DeadlineExceeded) {
			return fail("deadline", true)
		}
		if errors.Is(err, ai.ErrPermitUnread) {
			p.c.Log.WarnContext(ctx, "outfits: the user's consent could not be read", "err", err.Error())
			return fail(ai.ConsentUnread, true)
		}
		var providerErr *ai.Error
		if errors.As(err, &providerErr) {
			again := !providerErr.Billed()
			return fail("provider_"+string(providerErr.Kind), again)
		}
		return fail("error", true)
	}

	text, ok, err := call(messages)
	if err != nil {
		return failure(err)
	}
	if !ok {
		return fail("deadline", true)
	}
	ranking, explanation, err := engine.InterpretRanking(text, refs)
	if err != nil {
		// One correction, with the same provider.
		corrected = true
		var invalid *engine.InvalidRankingError
		errors.As(err, &invalid)
		correction := append(append([]ai.Message{}, messages...),
			ai.Message{Role: "assistant", Content: text},
			ai.Message{Role: "system", Content: engine.RankingCorrection(invalid.Reason, refs)})
		second, ok, err := call(correction)
		if err != nil {
			return failure(err)
		}
		if !ok {
			return fail("deadline", true)
		}
		ranking, explanation, err = engine.InterpretRanking(second, refs)
		if err != nil {
			// The provider answered twice, and may have billed both: asked
			// again on the next attempt, it would bill again.
			errors.As(err, &invalid)
			return fail("invalid_after_correction_"+invalid.Reason, false)
		}
	}

	// The choice is the model's; its wording reaches the user only when it
	// follows the Uzbek output policy, else only the label is shown.
	choice := chosen{index: indexOf(refs, ranking[0])}
	if len(engine.ExposedCatalogTerms(explanation)) == 0 && !engine.HasCyrillic(explanation) {
		explained := platform.StripNUL(explanation)
		choice.explanation = &explained
	} else {
		p.c.Log.InfoContext(ctx, "ai.outfit.explanation_replaced", "reason", "wording_policy", "provider", provider, "model", model)
	}
	request("ok", "", true)
	return choice, nil
}

func indexOf(refs []string, ref string) int {
	for i, r := range refs {
		if r == ref {
			return i
		}
	}
	return -1 // InterpretRanking lets no unknown reference through
}

// EndAbandonedPicks ends none up to limit choices still pending
// AbandonedPickAfter after their generation, each with its unit given back,
// as the job's last attempt would have. A choice with a job that can still
// run is not abandoned; a job marked running whose attempt began
// AbandonedPickAfter ago cannot run (its worker stopped, and River gives such
// a job back only after an hour). It says how many it ended (not one removed
// or ended meanwhile).
func (p *Picker) EndAbandonedPicks(ctx context.Context, limit int) (int, error) {
	after := AbandonedPickAfter.Seconds()
	rows, err := store.New(p.c.Pool).AbandonedPicks(ctx, store.AbandonedPicksParams{AfterSeconds: after, RowLimit: int32(limit)})
	if err != nil {
		return 0, fmt.Errorf("outfits: find abandoned choices: %w", err)
	}
	ended := 0
	reason := PickReasonAIUnavailable
	for _, r := range rows {
		// Each end runs on its own context (a unit is held); a stopped run
		// leaves the rest to the next.
		if err := ctx.Err(); err != nil {
			return ended, err
		}
		row := store.PickToMakeRow{PickId: r.PickId, UserId: r.UserId}
		wrote, err := p.endIn(ctx, row, refund{reason: "pick_abandoned"}, func(ctx context.Context, q *store.Queries) error {
			// A job may have come between the read and the lock.
			still, err := q.PickStillAbandoned(ctx, store.PickStillAbandonedParams{PickID: row.PickId, AfterSeconds: after})
			if err != nil {
				return err
			}
			if !still {
				return errNotAbandoned
			}
			return q.EndPick(ctx, store.EndPickParams{State: PickNone, Reason: &reason, PickID: row.PickId})
		})
		if errors.Is(err, errNotAbandoned) {
			continue
		}
		if err != nil {
			return ended, err
		}
		if !wrote {
			continue
		}
		p.c.Log.WarnContext(ctx, "outfits: a choice was abandoned; it ended none", "pick", *row.PickId, "userId", row.UserId)
		ended++
	}
	return ended, nil
}

// errNotAbandoned leaves a choice that has a job again by the time it is
// locked.
var errNotAbandoned = errors.New("outfits: the choice is not abandoned")
