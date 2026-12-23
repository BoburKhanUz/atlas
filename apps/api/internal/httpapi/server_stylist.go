package httpapi

import (
	"context"
	"errors"
	"net/http"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
	"lookly/internal/i18n"
	"lookly/internal/idempotency"
	"lookly/internal/stylist"
	"lookly/internal/wardrobe"
)

// The messages of the stylist chat's refusals.
var (
	msgConversationNotFound = i18n.T("Suhbat topilmadi.", "Conversation not found.", "Беседа не найдена.")
	msgStylistUnavailable   = i18n.T("AI stilist hozir javob bera olmadi. Xabaringiz saqlanmadi — birozdan so‘ng qayta yuboring.",
		"The AI stylist could not answer right now. Your message was not saved — please send it again shortly.",
		"AI-стилист сейчас не смог ответить. Ваше сообщение не сохранено — отправьте его ещё раз чуть позже.")
	// msgRetryUnavailable: the message stays stored and failed, so the user
	// asks again rather than sends again.
	msgRetryUnavailable = i18n.T("AI stilist hozir javob bera olmadi. Birozdan so‘ng qayta urinib ko‘ring.",
		"The AI stylist could not answer right now. Please try again shortly.",
		"AI-стилист сейчас не смог ответить. Повторите попытку чуть позже.")
	msgStylistQuota = i18n.T("Bugungi AI stilist limiti tugadi. Limit Toshkent vaqti bilan yarim tunda yangilanadi.",
		"Today's AI stylist limit has been reached. It resets at midnight Tashkent time.",
		"Дневной лимит AI-стилиста исчерпан. Он обновится в полночь по ташкентскому времени.")
	msgStylistAnswering = i18n.T("Stilist oldingi xabaringizga javob tayyorlamoqda. Javobdan so‘ng yozing.",
		"The stylist is preparing an answer to your previous message. Please write after it arrives.",
		"Стилист готовит ответ на ваше предыдущее сообщение. Напишите после ответа.")
	msgTooManyAnswering = i18n.T("Stilist bir nechta xabaringizga javob tayyorlamoqda. Ulardan biri tugagach, yana yozing.",
		"The stylist is preparing answers to several of your messages. Write again once one of them is done.",
		"Стилист готовит ответы на несколько ваших сообщений. Напишите снова, когда один из них будет готов.")
	msgNotRetriable = i18n.T("Bu xabarga qayta javob so‘rab bo‘lmaydi.",
		"A new answer cannot be requested for this message.", "Для этого сообщения нельзя запросить ответ повторно.")
)

const (
	// stylistRetryAfter is the wait an unavailable stylist asks for.
	stylistRetryAfter = 15 * time.Second
	// answeringRetryAfter is the wait for an answer being prepared (the
	// stylist answers in seconds).
	answeringRetryAfter = 5 * time.Second
)

// chatRequest is the turn a judged body asks for (the gate's body rule has
// trimmed it); an event that is empty after trimming is none.
func chatRequest(body *contract.StylistChatRequest) stylist.Request {
	r := stylist.Request{Message: body.Message}
	if id, err := body.ConversationId.Get(); err == nil {
		r.ConversationID = &id
	}
	if w, err := body.Weather.Get(); err == nil {
		r.Weather = &stylist.PartialWeather{
			Temperature: w.Temperature, FeelsLike: w.FeelsLike, Condition: w.Condition,
			PrecipitationProbability: w.PrecipitationProbability, Humidity: w.Humidity, WindSpeed: w.WindSpeed, UVIndex: w.UvIndex,
		}
	}
	if event, err := body.Event.Get(); err == nil && event != "" {
		r.Event = &event
	}
	return r
}

// StylistChat: stores a message of the user's and queues its answer (B12
// part 2). The gate's body rule has judged the body; the Idempotency-Key is
// judged after it.
func (s *Server) StylistChat(ctx context.Context, request contract.StylistChatRequestObject) (contract.StylistChatResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errors.New("stylist chat: the gate's body rule left no body")
	}
	// The owner turned the stylist off (P1.4): refused before anything is
	// claimed or stored.
	if s.features(ctx).StylistOff {
		return nil, apierr.New(apierr.FeatureDisabled)
	}
	key, _, refusal := IdempotencyKey(requestFrom(ctx))
	if refusal != nil {
		return nil, refusal
	}
	accepted, err := s.s.Stylist.Accept(ctx, id.UserID, chatRequest(request.Body), key)
	if err != nil {
		return nil, chatError(err)
	}
	return askedResponse{body: askedBodyOf(accepted.Message), replayed: accepted.Replayed}, nil
}

// RetryStylistMessage: prepares the answer to a failed message of the
// user's again.
func (s *Server) RetryStylistMessage(ctx context.Context, request contract.RetryStylistMessageRequestObject) (contract.RetryStylistMessageResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if s.features(ctx).StylistOff {
		return nil, apierr.New(apierr.FeatureDisabled)
	}
	m, err := s.s.Stylist.Retry(ctx, id.UserID, itemID(request.Id))
	var failure *stylist.Failure
	if errors.As(err, &failure) && failure.Kind == stylist.Unavailable {
		e := apierr.With(apierr.AiUnavailable, msgRetryUnavailable)
		e.RetryAfter = stylistRetryAfter
		return nil, e
	}
	if err != nil {
		return nil, chatError(err)
	}
	return askedResponse{body: askedBodyOf(m)}, nil
}

// askedBody is the contract's StylistMessageResponse.
type askedBody struct {
	ConversationID string          `json:"conversationId"`
	Message        userMessageBody `json:"message"`
}

// userMessageBody is the contract's StylistUserMessage.
type userMessageBody struct {
	ID         string `json:"id"`
	Content    string `json:"content"`
	CreatedAt  string `json:"createdAt"`
	ReplyState string `json:"replyState"`
}

func askedBodyOf(m stylist.AskedMessage) askedBody {
	return askedBody{ConversationID: m.ConversationID, Message: userMessageBody{
		ID: m.ID, Content: m.Content, CreatedAt: isoMillis(m.CreatedAt), ReplyState: m.ReplyState,
	}}
}

// askedResponse is a message accepted for its answer: 202.
type askedResponse struct {
	body     askedBody
	replayed bool
}

func (r askedResponse) write(w http.ResponseWriter) error {
	if r.replayed {
		w.Header().Set("Idempotent-Replayed", "true")
	}
	return writeJSON(w, http.StatusAccepted, r.body)
}

func (r askedResponse) VisitStylistChatResponse(w http.ResponseWriter) error { return r.write(w) }

func (r askedResponse) VisitRetryStylistMessageResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// stylistItemBody is a wardrobe item an answer names (StylistItem).
type stylistItemBody struct {
	ID          string     `json:"id"`
	Category    string     `json:"category"`
	Subcategory *string    `json:"subcategory"`
	Colors      []string   `json:"colors"`
	Image       *imageBody `json:"image"`
}

// stylistOutfitBody is whether an answer can be saved (StylistOutfit).
type stylistOutfitBody struct {
	CanSave       bool    `json:"canSave"`
	SavedOutfitID *string `json:"savedOutfitId"`
}

// shown is the items and outfit members of what an answer shows, each
// item with its primary image signed now.
func (s *Server) shown(answer stylist.Shown, now time.Time) ([]stylistItemBody, stylistOutfitBody) {
	items := make([]stylistItemBody, len(answer.Items))
	for i, item := range answer.Items {
		items[i] = stylistItemBody{ID: item.ID, Category: item.Category, Subcategory: item.Subcategory, Colors: item.Colors}
		if p := wardrobe.Primary(item.Images); p >= 0 {
			image := s.imageBody(item.Images[p], now)
			items[i].Image = &image
		}
	}
	return items, stylistOutfitBody{CanSave: answer.CanSave, SavedOutfitID: answer.SavedOutfitID}
}

// chatError is a refusal of a message or of its retry as the contract
// answers it.
func chatError(err error) error {
	var failure *stylist.Failure
	var busy *idempotency.InProgressError
	switch {
	case errors.As(err, &failure) && failure.Kind == stylist.QuotaExceeded:
		e := apierr.With(apierr.AiQuotaExceeded, msgStylistQuota)
		e.RetryAfter = failure.RetryAfter
		return e
	case errors.As(err, &failure):
		// Not in the rollout: the answer's own failures end the message
		// failed in the worker, never here.
		e := apierr.With(apierr.AiUnavailable, msgStylistUnavailable)
		e.RetryAfter = stylistRetryAfter
		return e
	case errors.Is(err, stylist.ErrConversationNotFound):
		return apierr.With(apierr.NotFound, msgConversationNotFound)
	case errors.Is(err, stylist.ErrMessageNotFound):
		return apierr.New(apierr.NotFound)
	case errors.Is(err, stylist.ErrAnswering):
		e := apierr.With(apierr.Conflict, msgStylistAnswering)
		e.RetryAfter = answeringRetryAfter
		return e
	case errors.Is(err, stylist.ErrNotRetriable):
		return apierr.With(apierr.Conflict, msgNotRetriable)
	case errors.Is(err, stylist.ErrTooManyAnswering):
		e := apierr.With(apierr.RateLimited, msgTooManyAnswering)
		e.RetryAfter = answeringRetryAfter
		return e
	case errors.Is(err, stylist.ErrReplayGone):
		return apierr.New(apierr.NotFound)
	case errors.Is(err, stylist.ErrNoUser):
		// The account was deleted after the gate let the request in.
		return apierr.New(apierr.Unauthorized)
	case errors.Is(err, idempotency.ErrMismatch):
		return apierr.New(apierr.IdempotencyKeyMismatch)
	case errors.As(err, &busy):
		e := apierr.New(apierr.IdempotencyInProgress)
		e.RetryAfter = busy.RetryAfter
		return e
	case errors.Is(err, idempotency.ErrClaimLost):
		// Another request with the key took this one's place while it ran:
		// that one answers; this one stored nothing.
		e := apierr.New(apierr.IdempotencyInProgress)
		e.RetryAfter = 5 * time.Second
		return e
	}
	return err
}

// ListConversations: the caller's latest changed conversations.
func (s *Server) ListConversations(ctx context.Context, _ contract.ListConversationsRequestObject) (contract.ListConversationsResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	found, err := s.s.Stylist.Conversations(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	body := conversationListBody{Conversations: make([]conversationSummaryBody, len(found))}
	for i, c := range found {
		body.Conversations[i] = conversationSummaryBody{
			ID: c.ID, Title: c.Title, UpdatedAt: isoMillis(c.UpdatedAt), LastMessage: c.LastMessage, LastRole: c.LastRole,
		}
	}
	return conversationListResponse{body}, nil
}

type conversationListBody struct {
	Conversations []conversationSummaryBody `json:"conversations"`
}

type conversationSummaryBody struct {
	ID          string  `json:"id"`
	Title       *string `json:"title"`
	UpdatedAt   string  `json:"updatedAt"`
	LastMessage *string `json:"lastMessage"`
	LastRole    *string `json:"lastRole"`
}

type conversationListResponse struct{ body conversationListBody }

func (r conversationListResponse) VisitListConversationsResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}

// GetConversation: one of the caller's conversations with its messages.
func (s *Server) GetConversation(ctx context.Context, request contract.GetConversationRequestObject) (contract.GetConversationResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	c, err := s.s.Stylist.Conversation(ctx, id.UserID, itemID(request.Id))
	if errors.Is(err, stylist.ErrConversationNotFound) {
		return nil, apierr.New(apierr.NotFound)
	}
	if err != nil {
		return nil, err
	}
	body := conversationBody{
		ID: c.ID, Title: c.Title, CreatedAt: isoMillis(c.CreatedAt), UpdatedAt: isoMillis(c.UpdatedAt),
		Messages: make([]messageBody, len(c.Messages)),
	}
	now := s.now()
	for i, m := range c.Messages {
		body.Messages[i] = messageBody{ID: m.ID, Role: m.Role, Content: m.Content, CreatedAt: isoMillis(m.CreatedAt), ReplyState: m.ReplyState, Reported: m.Reported}
		body.Messages[i].Items, body.Messages[i].Outfit = s.shown(m.Shown, now)
	}
	return conversationResponse{conversationEnvelope{body}}, nil
}

// conversationBody is the conversation the contract describes (the Next.js
// route also sent its owner and its stored context, which no client reads).
type conversationBody struct {
	ID        string        `json:"id"`
	Title     *string       `json:"title"`
	CreatedAt string        `json:"createdAt"`
	UpdatedAt string        `json:"updatedAt"`
	Messages  []messageBody `json:"messages"`
}

type messageBody struct {
	ID        string            `json:"id"`
	Role      string            `json:"role"`
	Content   string            `json:"content"`
	CreatedAt string            `json:"createdAt"`
	Items     []stylistItemBody `json:"items"`
	Outfit    stylistOutfitBody `json:"outfit"`
	// ReplyState is a user message's answer state; nil for an answer.
	ReplyState *string `json:"replyState"`
	// Reported: the user reported this answer (docs/plan/R4.md).
	Reported bool `json:"reported"`
}

type conversationEnvelope struct {
	Conversation conversationBody `json:"conversation"`
}

type conversationResponse struct{ body conversationEnvelope }

func (r conversationResponse) VisitGetConversationResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}

// SaveStylistOutfit: saves the items of one of the caller's stylist answers
// as an outfit; the outfit saved from it before when it still exists.
func (s *Server) SaveStylistOutfit(ctx context.Context, request contract.SaveStylistOutfitRequestObject) (contract.SaveStylistOutfitResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	saved, created, err := s.s.Stylist.SaveOutfit(ctx, id.UserID, itemID(request.Id))
	var notAnOutfit *stylist.NotAnOutfitError
	switch {
	case errors.Is(err, stylist.ErrAnswerNotFound):
		return nil, apierr.New(apierr.NotFound)
	case errors.As(err, &notAnOutfit):
		message := notAnOutfit.Problem.Message()
		return nil, apierr.Validation(message, apierr.Detail{Path: "items", Message: message})
	case err != nil:
		return nil, err
	}
	status := http.StatusOK
	if created {
		status = http.StatusCreated
	}
	return outfitResponse{status, map[string]any{"outfit": savedBody(saved)}}, nil
}
