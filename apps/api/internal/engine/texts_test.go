package engine

import (
	"testing"

	"lookly/internal/i18n"
)

// TestTheTextsMatchTheTables: every problem and composition error of
// tables.json has a text in the three languages, its Uzbek the table's.
func TestTheTextsMatchTheTables(t *testing.T) {
	if len(problemTexts) != len(tables.ProblemMessages) {
		t.Errorf("%d problem texts for %d problems of tables.json", len(problemTexts), len(tables.ProblemMessages))
	}
	for p, uz := range tables.ProblemMessages {
		if got := p.Message().In(i18n.Uzbek); got != uz {
			t.Errorf("%s: Uzbek %q, tables.json %q", p, got, uz)
		}
	}
	if len(compositionTexts) != len(tables.CompositionMessages) {
		t.Errorf("%d composition texts for %d errors of tables.json", len(compositionTexts), len(tables.CompositionMessages))
	}
	for e, uz := range tables.CompositionMessages {
		if got := e.Message().In(i18n.Uzbek); got != uz {
			t.Errorf("%s: Uzbek %q, tables.json %q", e, got, uz)
		}
	}
}
