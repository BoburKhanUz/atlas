package jobs

import (
	"errors"
	"fmt"
	"testing"

	"github.com/riverqueue/river"

	"lookly/internal/mail"
)

// A code job whose recipient the mail server refused for good (5xx to
// RCPT) is cancelled, so no new code is made on each retry; any other
// failure is retried.
func TestACodeJobIsCancelledOnlyWhenTheRecipientIsRefusedForGood(t *testing.T) {
	t.Parallel()
	if codeMailOutcome(nil) != nil {
		t.Error("success became an error")
	}
	refused := fmt.Errorf("send registration code c1: %w", mail.HideRecipient(&mail.Refusal{Step: "recipient", Code: 550}, "a@example.uz"))
	var cancel *river.JobCancelError
	if err := codeMailOutcome(refused); !errors.As(err, &cancel) || !errors.Is(err, refused) {
		t.Errorf("a refused recipient: %#v", err)
	}
	for name, err := range map[string]error{
		"a temporary refusal": &mail.Refusal{Step: "recipient", Code: 450},
		"the message refused": &mail.Refusal{Step: "data", Code: 554},
		"the network":         errors.New("mail: connect to the SMTP server: refused"),
	} {
		if got := codeMailOutcome(err); errors.As(got, &cancel) || got != err {
			t.Errorf("%s: %#v", name, got)
		}
	}
}
