package httpapi

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/httpapi/contract"
	"lookly/internal/outfits"
)

// The calendar's refusals, as the user reads them (docs/plan/G3.md).
var calendarRefusals = map[outfits.DayRefusal]string{
	outfits.PlanOutsideWindow: fmt.Sprintf("Obrazni bugundan %d kungacha bo‘lgan kunga rejalashtirish mumkin", outfits.PlanAhead),
	outfits.PlanInThePast:     "O‘tgan kunga faqat kiyilgan obraz qo‘yiladi",
	outfits.WornOutsideWindow: fmt.Sprintf("«Kiydim» faqat bugun va o‘tgan %d kun uchun belgilanadi", outfits.WornBack),
	outfits.NotSaved:          "Avval obrazni saqlang",
}

// calendarDayBody is a calendar day (CalendarDay).
type calendarDayBody struct {
	Date   string            `json:"date"`
	Worn   bool              `json:"worn"`
	Outfit outfitSummaryBody `json:"outfit"`
}

func (s *Server) calendarDay(day outfits.Day, now time.Time) calendarDayBody {
	return calendarDayBody{Date: day.Date.Format(time.DateOnly), Worn: day.Worn, Outfit: s.summaryBody(day.Outfit, now)}
}

// GetCalendar: the caller's days with an outfit, from from to to. The
// gate's query rule has judged the two days and the span.
func (s *Server) GetCalendar(ctx context.Context, request contract.GetCalendarRequestObject) (contract.GetCalendarResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if err := s.premiumOnly(ctx, id.UserID, appsettings.PremiumCalendar); err != nil {
		return nil, err
	}
	first, refusal := CalendarDate(request.Params.From)
	if refusal != nil {
		return nil, refusal
	}
	last, refusal := CalendarDate(request.Params.To)
	if refusal != nil {
		return nil, refusal
	}
	days, err := s.s.Outfits.Calendar(ctx, id.UserID, first, last)
	if err != nil {
		return nil, err
	}
	now := s.now()
	body := make([]calendarDayBody, 0, len(days))
	for _, day := range days {
		body = append(body, s.calendarDay(day, now))
	}
	return outfitResponse{http.StatusOK, map[string]any{"days": body}}, nil
}

// SetCalendarDay: puts one of the caller's saved outfits on a day, planned
// or worn. The gate has judged the day and the body.
func (s *Server) SetCalendarDay(ctx context.Context, request contract.SetCalendarDayRequestObject) (contract.SetCalendarDayResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errors.New("calendar day: the gate's body rule left no body")
	}
	if err := s.premiumOnly(ctx, id.UserID, appsettings.PremiumCalendar); err != nil {
		return nil, err
	}
	date, refusal := CalendarDate(request.Date)
	if refusal != nil {
		return nil, refusal
	}
	now := s.now()
	day, err := s.s.Outfits.SetDay(ctx, id.UserID, date, request.Body.OutfitId, request.Body.Worn, now)
	var dayRefusal outfits.DayRefusal
	switch {
	case errors.As(err, &dayRefusal):
		message := calendarRefusals[dayRefusal]
		path := "date"
		if dayRefusal == outfits.NotSaved {
			path = "outfitId"
		}
		return nil, apierr.Validation(message, apierr.Detail{Path: path, Message: message})
	case errors.Is(err, outfits.ErrNotFound):
		return nil, apierr.New(apierr.NotFound)
	case err != nil:
		return nil, err
	}
	return outfitResponse{http.StatusOK, map[string]any{"day": s.calendarDay(day, now)}}, nil
}

// DeleteCalendarDay: takes the outfit off one of the caller's days.
func (s *Server) DeleteCalendarDay(ctx context.Context, request contract.DeleteCalendarDayRequestObject) (contract.DeleteCalendarDayResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	date, refusal := CalendarDate(request.Date)
	if refusal != nil {
		return nil, refusal
	}
	if err := s.s.Outfits.ClearDay(ctx, id.UserID, date); err != nil {
		return nil, err
	}
	return outfitResponse{http.StatusOK, map[string]any{"ok": true}}, nil
}

func (r outfitResponse) VisitGetCalendarResponse(w http.ResponseWriter) error    { return r.write(w) }
func (r outfitResponse) VisitSetCalendarDayResponse(w http.ResponseWriter) error { return r.write(w) }
func (r outfitResponse) VisitDeleteCalendarDayResponse(w http.ResponseWriter) error {
	return r.write(w)
}
