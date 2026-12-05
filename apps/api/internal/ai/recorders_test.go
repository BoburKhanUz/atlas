package ai_test

import (
	"context"
	"testing"

	"lookly/internal/ai"
)

func TestEveryRecorderIsToldOfACall(t *testing.T) {
	t.Parallel()
	first, second := &records{}, &records{}
	both := ai.Recorders{first, second}
	call := ai.CallRecord{Feature: ai.StylistChat, Provider: "openai", Model: "gpt-5-mini", Outcome: "ok"}
	both.RecordCall(context.Background(), call)
	for name, r := range map[string]*records{"first": first, "second": second} {
		got := r.all()
		if len(got) != 1 || got[0].Feature != call.Feature || got[0].Model != call.Model {
			t.Errorf("%s recorder was told %+v, want the one call", name, got)
		}
	}
}
