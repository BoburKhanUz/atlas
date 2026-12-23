package weather

import (
	"testing"

	"lookly/internal/i18n"
)

// TestTheLabelInEachLanguage: Uzbek answers send the stored label as it
// is; English and Russian translate every label the providers store, and a
// label the table does not know is named by its condition.
func TestTheLabelInEachLanguage(t *testing.T) {
	for code, c := range conditions {
		stored := Current{Condition: c.id, ConditionLabel: c.label.String()}
		for _, lang := range i18n.Langs() {
			if got := Label(stored, lang); got != c.label.In(lang) {
				t.Errorf("code %v in %s: %q, want %q", code, lang, got, c.label.In(lang))
			}
		}
	}
	for _, c := range []struct {
		stored     Current
		uz, en, ru string
	}{
		{Current{Condition: "rain", ConditionLabel: "Yomg'ir (muz) "}, "Yomg'ir (muz) ", "Freezing rain", "Ледяной дождь"},
		{Current{Condition: "partly_cloudy", ConditionLabel: "Qisman bulutli (demo)"}, "Qisman bulutli (demo)", "Partly cloudy (demo)", "Переменная облачность (демо)"},
		{Current{Condition: "snow", ConditionLabel: "Qor bo‘roni"}, "Qor bo‘roni", "Snow", "Снег"},
		{Current{Condition: "sandstorm", ConditionLabel: "Qum bo‘roni"}, "Qum bo‘roni", "Qum bo‘roni", "Qum bo‘roni"},
	} {
		for lang, want := range map[i18n.Lang]string{i18n.Uzbek: c.uz, i18n.English: c.en, i18n.Russian: c.ru} {
			if got := Label(c.stored, lang); got != want {
				t.Errorf("%+v in %s: %q, want %q", c.stored, lang, got, want)
			}
		}
	}
	if len(conditionTexts) != 7 {
		t.Errorf("%d condition texts, want the 7 conditions", len(conditionTexts))
	}
	for _, c := range conditions {
		if _, ok := conditionTexts[c.id]; !ok {
			t.Errorf("the condition %s has no text", c.id)
		}
	}
}
