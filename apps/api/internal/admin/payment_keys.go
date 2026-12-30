package admin

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/config"
	"lookly/internal/i18n"
	"lookly/internal/payments"
	"lookly/internal/ratelimit"
	"lookly/internal/store"
)

// The website's payment ways in Obuna va to‘lovlar
// (docs/plan/PX-payment-keys.md): a Super Admin connects Click, Payme and
// PayX with the keys of their cabinets and disconnects them. Connecting a
// way never turns payments on. The keys are never given back, and are in no
// audit entry.

// PaymentKeysPerAdmin limits everything about the keys together: a stolen
// session gets few guesses at the authenticator's code. Every attempt that
// reaches the service counts.
var PaymentKeysPerAdmin = ratelimit.Rule{Name: "admin-payment-keys:admin", Limit: 30, Window: time.Hour}

// The audit log's actions on the ways.
const (
	ActionPaymentWayConnected    = "payments.way_connected"
	ActionPaymentWayDisconnected = "payments.way_disconnected"
)

// Messages about the ways.
var (
	MsgClickID = i18n.T("ID noto‘g‘ri. Uni Click kabinetidagi ko‘rinishda, faqat raqamlar bilan kiriting",
		"The ID is not valid. Enter it as the Click cabinet shows it, digits only", "Неверный ID. Введите его, как в кабинете Click, только цифрами")
	MsgPaymeID = i18n.T("Kassa ID’si noto‘g‘ri. Uni Payme kabinetidagi ko‘rinishda to‘liq kiriting (24 ta belgi)",
		"The cash register's ID is not valid. Enter it in full, as the Payme cabinet shows it (24 characters)", "Неверный ID кассы. Введите его полностью, как в кабинете Payme (24 символа)")
	MsgPaymentKey = i18n.T("Kalit noto‘g‘ri. Uni to‘lov xizmati kabineti bergan ko‘rinishda, bo‘sh joysiz to‘liq kiriting",
		"The key is not valid. Enter it in full and without spaces, as the payment service's cabinet gave it", "Неверный ключ. Введите его полностью и без пробелов, как его выдал кабинет платёжного сервиса")
	MsgPayXRefused = i18n.T("PayX bu kalitni qabul qilmadi. Loyiha kalitini kabinetdan qayta nusxalab kiriting",
		"PayX did not accept this key. Copy the project's key from the cabinet again", "PayX не принял этот ключ. Скопируйте ключ проекта из кабинета ещё раз")
	MsgPayXLive = i18n.T("Bu haqiqiy to‘lovlar kaliti, bu server esa faqat sinov to‘lovlarini oladi. PayX loyihasining sinov kalitini kiriting",
		"This key takes real payments, and this server takes only test ones. Enter the PayX project's test key", "Это ключ реальных платежей, а этот сервер принимает только тестовые. Введите тестовый ключ проекта PayX")
	MsgPayXTest = i18n.T("Bu sinov kaliti, bu server esa faqat haqiqiy to‘lovlarni oladi. PayX loyihasining haqiqiy kalitini kiriting",
		"This is a test key, and this server takes only real payments. Enter the PayX project's live key", "Это тестовый ключ, а этот сервер принимает только реальные платежи. Введите боевой ключ проекта PayX")
	MsgPayXSilent = i18n.T("PayX hozir javob bermadi, shuning uchun kalit tekshirilmadi va saqlanmadi. Birozdan so‘ng qayta urinib ko‘ring",
		"PayX did not answer, so the key was not checked and not saved. Try again a little later", "PayX не ответил, поэтому ключ не проверен и не сохранён. Попробуйте немного позже")
	MsgPayXTerms = i18n.T("PayX kalitni tanidi, lekin 10 000 so‘mlik hisob ochmadi, shuning uchun kalit saqlanmadi. Loyihadagi eng kam va eng ko‘p to‘lov chegarasini tekshiring",
		"PayX knows the key but did not make an invoice of 10,000 so‘m, so the key was not saved. Check the project's lowest and highest payment", "PayX узнал ключ, но не создал счёт на 10 000 сумов, поэтому ключ не сохранён. Проверьте минимальную и максимальную сумму платежа в проекте")
	MsgClickStaging = i18n.T("Click’da sinov to‘lovi yo‘q, bu server esa faqat sinov to‘lovlarini oladi. Click bu serverda ulanmaydi",
		"Click has no test payments, and this server takes only test ones. Click cannot be connected on this server", "У Click нет тестовых платежей, а этот сервер принимает только тестовые. Click на этом сервере не подключается")
	MsgWayNotConnected = i18n.T("Bu to‘lov usuli admin panelda ulanmagan", "This payment way is not connected in the admin panel", "Этот способ оплаты не подключён в админ-панели")
)

// PaymentWays is the service that takes the payments (*payments.Service).
type PaymentWays interface {
	Ways(ctx context.Context) (map[string]payments.Way, error)
	TryPayX(ctx context.Context, token string) (test bool, err error)
	TakesPayX(test bool) bool
}

// PaymentKeys manages the ways' keys.
type PaymentKeys struct {
	service *Service
	limiter Limiter
	codes   Codes
	seals   payments.Seals
	ways    PaymentWays
}

// PaymentKeysConfig is what a PaymentKeys needs.
type PaymentKeysConfig struct {
	Service *Service
	Limiter Limiter
	Codes   Codes
	Seals   payments.Seals
	Ways    PaymentWays
}

// NewPaymentKeys is a PaymentKeys.
func NewPaymentKeys(c PaymentKeysConfig) *PaymentKeys {
	return &PaymentKeys{service: c.Service, limiter: c.Limiter, codes: c.Codes, seals: c.Seals, ways: c.Ways}
}

// invalid is a refusal on one field.
func invalid(path string, message i18n.Text) error {
	return apierr.Validation(message, apierr.Detail{Path: path, Message: message})
}

// ConnectClick connects Click with its keys, in place of those there. The
// Super Admin's authenticator code is used, as by every change here.
func (p *PaymentKeys) ConnectClick(ctx context.Context, who Identity, keys payments.ClickKeys, code string) error {
	if err := take(ctx, p.limiter, PaymentKeysPerAdmin.For(who.AdminID)); err != nil {
		return err
	}
	ways, err := p.ways.Ways(ctx)
	switch {
	case err != nil:
		return err
	case !ways[payments.Click].Connectable:
		return apierr.With(apierr.Conflict, MsgClickStaging)
	case !config.ValidClickID(keys.ServiceID):
		return invalid("serviceId", MsgClickID)
	case !config.ValidClickID(keys.MerchantID):
		return invalid("merchantId", MsgClickID)
	case !payments.ValidSecret(keys.SecretKey):
		return invalid("secretKey", MsgPaymentKey)
	}
	return p.connect(ctx, who, payments.Click, keys, nil, code)
}

// ConnectPayme connects Payme.
func (p *PaymentKeys) ConnectPayme(ctx context.Context, who Identity, keys payments.PaymeKeys, code string) error {
	if err := take(ctx, p.limiter, PaymentKeysPerAdmin.For(who.AdminID)); err != nil {
		return err
	}
	switch {
	case !config.ValidPaymeID(keys.MerchantID):
		return invalid("merchantId", MsgPaymeID)
	case !payments.ValidSecret(keys.Key):
		return invalid("key", MsgPaymentKey)
	}
	return p.connect(ctx, who, payments.Payme, keys, nil, code)
}

// ConnectPayX connects PayX, once PayX itself took the token and its
// payments are of the kind this server takes.
func (p *PaymentKeys) ConnectPayX(ctx context.Context, who Identity, token, webhookSecret, code string) error {
	if err := take(ctx, p.limiter, PaymentKeysPerAdmin.For(who.AdminID)); err != nil {
		return err
	}
	switch {
	case !payments.ValidSecret(token):
		return invalid("token", MsgPaymentKey)
	case webhookSecret != "" && !payments.ValidSecret(webhookSecret):
		return invalid("webhookSecret", MsgPaymentKey)
	}
	// The code first: a session alone does not make this server call PayX.
	if err := p.checkCode(ctx, who, code); err != nil {
		return err
	}
	test, err := p.ways.TryPayX(ctx, token)
	switch {
	case errors.Is(err, payments.ErrPayXKey):
		return invalid("token", MsgPayXRefused)
	case errors.Is(err, payments.ErrPayXTerms):
		return errors.Join(apierr.With(apierr.PaymentUnavailable, MsgPayXTerms), err)
	case err != nil:
		return errors.Join(apierr.With(apierr.PaymentUnavailable, MsgPayXSilent), err)
	case !p.ways.TakesPayX(test) && test:
		return invalid("token", MsgPayXTest)
	case !p.ways.TakesPayX(test):
		return invalid("token", MsgPayXLive)
	}
	return p.connect(ctx, who, payments.PayX, payments.PayXKeys{Token: token, WebhookSecret: webhookSecret, Test: test}, map[string]any{"test": test}, code)
}

func (p *PaymentKeys) connect(ctx context.Context, who Identity, provider string, keys any, details map[string]any, code string) error {
	sealed, err := p.seals.Seal(provider, keys)
	if err != nil {
		return err
	}
	return p.change(ctx, who, code, func(q *store.Queries) (Entry, error) {
		return wayEntry(who, ActionPaymentWayConnected, provider, details), q.PutPaymentKeys(ctx, store.PutPaymentKeysParams{Provider: provider, Keys: sealed})
	})
}

// Disconnect removes a way's keys. The server's own settings, if they have
// some, are used again.
func (p *PaymentKeys) Disconnect(ctx context.Context, who Identity, provider, code string) error {
	if err := take(ctx, p.limiter, PaymentKeysPerAdmin.For(who.AdminID)); err != nil {
		return err
	}
	return p.change(ctx, who, code, func(q *store.Queries) (Entry, error) {
		removed, err := q.DeletePaymentKeys(ctx, provider)
		if err == nil && removed == 0 {
			err = apierr.With(apierr.Conflict, MsgWayNotConnected)
		}
		return wayEntry(who, ActionPaymentWayDisconnected, provider, nil), err
	})
}

// checkCode says whether the code is right and leaves it unused: the change
// itself uses it.
func (p *PaymentKeys) checkCode(ctx context.Context, who Identity, code string) error {
	tx, err := p.service.pool.Begin(ctx)
	if err != nil {
		return fmt.Errorf("check the code: %w", err)
	}
	defer func() { _ = tx.Rollback(context.WithoutCancel(ctx)) }()
	ok, err := p.codes.UseCodeTx(ctx, tx, who.AdminID, code)
	if err == nil && !ok {
		err = invalid("code", MsgWrongCode)
	}
	return err
}

// change makes one change, with its audit entry, once the Super Admin's code
// is right; what fails leaves the code unused.
func (p *PaymentKeys) change(ctx context.Context, who Identity, code string, apply func(*store.Queries) (Entry, error)) error {
	return pgx.BeginTxFunc(ctx, p.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if err := q.LockPaymentKeysChange(ctx); err != nil {
			return fmt.Errorf("lock the payment keys' changes: %w", err)
		}
		ok, err := p.codes.UseCodeTx(ctx, tx, who.AdminID, code)
		if err != nil {
			return err
		}
		if !ok {
			return invalid("code", MsgWrongCode)
		}
		entry, err := apply(q)
		if err != nil {
			return err
		}
		return audit(ctx, q, p.service.now(), entry)
	})
}

// wayLabels are the ways' names in the audit log.
var wayLabels = map[string]string{payments.Click: "Click", payments.Payme: "Payme", payments.PayX: "PayX"}

// wayEntry is an audit entry about a way; the keys are never in one.
func wayEntry(who Identity, action, provider string, details map[string]any) Entry {
	return Entry{
		AdminID: who.AdminID, AdminEmail: who.Email, Action: action,
		TargetType: "payment_way", TargetID: provider, TargetLabel: wayLabels[provider], Details: details, IP: who.IP,
	}
}
