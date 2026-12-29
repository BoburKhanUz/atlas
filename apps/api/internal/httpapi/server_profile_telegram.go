package httpapi

import (
	"context"
	"fmt"
	"time"

	"github.com/oapi-codegen/nullable"

	"lookly/internal/accounts"
	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/httpapi/contract"
	"lookly/internal/i18n"
	"lookly/internal/telegram"
	"lookly/internal/weather"
)

// The Telegram account in the profile (docs/plan/TG-telegram-bot.md, TG3
// design): linking, unlinking and what the bot sends.

// telegramNoticesOn: the owner's switch is on and the connected bot works,
// as telegramSignInOn.
func (s *Server) telegramNoticesOn(ctx context.Context) bool {
	if !s.features(ctx).TelegramNotificationsOn || s.s.Telegram == nil {
		return false
	}
	works, err := s.s.Telegram.Works(ctx)
	if err != nil {
		infoFrom(ctx).log.Warn("telegram: whether the bot works could not be read; its notifications are not offered", "err", err.Error())
	}
	return works && err == nil
}

// telegramCaller is the signed-in request; needed says that linking must be
// offered now.
func (s *Server) telegramCaller(ctx context.Context, needed bool) (accounts.Session, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return accounts.Session{}, apierr.New(apierr.Unauthorized)
	}
	if needed && !s.telegramNoticesOn(ctx) {
		return accounts.Session{}, apierr.New(apierr.FeatureDisabled)
	}
	return accounts.Session{ID: id.SessionID, UserID: id.UserID}, nil
}

// GetProfileTelegram is the state.
func (s *Server) GetProfileTelegram(ctx context.Context, _ contract.GetProfileTelegramRequestObject) (contract.GetProfileTelegramResponseObject, error) {
	caller, err := s.telegramCaller(ctx, false)
	if err != nil {
		return nil, err
	}
	state, err := s.profileTelegram(ctx, caller)
	return contract.GetProfileTelegram200JSONResponse(state), err
}

// StartProfileTelegramLink makes a link that opens the bot.
func (s *Server) StartProfileTelegramLink(ctx context.Context, _ contract.StartProfileTelegramLinkRequestObject) (contract.StartProfileTelegramLinkResponseObject, error) {
	caller, err := s.telegramCaller(ctx, true)
	if err != nil {
		return nil, err
	}
	url, expiresIn, err := s.s.Accounts.StartTelegramLink(ctx, caller)
	if err != nil {
		return nil, err
	}
	return contract.StartProfileTelegramLink200JSONResponse{Url: url, ExpiresInSeconds: int(expiresIn.Seconds())}, nil
}

// VerifyProfileTelegramLink links the Telegram account with the bot's code.
func (s *Server) VerifyProfileTelegramLink(ctx context.Context, request contract.VerifyProfileTelegramLinkRequestObject) (contract.VerifyProfileTelegramLinkResponseObject, error) {
	caller, err := s.telegramCaller(ctx, true)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, errNoBody
	}
	if err := s.s.Accounts.VerifyTelegramLink(ctx, caller, request.Body.Code); err != nil {
		return nil, err
	}
	state, err := s.profileTelegram(ctx, caller)
	return contract.VerifyProfileTelegramLink200JSONResponse(state), err
}

// UnlinkProfileTelegram unlinks the Telegram account.
func (s *Server) UnlinkProfileTelegram(ctx context.Context, _ contract.UnlinkProfileTelegramRequestObject) (contract.UnlinkProfileTelegramResponseObject, error) {
	caller, err := s.telegramCaller(ctx, false)
	if err != nil {
		return nil, err
	}
	if err := s.s.Accounts.UnlinkTelegram(ctx, caller, s.smsSignInOn(ctx)); err != nil {
		return nil, err
	}
	state, err := s.profileTelegram(ctx, caller)
	return contract.UnlinkProfileTelegram200JSONResponse(state), err
}

// PutProfileTelegramNotifications saves what the bot sends; the gate's body
// rule checked each value.
func (s *Server) PutProfileTelegramNotifications(ctx context.Context, request contract.PutProfileTelegramNotificationsRequestObject) (contract.PutProfileTelegramNotificationsResponseObject, error) {
	caller, err := s.telegramCaller(ctx, false)
	if err != nil {
		return nil, err
	}
	b := request.Body
	if b == nil {
		return nil, errNoBody
	}
	chosen := accounts.TelegramNotifications{
		NewSignIn: b.NewSignIn, Premium: b.Premium, GarmentAnalysis: b.GarmentAnalysis, MorningOutfit: b.MorningOutfit,
	}
	if chosen.MorningMinute, err = minuteOfDay(b.MorningTime); err != nil {
		return nil, err
	}
	if b.MorningCity.IsSpecified() && !b.MorningCity.IsNull() {
		city := string(b.MorningCity.MustGet())
		chosen.MorningCity = &city
	}
	if err := s.s.Accounts.SetTelegramNotifications(ctx, caller, chosen); err != nil {
		return nil, err
	}
	state, err := s.profileTelegram(ctx, caller)
	return contract.PutProfileTelegramNotifications200JSONResponse(state), err
}

func (s *Server) profileTelegram(ctx context.Context, caller accounts.Session) (contract.ProfileTelegram, error) {
	state, err := s.s.Accounts.TelegramProfile(ctx, caller.UserID, s.smsSignInOn(ctx))
	if err != nil {
		return contract.ProfileTelegram{}, err
	}
	out := contract.ProfileTelegram{
		Linked: state.LinkedAt != nil, LinkedAt: nullableOf(state.LinkedAt, time.Time.UTC), Blocked: state.Blocked, CanUnlink: state.CanUnlink,
		BotUrl: nullable.NewNullNullable[string](), Notifications: nullable.NewNullNullable[contract.TelegramNotifications](),
		Offered: telegramKindsOf(s.features(ctx).NoticesSent()),
	}
	if state.Bot != "" {
		out.BotUrl = nullable.NewNullableWithValue(telegram.BotLink(state.Bot))
	}
	if n := state.Notifications; out.Linked {
		out.Notifications = nullable.NewNullableWithValue(contract.TelegramNotifications{
			NewSignIn: n.NewSignIn, Premium: n.Premium, GarmentAnalysis: n.GarmentAnalysis, MorningOutfit: n.MorningOutfit,
			MorningTime: fmt.Sprintf("%02d:%02d", n.MorningMinute/60, n.MorningMinute%60),
			MorningCity: nullableOf(n.MorningCity, func(id string) contract.TelegramCity { return contract.TelegramCity(id) }),
		})
	}
	return out, nil
}

func telegramKindsOf(k appsettings.TelegramKinds) contract.TelegramNoticeKinds {
	return contract.TelegramNoticeKinds{NewSignIn: k.NewSignIn, Premium: k.Premium, MorningOutfit: k.MorningOutfit, GarmentAnalysis: k.GarmentAnalysis}
}

// minuteOfDay reads a time of the day, HH:MM.
func minuteOfDay(s string) (int, error) {
	t, err := time.Parse("15:04", s)
	if err != nil || len(s) != 5 {
		return 0, fmt.Errorf("telegram: %q is not a time of the day", s)
	}
	return t.Hour()*60 + t.Minute(), nil
}

// Messages of the notifications' settings.
var (
	msgMorningTime = i18n.T("Vaqt 05:00 dan 12:00 gacha, yarim soatlik qadam bilan bo‘lsin",
		"The time must be from 05:00 to 12:00, in half hours", "Время должно быть от 05:00 до 12:00 с шагом в полчаса")
	msgMorningCity = i18n.T("Shaharni tanlang", "Choose a city", "Выберите город")
)

// TelegramLinkVerifyBody is the body of POST
// /api/v1/profile/telegram/link/verify.
func TelegramLinkVerifyBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	return v.result(map[string]any{"code": v.code()})
}

// TelegramNotificationsBody is the body of PUT
// /api/v1/profile/telegram/notifications.
func TelegramNotificationsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{"morningCity": nil}
	for _, name := range []string{"newSignIn", "premium", "garmentAnalysis", "morningOutfit"} {
		v.requiredBoolean(out, name, msgFeatureSwitch)
	}
	out["morningTime"], _ = v.text("morningTime", textRule{typeMessage: msgMorningTime, checks: []check{func(s string) i18n.Text {
		if minute, err := minuteOfDay(s); err != nil || !accounts.ValidMorning(minute) {
			return msgMorningTime
		}
		return noIssue
	}}})
	city, has := v.members["morningCity"]
	switch {
	case !has || isNull(city):
		if out["morningOutfit"] == true {
			v.report("morningCity", msgMorningCity)
		}
	default:
		ids := make([]string, len(weather.Cities))
		for i, c := range weather.Cities {
			ids[i] = c.ID
		}
		if id, ok := oneOf(city, ids); ok {
			out["morningCity"] = id
		} else {
			v.report("morningCity", msgMorningCity)
		}
	}
	return v.result(out)
}
