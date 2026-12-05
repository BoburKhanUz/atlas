package httpapi

import (
	"context"
	"time"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/admin"
	"lookly/internal/httpapi/contract"
)

// ListAdminAudit is a page of the audit log (B8.7b) for both roles. The
// gate has checked the query (AdminAuditQuery): the dates are real days and
// only a custom period has them.
func (s *Server) ListAdminAudit(ctx context.Context, request contract.ListAdminAuditRequestObject) (contract.ListAdminAuditResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	p := request.Params
	f := admin.AuditFilter{Period: "all", Page: 1}
	if p.Admin != nil {
		f.AdminID = *p.Admin
	}
	if p.Action != nil {
		f.Action = string(*p.Action)
	}
	if p.Target != nil {
		f.Target = *p.Target
	}
	if p.Period != nil {
		f.Period = string(*p.Period)
	}
	if p.From != nil && p.To != nil {
		var err error
		if f.From, err = time.Parse(time.DateOnly, *p.From); err != nil {
			return nil, err
		}
		if f.To, err = time.Parse(time.DateOnly, *p.To); err != nil {
			return nil, err
		}
	}
	if p.Page != nil {
		f.Page = *p.Page
	}
	page, err := s.s.Admin.Service.Audit(ctx, f)
	if err != nil {
		return nil, err
	}
	out := contract.AdminAuditList{Entries: []contract.AdminAuditEntry{}, Page: page.Page, PageSize: admin.AuditPageSize, Total: page.Total, Admins: []contract.AdminAuditAdmin{}}
	for _, a := range page.Admins {
		out.Admins = append(out.Admins, contract.AdminAuditAdmin{Id: a.ID, Name: a.Name, Email: a.Email})
	}
	for _, e := range page.Entries {
		entry := contract.AdminAuditEntry{
			Id: int(e.ID), At: e.At, Action: contract.AdminAuditAction(e.Action), Details: e.Details, Ip: optionalText(e.IP),
			Actor: contract.AdminAuditActor{
				Kind: contract.AdminAuditActorKind(e.ActorKind), Id: optionalText(e.ActorID), Name: optionalText(e.ActorName), Email: e.ActorEmail,
			},
			Target: nullable.NewNullNullable[contract.AdminAuditTarget](),
		}
		if e.TargetType != nil {
			entry.Target = nullable.NewNullableWithValue(contract.AdminAuditTarget{
				Type: contract.AdminAuditTargetType(*e.TargetType), Id: optionalText(e.TargetID), Label: optionalText(e.TargetText),
			})
		}
		out.Entries = append(out.Entries, entry)
	}
	return contract.ListAdminAudit200JSONResponse(out), nil
}
