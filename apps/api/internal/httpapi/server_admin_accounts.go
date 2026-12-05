package httpapi

import (
	"context"
	"strings"

	"lookly/internal/admin"
	"lookly/internal/httpapi/contract"
)

// The Adminlar page (B8.7d, B8.7e); the gate lets only a Super Admin here.

func adminAccountOf(a admin.Account) contract.AdminAccount {
	return contract.AdminAccount{
		Id: a.ID, Email: a.Email, Name: a.Name, Role: contract.AdminRole(a.Role),
		TwoFactor: contract.AdminAccountTwoFactor(a.TwoFactor), LastLoginAt: optionalTime(a.LastLoginAt),
		Status: contract.AdminAccountStatus(a.Status), InviteExpiresAt: optionalTime(a.InviteExpiresAt),
	}
}

// ListAdminAccounts lists every admin.
func (s *Server) ListAdminAccounts(ctx context.Context, _ contract.ListAdminAccountsRequestObject) (contract.ListAdminAccountsResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	accounts, err := s.s.AdminAccounts.List(ctx, who)
	if err != nil {
		return nil, err
	}
	out := contract.AdminAccountsResponse{Admins: make([]contract.AdminAccount, 0, len(accounts))}
	for _, a := range accounts {
		out.Admins = append(out.Admins, adminAccountOf(a))
	}
	return contract.ListAdminAccounts200JSONResponse(out), nil
}

// ChangeAdminAccountRole gives an admin another role.
func (s *Server) ChangeAdminAccountRole(ctx context.Context, request contract.ChangeAdminAccountRoleRequestObject) (contract.ChangeAdminAccountRoleResponseObject, error) {
	a, err := s.changeAdminAccount(ctx, request.Id, func(who admin.Identity, id string) (admin.Account, error) {
		return s.s.AdminAccounts.ChangeRole(ctx, who, id, admin.Role(request.Body.Role))
	})
	if err != nil {
		return nil, err
	}
	return contract.ChangeAdminAccountRole200JSONResponse(a), nil
}

// DisableAdminAccount disables an admin.
func (s *Server) DisableAdminAccount(ctx context.Context, request contract.DisableAdminAccountRequestObject) (contract.DisableAdminAccountResponseObject, error) {
	a, err := s.changeAdminAccount(ctx, request.Id, func(who admin.Identity, id string) (admin.Account, error) {
		return s.s.AdminAccounts.Disable(ctx, who, id)
	})
	if err != nil {
		return nil, err
	}
	return contract.DisableAdminAccount200JSONResponse(a), nil
}

// EnableAdminAccount enables a disabled admin.
func (s *Server) EnableAdminAccount(ctx context.Context, request contract.EnableAdminAccountRequestObject) (contract.EnableAdminAccountResponseObject, error) {
	a, err := s.changeAdminAccount(ctx, request.Id, func(who admin.Identity, id string) (admin.Account, error) {
		return s.s.AdminAccounts.Enable(ctx, who, id)
	})
	if err != nil {
		return nil, err
	}
	return contract.EnableAdminAccount200JSONResponse(a), nil
}

// ResetAdminAccountTwoFactor removes an admin's authenticator.
func (s *Server) ResetAdminAccountTwoFactor(ctx context.Context, request contract.ResetAdminAccountTwoFactorRequestObject) (contract.ResetAdminAccountTwoFactorResponseObject, error) {
	a, err := s.changeAdminAccount(ctx, request.Id, func(who admin.Identity, id string) (admin.Account, error) {
		return s.s.AdminAccounts.ResetTwoFactor(ctx, who, id)
	})
	if err != nil {
		return nil, err
	}
	return contract.ResetAdminAccountTwoFactor200JSONResponse(a), nil
}

// AddAdminAccount adds an admin and queues their invite.
func (s *Server) AddAdminAccount(ctx context.Context, request contract.AddAdminAccountRequestObject) (contract.AddAdminAccountResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	b := request.Body
	a, err := s.s.AdminAccounts.Add(ctx, who, b.Email, b.Name, admin.Role(b.Role))
	if err != nil {
		return nil, err
	}
	return contract.AddAdminAccount200JSONResponse(contract.AdminAccountResponse{Admin: adminAccountOf(a)}), nil
}

// ResendAdminInvite sends an admin's invite again.
func (s *Server) ResendAdminInvite(ctx context.Context, request contract.ResendAdminInviteRequestObject) (contract.ResendAdminInviteResponseObject, error) {
	a, err := s.changeAdminAccount(ctx, request.Id, func(who admin.Identity, id string) (admin.Account, error) {
		return s.s.AdminAccounts.ResendInvite(ctx, who, id)
	})
	if err != nil {
		return nil, err
	}
	return contract.ResendAdminInvite200JSONResponse(a), nil
}

// changeAdminAccount runs a change for the signed-in Super Admin and
// answers the admin as it is after it.
func (s *Server) changeAdminAccount(ctx context.Context, rawID string, change func(who admin.Identity, id string) (admin.Account, error)) (contract.AdminAccountResponse, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return contract.AdminAccountResponse{}, err
	}
	a, err := change(who, strings.TrimSpace(rawID))
	if err != nil {
		return contract.AdminAccountResponse{}, err
	}
	return contract.AdminAccountResponse{Admin: adminAccountOf(a)}, nil
}
