package httpapi

import (
	"strings"
	"time"
	"unicode"

	"lookly/internal/aireports"
	"lookly/internal/apierr"
	"lookly/internal/i18n"
)

// The report's own messages (docs/plan/R4.md).
var (
	msgNoteCharacter = i18n.T("Izohda ruxsat etilmagan belgi bor.",
		"The note contains a character that is not allowed.", "Комментарий содержит недопустимый символ.")
	msgAnalyzedAtNeeded = i18n.T("Rang profili uchun tahlil vaqti (analyzedAt) kerak.",
		"The analysis time (analyzedAt) is needed for a colour profile.", "Для цветового профиля нужно время анализа (analyzedAt).")
	msgAnalyzedAtNotWanted = i18n.T("Tahlil vaqti (analyzedAt) faqat rang profili uchun yuboriladi.",
		"The analysis time (analyzedAt) is sent only for a colour profile.", "Время анализа (analyzedAt) передаётся только для цветового профиля.")
)

const analyzedAtMax = 40

// AiReportBody is the body of POST /api/v1/ai-reports: the kind of object,
// its id (trimmed, 1 to idMax characters, no U+0000), the reason, the analysis's time
// (an RFC 3339 instant with its offset; required for a colour profile and
// refused for any other kind, null counting as none) and the optional note
// (trimmed, empty is none, at most aireports.MaxNote units, no control
// character but a line break). The time is written in UTC.
func AiReportBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	if _, has := v.members["kind"]; has {
		v.choice(out, "kind", aireports.Kinds, false)
	} else {
		v.report("kind", msgNotOneOf(aireports.Kinds))
	}
	if id, ok := v.text("id", textRule{trim: true, checks: []check{minLength(1), maxLength(idMax), noNUL}}); ok {
		out["id"] = id
	}
	if _, has := v.members["reason"]; has {
		v.choice(out, "reason", aireports.Reasons, false)
	} else {
		v.report("reason", msgNotOneOf(aireports.Reasons))
	}
	kind, known := out["kind"].(string)
	if member, has := v.members["analyzedAt"]; has && !isNull(member) {
		value, ok := v.text("analyzedAt", textRule{typeMessage: msgNotADateTime, trim: true, checks: []check{maxLength(analyzedAtMax, msgNotADateTime)}})
		at, bad := time.Time{}, true
		if ok && utf16Length(value) <= analyzedAtMax {
			var err error
			at, err = time.Parse(time.RFC3339Nano, value)
			bad = err != nil
			if bad {
				v.report("analyzedAt", msgNotADateTime)
			}
		}
		switch {
		case !ok || bad:
		case known && kind != aireports.ColorProfile:
			v.report("analyzedAt", msgAnalyzedAtNotWanted)
		default:
			out["analyzedAt"] = at.UTC().Format(time.RFC3339Nano)
		}
	} else if known && kind == aireports.ColorProfile {
		v.report("analyzedAt", msgAnalyzedAtNeeded)
	}
	if isNull(v.members["note"]) {
		out["note"] = nil
	} else if note, ok := v.text("note", textRule{optional: true, trim: true, checks: []check{maxLength(aireports.MaxNote), noControl}}); ok {
		if note == "" {
			out["note"] = nil
		} else {
			out["note"] = note
		}
	}
	return v.result(out)
}

// noControl refuses a control character other than a line break (NUL, a
// tab, a carriage return, the C1 controls).
func noControl(s string) i18n.Text {
	if strings.IndexFunc(s, func(r rune) bool { return unicode.IsControl(r) && r != '\n' }) >= 0 {
		return msgNoteCharacter
	}
	return noIssue
}
