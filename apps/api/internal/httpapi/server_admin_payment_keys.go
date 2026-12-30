package httpapi

import (
	"context"

	"lookly/internal/admin"
	"lookly/internal/httpapi/contract"
	"lookly/internal/payments"
)

// The keys of the website's payment ways (Obuna va to‘lovlar, To‘lov
// usullari; docs/plan/PX-payment-keys.md): a Super Admin's, which the gate
// checks. Each change answers payments' settings as they now are.

func (s *Server) changePaymentKeys(ctx context.Context, change func(who admin.Identity) error) (contract.AdminPaymentsResponse, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return contract.AdminPaymentsResponse{}, err
	}
	if err := change(who); err != nil {
		return contract.AdminPaymentsResponse{}, err
	}
	all, err := s.s.Settings.All(ctx)
	if err != nil {
		return contract.AdminPaymentsResponse{}, err
	}
	body, err := s.adminPayments(ctx, all)
	return contract.AdminPaymentsResponse{Payments: body}, err
}

// PutAdminClickKeys connects Click.
func (s *Server) PutAdminClickKeys(ctx context.Context, request contract.PutAdminClickKeysRequestObject) (contract.PutAdminClickKeysResponseObject, error) {
	b := request.Body
	body, err := s.changePaymentKeys(ctx, func(who admin.Identity) error {
		return s.s.AdminPaymentKeys.ConnectClick(ctx, who, payments.ClickKeys{ServiceID: b.ServiceId, MerchantID: b.MerchantId, SecretKey: b.SecretKey}, b.Code)
	})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminClickKeys200JSONResponse(body), nil
}

// PutAdminPaymeKeys connects Payme.
func (s *Server) PutAdminPaymeKeys(ctx context.Context, request contract.PutAdminPaymeKeysRequestObject) (contract.PutAdminPaymeKeysResponseObject, error) {
	b := request.Body
	body, err := s.changePaymentKeys(ctx, func(who admin.Identity) error {
		return s.s.AdminPaymentKeys.ConnectPayme(ctx, who, payments.PaymeKeys{MerchantID: b.MerchantId, Key: b.Key}, b.Code)
	})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminPaymeKeys200JSONResponse(body), nil
}

// PutAdminPayXKeys connects PayX.
func (s *Server) PutAdminPayXKeys(ctx context.Context, request contract.PutAdminPayXKeysRequestObject) (contract.PutAdminPayXKeysResponseObject, error) {
	b := request.Body
	secret := ""
	if b.WebhookSecret != nil {
		secret = *b.WebhookSecret
	}
	body, err := s.changePaymentKeys(ctx, func(who admin.Identity) error {
		return s.s.AdminPaymentKeys.ConnectPayX(ctx, who, b.Token, secret, b.Code)
	})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminPayXKeys200JSONResponse(body), nil
}

// DisconnectAdminPaymentKeys disconnects one way.
func (s *Server) DisconnectAdminPaymentKeys(ctx context.Context, request contract.DisconnectAdminPaymentKeysRequestObject) (contract.DisconnectAdminPaymentKeysResponseObject, error) {
	body, err := s.changePaymentKeys(ctx, func(who admin.Identity) error {
		return s.s.AdminPaymentKeys.Disconnect(ctx, who, string(request.Body.Provider), request.Body.Code)
	})
	if err != nil {
		return nil, err
	}
	return contract.DisconnectAdminPaymentKeys200JSONResponse(body), nil
}

func paymentWayBody(w payments.Way) contract.AdminPaymentWay {
	return contract.AdminPaymentWay{Source: contract.AdminPaymentWaySource(w.From), Ready: w.Ready, Test: w.Test, Connectable: w.Connectable, ConnectedAt: optionalTime(w.ConnectedAt)}
}
