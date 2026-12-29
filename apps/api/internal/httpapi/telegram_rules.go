package httpapi

import (
	"lookly/internal/apierr"
)

// The bodies of the sign-in through the Telegram bot
// (docs/plan/TG-telegram-bot.md, TG2 design).

// maxAttemptText is the most an attempt's name or secret has.
const maxAttemptText = 64

// telegramAttempt is the two members that name an attempt.
type telegramAttempt struct {
	AttemptID string `json:"attemptId"`
	Secret    string `json:"secret"`
}

// attempt reads them. What is no attempt's name is told as an attempt that
// is over is: the app starts again either way.
func (v *validation) attempt() telegramAttempt {
	message := apierr.TelegramSignInExpired.Message()
	rule := textRule{typeMessage: message, checks: []check{minLength(1, message), maxLength(maxAttemptText, message)}}
	var out telegramAttempt
	out.AttemptID, _ = v.text("attemptId", rule)
	out.Secret, _ = v.text("secret", rule)
	return out
}

// TelegramStartBody is the body of POST /api/v1/auth/telegram/start.
func TelegramStartBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Language *string `json:"language,omitempty"`
	}
	out.Language = v.language()
	return v.result(out)
}

// TelegramAttemptBody is the body of POST /api/v1/auth/telegram/sms-code.
func TelegramAttemptBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	return v.result(v.attempt())
}

// TelegramVerifyBody is the body of POST /api/v1/auth/telegram/verify and
// POST /api/v1/auth/telegram/sms-verify.
func TelegramVerifyBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		telegramAttempt
		Code       string  `json:"code"`
		DeviceName *string `json:"deviceName,omitempty"`
	}
	out.telegramAttempt = v.attempt()
	out.Code = v.code()
	out.DeviceName = v.optionalText("deviceName", deviceNameRule)
	return v.result(out)
}
