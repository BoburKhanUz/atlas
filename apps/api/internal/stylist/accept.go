package stylist

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"

	"lookly/internal/idempotency"
	"lookly/internal/platform"
	"lookly/internal/store"
)

// A user's message stored when it is sent, its answer prepared by the worker
// (docs/plan/B12-2.md): the refusals that need no AI happen here, before
// anything is stored; the message, its state and its job are written in one
// transaction.

// The states of a message's answer ("AiMessage"."replyState").
const (
	ReplyAnswering = "answering"
	ReplyAnswered  = "answered"
	ReplyFailed    = "failed"
)

// The reasons an answer failed ("AiMessage"."replyReason").
const (
	// ReasonAIUnavailable: the AI failed after the job's attempts, or its
	// answer broke the contract.
	ReasonAIUnavailable = "ai_unavailable"
	// ReasonStylistDisabled: the owner switched the stylist off before the
	// answer was prepared.
	ReasonStylistDisabled = "stylist_disabled"
)

// MaxAnsweringPerUser is how many of one user's messages may wait for their
// answer at once (across conversations): every user's answers share one
// worker queue.
const MaxAnsweringPerUser = 3

// acceptTimeout bounds the transaction that stores a message and its job:
// it does not stop with the request once the unit is taken.
const acceptTimeout = 10 * time.Second

// The refusals of a message (besides those of Chat).
var (
	// ErrAnswering: the conversation's last message still waits for its
	// answer.
	ErrAnswering = errors.New("stylist: an answer is being prepared in the conversation")
	// ErrTooManyAnswering: MaxAnsweringPerUser of the user's messages wait.
	ErrTooManyAnswering = errors.New("stylist: too many answers being prepared")
	// ErrMessageNotFound: no such message of the user's.
	ErrMessageNotFound = errors.New("stylist: no such message")
	// ErrNotRetriable: the message's answer did not fail, or the message is
	// not its conversation's last.
	ErrNotRetriable = errors.New("stylist: the message cannot be answered again")
)

// AskedMessage is a user's message as its sender sees it.
type AskedMessage struct {
	ID, ConversationID, Content string
	CreatedAt                   time.Time
	// ReplyState is the answer's state; ReplyReason why it failed.
	ReplyState  string
	ReplyReason *string
	// Last: the conversation's last message (only that one may be retried).
	Last bool
}

// Accepted is a message stored for its answer.
type Accepted struct {
	Message AskedMessage
	// Replayed: the message of an earlier request with the same key.
	Replayed bool
}

// Accept stores the user's message and queues its answer. key is the
// request's Idempotency-Key ("" for none). The refusals:
// ErrConversationNotFound, ErrReplayGone, ErrNoUser, ErrAnswering,
// ErrTooManyAnswering, *Failure (not in the rollout; the day's limit),
// idempotency.ErrMismatch, *idempotency.InProgressError and
// idempotency.ErrClaimLost.
func (s *Service) Accept(ctx context.Context, userID string, r Request, key string) (Accepted, error) {
	q := store.New(s.c.Pool)
	if r.ConversationID != nil {
		if _, err := q.ConversationOfUser(ctx, store.ConversationOfUserParams{ID: *r.ConversationID, UserID: userID}); err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return Accepted{}, ErrConversationNotFound
			}
			return Accepted{}, fmt.Errorf("stylist: conversation: %w", err)
		}
	}
	var claim *idempotency.Claim
	if key != "" {
		c, replay, err := s.c.Keys.Begin(ctx, idempotency.Request{UserID: userID, Route: Route, Key: key, Hash: r.Hash()})
		if err != nil {
			return Accepted{}, err
		}
		if replay != nil {
			return s.replayAccepted(ctx, q, userID, replay)
		}
		claim = c
	}
	accepted, err := s.accept(ctx, userID, r, claim)
	if err != nil && claim != nil {
		if released := s.c.Keys.Release(context.WithoutCancel(ctx), *claim); released != nil {
			s.c.Log.ErrorContext(ctx, "stylist: the idempotency key could not be released", "err", released.Error())
		}
	}
	return accepted, err
}

// replayAccepted is the message stored by the request that completed the
// key, as it is now.
func (s *Service) replayAccepted(ctx context.Context, q *store.Queries, userID string, r *idempotency.Replay) (Accepted, error) {
	if r.ResourceID == nil {
		return Accepted{}, ErrReplayGone
	}
	m, err := s.asked(ctx, q, userID, *r.ResourceID)
	if errors.Is(err, ErrMessageNotFound) {
		return Accepted{}, ErrReplayGone
	}
	if err != nil {
		return Accepted{}, err
	}
	return Accepted{Message: m, Replayed: true}, nil
}

// asked reads a message of the user's; ErrMessageNotFound when there is none.
func (s *Service) asked(ctx context.Context, q *store.Queries, userID, id string) (AskedMessage, error) {
	row, err := q.AskedMessageOfUser(ctx, store.AskedMessageOfUserParams{UserID: userID, ID: id})
	if errors.Is(err, pgx.ErrNoRows) {
		return AskedMessage{}, ErrMessageNotFound
	}
	if err != nil {
		return AskedMessage{}, fmt.Errorf("stylist: read the message: %w", err)
	}
	m := AskedMessage{ID: row.ID, ConversationID: row.ConversationId, Content: row.Content, CreatedAt: row.CreatedAt, ReplyReason: row.ReplyReason}
	if row.ReplyState != nil {
		m.ReplyState = *row.ReplyState
	}
	if row.Last != nil {
		m.Last = *row.Last
	}
	return m, nil
}

// waiting refuses a message while one of the conversation's (nil: a new
// one) waits for its answer, or MaxAnsweringPerUser of the user's.
func waiting(ctx context.Context, q *store.Queries, userID string, conversationID *string) error {
	if conversationID != nil {
		busy, err := q.AnsweringInConversation(ctx, *conversationID)
		if err != nil {
			return fmt.Errorf("stylist: answers in the conversation: %w", err)
		}
		if busy {
			return ErrAnswering
		}
	}
	n, err := q.CountAnsweringOfUser(ctx, userID)
	if err != nil {
		return fmt.Errorf("stylist: answers of the user: %w", err)
	}
	if n >= MaxAnsweringPerUser {
		return ErrTooManyAnswering
	}
	return nil
}

// chargedDay is the day of the unit an admission holds, none for the mock.
func chargedDay(a admission) pgtype.Date {
	if a.charge == nil {
		return pgtype.Date{}
	}
	return a.charge.Day()
}

// accept checks the waits, takes the unit and stores the message with its
// job, completing the claim (when there is one) in the same transaction.
func (s *Service) accept(ctx context.Context, userID string, r Request, claim *idempotency.Claim) (Accepted, error) {
	// Refused before a unit is taken; checked again under the user's lock.
	if err := waiting(ctx, store.New(s.c.Pool), userID, r.ConversationID); err != nil {
		return Accepted{}, err
	}
	adm, err := s.admit(ctx, userID)
	if err != nil {
		return Accepted{}, err
	}
	id := platform.NewID()
	var accepted Accepted
	written, err := s.inUser(ctx, userID, func(q *store.Queries, tx pgx.Tx) error {
		if err := waiting(ctx, q, userID, r.ConversationID); err != nil {
			return err
		}
		var conversationID string
		if r.ConversationID != nil {
			conversationID = *r.ConversationID
			// Still the user's: it may have been deleted meanwhile.
			touched, err := q.TouchAskedConversation(ctx, store.TouchAskedConversationParams{ID: conversationID, UserID: userID})
			if err != nil {
				return err
			}
			if touched != 1 {
				return ErrConversationNotFound
			}
		} else {
			conversationID = platform.NewID()
			title := platform.StripNUL(r.Title())
			if err := q.CreateAskedConversation(ctx, store.CreateAskedConversationParams{
				ID: conversationID, UserID: userID, Title: &title, ContextJson: r.Metadata(),
			}); err != nil {
				return err
			}
		}
		if err := q.CreateAskedMessage(ctx, store.CreateAskedMessageParams{
			ID: id, ConversationID: conversationID, Content: platform.StripNUL(r.Message), MetadataJson: r.Metadata(), ChargedDay: chargedDay(adm),
		}); err != nil {
			return err
		}
		if err := s.c.Queue.AnswerStylistTx(ctx, tx, id); err != nil {
			return err
		}
		if claim != nil {
			if err := idempotency.Complete(ctx, q, *claim, id, 202); err != nil {
				return err
			}
		}
		m, err := s.asked(ctx, q, userID, id)
		accepted = Accepted{Message: m}
		return err
	})
	if err == nil {
		return accepted, nil
	}
	return Accepted{}, s.unstored(ctx, userID, adm, written, "accept_failed", err)
}

// Retry prepares the answer to a failed message of the user's again: it
// takes a new unit of the day (none for the mock) and queues the answer,
// with the message answering, in one transaction. The refusals:
// ErrMessageNotFound, ErrNotRetriable, ErrTooManyAnswering, ErrNoUser and
// *Failure (not in the rollout; the day's limit).
func (s *Service) Retry(ctx context.Context, userID, id string) (AskedMessage, error) {
	q := store.New(s.c.Pool)
	m, err := s.asked(ctx, q, userID, id)
	if err != nil {
		return AskedMessage{}, err
	}
	if m.ReplyState != ReplyFailed || !m.Last {
		return AskedMessage{}, ErrNotRetriable
	}
	// Refused before a unit is taken; checked again under the user's lock.
	if err := waiting(ctx, q, userID, nil); err != nil {
		return AskedMessage{}, err
	}
	adm, err := s.admit(ctx, userID)
	if err != nil {
		return AskedMessage{}, err
	}
	var restarted AskedMessage
	written, err := s.inUser(ctx, userID, func(q *store.Queries, tx pgx.Tx) error {
		locked, err := q.LockAskedMessageOfUser(ctx, store.LockAskedMessageOfUserParams{UserID: userID, ID: id})
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrMessageNotFound
		}
		if err != nil {
			return err
		}
		// Another retry, or a new message, may have come first.
		if locked.ReplyState == nil || *locked.ReplyState != ReplyFailed || locked.Last == nil || !*locked.Last {
			return ErrNotRetriable
		}
		if err := waiting(ctx, q, userID, nil); err != nil {
			return err
		}
		if err := q.RestartAskedMessage(ctx, store.RestartAskedMessageParams{ID: id, ChargedDay: chargedDay(adm)}); err != nil {
			return err
		}
		if err := s.c.Queue.AnswerStylistTx(ctx, tx, id); err != nil {
			return err
		}
		restarted, err = s.asked(ctx, q, userID, id)
		return err
	})
	if err == nil {
		return restarted, nil
	}
	return AskedMessage{}, s.unstored(ctx, userID, adm, written, "retry_failed", err)
}

// inUser runs write in a transaction that holds the user (the order of an
// account's deletion and of an answer's end); written says the transaction
// was committed or its commit's outcome is not known. It does not stop with
// the request: the unit is already taken.
func (s *Service) inUser(ctx context.Context, userID string, write func(q *store.Queries, tx pgx.Tx) error) (written bool, err error) {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), acceptTimeout)
	defer cancel()
	err = pgx.BeginTxFunc(ctx, s.c.Pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) (err error) {
		defer func() { written = err == nil }()
		q := store.New(tx)
		if _, err := q.LockUser(ctx, userID); err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return ErrNoUser
			}
			return err
		}
		return write(q, tx)
	})
	return written, err
}

// unstored is the refusal of a message whose transaction failed, with the
// admission's unit given back, unless the commit's outcome is not known: if
// it landed, the message holds the unit and its job gives it back if unused;
// if not, the unit is lost to the user's day. Neither can be told here.
func (s *Service) unstored(ctx context.Context, userID string, adm admission, written bool, reason string, err error) error {
	if written {
		s.c.Log.ErrorContext(ctx, "stylist: whether a message holds its unit is not known", "userId", userID, "err", err.Error())
		return fmt.Errorf("stylist: store the message: %w", err)
	}
	s.release(ctx, adm, reason)
	var pgErr *pgconn.PgError
	switch {
	case errors.As(err, &pgErr) && pgErr.Code == foreignKeyViolation:
		return ErrNoUser
	case errors.Is(err, ErrConversationNotFound), errors.Is(err, ErrNoUser), errors.Is(err, ErrAnswering),
		errors.Is(err, ErrTooManyAnswering), errors.Is(err, ErrMessageNotFound), errors.Is(err, ErrNotRetriable),
		errors.Is(err, idempotency.ErrClaimLost):
		return err
	}
	return fmt.Errorf("stylist: store the message: %w", err)
}
