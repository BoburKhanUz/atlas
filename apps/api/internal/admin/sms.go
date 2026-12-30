package admin

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/sms"
	"lookly/internal/store"
)

// The SMS gateway in Tizim sozlamalari (docs/plan/SP-sms-panel.md): a Super
// Admin connects it with the key of its cabinet, sets the most SMS a day,
// sends a test message and disconnects it; every admin sees its state. The
// key is never given back, and is in no audit entry.

// SMSPerAdmin limits everything about the gateway together: a stolen
// session gets few guesses at the authenticator's code. Every attempt that
// reaches the service counts.
var SMSPerAdmin = ratelimit.Rule{Name: "admin-sms:admin", Limit: 30, Window: time.Hour}

// SMSTestsPerAdmin and SMSTestsPerAdminDay limit the test messages: each is a
// paid SMS, to a number the admin names, and takes one of the server's day.
// One that was not sent is given back (it still counts in SMSPerAdmin).
var (
	SMSTestsPerAdmin    = ratelimit.Rule{Name: "admin-sms-test:admin", Limit: 5, Window: time.Hour}
	SMSTestsPerAdminDay = ratelimit.Rule{Name: "admin-sms-test:admin:day", Limit: 10, Window: 24 * time.Hour}
)

// smsTestTimeout bounds a test message with its audit entry, which the admin
// closing the page does not cut short; the send has a shorter one of its own.
const smsTestTimeout = 30 * time.Second

// The audit log's actions on the gateway.
const (
	ActionSMSConnected    = "sms.connected"
	ActionSMSLimitChanged = "sms.limit_changed"
	ActionSMSDisconnected = "sms.disconnected"
	ActionSMSTestSent     = "sms.test_message_sent"
)

// Messages about the gateway.
var (
	MsgSMSKey = i18n.T("Kalit noto‘g‘ri. Uni SMS xizmati kabineti bergan ko‘rinishda to‘liq kiriting (sk_ bilan boshlanadi)",
		"The key is not valid. Enter it in full, as the SMS service's cabinet gave it (it starts with sk_)", "Неверный ключ. Введите его полностью, как его выдал кабинет SMS-сервиса (начинается с sk_)")
	MsgSMSPerDay = i18n.T("Kunlik chegara 1 dan 1 000 000 gacha butun son bo‘lsin",
		"The daily limit must be a whole number from 1 to 1,000,000", "Дневной лимит должен быть целым числом от 1 до 1 000 000")
	MsgSMSNotConnected = i18n.T("SMS xizmati admin panelda ulanmagan", "The SMS service is not connected in the admin panel", "SMS-сервис не подключён в админ-панели")
)

// SMSGateway is what sends the SMS now (*sms.Gateway).
type SMSGateway interface {
	Current(ctx context.Context) sms.Current
	Refresh(ctx context.Context)
}

// SMSTester sends a test message (*accounts.Service).
type SMSTester interface {
	SendTestSMS(ctx context.Context, phone string) error
}

// SMS manages the gateway.
type SMS struct {
	service *Service
	limiter Limiter
	codes   Codes
	keys    sms.Keys
	gateway SMSGateway
	tester  SMSTester
}

// SMSConfig is what an SMS needs.
type SMSConfig struct {
	Service *Service
	Limiter Limiter
	Codes   Codes
	Keys    sms.Keys
	Gateway SMSGateway
	Tester  SMSTester
}

// NewSMS is an SMS.
func NewSMS(c SMSConfig) *SMS {
	return &SMS{service: c.Service, limiter: c.Limiter, codes: c.Codes, keys: c.Keys, gateway: c.Gateway, tester: c.Tester}
}

// SMSState is what sends the SMS: From is sms.FromPanel, FromServer or
// FromNowhere. Ready is false while nothing can be sent: nothing is set up,
// or the panel's key can no longer be opened. PerDay is nil while nothing is
// set up, ConnectedAt unless the panel connected it.
type SMSState struct {
	From        string
	Ready       bool
	PerDay      *int
	ConnectedAt *time.Time
}

// State reads the state.
func (s *SMS) State(ctx context.Context) (SMSState, error) {
	row, err := store.New(s.service.pool).SmsGateway(ctx)
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return SMSState{}, fmt.Errorf("read the gateway: %w", err)
	}
	connected := err == nil
	now := s.gateway.Current(ctx)
	if connected != (now.From == sms.FromPanel) {
		s.gateway.Refresh(ctx) // changed on another instance since it was read
		if now = s.gateway.Current(ctx); connected != (now.From == sms.FromPanel) {
			return SMSState{}, errors.New("the gateway in use is not the one stored")
		}
	}
	out := SMSState{From: now.From, Ready: now.Sender != nil}
	switch {
	case connected:
		perDay := int(row.PerDay)
		out.PerDay, out.ConnectedAt = &perDay, &row.ConnectedAt
	case now.From == sms.FromServer:
		out.PerDay = &now.PerDay
	}
	return out, nil
}

// Connect connects the gateway with its key and the most SMS a day, in
// place of the one there; without a key (nil) the one there keeps its own
// and only the limit changes. The Super Admin's authenticator code is used.
func (s *SMS) Connect(ctx context.Context, who Identity, rawKey *string, perDay int, code string) (SMSState, error) {
	if err := take(ctx, s.limiter, SMSPerAdmin.For(who.AdminID)); err != nil {
		return SMSState{}, err
	}
	var key string
	if rawKey != nil {
		var ok bool
		if key, ok = sms.ParseKey(*rawKey); !ok {
			return SMSState{}, apierr.Validation(MsgSMSKey, apierr.Detail{Path: "key", Message: MsgSMSKey})
		}
	}
	return s.change(ctx, who, code, func(q *store.Queries, before *store.SmsGateway) (Entry, error) {
		details := map[string]any{"perDay": perDay}
		if before != nil {
			details["oldPerDay"] = before.PerDay
		}
		if rawKey == nil {
			if before == nil {
				return Entry{}, apierr.With(apierr.Conflict, MsgSMSNotConnected)
			}
			return smsEntry(who, ActionSMSLimitChanged, gatewayLabel, details), q.SetSmsGatewayPerDay(ctx, int32(perDay))
		}
		return smsEntry(who, ActionSMSConnected, gatewayLabel, details), q.PutSmsGateway(ctx, store.PutSmsGatewayParams{Key: s.keys.Seal(key), PerDay: int32(perDay)})
	})
}

// Disconnect removes the gateway and its key. The server's own setting, if
// there is one, sends the codes again.
func (s *SMS) Disconnect(ctx context.Context, who Identity, code string) (SMSState, error) {
	if err := take(ctx, s.limiter, SMSPerAdmin.For(who.AdminID)); err != nil {
		return SMSState{}, err
	}
	return s.change(ctx, who, code, func(q *store.Queries, before *store.SmsGateway) (Entry, error) {
		if before == nil {
			return Entry{}, apierr.With(apierr.Conflict, MsgSMSNotConnected)
		}
		return smsEntry(who, ActionSMSDisconnected, gatewayLabel, nil), q.DeleteSmsGateway(ctx)
	})
}

// change makes one change of the gateway, with its audit entry, once the
// Super Admin's code is right; what fails leaves the code unused. The server
// then uses the change at once.
func (s *SMS) change(ctx context.Context, who Identity, code string, apply func(*store.Queries, *store.SmsGateway) (Entry, error)) (SMSState, error) {
	err := pgx.BeginTxFunc(ctx, s.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if err := q.LockSmsGatewayChange(ctx); err != nil {
			return fmt.Errorf("lock the gateway's changes: %w", err)
		}
		ok, err := s.codes.UseCodeTx(ctx, tx, who.AdminID, code)
		if err != nil {
			return err
		}
		if !ok {
			return apierr.Validation(MsgWrongCode, apierr.Detail{Path: "code", Message: MsgWrongCode})
		}
		var before *store.SmsGateway
		switch row, err := q.SmsGateway(ctx); {
		case err == nil:
			before = &row
		case !errors.Is(err, pgx.ErrNoRows):
			return fmt.Errorf("read the gateway: %w", err)
		}
		entry, err := apply(q, before)
		if err != nil {
			return err
		}
		return audit(ctx, q, s.service.now(), entry)
	})
	if err != nil {
		return SMSState{}, err
	}
	s.gateway.Refresh(ctx)
	return s.State(ctx)
}

// Test sends a test message to phone (normalised by the caller). It is
// audited unless nothing was sent: one whose outcome is not known may have
// arrived, and been paid for.
func (s *SMS) Test(ctx context.Context, who Identity, phone string) error {
	tests := []ratelimit.Hit{SMSTestsPerAdmin.For(who.AdminID), SMSTestsPerAdminDay.For(who.AdminID)}
	if err := take(ctx, s.limiter, append(tests, SMSPerAdmin.For(who.AdminID))...); err != nil {
		return err
	}
	label := gatewayLabel
	if s.gateway.Current(ctx).From == sms.FromServer {
		label = "server"
	}
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), smsTestTimeout)
	defer cancel()
	sendErr := s.tester.SendTestSMS(ctx, phone)
	details := map[string]any{"phone": platform.MaskPhone(phone)}
	if sendErr != nil {
		var known *apierr.Error
		if !errors.As(sendErr, &known) || known.Code != apierr.SmsUnavailable {
			return errors.Join(sendErr, s.limiter.Refund(ctx, tests...))
		}
		details["outcome"] = "unknown"
	}
	return errors.Join(sendErr, audit(ctx, store.New(s.service.pool), s.service.now(), smsEntry(who, ActionSMSTestSent, label, details)))
}

// gatewayLabel names the gateway in the audit log; one of the server's own
// settings is "server".
const gatewayLabel = "sms.onlinegroup.uz"

// smsEntry is an audit entry about the gateway; the key is never in one.
func smsEntry(who Identity, action, label string, details map[string]any) Entry {
	return Entry{
		AdminID: who.AdminID, AdminEmail: who.Email, Action: action,
		TargetType: "sms_gateway", TargetID: "1", TargetLabel: label, Details: details, IP: who.IP,
	}
}
