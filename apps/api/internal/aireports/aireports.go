// Package aireports takes a user's reports of AI content (Shikoyat qilish,
// docs/plan/R4.md): a stylist answer, the stylist's choice among a
// generation's outfits, a saved outfit whose explanation the server marked
// as the stylist's, and the colour profile's current analysis. A report
// names a server-side object, never text from the app; it keeps a copy of
// what was reported, read here in the same transaction. One user reports
// one AI text once: a saved outfit's text is the answer's or the choice's
// it came from, and a repeat answers with the existing report. New reports
// are limited to HourLimit an hour and DayLimit a Tashkent day per user.
package aireports

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/color"
	"lookly/internal/platform"
	"lookly/internal/store"
)

// The kinds of object a report names.
const (
	StylistAnswer = "stylist_answer"
	OutfitChoice  = "outfit_choice"
	SavedOutfit   = "saved_outfit"
	ColorProfile  = "color_profile"
)

// Kinds are the kinds of object, in the contract's order.
var Kinds = []string{StylistAnswer, OutfitChoice, SavedOutfit, ColorProfile}

// Reasons are the reasons a user picks, in the owner's order: "Haqoratli
// yoki noo‘rin", "Xavfli maslahat", "Noto‘g‘ri yoki ma’nosiz", "Boshqa".
var Reasons = []string{"offensive", "dangerous", "wrong", "other"}

const (
	// MaxNote is a note's longest length, in UTF-16 units (as the block
	// note counts them).
	MaxNote = 500
	// HourLimit is how many new reports a user makes in an hour.
	HourLimit = 10
	// DayLimit is how many new reports a user makes in a Tashkent day.
	DayLimit = 20
)

var (
	// ErrNotFound: the object is not the user's, or not reportable now.
	ErrNotFound = errors.New("aireports: nothing to report")
	// ErrNoUser: the account was deleted after the gate let the request in.
	ErrNoUser = errors.New("aireports: no such user")
)

// LimitError: a new report would pass a limit; one may be made after
// RetryAfter.
type LimitError struct{ RetryAfter time.Duration }

func (e *LimitError) Error() string { return "aireports: too many new reports" }

// Request is a report as the body rule took it.
type Request struct {
	Kind, ID, Reason string
	// AnalyzedAt is the colour profile analysis the user saw (color_profile
	// only).
	AnalyzedAt *time.Time
	// Note is the user's note, trimmed and not empty; nil for none.
	Note *string
}

// Report is a stored report as the user's answer carries it.
type Report struct {
	ID, Kind, Reason string
	CreatedAt        time.Time
}

// Service takes reports.
type Service struct {
	pool *pgxpool.Pool
	log  *slog.Logger
}

// New returns a Service over the pool.
func New(pool *pgxpool.Pool, log *slog.Logger) *Service {
	return &Service{pool: pool, log: log}
}

// subject is the AI text an object is: the answer, the choice, or the
// colour profile's analysis (its id and time).
type subject struct {
	kind, id string
	at       *time.Time
}

// reported is an object found reportable: its text and the copy to keep.
type reported struct {
	subject subject
	content any
}

// Report stores the user's report, or answers with the user's report of
// the same AI text (created false), which it leaves as it is. The refusals:
// ErrNotFound, *LimitError and ErrNoUser, in the spec's order (the object,
// then an existing report, then the limits). A user's reports are made one
// at a time (the user's row is locked), so two reports of one text sent
// at once make one, and the limits count exactly.
func (s *Service) Report(ctx context.Context, userID string, r Request) (report Report, created bool, err error) {
	err = pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if _, err := q.LockUser(ctx, userID); errors.Is(err, pgx.ErrNoRows) {
			return ErrNoUser
		} else if err != nil {
			return fmt.Errorf("the user: %w", err)
		}
		object, err := find(ctx, q, userID, r)
		if err != nil {
			return err
		}
		existing, err := q.AiReportOfSubject(ctx, store.AiReportOfSubjectParams{
			UserID: userID, SubjectKind: object.subject.kind, SubjectID: object.subject.id, SubjectAt: object.subject.at,
		})
		if err == nil {
			report = Report{ID: existing.ID, Kind: existing.Kind, Reason: existing.Reason, CreatedAt: existing.CreatedAt}
			return nil
		}
		if !errors.Is(err, pgx.ErrNoRows) {
			return fmt.Errorf("an existing report: %w", err)
		}
		if err := withinLimits(ctx, q, userID); err != nil {
			return err
		}
		content, err := json.Marshal(object.content)
		if err != nil {
			return fmt.Errorf("the copy: %w", err)
		}
		row, err := q.InsertAiReport(ctx, store.InsertAiReportParams{
			ID: platform.NewID(), UserID: userID, Kind: r.Kind, ObjectID: r.ID, SubjectKind: object.subject.kind,
			SubjectID: object.subject.id, SubjectAt: object.subject.at, Reason: r.Reason, Note: r.Note, Content: content,
		})
		if err != nil {
			return fmt.Errorf("the report: %w", err)
		}
		report, created = Report{ID: row.ID, Kind: row.Kind, Reason: row.Reason, CreatedAt: row.CreatedAt}, true
		return nil
	})
	var limited *LimitError
	switch {
	case errors.Is(err, ErrNotFound), errors.Is(err, ErrNoUser), errors.As(err, &limited):
		return Report{}, false, err
	case err != nil:
		return Report{}, false, fmt.Errorf("aireports: report: %w", err)
	}
	// Only the report's id and kind: never the note or the reported text.
	if created {
		s.log.InfoContext(ctx, "ai content reported", "reportId", report.ID, "kind", report.Kind)
	}
	return report, created, nil
}

// withinLimits refuses (*LimitError) a new report past HourLimit in the
// last hour or DayLimit since the Tashkent day's midnight, on the
// database's clock; the wait is until the first limit passed frees a place.
func withinLimits(ctx context.Context, q *store.Queries, userID string) error {
	clock, err := q.AiReportClock(ctx)
	if err != nil {
		return fmt.Errorf("the clock: %w", err)
	}
	now, midnight := clock.Now.Time, clock.Midnight.Time
	hourAgo := now.Add(-time.Hour)
	times, err := q.AiReportTimesSince(ctx, store.AiReportTimesSinceParams{UserID: userID, Since: earliest(hourAgo, midnight)})
	if err != nil {
		return fmt.Errorf("the reports' times: %w", err)
	}
	var lastHour []time.Time
	today := 0
	for _, t := range times {
		if t.After(hourAgo) {
			lastHour = append(lastHour, t) // the newest first
		}
		if !t.Before(midnight) {
			today++
		}
	}
	var wait time.Duration
	if len(lastHour) >= HourLimit {
		// The place frees when the HourLimit-th newest leaves the hour.
		wait = lastHour[HourLimit-1].Add(time.Hour).Sub(now)
	}
	if today >= DayLimit {
		wait = max(wait, midnight.Add(24*time.Hour).Sub(now))
	}
	if wait > 0 {
		return &LimitError{RetryAfter: wait}
	}
	return nil
}

func earliest(a, b time.Time) time.Time {
	if a.Before(b) {
		return a
	}
	return b
}

// find is the object the request names, when it is the user's and
// reportable now, with the AI text it is and the copy to keep; ErrNotFound
// otherwise.
func find(ctx context.Context, q *store.Queries, userID string, r Request) (reported, error) {
	switch r.Kind {
	case StylistAnswer:
		copied, err := answerCopy(ctx, q, userID, r.ID)
		if err != nil {
			return reported{}, err
		}
		return reported{subject{kind: StylistAnswer, id: r.ID}, copied}, nil
	case OutfitChoice:
		choice, err := q.StylistChoice(ctx, store.StylistChoiceParams{PickID: r.ID, UserID: userID})
		if err != nil {
			return reported{}, notFound(err, "the choice")
		}
		return reported{subject{kind: OutfitChoice, id: r.ID}, choiceContent{
			Kind: OutfitChoice, Explanation: choice.Explanation, Occasion: choice.Occasion, GeneratedAt: isoMillis(choice.At),
		}}, nil
	case SavedOutfit:
		outfit, err := q.ReportableOutfit(ctx, store.ReportableOutfitParams{ID: r.ID, UserID: userID})
		if err != nil {
			return reported{}, notFound(err, "the outfit")
		}
		copied := outfitContent{Kind: SavedOutfit, Explanation: outfit.Explanation, Name: outfit.Name, Source: outfit.Source}
		if outfit.Source == StylistAnswer {
			// The answer's question, while the answer exists.
			answer, err := answerCopy(ctx, q, userID, outfit.SourceID)
			switch {
			case err == nil:
				copied.Question = answer.Question
			case !errors.Is(err, ErrNotFound):
				return reported{}, err
			}
		}
		return reported{subject{kind: outfit.Source, id: outfit.SourceID}, copied}, nil
	case ColorProfile:
		profile, err := color.CurrentIn(ctx, q, userID)
		if err != nil {
			return reported{}, err
		}
		// The current analysis only: a re-analysed or deleted one is gone.
		if profile == nil || profile.ID != r.ID || r.AnalyzedAt == nil || !profile.AnalyzedAt.Equal(*r.AnalyzedAt) {
			return reported{}, ErrNotFound
		}
		at := profile.AnalyzedAt.UTC()
		return reported{subject{kind: ColorProfile, id: profile.ID, at: &at}, colorContent{
			Kind: ColorProfile, Season: profile.Season, SecondarySeason: profile.SecondarySeason, Undertone: profile.Undertone,
			ContrastLevel: profile.ContrastLevel, SkinTone: profile.SkinTone, HairColor: profile.HairColor, EyeColor: profile.EyeColor,
			RecommendedColors: profile.RecommendedColors, NeutralColors: profile.NeutralColors, CautionColors: profile.Caution,
			Confidence: profile.Confidence, AnalyzedAt: isoMillis(profile.AnalyzedAt),
		}}, nil
	}
	return reported{}, ErrNotFound
}

// answerCopy is the copy of a stylist answer of the user's: its text, its
// time and the user's message it answered.
func answerCopy(ctx context.Context, q *store.Queries, userID, id string) (answerContent, error) {
	answer, err := q.ReportableAnswer(ctx, store.ReportableAnswerParams{UserID: userID, ID: id})
	if err != nil {
		return answerContent{}, notFound(err, "the answer")
	}
	copied := answerContent{Kind: StylistAnswer, Answer: answer.Content, AnsweredAt: isoMillis(answer.CreatedAt)}
	question, err := q.QuestionBefore(ctx, store.QuestionBeforeParams{ConversationID: answer.ConversationId, BeforeAt: answer.CreatedAt, BeforeID: answer.ID})
	switch {
	case err == nil:
		copied.Question = &question
	case !errors.Is(err, pgx.ErrNoRows):
		return answerContent{}, fmt.Errorf("the question: %w", err)
	}
	return copied, nil
}

func notFound(err error, what string) error {
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrNotFound
	}
	return fmt.Errorf("%s: %w", what, err)
}

func isoMillis(t time.Time) string { return t.UTC().Format("2006-01-02T15:04:05.000Z") }

// The copies, in the shapes the admin's report answers them
// (AdminAiReportContent in docs/api/openapi.json).

type answerContent struct {
	Kind       string  `json:"kind"`
	Answer     string  `json:"answer"`
	AnsweredAt string  `json:"answeredAt"`
	Question   *string `json:"question"`
}

type choiceContent struct {
	Kind        string  `json:"kind"`
	Explanation string  `json:"explanation"`
	Occasion    *string `json:"occasion"`
	GeneratedAt string  `json:"generatedAt"`
}

type outfitContent struct {
	Kind        string  `json:"kind"`
	Explanation string  `json:"explanation"`
	Name        *string `json:"name"`
	Source      string  `json:"source"`
	Question    *string `json:"question"`
}

type colorContent struct {
	Kind              string   `json:"kind"`
	Season            *string  `json:"season"`
	SecondarySeason   *string  `json:"secondarySeason"`
	Undertone         *string  `json:"undertone"`
	ContrastLevel     *string  `json:"contrastLevel"`
	SkinTone          *string  `json:"skinTone"`
	HairColor         *string  `json:"hairColor"`
	EyeColor          *string  `json:"eyeColor"`
	RecommendedColors []string `json:"recommendedColors"`
	NeutralColors     []string `json:"neutralColors"`
	CautionColors     []string `json:"cautionColors"`
	Confidence        *float64 `json:"confidence"`
	AnalyzedAt        string   `json:"analyzedAt"`
}
