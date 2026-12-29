package httpapi

import (
	"context"
	"net/http"

	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
	"lookly/internal/i18n"
)

// Sign-in with an e-mail address and a code, and linking an address from the
// profile (AU, docs/plan/AU-one-sign-in.md): there whenever the server can
// send mail (the accounts service refuses otherwise), with no owner switch.

// RequestEmailCode queues a sign-in code. The answer is the same whether the
// address has an account or not.
func (s *Server) RequestEmailCode(ctx context.Context, request contract.RequestEmailCodeRequestObject) (contract.RequestEmailCodeResponseObject, error) {
	if request.Body == nil {
		return nil, errNoBody
	}
	sent, err := s.s.Accounts.RequestEmailSignInCode(ctx, request.Body.Email, i18n.FromContext(ctx), s.client(requestFrom(ctx), nil))
	if err != nil {
		return nil, err
	}
	return contract.RequestEmailCode200JSONResponse(emailCodeBody(sent)), nil
}

// VerifyEmailCode signs in with a code: 201 when a new account was made for
// the address, 200 for the address's account; the answer is a sign-in's.
func (s *Server) VerifyEmailCode(ctx context.Context, request contract.VerifyEmailCodeRequestObject) (contract.VerifyEmailCodeResponseObject, error) {
	if request.Body == nil {
		return nil, errNoBody
	}
	c := s.client(requestFrom(ctx), request.Body.DeviceName)
	user, issued, created, err := s.s.Accounts.VerifyEmailSignIn(ctx, request.Body.Email, request.Body.Code, chosenLanguage(request.Body.Language), c)
	if err != nil {
		return nil, err
	}
	status := http.StatusOK
	if created {
		status = http.StatusCreated
	}
	return signedIn{status: status, mode: c.Type, user: user, issued: issued, secure: s.s.CookieSecure}, nil
}

// RequestEmailLinkCode queues a code for linking an address to the signed-in
// account.
func (s *Server) RequestEmailLinkCode(ctx context.Context, request contract.RequestEmailLinkCodeRequestObject) (contract.RequestEmailLinkCodeResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errNoBody
	}
	sent, err := s.s.Accounts.RequestEmailLinkCode(ctx, id.UserID, id.SessionID, request.Body.Email, i18n.FromContext(ctx), s.client(requestFrom(ctx), nil))
	if err != nil {
		return nil, err
	}
	return contract.RequestEmailLinkCode200JSONResponse(emailCodeBody(sent)), nil
}

// VerifyEmailLink links the address with its code.
func (s *Server) VerifyEmailLink(ctx context.Context, request contract.VerifyEmailLinkRequestObject) (contract.VerifyEmailLinkResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errNoBody
	}
	address, err := s.s.Accounts.VerifyEmailLink(ctx, id.UserID, id.SessionID, request.Body.Email, request.Body.Code, s.client(requestFrom(ctx), nil))
	if err != nil {
		return nil, err
	}
	return contract.VerifyEmailLink200JSONResponse{Email: address}, nil
}

func (r signedIn) VisitVerifyEmailCodeResponse(w http.ResponseWriter) error { return r.write(w) }
