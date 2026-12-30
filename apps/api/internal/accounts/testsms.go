package accounts

import (
	"context"
	"errors"
	"fmt"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/sms"
	"lookly/internal/store"
)

// Messages about a test message.
var (
	MsgSMSKeyRefused = i18n.T("SMS xizmati kalitni qabul qilmadi. Kabinetda kalit o‘chirilmaganini va unda sms:send ruxsati borligini tekshiring",
		"The SMS service does not take the key. Check in its cabinet that the key was not deleted and has the sms:send permission", "SMS-сервис не принял ключ. Проверьте в кабинете, что ключ не удалён и у него есть разрешение sms:send")
	MsgSMSNumberRefused = i18n.T("SMS xizmati xabarni qabul qilmadi. Raqamni tekshiring yoki birozdan so‘ng qayta urinib ko‘ring",
		"The SMS service did not take the message. Check the number or try again a little later", "SMS-сервис не принял сообщение. Проверьте номер или повторите попытку чуть позже")
	MsgSMSNotSent = i18n.T("SMS yuborilmadi: SMS xizmati bilan bog‘lanib bo‘lmadi yoki u xabarni rad etdi",
		"The SMS was not sent: the SMS service could not be reached or refused the message", "SMS не отправлено: SMS-сервис недоступен или отклонил сообщение")
)

// SendTestSMS sends an admin's test message to phone (normalised by the
// caller) through what sends the codes now, whether signing in by SMS is
// switched on or not. It counts against the limits of the number and of the
// whole server's day as a code does. SMS_UNAVAILABLE means that the outcome
// is not known; with any other error nothing was sent.
func (s *Service) SendTestSMS(ctx context.Context, phone string) error {
	service, ok := s.smsNow(ctx)
	if !ok {
		return apierr.New(apierr.FeatureDisabled)
	}
	now, err := store.New(s.pool).PhoneClock(ctx)
	if err != nil {
		return fmt.Errorf("read the database clock: %w", err)
	}
	hits, counts, err := s.takeCounted(ctx, []limitStep{
		{SMSPerNumberResend.For(phone), msgResendTooSoon},
		{SMSPerNumberDay.ForDay(now, phone), msgNumberDayUsed},
		{smsServerDay(service).ForDay(now, "all"), msgServerDayUsed},
	})
	if err != nil {
		return err
	}
	s.noteSMSDay(ctx, now, counts[len(counts)-1], service.PerDay)
	sendCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), smsSendTimeout)
	defer cancel()
	if err := service.Sender.Send(sendCtx, phone, sms.TestText); err != nil {
		if errors.Is(err, sms.ErrNotSent) {
			s.giveBack(ctx, hits)
		}
		s.log.WarnContext(ctx, "sms: the test message could not be sent", "phone", platform.MaskPhone(phone), "err", err.Error())
		switch {
		case errors.Is(err, sms.ErrOnlineGroupKey):
			return apierr.With(apierr.Conflict, MsgSMSKeyRefused)
		case errors.Is(err, sms.ErrOnlineGroupRefused):
			return apierr.With(apierr.Conflict, MsgSMSNumberRefused)
		case errors.Is(err, sms.ErrNotSent):
			return apierr.With(apierr.Conflict, MsgSMSNotSent)
		}
		return apierr.New(apierr.SmsUnavailable)
	}
	s.log.InfoContext(ctx, "sms: test message sent", "phone", platform.MaskPhone(phone))
	return nil
}
