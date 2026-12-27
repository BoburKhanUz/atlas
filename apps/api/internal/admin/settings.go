package admin

import (
	"context"
	"fmt"
	"slices"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/ratelimit"
	"lookly/internal/store"
)

// ChangesPerAdmin limits the settings saves and the changes to admins
// (Accounts) together (docs/plan/B8.md: rate limits), so a stolen Super
// Admin session cannot flood the audit log. Every save or change that
// reaches the service counts; one the limit refuses writes no audit entry.
var ChangesPerAdmin = ratelimit.Rule{Name: "admin-change:admin", Limit: 60, Window: time.Hour}

// ActionSettingChanged is the audit log's action for a setting a Super
// Admin changed: its key is the target, the old and new values the details.
const ActionSettingChanged = "setting.changed"

// SettingsService saves the settings of Tizim sozlamalari (story 22, 23 and
// the AI budget); appsettings reads them.
type SettingsService struct {
	service  *Service
	limiter  Limiter
	settings *appsettings.Service
	saved    func(context.Context)
}

// NewSettings is a SettingsService; settings reads the values back.
func NewSettings(service *Service, limiter Limiter, settings *appsettings.Service) *SettingsService {
	return &SettingsService{service: service, limiter: limiter, settings: settings}
}

// AfterSave sets what runs after each save has committed: the app policy's
// cache reads the settings again, so the gate applies a save at once.
func (s *SettingsService) AfterSave(fn func(context.Context)) { s.saved = fn }

// Save stores the values a Super Admin saved (key → value; nil clears the
// key) and writes one audit entry per value that changed. Each value must
// be valid for its key (appsettings.Valid; the request's rules check the
// same). The saves are serialized, so each entry's old value is the one it
// replaced. Only a Super Admin saves (the gate refuses an Admin first; this
// is the second check). The answer is the settings as they now are.
func (s *SettingsService) Save(ctx context.Context, who Identity, values map[string]*string) (appsettings.Settings, error) {
	if who.Role != SuperAdmin {
		return appsettings.Settings{}, apierr.New(apierr.Forbidden)
	}
	if err := s.save(ctx, who, values); err != nil {
		return appsettings.Settings{}, err
	}
	if s.saved != nil {
		s.saved(ctx)
	}
	return s.settings.All(ctx)
}

func (s *SettingsService) save(ctx context.Context, who Identity, values map[string]*string) error {
	keys := make([]string, 0, len(values))
	for key, v := range values {
		if !appsettings.Known(key) {
			return fmt.Errorf("settings: %q is not a setting", key)
		}
		if v != nil && !appsettings.Valid(key, *v) {
			return fmt.Errorf("settings: the value of %q is not valid", key)
		}
		keys = append(keys, key)
	}
	slices.Sort(keys)
	if err := take(ctx, s.limiter, ChangesPerAdmin.For(who.AdminID)); err != nil {
		return err
	}
	return pgx.BeginTxFunc(ctx, s.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if err := q.LockAppSettingsForChange(ctx); err != nil {
			return fmt.Errorf("lock the settings: %w", err)
		}
		rows, err := q.AppSettings(ctx, keys)
		if err != nil {
			return fmt.Errorf("read the settings: %w", err)
		}
		old := map[string]string{}
		for _, r := range rows {
			old[r.Key] = r.Value
		}
		// The rules between the policy's values are checked against what is
		// stored, under the lock (docs/plan/P0-app-policy.md, Validation).
		if touchesPolicy(values) {
			policyRows, err := q.AppSettings(ctx, appsettings.PolicyKeys())
			if err != nil {
				return fmt.Errorf("read the app policy: %w", err)
			}
			stored := map[string]string{}
			for _, r := range policyRows {
				if appsettings.Valid(r.Key, r.Value) {
					stored[r.Key] = r.Value
				}
			}
			if refusal := policyRefusal(stored, values, s.service.now()); refusal != nil {
				return refusal
			}
			if refusal := billingRefusal(stored, values, s.settings.PublicSales()); refusal != nil {
				return refusal
			}
			refusal, err := testAccountsRefusal(ctx, q, stored, values)
			if err != nil {
				return err
			}
			if refusal != nil {
				return refusal
			}
		}
		for _, key := range keys {
			before, had := old[key]
			after := values[key]
			switch {
			case after == nil && !had, after != nil && had && *after == before:
				continue
			case after == nil:
				err = q.DeleteAppSetting(ctx, key)
			default:
				err = q.PutAppSetting(ctx, store.PutAppSettingParams{Key: key, Value: *after})
			}
			if err != nil {
				return fmt.Errorf("save the setting %s: %w", key, err)
			}
			details := map[string]any{"old": nil, "new": nil}
			if had {
				details["old"] = before
			}
			if after != nil {
				details["new"] = *after
			}
			if err := audit(ctx, q, s.service.now(), Entry{
				AdminID: who.AdminID, AdminEmail: who.Email, Action: ActionSettingChanged,
				TargetType: "setting", TargetID: key, TargetLabel: key, Details: details, IP: who.IP,
			}); err != nil {
				return err
			}
		}
		return nil
	})
}
