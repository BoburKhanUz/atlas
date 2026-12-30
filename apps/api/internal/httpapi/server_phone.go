package httpapi

import (
	"context"
	"errors"
	"net/http"

	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
)

// Sign-in with a phone number and an SMS code, and linking a number from
// the profile (B9, docs/plan/B9.md). The gate's body rules normalised the
// number.

// smsSignInOn: the owner's switch is on (off by default and while no
// policy has been read) and the server has an SMS provider.
func (s *Server) smsSignInOn(ctx context.Context) bool {
	return s.features(ctx).SMSSignInOn && s.s.Accounts.SMSAvailable(ctx)
}

func (s *Server) requireSMS(ctx context.Context) error {
	if !s.smsSignInOn(ctx) {
		return apierr.New(apierr.FeatureDisabled)
	}
	return nil
}

var errNoBody = errors.New("phone: the gate's body rule left no body")

// RequestPhoneCode sends a sign-in code. The answer is the same whether
// the number has an account or not.
func (s *Server) RequestPhoneCode(ctx context.Context, request contract.RequestPhoneCodeRequestObject) (contract.RequestPhoneCodeResponseObject, error) {
	if err := s.requireSMS(ctx); err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, errNoBody
	}
	sent, err := s.s.Accounts.RequestSignInCode(ctx, request.Body.Phone, s.client(requestFrom(ctx), nil))
	if err != nil {
		return nil, err
	}
	return contract.RequestPhoneCode200JSONResponse(codeSentBody(sent.Phone, sent.ExpiresIn.Seconds(), sent.ResendAfter.Seconds())), nil
}

// VerifyPhoneCode signs in with a code: 201 when a new account was made
// for the number, 200 for the number's account; the answer is a sign-in's.
func (s *Server) VerifyPhoneCode(ctx context.Context, request contract.VerifyPhoneCodeRequestObject) (contract.VerifyPhoneCodeResponseObject, error) {
	if err := s.requireSMS(ctx); err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, errNoBody
	}
	c := s.client(requestFrom(ctx), request.Body.DeviceName)
	user, issued, created, err := s.s.Accounts.VerifySignIn(ctx, request.Body.Phone, request.Body.Code, chosenLanguage(request.Body.Language), c)
	if err != nil {
		return nil, err
	}
	status := http.StatusOK
	if created {
		status = http.StatusCreated
	}
	return signedIn{status: status, mode: c.Type, user: user, issued: issued, secure: s.s.CookieSecure}, nil
}

// RequestPhoneLinkCode sends a code for linking a number to the signed-in
// account.
func (s *Server) RequestPhoneLinkCode(ctx context.Context, request contract.RequestPhoneLinkCodeRequestObject) (contract.RequestPhoneLinkCodeResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if err := s.requireSMS(ctx); err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, errNoBody
	}
	sent, err := s.s.Accounts.RequestLinkCode(ctx, id.UserID, id.SessionID, request.Body.Phone, s.client(requestFrom(ctx), nil))
	if err != nil {
		return nil, err
	}
	return contract.RequestPhoneLinkCode200JSONResponse(codeSentBody(sent.Phone, sent.ExpiresIn.Seconds(), sent.ResendAfter.Seconds())), nil
}

// VerifyPhoneLink links the number with its code.
func (s *Server) VerifyPhoneLink(ctx context.Context, request contract.VerifyPhoneLinkRequestObject) (contract.VerifyPhoneLinkResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if err := s.requireSMS(ctx); err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, errNoBody
	}
	phone, err := s.s.Accounts.VerifyLink(ctx, id.UserID, id.SessionID, request.Body.Phone, request.Body.Code, s.client(requestFrom(ctx), nil))
	if err != nil {
		return nil, err
	}
	return contract.VerifyPhoneLink200JSONResponse{Phone: phone}, nil
}

func codeSentBody(phone string, expiresIn, resendAfter float64) contract.PhoneCodeResponse {
	return contract.PhoneCodeResponse{Phone: phone, ExpiresInSeconds: int(expiresIn), ResendAfterSeconds: int(resendAfter)}
}

func (r signedIn) VisitVerifyPhoneCodeResponse(w http.ResponseWriter) error { return r.write(w) }
