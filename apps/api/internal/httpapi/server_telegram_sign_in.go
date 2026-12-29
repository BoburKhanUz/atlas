package httpapi

import (
	"context"
	"net/http"

	"lookly/internal/accounts"
	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/httpapi/contract"
	"lookly/internal/session"
)

// Sign-in through the Telegram bot (docs/plan/TG-telegram-bot.md, TG2
// design): the app's side; the bot's is internal/telegram.

// telegramSignInOn: the owner's switch is on, on an iPhone its own too, and
// the connected bot works. Whether it works is what Telegram last said
// (telegram.AskWebhook): Telegram is not asked here.
func (s *Server) telegramSignInOn(ctx context.Context) bool {
	switches := s.features(ctx)
	if !switches.TelegramSignInOn || s.s.Telegram == nil {
		return false
	}
	r := requestFrom(ctx)
	if platform, named := RequestPlatform(r); named && platform == appsettings.IOS && !switches.TelegramSignInIOSOn {
		return false
	}
	works, err := s.s.Telegram.Works(ctx)
	if err != nil {
		infoFrom(ctx).log.Warn("telegram: whether the bot works could not be read; signing in through it is not offered", "err", err.Error())
	}
	return works && err == nil
}

func (s *Server) requireTelegram(ctx context.Context) error {
	if !s.telegramSignInOn(ctx) {
		return apierr.New(apierr.FeatureDisabled)
	}
	return nil
}

// requireTelegramProof: the SMS proof needs SMS as well.
func (s *Server) requireTelegramProof(ctx context.Context) error {
	if err := s.requireTelegram(ctx); err != nil {
		return err
	}
	return s.requireSMS(ctx)
}

// StartTelegramSignIn starts an attempt and names the link that opens it.
func (s *Server) StartTelegramSignIn(ctx context.Context, request contract.StartTelegramSignInRequestObject) (contract.StartTelegramSignInResponseObject, error) {
	if err := s.requireTelegram(ctx); err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, errNoBody
	}
	started, err := s.s.Accounts.StartTelegramSignIn(ctx, chosenLanguage(request.Body.Language), s.client(requestFrom(ctx), nil))
	if err != nil {
		return nil, err
	}
	return contract.StartTelegramSignIn200JSONResponse{
		AttemptId: started.ID, Secret: started.Secret, Url: started.URL, ExpiresInSeconds: int(started.ExpiresIn.Seconds()),
	}, nil
}

// VerifyTelegramSignIn signs in with the bot's code, as VerifyPhoneCode with
// an SMS code's.
func (s *Server) VerifyTelegramSignIn(ctx context.Context, request contract.VerifyTelegramSignInRequestObject) (contract.VerifyTelegramSignInResponseObject, error) {
	if err := s.requireTelegram(ctx); err != nil {
		return nil, err
	}
	b := request.Body
	if b == nil {
		return nil, errNoBody
	}
	c := s.client(requestFrom(ctx), b.DeviceName)
	user, issued, created, err := s.s.Accounts.VerifyTelegramCode(ctx, accounts.TelegramAttempt{ID: b.AttemptId, Secret: b.Secret}, b.Code, s.smsSignInOn(ctx), c)
	if err != nil {
		return nil, err
	}
	return s.telegramSignedIn(c, user, issued, created), nil
}

// RequestTelegramSmsCode sends the SMS proof's code.
func (s *Server) RequestTelegramSmsCode(ctx context.Context, request contract.RequestTelegramSmsCodeRequestObject) (contract.RequestTelegramSmsCodeResponseObject, error) {
	if err := s.requireTelegramProof(ctx); err != nil {
		return nil, err
	}
	b := request.Body
	if b == nil {
		return nil, errNoBody
	}
	sent, err := s.s.Accounts.RequestTelegramSMSCode(ctx, accounts.TelegramAttempt{ID: b.AttemptId, Secret: b.Secret}, s.client(requestFrom(ctx), nil))
	if err != nil {
		return nil, err
	}
	return contract.RequestTelegramSmsCode200JSONResponse(codeSentBody(sent.Phone, sent.ExpiresIn.Seconds(), sent.ResendAfter.Seconds())), nil
}

// VerifyTelegramSmsCode signs in with the SMS proof's code.
func (s *Server) VerifyTelegramSmsCode(ctx context.Context, request contract.VerifyTelegramSmsCodeRequestObject) (contract.VerifyTelegramSmsCodeResponseObject, error) {
	if err := s.requireTelegramProof(ctx); err != nil {
		return nil, err
	}
	b := request.Body
	if b == nil {
		return nil, errNoBody
	}
	c := s.client(requestFrom(ctx), b.DeviceName)
	user, issued, created, err := s.s.Accounts.VerifyTelegramSMSCode(ctx, accounts.TelegramAttempt{ID: b.AttemptId, Secret: b.Secret}, b.Code, c)
	if err != nil {
		return nil, err
	}
	return s.telegramSignedIn(c, user, issued, created), nil
}

func (s *Server) telegramSignedIn(c accounts.Client, user session.User, issued session.Issued, created bool) signedIn {
	status := http.StatusOK
	if created {
		status = http.StatusCreated
	}
	return signedIn{status: status, mode: c.Type, user: user, issued: issued, secure: s.s.CookieSecure}
}

func (r signedIn) VisitVerifyTelegramSignInResponse(w http.ResponseWriter) error { return r.write(w) }

func (r signedIn) VisitVerifyTelegramSmsCodeResponse(w http.ResponseWriter) error { return r.write(w) }
