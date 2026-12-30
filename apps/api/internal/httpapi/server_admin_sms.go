package httpapi

import (
	"context"

	"lookly/internal/admin"
	"lookly/internal/httpapi/contract"
)

// GetAdminSms is what sends the SMS (Tizim sozlamalari, SMS xizmati).
func (s *Server) GetAdminSms(ctx context.Context, _ contract.GetAdminSmsRequestObject) (contract.GetAdminSmsResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	state, err := s.s.AdminSMS.State(ctx)
	if err != nil {
		return nil, err
	}
	return contract.GetAdminSms200JSONResponse(adminSmsOf(state)), nil
}

// PutAdminSms connects the gateway, or changes its daily limit alone (a
// Super Admin's, which the gate checks).
func (s *Server) PutAdminSms(ctx context.Context, request contract.PutAdminSmsRequestObject) (contract.PutAdminSmsResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	state, err := s.s.AdminSMS.Connect(ctx, who, request.Body.Key, request.Body.PerDay, request.Body.Code)
	if err != nil {
		return nil, err
	}
	return contract.PutAdminSms200JSONResponse(adminSmsOf(state)), nil
}

// DisconnectAdminSms removes the gateway (as above).
func (s *Server) DisconnectAdminSms(ctx context.Context, request contract.DisconnectAdminSmsRequestObject) (contract.DisconnectAdminSmsResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	state, err := s.s.AdminSMS.Disconnect(ctx, who, request.Body.Code)
	if err != nil {
		return nil, err
	}
	return contract.DisconnectAdminSms200JSONResponse(adminSmsOf(state)), nil
}

// SendAdminSmsTestMessage sends one test SMS (as above).
func (s *Server) SendAdminSmsTestMessage(ctx context.Context, request contract.SendAdminSmsTestMessageRequestObject) (contract.SendAdminSmsTestMessageResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	if err := s.s.AdminSMS.Test(ctx, who, request.Body.Phone); err != nil {
		return nil, err
	}
	return contract.SendAdminSmsTestMessage200JSONResponse{Ok: true}, nil
}

func adminSmsOf(s admin.SMSState) contract.AdminSms {
	return contract.AdminSms{Source: contract.AdminSmsSource(s.From), Ready: s.Ready, PerDay: optionalInt(s.PerDay), ConnectedAt: optionalTime(s.ConnectedAt)}
}
