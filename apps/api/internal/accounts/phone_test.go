package accounts_test

import (
	"testing"

	"lookly/internal/accounts"
	"lookly/internal/sms"
)

// The onlinegroup gateway drops a message it could not send within its
// ttl_seconds (internal/sms cannot import this package): it must be the
// code's lifetime, so that a code never arrives after it expired, and no
// code is dropped while it still works.
func TestTheGatewayKeepsAMessageExactlyAsLongAsItsCodeWorks(t *testing.T) {
	t.Parallel()
	if sms.OnlineGroupTTL != accounts.PhoneCodeTTL {
		t.Errorf("the gateway keeps a message %s, a code works %s", sms.OnlineGroupTTL, accounts.PhoneCodeTTL)
	}
}
