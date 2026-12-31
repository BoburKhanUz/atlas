package httpapi

import (
	"context"
	"strings"
	"time"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/admin"
	"lookly/internal/httpapi/contract"
)

// joinedDays are the sign-up periods of the users' list.
var joinedDays = map[contract.ListAdminUsersParamsJoined]int{"7d": 7, "30d": 30, "90d": 90}

// ListAdminUsers is a page of users (story 9). The gate has already put the
// query in canonical form (AdminUsersQuery).
func (s *Server) ListAdminUsers(ctx context.Context, request contract.ListAdminUsersRequestObject) (contract.ListAdminUsersResponseObject, error) {
	if _, err := s.adminSignedIn(ctx); err != nil {
		return nil, err
	}
	p := request.Params
	f := admin.UserFilter{Status: "all", Page: 1}
	if p.Search != nil {
		f.Search = *p.Search
	}
	if p.Status != nil {
		f.Status = string(*p.Status)
	}
	if p.Joined != nil {
		f.JoinedDays = joinedDays[*p.Joined]
	}
	if p.Page != nil {
		f.Page = *p.Page
	}
	page, err := s.s.Admin.Service.ListUsers(ctx, f)
	if err != nil {
		return nil, err
	}
	out := contract.AdminUserList{Users: []contract.AdminUserRow{}, Page: page.Page, PageSize: admin.UsersPageSize, Total: page.Total}
	for _, u := range page.Users {
		out.Users = append(out.Users, contract.AdminUserRow{
			Id: u.ID, Email: optionalText(u.Email), Phone: optionalText(u.Phone), Name: optionalText(u.Name), CreatedAt: u.CreatedAt.UTC(),
			LastActiveAt: optionalTime(u.LastActiveAt), Items: u.Items, SavedOutfits: u.SavedOutfits, Status: userStatus(u.Blocked), Demo: u.Demo,
		})
	}
	return contract.ListAdminUsers200JSONResponse(out), nil
}

// GetAdminUser is a user's card (story 10); the service audits the opening.
func (s *Server) GetAdminUser(ctx context.Context, request contract.GetAdminUserRequestObject) (contract.GetAdminUserResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	c, err := s.s.Admin.Service.UserCard(ctx, who, strings.TrimSpace(request.Id))
	if err != nil {
		return nil, err
	}
	var out contract.AdminUserCard
	out.User.Id, out.User.Email, out.User.Phone, out.User.Name = c.ID, optionalText(c.Email), optionalText(c.Phone), optionalText(c.Name)
	out.User.CreatedAt, out.User.LastActiveAt = c.CreatedAt.UTC(), optionalTime(c.LastActiveAt)
	out.User.Status = userStatus(c.Block != nil)
	if c.LastClient != "" {
		out.User.LastClient = nullable.NewNullableWithValue(contract.AdminUserCardUserLastClient(c.LastClient))
	} else {
		out.User.LastClient = nullable.NewNullNullable[contract.AdminUserCardUserLastClient]()
	}
	out.Counts.Items, out.Counts.SavedOutfits, out.Counts.CandidatesShown = c.Items, c.SavedOutfits, c.CandidatesShown
	out.Counts.Conversations, out.Counts.ColorProfile = c.Conversations, c.ColorProfile
	out.AiUse = make([]contract.AdminAiUse, 0, len(c.AIUse))
	for _, u := range c.AIUse {
		out.AiUse = append(out.AiUse, contract.AdminAiUse{Feature: contract.AdminAiUseFeature(u.Feature), Today: u.Today, DailyLimit: u.DailyLimit, Last30Days: u.Last30Days})
	}
	out.Block = nullable.NewNullNullable[contract.AdminUserBlock]()
	if b := c.Block; b != nil {
		block := contract.AdminUserBlock{At: b.At.UTC(), Reason: contract.AdminUserBlockReason(b.Reason), Note: optionalText(b.Note), By: nullable.NewNullNullable[string]()}
		if b.By != "" {
			block.By = nullable.NewNullableWithValue(b.By)
		}
		out.Block = nullable.NewNullableWithValue(block)
	}
	return contract.GetAdminUser200JSONResponse(out), nil
}

func userStatus(blocked bool) contract.AdminUserStatus {
	if blocked {
		return contract.AdminUserStatusBlocked
	}
	return contract.AdminUserStatusActive
}

// optionalText is a nullable member from a column that may be NULL.
func optionalText(s *string) nullable.Nullable[string] {
	if s == nil {
		return nullable.NewNullNullable[string]()
	}
	return nullable.NewNullableWithValue(*s)
}

// optionalTime is a nullable time, in UTC.
func optionalTime(t *time.Time) nullable.Nullable[time.Time] {
	if t == nil {
		return nullable.NewNullNullable[time.Time]()
	}
	return nullable.NewNullableWithValue(t.UTC())
}

// BlockAdminUser blocks a user (story 11); the service ends the user's
// sessions and audits.
func (s *Server) BlockAdminUser(ctx context.Context, request contract.BlockAdminUserRequestObject) (contract.BlockAdminUserResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	b := request.Body
	var note *string
	if b.Note.IsSpecified() && !b.Note.IsNull() {
		n := b.Note.MustGet()
		note = &n
	}
	block, err := s.s.AdminUsers.Block(ctx, who, strings.TrimSpace(request.Id), string(b.Reason), note)
	if err != nil {
		return nil, err
	}
	return contract.BlockAdminUser200JSONResponse(contract.AdminBlockResponse{Block: contract.AdminUserBlock{
		At: block.At.UTC(), By: nullable.NewNullableWithValue(block.By), Reason: contract.AdminUserBlockReason(block.Reason), Note: optionalText(block.Note),
	}}), nil
}

// UnblockAdminUser lifts a user's block (story 12).
func (s *Server) UnblockAdminUser(ctx context.Context, request contract.UnblockAdminUserRequestObject) (contract.UnblockAdminUserResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	if err := s.s.AdminUsers.Unblock(ctx, who, strings.TrimSpace(request.Id)); err != nil {
		return nil, err
	}
	return contract.UnblockAdminUser200JSONResponse(contract.OkResponse{Ok: true}), nil
}

// DeleteAdminUser deletes a user's account (story 13); the gate lets only a
// Super Admin here.
func (s *Server) DeleteAdminUser(ctx context.Context, request contract.DeleteAdminUserRequestObject) (contract.DeleteAdminUserResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	if err := s.s.AdminUsers.Delete(ctx, who, strings.TrimSpace(request.Id), request.Body.Email, request.Body.Code); err != nil {
		return nil, err
	}
	return contract.DeleteAdminUser200JSONResponse(contract.OkResponse{Ok: true}), nil
}
