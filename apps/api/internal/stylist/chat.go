package stylist

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/config"
	"lookly/internal/engine"
	"lookly/internal/idempotency"
	"lookly/internal/platform"
	"lookly/internal/quota"
	"lookly/internal/store"
	"lookly/internal/wardrobe"
)

// The stylist chat (B12 part 2, docs/plan/B12-2.md). A message is admitted
// in the request (accept.go): the conversation's owner → the Idempotency-Key
// → the waits → the rollout and the day's unit → the message and its job,
// stored together. Its answer is prepared in the worker (reply.go): a
// bounded context (the engine picks the outfits, the model explains them) →
// the provider → the answer validated and grounded, with one correction for
// unknown references → the answer stored and the message ended, together.

const (
	// Route names the chat in the idempotency keys (the Next.js route's).
	Route = "POST /api/v1/stylist/chat"
	// historyRows is how many stored messages an answer reads (the context
	// keeps the last twelve meaningful ones).
	historyRows = 60
	// wardrobeRows bounds what is read of a wardrobe: above what one may hold.
	wardrobeRows = 2 * wardrobe.MaxItems
	// ConversationsShown is how many conversations the list has.
	ConversationsShown = 50
	// MessagesShown is how many of a conversation's messages are shown: the
	// newest (the Next.js route showed them all).
	MessagesShown = 1000
	// minimumAttempt: an attempt with less time left is not made.
	minimumAttempt = time.Second
	temperature    = 0.7
)

// The refusals of a turn.
var (
	// ErrConversationNotFound: the conversation is not the user's, or is gone.
	ErrConversationNotFound = errors.New("stylist: no such conversation")
	// ErrReplayGone: the request's key was completed earlier, and its
	// answer is gone since (the conversation was deleted).
	ErrReplayGone = errors.New("stylist: the earlier answer is gone")
	// ErrNoUser: the account was deleted while the request ran.
	ErrNoUser = errors.New("stylist: the user is gone")
)

// The kinds of a Failure.
const (
	// Unavailable: the user is not in the stylist's rollout; the message
	// is refused before anything is stored or counted. It is also the
	// monitoring outcome of a turn the worker could not answer (whose
	// message then fails with ReasonAIUnavailable).
	Unavailable = "ai_unavailable"
	// QuotaExceeded: the day's limit is reached.
	QuotaExceeded = "quota_exceeded"
)

// Failure is a turn the stylist could not answer.
type Failure struct {
	Kind string
	// RetryAfter is when the next day's count begins (QuotaExceeded).
	RetryAfter time.Duration
}

func (f *Failure) Error() string { return "stylist: " + f.Kind }

// TextClient asks a text model (*ai.Client).
type TextClient interface {
	TextProviderOf(feature ai.Feature) (provider, model string)
	GenerateText(ctx context.Context, feature ai.Feature, request ai.TextRequest) (ai.TextResult, error)
}

// Quotas charge and refund the day's turns (*quota.Service).
type Quotas interface {
	Charge(ctx context.Context, userID string, feature ai.Feature, provider string) (quota.Charge, error)
	Refund(ctx context.Context, charge quota.Charge, reason string)
}

// Monitor is told about each turn (*ai.Monitor).
type Monitor interface {
	RecordCall(ctx context.Context, record ai.CallRecord)
	RecordRequest(ctx context.Context, record ai.RequestRecord)
}

// Keys claim and release Idempotency-Keys (*idempotency.Service).
type Keys interface {
	Begin(ctx context.Context, r idempotency.Request) (*idempotency.Claim, *idempotency.Replay, error)
	Release(ctx context.Context, c idempotency.Claim) error
}

// Config is what the Service works with.
type Config struct {
	Pool    *pgxpool.Pool
	Keys    Keys
	Client  TextClient
	Quotas  Quotas
	Monitor Monitor
	// Route is the stylist's settings (the time limit of one attempt).
	Route   config.AIRoute
	Rollout config.AIRollout
	Log     *slog.Logger
	// Deadline bounds a turn's provider calls together (zero: DeadlineMs).
	Deadline time.Duration
	// Now is the clock of the deadline and the latencies (nil: the real one).
	Now func() time.Time
	// Queue queues the answer to a message (B12 part 2).
	Queue Queue
	// Allowed says whether the owner left the stylist on (the admin panel's
	// switch); nil: always. The worker reads it before preparing an answer.
	Allowed func(ctx context.Context) bool
	// Consented is asked by the worker right before each answer: whether the
	// user's data may go to the AI service now.
	Consented ai.Consented
	// Events are told every unit given back by the worker (the monitoring's
	// "ai.quota").
	Events quota.Recorder
}

// Queue queues, inside tx, the job that prepares the answer to a message:
// the job exists if and only if tx commits (*jobs.Queue).
type Queue interface {
	AnswerStylistTx(ctx context.Context, tx pgx.Tx, messageID string) error
}

// Service is the stylist chat and its conversations.
type Service struct{ c Config }

// New returns the service.
func New(c Config) *Service {
	if c.Deadline == 0 {
		c.Deadline = DeadlineMs * time.Millisecond
	}
	if c.Now == nil {
		c.Now = time.Now
	}
	return &Service{c: c}
}

// Summary is what the stylist was given for an answer.
type Summary struct {
	WardrobeItemCount int
	WeatherProvided   bool
	EventProvided     bool
}

// assistantMetadata is what is stored with an answer, member by member as
// the Next.js route wrote it.
type assistantMetadata struct {
	WardrobeItemCount int      `json:"wardrobeItemCount"`
	WeatherProvided   bool     `json:"weatherProvided"`
	EventProvided     bool     `json:"eventProvided"`
	Provider          string   `json:"provider"`
	Model             string   `json:"model"`
	PromptVersion     string   `json:"promptVersion"`
	ReferencedItemIDs []string `json:"referencedItemIds"`
	NeedsMoreInfo     bool     `json:"needsMoreInfo"`
}

const foreignKeyViolation = "23503"

// ─── The turn ───────────────────────────────────────────────────────────────

// turn is a grounded answer.
type turn struct {
	// text is shown and stored: the references resolved to item names.
	text string
	// referencedIDs are the ids of the items the answer used (stored, never
	// returned).
	referencedIDs   []string
	needsMoreInfo   bool
	provider, model string
}

// ground resolves an answer's references.
func ground(answer Answer, built Built) (text string, ids []string, err error) {
	text, err = Resolve(answer.Answer, built.Items)
	if err != nil {
		return "", nil, err
	}
	ids = make([]string, len(answer.ReferencedItems))
	for i, ref := range answer.ReferencedItems {
		ids[i] = built.Items[ref].ID
	}
	return text, ids, nil
}

// unanswered is a turn the model did not answer usably: reason is the
// monitoring's code; again says whether asking again may answer (the
// provider failed or the time ran out), not when the model's answer broke
// the contract (it answered and may have billed it).
type unanswered struct {
	reason string
	again  bool
}

func (u *unanswered) Error() string { return "stylist: no answer: " + u.reason }

// refundReason is the reason a unit goes back after the turn's failure.
func refundReason(err error) string {
	var u *unanswered
	if errors.As(err, &u) {
		return u.reason
	}
	return "internal_error"
}

// admission is a turn allowed to ask the model: charge is the day's unit
// taken for it, nil when the development mock answers (no unit).
type admission struct {
	provider, model string
	charge          *quota.Charge
}

// admit applies the rollout and takes the day's unit (none for the mock).
// The refusals: *Failure (Unavailable: not in the rollout; QuotaExceeded).
func (s *Service) admit(ctx context.Context, userID string) (admission, error) {
	provider, model := s.c.Client.TextProviderOf(ai.StylistChat)
	// The rollout: no provider, and no mock in its place, unless eligible.
	if eligible, reason := ai.Eligible(ai.StylistChat, userID, s.c.Rollout); !eligible {
		s.c.Monitor.RecordRequest(ctx, ai.RequestRecord{Feature: ai.StylistChat, Provider: provider, Model: model, Outcome: "disabled", Reason: reason})
		return admission{}, &Failure{Kind: Unavailable}
	}
	if provider == config.AIMock {
		return admission{provider: provider, model: model}, nil
	}
	charge, err := s.c.Quotas.Charge(ctx, userID, ai.StylistChat, provider)
	if err != nil {
		return admission{}, fmt.Errorf("stylist: quota: %w", err)
	}
	if !charge.Allowed {
		s.c.Monitor.RecordRequest(ctx, ai.RequestRecord{Feature: ai.StylistChat, Provider: provider, Model: model, Outcome: QuotaExceeded, Billable: false})
		return admission{}, &Failure{Kind: QuotaExceeded, RetryAfter: charge.RetryAfter}
	}
	return admission{provider: provider, model: model, charge: &charge}, nil
}

// release gives an admission's unit back (none for the mock).
func (s *Service) release(ctx context.Context, a admission, reason string) {
	if a.charge != nil {
		s.c.Quotas.Refund(context.WithoutCancel(ctx), *a.charge, reason)
	}
}

// turn asks the model (or, when mock, the development mock) for the answer
// to message. A failure is *unanswered, or another error (a fault of the
// server's, worth asking again); the caller gives the unit back.
func (s *Service) turn(ctx context.Context, userID, message string, event *string, built Built, history []HistoryRow, mock bool) (turn, error) {
	provider, model := s.c.Client.TextProviderOf(ai.StylistChat)
	started := s.c.Now()
	corrected := false
	request := func(outcome, reason string, billable bool) {
		latency := s.c.Now().Sub(started)
		s.c.Monitor.RecordRequest(context.WithoutCancel(ctx), ai.RequestRecord{
			Feature: ai.StylistChat, Provider: provider, Model: model, Outcome: outcome, Reason: reason,
			Corrected: &corrected, Billable: billable, Latency: &latency,
		})
	}

	// Asked before every request to the provider: the user may have
	// withdrawn a consent, or been blocked, since the message was taken or
	// since the request before.
	permit := s.c.Consented.Permit(userID)
	// stopped ends a turn the permit stopped.
	stopped := func(err error) (turn, error) {
		if errors.Is(err, ai.ErrNotPermitted) {
			request("disabled", ai.ConsentMissing, false)
			return turn{}, &unanswered{reason: ai.ConsentMissing, again: false}
		}
		s.c.Log.WarnContext(ctx, "stylist: the user's consent could not be read", "err", err.Error())
		request(Unavailable, ai.ConsentUnread, false)
		return turn{}, &unanswered{reason: ai.ConsentUnread, again: true}
	}

	if mock {
		if err := permit.Check(ctx); err != nil {
			return stopped(err)
		}
		answer := Mock(built.Refs, built.FirstCandidate)
		text, ids, err := ground(answer, built)
		if err != nil {
			return turn{}, fmt.Errorf("stylist: the mock's answer: %w", err)
		}
		latency := s.c.Now().Sub(started)
		s.c.Monitor.RecordCall(ctx, ai.CallRecord{Feature: ai.StylistChat, Provider: provider, Model: model, Outcome: "ok", Latency: latency, Attempts: 1})
		s.c.Monitor.RecordRequest(ctx, ai.RequestRecord{Feature: ai.StylistChat, Provider: provider, Model: model, Outcome: "ok", Latency: &latency})
		return turn{text: text, referencedIDs: ids, needsMoreInfo: answer.NeedsMoreInfo, provider: provider, model: model}, nil
	}

	// unavailable: no usable answer; again says whether asking again may
	// give one.
	unavailable := func(reason string, again bool) (turn, error) {
		s.c.Log.WarnContext(ctx, "ai.stylist.failed", "provider", provider, "model", model, "version", PromptVersion, "reason", reason)
		request(Unavailable, reason, false)
		return turn{}, &unanswered{reason: reason, again: again}
	}

	deadline := started.Add(s.c.Deadline)
	budget, cancel := context.WithDeadline(ctx, deadline)
	defer cancel()
	tokens, temp := MaxOutputTokens, temperature
	schema := &ai.Schema{Name: "stylist_answer", Schema: Schema(built.Refs)}
	var messages []ai.Message
	for _, m := range Messages(built.Data, History(history), message, event) {
		messages = append(messages, ai.Message{Role: m.Role, Content: m.Content})
	}
	// call asks the model (each attempt within the route's time limit, all
	// of them within the deadline); ok is false when too little time is left.
	call := func(msgs []ai.Message) (text string, ok bool, err error) {
		remaining := deadline.Sub(s.c.Now()).Truncate(time.Millisecond)
		if remaining < minimumAttempt {
			return "", false, nil
		}
		result, err := s.c.Client.GenerateText(budget, ai.StylistChat, ai.TextRequest{
			Messages: msgs, Temperature: &temp, MaxOutputTokens: &tokens, JSONSchema: schema, Permit: permit,
		})
		return result.Text, true, err
	}
	failed := func(err error) (turn, error) {
		if errors.Is(err, ai.ErrNotPermitted) {
			return stopped(err)
		}
		// The turn's own time ran out (not the caller's).
		if ctx.Err() == nil && budget.Err() != nil {
			return unavailable("deadline", true)
		}
		if errors.Is(err, ai.ErrPermitUnread) {
			return stopped(err)
		}
		var providerErr *ai.Error
		if errors.As(err, &providerErr) {
			again := !providerErr.Billed()
			return unavailable("provider_"+string(providerErr.Kind), again)
		}
		request("internal_error", "internal_error", false)
		return turn{}, fmt.Errorf("stylist: provider: %w", err)
	}
	// interpret validates an answer and resolves its references.
	interpret := func(text string) (answer Answer, resolved string, ids []string, err error) {
		answer, err = Interpret(text, built.Refs)
		if err == nil {
			resolved, ids, err = ground(answer, built)
		}
		return answer, resolved, ids, err
	}

	first, ok, err := call(messages)
	switch {
	case err != nil:
		return failed(err)
	case !ok:
		return unavailable("deadline", true)
	}
	answer, text, ids, err := interpret(first)
	if err != nil {
		// Malformed output is never retried; only unknown references get one
		// correction.
		var invalid *InvalidOutputError
		if !errors.As(err, &invalid) || invalid.Reason != InvalidReference {
			return unavailable("malformed_output", false)
		}
		corrected = true
		correction := append(slices.Clone(messages),
			ai.Message{Role: "assistant", Content: first},
			ai.Message{Role: "system", Content: Correction(invalid.InvalidRefs, built.Refs)})
		second, ok, err := call(correction)
		switch {
		case err != nil:
			return failed(err)
		case !ok:
			return unavailable("deadline", true)
		}
		answer, text, ids, err = interpret(second)
		if err != nil {
			if errors.As(err, &invalid) && invalid.Reason == InvalidReference {
				return unavailable("ungrounded_after_correction", false)
			}
			return unavailable("malformed_output", false)
		}
	}
	request("ok", "", true)
	return turn{text: platform.StripNUL(text), referencedIDs: ids, needsMoreInfo: answer.NeedsMoreInfo, provider: provider, model: model}, nil
}

// ─── Loading ────────────────────────────────────────────────────────────────

// loaded is what a turn reads of the database.
type loaded struct {
	items       []WardrobeRow
	profile     engine.Profile
	preferences Preferences
	colors      *ColorProfile
	history     []HistoryRow
}

// list reads a stored JSON list of texts; what is not one counts as empty
// and is logged. what names the row and the column, never a value.
func (s *Service) list(ctx context.Context, raw string, what ...any) []string {
	var values []string
	if err := json.Unmarshal([]byte(raw), &values); err != nil || values == nil {
		s.c.Log.WarnContext(ctx, "stylist: a stored list is not a list of texts; it counts as empty", what...)
		return []string{}
	}
	return values
}

// load reads what the context may use of the user's data (the caller adds
// the conversation so far).
func (s *Service) load(ctx context.Context, q *store.Queries, userID string) (loaded, error) {
	var data loaded
	rows, err := q.WardrobeForStylist(ctx, store.WardrobeForStylistParams{UserID: userID, RowLimit: wardrobeRows})
	if err != nil {
		return loaded{}, fmt.Errorf("wardrobe: %w", err)
	}
	data.items = make([]WardrobeRow, len(rows))
	for i, r := range rows {
		data.items[i] = WardrobeRow{
			Item: engine.Item{
				ID: r.ID, Category: r.Category, Subcategory: r.Subcategory, Colors: s.list(ctx, r.Colors, "item", r.ID, "column", "colors"),
				Pattern: r.Pattern, Material: r.Material, SleeveLength: r.SleeveLength, Fit: r.Fit, Style: r.Style,
				Season: s.list(ctx, r.Season, "item", r.ID, "column", "season"), Gender: r.Gender, Formality: r.Formality,
			},
			CreatedAt: r.CreatedAt,
		}
	}

	// The profile and the preferences: a user may have neither row.
	data.preferences = Preferences{PreferredStyles: []string{}, DislikedStyles: []string{}, FavoriteColors: []string{}, DislikedColors: []string{}}
	var gender *string
	switch profile, err := q.UserProfileByUser(ctx, userID); {
	case err == nil:
		gender, data.preferences.PreferredFit = profile.Gender, profile.PreferredFit
	case !errors.Is(err, pgx.ErrNoRows):
		return loaded{}, fmt.Errorf("profile: %w", err)
	}
	switch preferences, err := q.UserPreferencesByUser(ctx, userID); {
	case err == nil:
		of := func(raw, column string) []string {
			return s.list(ctx, raw, "preferences", preferences.ID, "column", column)
		}
		data.preferences.PreferredStyles, data.preferences.DislikedStyles = of(preferences.PreferredStyles, "preferredStyles"), of(preferences.DislikedStyles, "dislikedStyles")
		data.preferences.FavoriteColors, data.preferences.DislikedColors = of(preferences.FavoriteColors, "favoriteColors"), of(preferences.DislikedColors, "dislikedColors")
	case !errors.Is(err, pgx.ErrNoRows):
		return loaded{}, fmt.Errorf("preferences: %w", err)
	}
	p := data.preferences
	data.profile = engine.Profile{
		Gender: gender, PreferredFit: p.PreferredFit, PreferredStyles: p.PreferredStyles, DislikedStyles: p.DislikedStyles,
		FavoriteColors: p.FavoriteColors, DislikedColors: p.DislikedColors,
	}
	// The stored colour profile's summary; never made up when there is none.
	switch colors, err := q.ColorProfileOfUser(ctx, userID); {
	case err == nil:
		of := func(raw, column string) []string {
			return s.list(ctx, raw, "colorProfile", colors.ID, "column", column)
		}
		data.colors = &ColorProfile{
			Season: colors.Season, Undertone: colors.Undertone, ContrastLevel: colors.ContrastLevel,
			RecommendedColors: of(colors.RecommendedColors, "recommendedColors"), NeutralColors: of(colors.NeutralColors, "neutralColors"),
			CautionColors: of(colors.CautionColors, "cautionColors"),
		}
	case !errors.Is(err, pgx.ErrNoRows):
		return loaded{}, fmt.Errorf("colour profile: %w", err)
	}

	return data, nil
}

// historyRow is a stored message as the context reads it: unreadable
// metadata is no metadata, as in the Next.js route.
func historyRow(role, content, metadataJSON string) HistoryRow {
	var meta any = map[string]any{}
	if err := json.Unmarshal([]byte(metadataJSON), &meta); err != nil {
		meta = map[string]any{}
	}
	return HistoryRow{Role: role, Content: content, Metadata: meta}
}

// ─── Conversations ──────────────────────────────────────────────────────────

// ConversationSummary is a conversation in the list.
type ConversationSummary struct {
	ID        string
	Title     *string
	UpdatedAt time.Time
	// LastMessage and LastRole are the newest message's (nil without one).
	LastMessage, LastRole *string
}

// Conversations are the user's latest changed conversations.
func (s *Service) Conversations(ctx context.Context, userID string) ([]ConversationSummary, error) {
	rows, err := store.New(s.c.Pool).ConversationsOfUser(ctx, store.ConversationsOfUserParams{UserID: userID, RowLimit: ConversationsShown})
	if err != nil {
		return nil, fmt.Errorf("stylist: conversations: %w", err)
	}
	out := make([]ConversationSummary, len(rows))
	for i, r := range rows {
		out[i] = ConversationSummary{ID: r.ID, Title: r.Title, UpdatedAt: r.UpdatedAt, LastMessage: r.LastContent, LastRole: r.LastRole}
	}
	return out, nil
}

// StoredMessage is a message of a conversation.
type StoredMessage struct {
	ID, Role, Content string
	CreatedAt         time.Time
	// Shown is what an answer shows of the wardrobe (a message of the
	// user's shows nothing).
	Shown Shown
	// ReplyState is a user message's answer state (ReplyAnswering,
	// ReplyAnswered, ReplyFailed); nil for an answer.
	ReplyState *string
	// Reported: the user reported this answer, or an outfit saved from it
	// (docs/plan/R4.md); never a message of the user's.
	Reported bool
}

// Conversation is a conversation with its messages, the oldest first.
type Conversation struct {
	ID                   string
	Title                *string
	CreatedAt, UpdatedAt time.Time
	Messages             []StoredMessage
}

// Conversation is one of the user's conversations; ErrConversationNotFound
// when it is not the user's.
func (s *Service) Conversation(ctx context.Context, userID, id string) (Conversation, error) {
	var out Conversation
	err := pgx.BeginTxFunc(ctx, s.c.Pool, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}, func(tx pgx.Tx) error {
		q := store.New(tx)
		c, err := q.ConversationOfUser(ctx, store.ConversationOfUserParams{ID: id, UserID: userID})
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrConversationNotFound
		}
		if err != nil {
			return err
		}
		rows, err := q.MessagesOfConversation(ctx, store.MessagesOfConversationParams{ConversationID: id, UserID: userID, RowLimit: MessagesShown})
		if err != nil {
			return err
		}
		out = Conversation{ID: c.ID, Title: c.Title, CreatedAt: c.CreatedAt, UpdatedAt: c.UpdatedAt, Messages: make([]StoredMessage, len(rows))}
		refs := make([]answerRefs, len(rows))
		var answers []string
		for i, m := range rows {
			at := len(rows) - 1 - i
			out.Messages[at] = StoredMessage{ID: m.ID, Role: m.Role, Content: m.Content, CreatedAt: m.CreatedAt}
			if m.Role == "user" {
				out.Messages[at].ReplyState = m.ReplyState
			}
			if m.Role == "assistant" {
				refs[at] = refsOf(m.MetadataJson)
				answers = append(answers, m.ID)
			}
		}
		shown, err := s.shownFor(ctx, q, userID, refs)
		if err != nil {
			return err
		}
		reported := map[string]bool{}
		if len(answers) > 0 {
			ids, err := q.ReportedAnswersAmong(ctx, store.ReportedAnswersAmongParams{UserID: userID, Ids: answers})
			if err != nil {
				return fmt.Errorf("the reported answers: %w", err)
			}
			for _, id := range ids {
				reported[id] = true
			}
		}
		for i := range out.Messages {
			out.Messages[i].Shown = shown[i]
			out.Messages[i].Reported = out.Messages[i].Role == "assistant" && reported[out.Messages[i].ID]
		}
		return nil
	})
	switch {
	case errors.Is(err, ErrConversationNotFound):
		return Conversation{}, err
	case err != nil:
		return Conversation{}, fmt.Errorf("stylist: conversation: %w", err)
	}
	return out, nil
}

// prepare is what the stylist is given for the request r: the engine's
// candidates from the wardrobe (the engine picks, the model explains) and the
// context built from what was loaded, with the summary of what it holds.
func prepare(data loaded, r Request) (Built, Summary) {
	weather := r.Weather.Complete()
	occasion := r.Occasion()
	var candidates []engine.Candidate
	if len(data.items) > 0 {
		wardrobeItems := make([]engine.Item, len(data.items))
		for i, row := range data.items {
			wardrobeItems[i] = row.Item
		}
		top := float64(OutfitCandidates)
		candidates = engine.Generate(engine.Input{
			Wardrobe: wardrobeItems, Weather: engineWeather(weather), Occasion: occasion, Profile: &data.profile, TopN: &top,
		}).Outfits
	}
	built := Build(BuildInput{
		Items: data.items, Candidates: candidates, Occasion: occasion, Weather: weather,
		Preferences: &data.preferences, ColorProfile: data.colors,
	})
	return built, Summary{WardrobeItemCount: len(built.Refs), WeatherProvided: weather != nil, EventProvided: r.Event != nil}
}
