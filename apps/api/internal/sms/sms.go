// Package sms sends the sign-in codes of B9 (docs/plan/B9.md): through
// Eskiz, or (development and tests) into an outbox directory, one file per
// message. The provider is chosen by LOOKLY_SMS_PROVIDER (internal/config).
// A message carries a code that signs its reader in: numbers and texts are
// never logged and never put in an error.
package sms

import (
	"context"
	"errors"
	"fmt"

	"lookly/internal/config"
	"lookly/internal/platform"
)

// Sender sends one text message to one number ("+998" and 9 digits).
type Sender interface {
	Send(ctx context.Context, phone, text string) error
}

// CodeText is the message that carries a code (the owner's text of B9:
// 48 GSM-7 characters, one SMS part). Eskiz sends only texts registered as
// a template in its cabinet, so a change here is registered there first.
func CodeText(code string) string {
	return fmt.Sprintf("Lookly kodingiz: %s. Uni hech kimga bermang.", code)
}

// New returns the sender the configuration asks for, or nil when it names
// no provider (phone sign-in is then unavailable whatever the admin switch
// says).
func New(c config.SMS) Sender {
	switch c.Provider {
	case config.SMSFake:
		return &Outbox{Dir: c.OutboxDir}
	case config.SMSEskiz:
		return NewEskiz(c.EskizEmail, c.EskizPassword, c.EskizFrom)
	default:
		return nil
	}
}

// errNotANumber: the caller passed something other than a normalised number.
var errNotANumber = errors.New("sms: the number is not +998 and 9 digits")

func checkNumber(phone string) error {
	if !platform.ValidUzPhone(phone) {
		return errNotANumber
	}
	return nil
}
