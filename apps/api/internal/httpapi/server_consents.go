package httpapi

import (
	"context"
	"errors"
	"net/http"
	"slices"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/appversion"
	"lookly/internal/httpapi/contract"
	"lookly/internal/legal"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
)

// The consents for each purpose (A1, ADR 0024): read, given and withdrawn
// one at a time. Both routes are served although the consent to the legal
// texts is out of date: a withdrawal never waits for anything else.

// GrantsPerUser bounds the consents one account gives, each of which writes
// a record, here and at the consent step (AcceptLegalDocuments). A
// withdrawal is never counted or refused.
var GrantsPerUser = ratelimit.Rule{Name: "consent-grant:user", Limit: 30, Window: time.Hour}

// takeGrants counts the consents a request gives against GrantsPerUser: all
// of them, or none and an error when they do not fit.
func (s *Server) takeGrants(ctx context.Context, userID string, given int) error {
	d, err := s.s.ConsentLimiter.Take(ctx, slices.Repeat([]ratelimit.Hit{{Rule: GrantsPerUser, Subject: userID}}, given)...)
	if err != nil {
		return err
	}
	if !d.Allowed {
		return apierr.TooManyAttempts(d.RetryAfter)
	}
	return nil
}

// ListConsents says of each consent whether it is in force now.
func (s *Server) ListConsents(ctx context.Context, _ contract.ListConsentsRequestObject) (contract.ListConsentsResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	consents, err := s.s.Legal.Consents(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	return consentsResponse{consentsBody(consents)}, nil
}

// ChangeConsent gives or withdraws one consent and answers with all of them.
func (s *Server) ChangeConsent(ctx context.Context, request contract.ChangeConsentRequestObject) (contract.ChangeConsentResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	kind, known := legal.ParseKind(string(request.Kind))
	if !known {
		return nil, apierr.New(apierr.NotFound)
	}
	via := consentChannel(requestFrom(ctx))
	var (
		consents []legal.Consent
		err      error
	)
	if request.Body.Granted {
		if err := s.takeGrants(ctx, id.UserID, 1); err != nil {
			return nil, err
		}
		consents, err = s.s.Legal.Grant(ctx, s.held(id), id.UserID, kind, via)
	} else {
		consents, err = s.s.Legal.Withdraw(ctx, s.held(id), id.UserID, kind, via)
	}
	switch {
	case errors.Is(err, legal.ErrNoUser):
		// The account was deleted after the gate let the request in.
		return nil, apierr.New(apierr.Unauthorized)
	case errors.Is(err, legal.ErrStepDue):
		return nil, apierr.New(apierr.ConsentRequired)
	case err != nil:
		return nil, err
	}
	return consentsResponse{consentsBody(consents)}, nil
}

// held runs a signed-in request's change only while its session stands: the
// gate read the session before the body, which can arrive much later.
func (s *Server) held(id Identity) session.Held { return s.s.Sessions.Held(id.SessionID, id.UserID) }

// consentChannel is the channel a consent came through, as the request names
// it: the website, or the app with its platform and version. What it says is
// recorded as evidence, never trusted for a decision.
func consentChannel(r *http.Request) legal.Channel {
	if ClientType(r) != session.Mobile {
		return legal.Channel{Via: legal.ViaWeb}
	}
	c := legal.Channel{Via: legal.ViaMobile}
	if platform, named := RequestPlatform(r); named {
		switch platform {
		case appsettings.Android:
			c.Via = legal.ViaAndroid
		case appsettings.IOS:
			c.Via = legal.ViaIOS
		}
	}
	if value, ok := header(r, AppVersionHeader); ok {
		if v, ok := appversion.ParseClient(value); ok {
			c.AppVersion = v.String()
		}
	}
	return c
}

type consentBody struct {
	Kind        string  `json:"kind"`
	Granted     bool    `json:"granted"`
	Version     *string `json:"version"`
	GrantedAt   *string `json:"grantedAt"`
	WithdrawnAt *string `json:"withdrawnAt"`
}

type consentsList struct {
	Consents []consentBody `json:"consents"`
}

func consentsBody(consents []legal.Consent) consentsList {
	at := func(t *time.Time) *string {
		if t == nil {
			return nil
		}
		text := isoMillis(*t)
		return &text
	}
	out := consentsList{Consents: make([]consentBody, len(consents))}
	for i, c := range consents {
		out.Consents[i] = consentBody{Kind: string(c.Kind), Granted: c.Granted, Version: c.Version, GrantedAt: at(c.GrantedAt), WithdrawnAt: at(c.WithdrawnAt)}
	}
	return out
}

type consentsResponse struct{ body consentsList }

func (r consentsResponse) VisitListConsentsResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}

func (r consentsResponse) VisitChangeConsentResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}
