package httpapi

import (
	"encoding/json"
	"errors"
	"io"
	"net/http"

	"lookly/internal/payments"
	"lookly/internal/stores"
)

// The payment providers' and the stores' callbacks (B11), served by hand:
// each answers in its provider's protocol, never the error envelope, also
// when the body does not parse. The gate lets them in as public routes; each
// checks its provider's signature or key itself.
const (
	clickPrepareRoute  = "POST /api/v1/payments/click/prepare"
	clickCompleteRoute = "POST /api/v1/payments/click/complete"
	paymeRoute         = "POST /api/v1/payments/payme"
	payxRoute          = "POST /api/v1/payments/payx"
	googleRTDNRoute    = "POST /api/v1/payments/google/rtdn"
	appleNotifyRoute   = "POST /api/v1/payments/apple/notifications"
)

var paymentRoutes = []string{clickPrepareRoute, clickCompleteRoute, paymeRoute, payxRoute, googleRTDNRoute, appleNotifyRoute}

// handPayments registers the callbacks on mux.
func (s *Server) handPayments(mux *http.ServeMux) {
	mux.HandleFunc(clickPrepareRoute, s.clickCallback(false))
	mux.HandleFunc(clickCompleteRoute, s.clickCallback(true))
	mux.HandleFunc(paymeRoute, s.paymeCallback)
	mux.HandleFunc(payxRoute, s.payxCallback)
	mux.HandleFunc(googleRTDNRoute, s.googleNotification)
	mux.HandleFunc(appleNotifyRoute, s.appleNotification)
}

// providerAnswer writes the JSON answer to a payment provider's, a store's
// or Telegram's call; nothing a provider reads
// is kept by a cache.
func providerAnswer(w http.ResponseWriter, r *http.Request, status int, body any) {
	w.Header().Set("Cache-Control", "no-store")
	if err := writeJSON(w, status, body); err != nil {
		infoFrom(r.Context()).log.Warn("the answer to a provider's callback could not be written", "error", err)
	}
}

func (s *Server) clickCallback(complete bool) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if s.s.Payments == nil {
			providerAnswer(w, r, http.StatusOK, map[string]any{"error": -8, "error_note": "Error in request from click"})
			return
		}
		// A body that does not parse leaves the form empty: Click's -8.
		_ = r.ParseForm()
		if complete {
			providerAnswer(w, r, http.StatusOK, s.s.Payments.ClickComplete(r.Context(), r.PostForm))
			return
		}
		providerAnswer(w, r, http.StatusOK, s.s.Payments.ClickPrepare(r.Context(), r.PostForm))
	}
}

func (s *Server) paymeCallback(w http.ResponseWriter, r *http.Request) {
	body, err := io.ReadAll(r.Body)
	if err != nil {
		body = nil // too large or cut: Payme's parse error
	}
	if s.s.Payments == nil {
		providerAnswer(w, r, http.StatusOK, map[string]any{"jsonrpc": "2.0", "id": nil, "error": map[string]any{
			"code": -32504, "message": map[string]string{"ru": "Недостаточно привилегий для выполнения метода", "uz": "Usulni bajarish uchun huquq yetarli emas", "en": "Insufficient privileges to perform the method"},
		}})
		return
	}
	providerAnswer(w, r, http.StatusOK, s.s.Payments.Payme(r.Context(), r.Header.Get("Authorization"), body))
}

// payxCallback takes PayX's call that an invoice was paid: any answer but a
// 2xx makes PayX call again.
func (s *Server) payxCallback(w http.ResponseWriter, r *http.Request) {
	log := infoFrom(r.Context()).log
	body, err := io.ReadAll(r.Body)
	switch {
	case err != nil:
		err = payments.ErrPayXCall // too large or cut
	case s.s.Payments == nil:
		err = payments.ErrPayXSignature
	default:
		err = s.s.Payments.PayXPaid(r.Context(), payments.PayXCall{
			Timestamp: r.Header.Get("X-PayX-Timestamp"), Signature: r.Header.Get("X-PayX-Signature"), Body: body,
		})
	}
	switch {
	case err == nil:
		providerAnswer(w, r, http.StatusOK, map[string]bool{"ok": true})
	case errors.Is(err, payments.ErrPayXSignature):
		log.Warn("payx: a call refused", "error", err)
		providerAnswer(w, r, http.StatusUnauthorized, webhookError{"unauthorized"})
	case errors.Is(err, payments.ErrPayXCall):
		log.Warn("payx: a call refused", "error", err)
		providerAnswer(w, r, http.StatusBadRequest, webhookError{"bad_request"})
	default:
		log.Error("payx: a call not handled", "error", err)
		providerAnswer(w, r, http.StatusServiceUnavailable, webhookError{"unavailable"})
	}
}

type webhookError struct {
	Error string `json:"error"`
}

// storeRefusal answers a store's callback that was not handled: the store
// retries what is unavailable.
func storeRefusal(w http.ResponseWriter, r *http.Request, err error, store string) {
	switch {
	case errors.Is(err, stores.ErrPushUnauthorized):
		providerAnswer(w, r, http.StatusUnauthorized, webhookError{"unauthorized"})
	case errors.Is(err, stores.ErrInvalid):
		infoFrom(r.Context()).log.Warn(store+": a notification refused", "error", err)
		providerAnswer(w, r, http.StatusBadRequest, webhookError{"bad_request"})
	default:
		infoFrom(r.Context()).log.Error(store+": a notification not handled", "error", err)
		providerAnswer(w, r, http.StatusServiceUnavailable, webhookError{"unavailable"})
	}
}

func (s *Server) googleNotification(w http.ResponseWriter, r *http.Request) {
	if s.s.Stores == nil {
		storeRefusal(w, r, stores.ErrUnavailable, "google play")
		return
	}
	body, err := io.ReadAll(r.Body)
	if err != nil {
		storeRefusal(w, r, stores.ErrInvalid, "google play")
		return
	}
	if err := s.s.Stores.HandleGoogleNotification(r.Context(), r.Header.Get("Authorization"), body); err != nil {
		storeRefusal(w, r, err, "google play")
		return
	}
	providerAnswer(w, r, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Server) appleNotification(w http.ResponseWriter, r *http.Request) {
	if s.s.Stores == nil {
		storeRefusal(w, r, stores.ErrUnavailable, "app store")
		return
	}
	var body struct {
		SignedPayload string `json:"signedPayload"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil || body.SignedPayload == "" {
		storeRefusal(w, r, stores.ErrInvalid, "app store")
		return
	}
	if err := s.s.Stores.HandleAppleNotification(r.Context(), body.SignedPayload); err != nil {
		storeRefusal(w, r, err, "app store")
		return
	}
	providerAnswer(w, r, http.StatusOK, map[string]bool{"ok": true})
}
