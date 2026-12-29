package httpapi

import (
	"context"
	"errors"
	"io"
	"net/http"
	"time"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/admin"
	"lookly/internal/appsettings"
	"lookly/internal/httpapi/contract"
	"lookly/internal/telegram"
)

// telegramWebhookRoute is where Telegram sends the bot's updates; it is
// served by hand, as the payment callbacks are.
const telegramWebhookRoute = "POST " + telegram.WebhookPath

// TelegramBodyLimit is the largest update read: a message is at most 4096
// characters, with the message it answers and their entities beside it.
const TelegramBodyLimit = 256 << 10

func (s *Server) handTelegram(mux *http.ServeMux) {
	mux.HandleFunc(telegramWebhookRoute, s.telegramUpdate)
}

// telegramUpdate takes one update of the bot. Whether it is Telegram's is
// settled before its body is read.
func (s *Server) telegramUpdate(w http.ResponseWriter, r *http.Request) {
	refuse := func(err error) {
		if errors.Is(err, telegram.ErrNotTelegram) {
			providerAnswer(w, r, http.StatusUnauthorized, webhookError{"unauthorized"})
			return
		}
		infoFrom(r.Context()).log.Error("telegram: an update not handled", "error", err)
		providerAnswer(w, r, http.StatusServiceUnavailable, webhookError{"unavailable"})
	}
	if s.s.Telegram == nil {
		refuse(telegram.ErrNotTelegram)
		return
	}
	bot, err := s.s.Telegram.Check(r.Context(), r.Header.Get(telegram.SecretHeader))
	if err != nil {
		refuse(err)
		return
	}
	body, err := io.ReadAll(r.Body)
	var tooLarge *http.MaxBytesError
	switch {
	case errors.As(err, &tooLarge):
		// Sent again it would be as large: taken, and dropped.
		infoFrom(r.Context()).log.Warn("telegram: an update too large to read was dropped")
		providerAnswer(w, r, http.StatusOK, struct{}{})
		return
	case err != nil:
		refuse(err)
		return
	}
	reply, err := s.s.Telegram.Handle(r.Context(), bot, body)
	if err != nil {
		refuse(err)
		return
	}
	if reply == nil {
		reply = struct{}{}
	}
	providerAnswer(w, r, http.StatusOK, reply)
}

// GetAdminTelegram is the bot's state (Tizim sozlamalari, Telegram bot).
func (s *Server) GetAdminTelegram(ctx context.Context, _ contract.GetAdminTelegramRequestObject) (contract.GetAdminTelegramResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	state, err := s.s.AdminTelegram.State(ctx)
	if err != nil {
		return nil, err
	}
	return contract.GetAdminTelegram200JSONResponse(adminTelegramOf(state)), nil
}

// PutAdminTelegram connects a bot (a Super Admin's, which the gate checks).
func (s *Server) PutAdminTelegram(ctx context.Context, request contract.PutAdminTelegramRequestObject) (contract.PutAdminTelegramResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	state, err := s.s.AdminTelegram.Connect(ctx, who, request.Body.Username, request.Body.Token, request.Body.Code)
	if err != nil {
		return nil, err
	}
	return contract.PutAdminTelegram200JSONResponse(adminTelegramOf(state)), nil
}

// DisconnectAdminTelegram removes the bot (as above).
func (s *Server) DisconnectAdminTelegram(ctx context.Context, request contract.DisconnectAdminTelegramRequestObject) (contract.DisconnectAdminTelegramResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	state, err := s.s.AdminTelegram.Disconnect(ctx, who, request.Body.Code)
	if err != nil {
		return nil, err
	}
	return contract.DisconnectAdminTelegram200JSONResponse(adminTelegramOf(state)), nil
}

// PutAdminTelegramSignIn saves the switches of signing in through the bot
// (as above).
func (s *Server) PutAdminTelegramSignIn(ctx context.Context, request contract.PutAdminTelegramSignInRequestObject) (contract.PutAdminTelegramSignInResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	state, err := s.s.AdminTelegram.SetSignIn(ctx, who, request.Body.Enabled, request.Body.Ios)
	if err != nil {
		return nil, err
	}
	return contract.PutAdminTelegramSignIn200JSONResponse(adminTelegramOf(state)), nil
}

// PutAdminTelegramNotifications saves the switches of the bot's
// notifications (as above).
func (s *Server) PutAdminTelegramNotifications(ctx context.Context, request contract.PutAdminTelegramNotificationsRequestObject) (contract.PutAdminTelegramNotificationsResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	k := request.Body.Kinds
	state, err := s.s.AdminTelegram.SetNotifications(ctx, who, request.Body.Enabled, appsettings.TelegramKinds{
		NewSignIn: k.NewSignIn, Premium: k.Premium, MorningOutfit: k.MorningOutfit, GarmentAnalysis: k.GarmentAnalysis,
	})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminTelegramNotifications200JSONResponse(adminTelegramOf(state)), nil
}

// GetAdminTelegramWebhook is how Telegram sees the webhook now.
func (s *Server) GetAdminTelegramWebhook(ctx context.Context, _ contract.GetAdminTelegramWebhookRequestObject) (contract.GetAdminTelegramWebhookResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	w, err := s.s.AdminTelegram.Webhook(ctx, who)
	if err != nil {
		return nil, err
	}
	return contract.GetAdminTelegramWebhook200JSONResponse(contract.AdminTelegramWebhook{
		TokenValid: w.TokenValid, Ours: w.Ours, PendingUpdates: w.Pending,
		LastErrorAt: nullableOf(w.ErrorAt, time.Time.UTC), LastErrorMessage: nullableOf(w.ErrorText, asIs),
	}), nil
}

// MakeAdminTelegramTestLink makes a test link (a Super Admin's).
func (s *Server) MakeAdminTelegramTestLink(ctx context.Context, _ contract.MakeAdminTelegramTestLinkRequestObject) (contract.MakeAdminTelegramTestLinkResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	link, err := s.s.AdminTelegram.TestLink(ctx, who)
	if err != nil {
		return nil, err
	}
	return contract.MakeAdminTelegramTestLink200JSONResponse(contract.AdminTelegramTestLink{Url: link}), nil
}

// SendAdminTelegramTestMessage sends a test message (a Super Admin's).
func (s *Server) SendAdminTelegramTestMessage(ctx context.Context, _ contract.SendAdminTelegramTestMessageRequestObject) (contract.SendAdminTelegramTestMessageResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	if err := s.s.AdminTelegram.TestMessage(ctx, who); err != nil {
		return nil, err
	}
	return contract.SendAdminTelegramTestMessage200JSONResponse(contract.OkResponse{Ok: true}), nil
}

func adminTelegramOf(state admin.TelegramState) contract.AdminTelegram {
	out := contract.AdminTelegram{Available: state.Available, Bot: nullable.NewNullNullable[contract.AdminTelegramBot](), SignIn: contract.AdminTelegramSignIn{
		Enabled: state.SignIn.Enabled, Ios: state.SignIn.IOS, Working: state.SignIn.Working, LinkedAccounts: state.SignIn.LinkedAccounts,
	}, Notifications: contract.AdminTelegramNotifications{
		Enabled: state.Notifications.Enabled, Kinds: telegramKindsOf(state.Notifications.Kinds), BlockedAccounts: state.Notifications.BlockedAccounts,
	}}
	if b := state.Bot; b != nil {
		out.Bot = nullable.NewNullableWithValue(contract.AdminTelegramBot{
			Username: b.Username, Name: b.Name, ConnectedAt: b.ConnectedAt.UTC(),
			LastUpdateAt: nullableOf(b.LastUpdateAt, time.Time.UTC), TestChat: nullableOf(b.TestChat, asIs), TestLink: b.TestLink,
		})
	}
	return out
}

func asIs(s string) string { return s }
