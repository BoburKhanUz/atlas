package httpapi

import (
	"context"

	"lookly/internal/accounts"
	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
	"lookly/internal/i18n"
)

// Signing out of the other devices, and the proof before the ways to sign in
// change (AP, docs/plan/AP-account-protection.md).

// SignOutOtherDevices ends every session of the user but the caller's.
func (s *Server) SignOutOtherDevices(ctx context.Context, _ contract.SignOutOtherDevicesRequestObject) (contract.SignOutOtherDevicesResponseObject, error) {
	caller, err := signedInCaller(ctx)
	if err != nil {
		return nil, err
	}
	if err := s.s.Accounts.SignOutOthers(ctx, caller); err != nil {
		return nil, err
	}
	return contract.SignOutOtherDevices200JSONResponse{Ok: true}, nil
}

// GetMethodProof says whether a proof is needed now, and what can be one.
func (s *Server) GetMethodProof(ctx context.Context, _ contract.GetMethodProofRequestObject) (contract.GetMethodProofResponseObject, error) {
	caller, err := signedInCaller(ctx)
	if err != nil {
		return nil, err
	}
	proof, err := s.s.Accounts.MethodProof(ctx, caller, s.smsSignInOn(ctx), s.telegramSignInOn(ctx))
	if err != nil {
		return nil, err
	}
	same := func(contact string) string { return contact }
	return contract.GetMethodProof200JSONResponse{
		Required: proof.Required, Phone: nullableOf(proof.Phone, same), Email: nullableOf(proof.Email, same), Telegram: proof.Telegram,
	}, nil
}

// RequestMethodProofCode sends a code to the account's own number or address.
func (s *Server) RequestMethodProofCode(ctx context.Context, request contract.RequestMethodProofCodeRequestObject) (contract.RequestMethodProofCodeResponseObject, error) {
	if request.Body == nil {
		return nil, errNoBody
	}
	caller, channel, err := s.proofCaller(ctx, request.Body.Channel)
	if err != nil {
		return nil, err
	}
	sent, err := s.s.Accounts.RequestProofCode(ctx, caller, channel, i18n.FromContext(ctx), s.client(requestFrom(ctx), nil))
	if err != nil {
		return nil, err
	}
	return contract.RequestMethodProofCode200JSONResponse{
		Channel: request.Body.Channel, SentTo: sent.SentTo,
		ExpiresInSeconds: int(sent.ExpiresIn.Seconds()), ResendAfterSeconds: int(sent.ResendAfter.Seconds()),
	}, nil
}

// VerifyMethodProof proves a way to sign in with its code.
func (s *Server) VerifyMethodProof(ctx context.Context, request contract.VerifyMethodProofRequestObject) (contract.VerifyMethodProofResponseObject, error) {
	if request.Body == nil {
		return nil, errNoBody
	}
	caller, channel, err := s.proofCaller(ctx, request.Body.Channel)
	if err != nil {
		return nil, err
	}
	if err := s.s.Accounts.VerifyProofCode(ctx, caller, channel, request.Body.Code, s.client(requestFrom(ctx), nil)); err != nil {
		return nil, err
	}
	return contract.VerifyMethodProof200JSONResponse{Ok: true}, nil
}

func signedInCaller(ctx context.Context) (accounts.Session, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return accounts.Session{}, apierr.New(apierr.Unauthorized)
	}
	return accounts.Session{ID: id.SessionID, UserID: id.UserID}, nil
}

// proofCaller is the signed-in request and the channel it names, which must
// work now (the accounts service refuses e-mail without a mail server).
func (s *Server) proofCaller(ctx context.Context, channel contract.MethodProofChannel) (accounts.Session, string, error) {
	caller, err := signedInCaller(ctx)
	if err != nil {
		return accounts.Session{}, "", err
	}
	if channel == accounts.ProofByPhone {
		err = s.requireSMS(ctx)
	}
	return caller, string(channel), err
}

var msgProofChannel = i18n.T("Kod qayerga yuborilishini tanlang", "Choose where to send the code", "Выберите, куда отправить код")

func (v *validation) proofChannel() string {
	channel, ok := oneOf(v.members["channel"], []string{accounts.ProofByPhone, accounts.ProofByEmail})
	if !ok {
		v.report("channel", msgProofChannel)
	}
	return channel
}

// MethodProofCodeBody is the body of POST /api/v1/profile/method-proof/code.
func MethodProofCodeBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	return v.result(map[string]any{"channel": v.proofChannel()})
}

// MethodProofVerifyBody is the body of POST
// /api/v1/profile/method-proof/verify.
func MethodProofVerifyBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	return v.result(map[string]any{"channel": v.proofChannel(), "code": v.code()})
}
