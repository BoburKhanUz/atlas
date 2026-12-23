package httpapi

import (
	"net/url"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/outfits"
)

// The calendar's request rules (docs/plan/G3.md).
var (
	msgCalendarDate  = i18n.T("Sana YYYY-OO-KK ko‘rinishida bo‘lishi kerak", "The date must be in the form YYYY-MM-DD", "Дата должна быть в формате ГГГГ-ММ-ДД")
	msgCalendarOrder = i18n.T("Boshlanish sanasi tugash sanasidan keyin bo‘lmasligi kerak",
		"The start date must not be after the end date", "Дата начала не должна быть позже даты окончания")
	msgCalendarSpan = i18n.T("Oraliq 62 kundan oshmasligi kerak", "The range must not exceed 62 days", "Период не должен превышать 62 дня")
	msgCalendarWorn = i18n.T("worn: true yoki false bo‘lishi kerak", "worn must be true or false", "worn должно быть true или false")
)

// CalendarDate reads a calendar day written YYYY-MM-DD, as midnight UTC; a
// day that does not exist (2026-02-30) is refused.
func CalendarDate(raw string) (time.Time, *apierr.Error) {
	day, err := time.Parse(time.DateOnly, raw)
	if err != nil || day.Format(time.DateOnly) != raw {
		return time.Time{}, apierr.Validation(msgCalendarDate, apierr.Detail{Path: "date", Message: msgCalendarDate})
	}
	return day, nil
}

// CalendarQuery is the query of GET /api/v1/calendar: from and to, both
// days, from not after to, at most outfits.CalendarSpan days in all.
func CalendarQuery(query url.Values) (url.Values, *apierr.Error) {
	v := &validation{issues: new([]apierr.Detail)}
	days := make(map[string]time.Time, 2)
	for _, name := range []string{"from", "to"} {
		day, err := time.Parse(time.DateOnly, query.Get(name))
		if err != nil || day.Format(time.DateOnly) != query.Get(name) {
			v.report(name, msgCalendarDate)
			continue
		}
		days[name] = day
	}
	if from, ok := days["from"]; ok {
		if to, ok := days["to"]; ok {
			switch {
			case to.Before(from):
				v.report("to", msgCalendarOrder)
			case to.After(from.AddDate(0, 0, outfits.CalendarSpan-1)):
				v.report("to", msgCalendarSpan)
			}
		}
	}
	if issues := *v.issues; len(issues) > 0 {
		return nil, apierr.Validation(issues[0].Message, issues...)
	}
	out := url.Values{}
	out.Set("from", days["from"].Format(time.DateOnly))
	out.Set("to", days["to"].Format(time.DateOnly))
	return out, nil
}

// CalendarDayBody is the body of PUT /api/v1/calendar/{date}: the outfit's
// id (trimmed, 1 to idMax characters) and whether it was worn.
func CalendarDayBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	if id, ok := v.text("outfitId", textRule{trim: true, checks: []check{minLength(1), maxLength(idMax), noNUL}}); ok {
		out["outfitId"] = id
	}
	v.requiredBoolean(out, "worn", msgCalendarWorn)
	return v.result(out)
}
