package httpapi

import (
	"context"
	"net/http"

	"lookly/internal/admin"
	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
)

// AdminCookie holds the admin panel's session token (B8): HttpOnly, sent
// only to the admin API (its path) and only from our own pages
// (SameSite=Strict).
const AdminCookie = "lookly_admin"

func adminCookie(value string, maxAge int, secure bool) *http.Cookie {
	c := &http.Cookie{Name: AdminCookie, Value: value, Path: "/api/admin", HttpOnly: true, Secure: secure, SameSite: http.SameSiteStrictMode, MaxAge: maxAge}
	if maxAge <= 0 {
		c.MaxAge = -1 // written as Max-Age=0: the browser drops it
	}
	return c
}

// adminSignedIn is the admin the gate found; a route without an admin rule
// in the gate has none, and is refused rather than answered for nobody.
func (s *Server) adminSignedIn(ctx context.Context) (admin.Identity, error) {
	who, ok := adminFrom(ctx)
	if !ok {
		return admin.Identity{}, apierr.New(apierr.Unauthorized)
	}
	return who, nil
}

func adminProfile(who admin.Identity) contract.AdminMeResponse {
	return contract.AdminMeResponse{Admin: contract.AdminProfile{
		Id: who.AdminID, Email: who.Email, Name: who.Name, Role: contract.AdminRole(who.Role), TwoFactor: true,
	}}
}

// AdminLogin checks the e-mail and password and starts the sign-in.
func (s *Server) AdminLogin(ctx context.Context, request contract.AdminLoginRequestObject) (contract.AdminLoginResponseObject, error) {
	addr, hasAddr := ClientAddr(requestFrom(ctx), s.s.TrustProxy)
	step, token, err := s.s.Admin.SignIn(ctx, request.Body.Email, request.Body.Password, addr, hasAddr)
	if err != nil {
		return nil, err
	}
	body := contract.AdminSignInStep{Step: contract.Code}
	if step.Enrolment != nil {
		body.Step = contract.Enrol
		body.Enrolment = &contract.AdminEnrolment{Key: step.Enrolment.Key, Uri: step.Enrolment.URI}
	}
	return adminWithCookie{cookie: adminCookie(token, int(admin.SignInTTL.Seconds()), s.s.CookieSecure), body: body}, nil
}

// AcceptAdminInvite sets an invited admin's password and starts the sign-in
// at the enrolment step.
func (s *Server) AcceptAdminInvite(ctx context.Context, request contract.AcceptAdminInviteRequestObject) (contract.AcceptAdminInviteResponseObject, error) {
	addr, hasAddr := ClientAddr(requestFrom(ctx), s.s.TrustProxy)
	step, token, err := s.s.Admin.AcceptInvite(ctx, request.Body.Token, request.Body.Password, addr, hasAddr)
	if err != nil {
		return nil, err
	}
	body := contract.AdminSignInStep{Step: contract.Enrol, Enrolment: &contract.AdminEnrolment{Key: step.Enrolment.Key, Uri: step.Enrolment.URI}}
	return adminWithCookie{cookie: adminCookie(token, int(admin.SignInTTL.Seconds()), s.s.CookieSecure), body: body}, nil
}

// AdminConfirmCode finishes the sign-in with the authenticator's code.
func (s *Server) AdminConfirmCode(ctx context.Context, request contract.AdminConfirmCodeRequestObject) (contract.AdminConfirmCodeResponseObject, error) {
	r := requestFrom(ctx)
	token, _ := cookie(r, AdminCookie)
	addr, hasAddr := ClientAddr(r, s.s.TrustProxy)
	who, session, err := s.s.Admin.ConfirmCode(ctx, token, request.Body.Code, addr, hasAddr)
	if err != nil {
		return nil, err
	}
	return adminWithCookie{cookie: adminCookie(session, int(admin.SessionTTL.Seconds()), s.s.CookieSecure), body: adminProfile(who)}, nil
}

// AdminLogout ends the cookie's session or sign-in and clears the cookie.
func (s *Server) AdminLogout(ctx context.Context, _ contract.AdminLogoutRequestObject) (contract.AdminLogoutResponseObject, error) {
	r := requestFrom(ctx)
	token, _ := cookie(r, AdminCookie)
	ip := ""
	if addr, ok := ClientAddr(r, s.s.TrustProxy); ok {
		ip = addr.String()
	}
	if err := s.s.Admin.SignOut(ctx, token, ip); err != nil {
		return nil, err
	}
	return adminWithCookie{cookie: adminCookie("", 0, s.s.CookieSecure), body: contract.OkResponse{Ok: true}}, nil
}

// GetAdminMe is the signed-in admin.
func (s *Server) GetAdminMe(ctx context.Context, _ contract.GetAdminMeRequestObject) (contract.GetAdminMeResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	return contract.GetAdminMe200JSONResponse(adminProfile(who)), nil
}

// ChangeAdminPassword sets the signed-in admin's new password.
func (s *Server) ChangeAdminPassword(ctx context.Context, request contract.ChangeAdminPasswordRequestObject) (contract.ChangeAdminPasswordResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	b := request.Body
	if err := s.s.Admin.ChangePassword(ctx, who, b.CurrentPassword, b.NewPassword, b.Code); err != nil {
		return nil, err
	}
	return contract.ChangeAdminPassword200JSONResponse(contract.OkResponse{Ok: true}), nil
}

// adminWithCookie is a 200 answer that sets or clears the admin cookie.
type adminWithCookie struct {
	cookie *http.Cookie
	body   any
}

func (r adminWithCookie) visit(w http.ResponseWriter) error {
	http.SetCookie(w, r.cookie)
	return writeJSON(w, http.StatusOK, r.body)
}

func (r adminWithCookie) VisitAdminLoginResponse(w http.ResponseWriter) error { return r.visit(w) }
func (r adminWithCookie) VisitAdminConfirmCodeResponse(w http.ResponseWriter) error {
	return r.visit(w)
}
func (r adminWithCookie) VisitAcceptAdminInviteResponse(w http.ResponseWriter) error {
	return r.visit(w)
}
func (r adminWithCookie) VisitAdminLogoutResponse(w http.ResponseWriter) error { return r.visit(w) }
