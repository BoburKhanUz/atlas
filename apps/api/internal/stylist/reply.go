package stylist

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/ai"
	"lookly/internal/platform"
	"lookly/internal/quota"
	"lookly/internal/store"
)

// The answer to a stored message, in the worker (docs/plan/B12-2.md). The
// job reads what the stylist may use when it runs (the conversation so far,
// the wardrobe, the profile, the colour profile; the weather and the event
// stored with the message), asks the model, and in one transaction stores
// the answer and ends the message answered. A failure worth trying again is
// returned for the job's next attempt; on its last attempt, or when the
// model's answer broke the contract, the message ends failed. The unit the
// message holds is given back, once, in the transaction that ends it failed
// (quota.GiveBack: within a daily bound when the model answered).

// AbandonedAfter is how long after it was sent, or retried, a message still
// waiting for its answer is taken for abandoned: longer than its job can last
// (three attempts of at most jobs.AnswerTimeout each, 80 seconds with the
// stylist's deadline, and River's waits of 1 and 16 seconds between them:
// about four and a half minutes) plus a wait in a busy queue. Its job is
// gone: the worker stopped during an attempt, or the last attempt could not
// write the end. A job marked running for longer than this has stopped too,
// since no attempt lasts that long.
const AbandonedAfter = 10 * time.Minute

// endTimeout bounds the transaction that ends an answer: it does not stop
// with the attempt, so an answer the provider gave is not lost to a timeout
// just after it.
const endTimeout = 10 * time.Second

// storedRequest is what the message's metadata says of its request: the
// weather and the event it was sent with (Request.Metadata).
type storedRequest struct {
	Weather *struct {
		Temperature              *float64 `json:"temperature"`
		FeelsLike                *float64 `json:"feelsLike"`
		Condition                *string  `json:"condition"`
		PrecipitationProbability *float64 `json:"precipitationProbability"`
		Humidity                 *float64 `json:"humidity"`
		WindSpeed                *float64 `json:"windSpeed"`
		UVIndex                  *float64 `json:"uvIndex"`
	} `json:"weather"`
	Event *string `json:"event"`
}

// requestOf is the request a stored message was sent with; metadata that
// cannot be read is a request without weather and event (logged).
func (s *Service) requestOf(ctx context.Context, m store.MessageToAnswerRow) Request {
	r := Request{Message: m.Content, ConversationID: &m.ConversationId}
	var stored storedRequest
	if err := json.Unmarshal([]byte(m.MetadataJson), &stored); err != nil {
		s.c.Log.WarnContext(ctx, "stylist: a message's metadata is not readable; it is answered without its weather and event", "message", m.ID)
		return r
	}
	if w := stored.Weather; w != nil {
		r.Weather = &PartialWeather{
			Temperature: w.Temperature, FeelsLike: w.FeelsLike, Condition: w.Condition,
			PrecipitationProbability: w.PrecipitationProbability, Humidity: w.Humidity, WindSpeed: w.WindSpeed, UVIndex: w.UVIndex,
		}
	}
	r.Event = stored.Event
	return r
}

// Answer prepares the answer to the message messageID, if it still waits for
// one (a message whose account is gone, or answered meanwhile, is no error:
// nothing is written). last says this is the job's last attempt: a failure
// worth trying again then ends the message failed instead of being returned.
// Any error returned is worth trying again.
func (s *Service) Answer(ctx context.Context, messageID string, last bool) error {
	m, err := store.New(s.c.Pool).MessageToAnswer(ctx, messageID)
	if errors.Is(err, pgx.ErrNoRows) {
		s.c.Log.InfoContext(ctx, "stylist: a message to answer is gone or answered", "message", messageID)
		return nil
	}
	if err != nil {
		return fmt.Errorf("stylist: read the message: %w", err)
	}
	if s.c.Allowed != nil && !s.c.Allowed(ctx) {
		provider, model := s.c.Client.TextProviderOf(ai.StylistChat)
		s.c.Monitor.RecordRequest(ctx, ai.RequestRecord{Feature: ai.StylistChat, Provider: provider, Model: model, Outcome: "disabled", Reason: ai.AdminDisabled})
		return s.fail(ctx, m, ReasonStylistDisabled, refund{reason: ai.AdminDisabled})
	}
	r := s.requestOf(ctx, m)

	var data loaded
	err = pgx.BeginTxFunc(ctx, s.c.Pool, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}, func(tx pgx.Tx) (err error) {
		q := store.New(tx)
		if data, err = s.load(ctx, q, m.UserId); err != nil {
			return err
		}
		rows, err := q.HistoryBefore(ctx, store.HistoryBeforeParams{ConversationID: m.ConversationId, CreatedAt: m.CreatedAt, ID: m.ID, RowLimit: historyRows})
		if err != nil {
			return fmt.Errorf("history: %w", err)
		}
		data.history = make([]HistoryRow, len(rows))
		for i, row := range rows {
			data.history[len(rows)-1-i] = historyRow(row.Role, row.Content, row.MetadataJson)
		}
		return nil
	})
	if err != nil {
		return s.retry(ctx, m, last, fmt.Errorf("stylist: load: %w", err))
	}
	built, summary := prepare(data, r)

	// A message holds a unit exactly when it was admitted for the provider;
	// one admitted for the mock stays with the mock.
	t, err := s.turn(ctx, m.UserId, r.Message, r.Event, built, data.history, !m.ChargedDay.Valid)
	var u *unanswered
	switch {
	case errors.As(err, &u) && !u.again:
		// The provider answered, but broke the contract: asked again on every
		// attempt, it would bill each answer. Or the user's consent ended.
		// The message ends failed now; the user may try again.
		return s.fail(ctx, m, ReasonAIUnavailable, refundOf(err))
	case err != nil:
		return s.retry(ctx, m, last, err)
	}
	meta, err := json.Marshal(assistantMetadata{
		WardrobeItemCount: summary.WardrobeItemCount, WeatherProvided: summary.WeatherProvided, EventProvided: summary.EventProvided,
		Provider: t.provider, Model: t.model, PromptVersion: PromptVersion, ReferencedItemIDs: t.referencedIDs, NeedsMoreInfo: t.needsMoreInfo,
	})
	if err != nil {
		return s.retry(ctx, m, last, fmt.Errorf("stylist: the answer's metadata: %w", err))
	}
	// The outcome could not be stored: worth trying again (it asks the
	// provider again), and on the last attempt the message ends failed
	// rather than waiting for ever.
	return s.retry(ctx, m, last, s.inMessage(ctx, m, refund{}, func(ctx context.Context, q *store.Queries) error {
		at, err := q.CreateAnswer(ctx, store.CreateAnswerParams{ID: platform.NewID(), Content: t.text, MetadataJson: string(meta), AskedID: m.ID})
		if err != nil {
			return err
		}
		if _, err := q.TouchConversation(ctx, store.TouchConversationParams{ID: m.ConversationId, UserID: m.UserId, At: at}); err != nil {
			return err
		}
		return q.EndAskedMessage(ctx, store.EndAskedMessageParams{ID: m.ID, State: ReplyAnswered})
	}))
}

// retry returns a failure worth trying again (nil: none), or, on the last
// attempt, ends the message failed with its unit back.
func (s *Service) retry(ctx context.Context, m store.MessageToAnswerRow, last bool, cause error) error {
	if cause == nil {
		return nil
	}
	if !last {
		if refundOf(cause).refused {
			s.markRefused(ctx, m.ID)
		}
		return cause
	}
	s.c.Log.WarnContext(ctx, "stylist: an answer failed for the last time", "message", m.ID, "err", cause.Error())
	return s.fail(ctx, m, ReasonAIUnavailable, refundOf(cause))
}

// markRefused keeps with the message that an attempt got an answer the
// server refused, for the end of a job that goes on (endIn). A mark that
// could not be written is logged: the unit then goes back as if no answer
// had come.
func (s *Service) markRefused(ctx context.Context, messageID string) {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), endTimeout)
	defer cancel()
	if err := store.New(s.c.Pool).MarkMessageAnswerRefused(ctx, messageID); err != nil {
		s.c.Log.ErrorContext(ctx, "stylist: a refused answer could not be marked", "message", messageID, "err", err.Error())
	}
}

// fail ends the message failed for reason, giving its unit back.
func (s *Service) fail(ctx context.Context, m store.MessageToAnswerRow, reason string, back refund) error {
	return s.inMessage(ctx, m, back, func(ctx context.Context, q *store.Queries) error {
		return q.EndAskedMessage(ctx, store.EndAskedMessageParams{ID: m.ID, State: ReplyFailed, Reason: &reason})
	})
}

// inMessage runs write in a transaction that holds the user and the message,
// still waiting for its answer, in that order (the order of an account's
// deletion), giving the unit the message holds back in it, as back says; an
// earlier attempt's refused answer makes it a refused one's. An account or a
// message gone, or answered, meanwhile ends it without writing.
func (s *Service) inMessage(ctx context.Context, m store.MessageToAnswerRow, back refund, write func(ctx context.Context, q *store.Queries) error) error {
	_, err := s.endIn(ctx, m, back, write)
	return err
}

// endIn is inMessage that also says whether write ran: false when the
// account or the message was gone, or the message answered or ended, by the
// time it was locked.
func (s *Service) endIn(ctx context.Context, m store.MessageToAnswerRow, back refund, write func(ctx context.Context, q *store.Queries) error) (bool, error) {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), endTimeout)
	defer cancel()
	refunded := false
	err := pgx.BeginTxFunc(ctx, s.c.Pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if _, err := q.LockUser(ctx, m.UserId); err != nil {
			return err
		}
		locked, err := q.LockMessageToAnswer(ctx, m.ID)
		if err != nil {
			return err
		}
		if err := write(ctx, q); err != nil {
			return err
		}
		if back.reason == "" || !locked.ChargedDay.Valid {
			return nil
		}
		refunded, err = quota.GiveBack(ctx, q, m.UserId, ai.StylistChat, locked.ChargedDay, back.refused || locked.RefusedAnswer)
		return err
	})
	if errors.Is(err, pgx.ErrNoRows) {
		s.c.Log.InfoContext(ctx, "stylist: a message was removed, answered or ended while its answer was prepared", "message", m.ID)
		return false, nil
	}
	if err != nil {
		return false, fmt.Errorf("stylist: end the answer: %w", err)
	}
	if refunded && s.c.Events != nil {
		s.c.Events.RecordQuota(ctx, ai.StylistChat, "", "refunded", back.reason)
	}
	return true, nil
}

// EndAbandoned ends as failed up to limit messages still waiting for their
// answer AbandonedAfter after they were sent or retried, each with its unit
// given back, as the job's last attempt would have; the user may try again.
// A message with an answer job that can still run is not abandoned; a job
// marked running whose attempt began AbandonedAfter ago cannot run (its
// worker stopped, and River gives such a job back only after an hour). One
// retried or given a job between the read and the lock is left as it is. It
// says how many it ended (not one removed or ended meanwhile).
func (s *Service) EndAbandoned(ctx context.Context, limit int) (int, error) {
	q := store.New(s.c.Pool)
	now, err := q.StylistNow(ctx)
	if err != nil {
		return 0, fmt.Errorf("stylist: clock: %w", err)
	}
	before := now.Add(-AbandonedAfter).UTC()
	rows, err := q.AbandonedAskedMessages(ctx, store.AbandonedAskedMessagesParams{Before: before, StuckSeconds: AbandonedAfter.Seconds(), RowLimit: int32(limit)})
	if err != nil {
		return 0, fmt.Errorf("stylist: find abandoned answers: %w", err)
	}
	ended := 0
	for _, row := range rows {
		// Each end runs on its own context (a unit is held); a stopped run
		// leaves the rest to the next.
		if err := ctx.Err(); err != nil {
			return ended, err
		}
		m := store.MessageToAnswerRow{ID: row.ID, UserId: row.UserId}
		reason := ReasonAIUnavailable
		wrote, err := s.endIn(ctx, m, refund{reason: "answer_abandoned"}, func(ctx context.Context, q *store.Queries) error {
			// A retry or a new job may have come between the read and the lock.
			still, err := q.AskedMessageStillAbandoned(ctx, store.AskedMessageStillAbandonedParams{ID: m.ID, Before: before, StuckSeconds: AbandonedAfter.Seconds()})
			if err != nil {
				return err
			}
			if !still {
				return errNotAbandoned
			}
			return q.EndAskedMessage(ctx, store.EndAskedMessageParams{ID: m.ID, State: ReplyFailed, Reason: &reason})
		})
		if errors.Is(err, errNotAbandoned) {
			continue
		}
		if err != nil {
			return ended, err
		}
		if !wrote {
			// Removed, or ended by another run, meanwhile.
			continue
		}
		s.c.Log.WarnContext(ctx, "stylist: an answer was abandoned; its message ended failed", "message", m.ID, "userId", m.UserId)
		ended++
	}
	return ended, nil
}

// errNotAbandoned leaves a message that waits again, or has a job again, by
// the time it is locked.
var errNotAbandoned = errors.New("stylist: the message is not abandoned")
