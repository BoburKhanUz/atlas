package httpapi

import (
	"context"

	"lookly/internal/accounts"
	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
	"lookly/internal/i18n"
)

// The e-mail codes and the password change (B9, docs/plan/B9-email.md):
// the code that confirms the address at registration, the password reset by
// a code inside the app, and the password change while signed in.

// emailCodeOn: the owner's switch is on (off by default and while no policy
// has been read) and the server can send mail.
func (s *Server) emailCodeOn(ctx context.Context) bool {
	return s.features(ctx).EmailCodeOn && s.s.Accounts.MailEnabled()
}

// RequestRegisterCode queues a code for the address of a registration.
func (s *Server) RequestRegisterCode(ctx context.Context, request contract.RequestRegisterCodeRequestObject) (contract.RequestRegisterCodeResponseObject, error) {
	if !s.emailCodeOn(ctx) {
		return nil, apierr.New(apierr.FeatureDisabled)
	}
	if request.Body == nil {
		return nil, errNoBody
	}
	sent, err := s.s.Accounts.RequestRegisterCode(ctx, request.Body.Email, i18n.FromContext(ctx), s.client(requestFrom(ctx), nil))
	if err != nil {
		return nil, err
	}
	return contract.RequestRegisterCode200JSONResponse(emailCodeBody(sent)), nil
}

// RequestPasswordResetCode queues a reset code for the account of the
// address, if there is one: the answer is the same either way.
func (s *Server) RequestPasswordResetCode(ctx context.Context, request contract.RequestPasswordResetCodeRequestObject) (contract.RequestPasswordResetCodeResponseObject, error) {
	if request.Body == nil {
		return nil, errNoBody
	}
	sent, err := s.s.Accounts.RequestResetCode(ctx, request.Body.Email, s.client(requestFrom(ctx), nil))
	if err != nil {
		return nil, err
	}
	return contract.RequestPasswordResetCode200JSONResponse(emailCodeBody(sent)), nil
}

// ResetPasswordWithCode sets the new password with the e-mailed code and
// signs every device out; the user signs in again.
func (s *Server) ResetPasswordWithCode(ctx context.Context, request contract.ResetPasswordWithCodeRequestObject) (contract.ResetPasswordWithCodeResponseObject, error) {
	if request.Body == nil {
		return nil, errNoBody
	}
	b := request.Body
	if err := s.s.Accounts.ResetPasswordWithCode(ctx, b.Email, b.Code, b.Password, s.client(requestFrom(ctx), nil)); err != nil {
		return nil, err
	}
	return contract.ResetPasswordWithCode200JSONResponse{Ok: true}, nil
}

// ChangePassword changes the signed-in user's password; this device stays
// signed in, the others sign in again.
func (s *Server) ChangePassword(ctx context.Context, request contract.ChangePasswordRequestObject) (contract.ChangePasswordResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errNoBody
	}
	if err := s.s.Accounts.ChangePassword(ctx, id.UserID, id.SessionID, request.Body.CurrentPassword, request.Body.NewPassword); err != nil {
		return nil, err
	}
	return contract.ChangePassword200JSONResponse{Ok: true}, nil
}

func emailCodeBody(sent accounts.EmailCodeSent) contract.EmailCodeResponse {
	return contract.EmailCodeResponse{
		Email: sent.Email, ExpiresInSeconds: int(sent.ExpiresIn.Seconds()), ResendAfterSeconds: int(sent.ResendAfter.Seconds()),
	}
}
