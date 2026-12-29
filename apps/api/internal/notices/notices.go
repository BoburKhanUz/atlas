// Package notices is the messages the Telegram bot sends to the users who
// linked their Telegram account (docs/plan/TG-telegram-bot.md, "TG3
// design"): it finds what is due in the rows the rest of the server already
// writes, keeps each message once, and sends it at an even pace.
//
// A message is marked before Telegram is asked. One whose outcome is not
// known is never sent again: a message lost now and then is better than one
// that comes twice.
package notices

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"sync/atomic"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"golang.org/x/sync/errgroup"

	"lookly/internal/appsettings"
	"lookly/internal/engine"
	"lookly/internal/i18n"
	"lookly/internal/legal"
	"lookly/internal/store"
	"lookly/internal/subscriptions"
	"lookly/internal/telegram"
	"lookly/internal/weather"
)

const (
	// Pace is the least time between two messages: 25 a second in all.
	// Telegram allows 30, and the codes of the sign-in are sent apart.
	Pace = 40 * time.Millisecond
	// senders is how many messages are on their way at a time: at Pace with
	// an answer in a quarter of a second.
	senders = 6
	// RunTime is how long one run goes on picking messages; the next minute's
	// goes on with the rest.
	RunTime = 45 * time.Second
	// perRun is more than RunTime lets out.
	perRun = 1500
	// afterwards bounds keeping how a message ended, which does not stop
	// when the run does.
	afterwards = 10 * time.Second
	// weatherSubject is whose count the weather questions of the morning
	// outfits are taken from: no user's own.
	weatherSubject = "telegram-morning"
)

// Outlets opens the bot's way to its users (*telegram.Messenger).
type Outlets interface {
	Outlet(ctx context.Context) (*telegram.Outlet, error)
}

// Config is what the messages need. On says whether the owner's main switch
// is on, Kinds which kinds are sent: both are asked before every message.
type Config struct {
	Pool     *pgxpool.Pool
	Outlets  Outlets
	On       func(context.Context) bool
	Kinds    func(context.Context) appsettings.TelegramKinds
	Standing func(ctx context.Context, userID string) (legal.Standing, error)
	Premium  func(ctx context.Context, userID string) (subscriptions.Status, error)
	Weather  func(ctx context.Context, userID string, lat, lon float64) (weather.Report, error)
	Morning  func(ctx context.Context, userID string, day time.Time, w *weather.Current) ([]engine.Item, error)
	Log      *slog.Logger
}

// Service sends the messages (the worker's side).
type Service struct{ Config }

// New is a Service.
func New(c Config) *Service { return &Service{c} }

// Run finds what is due and sends it, unless another run is at it.
func (s *Service) Run(ctx context.Context) error {
	conn, err := s.Pool.Acquire(ctx)
	if err != nil {
		return fmt.Errorf("notices: %w", err)
	}
	defer conn.Release()
	lock := store.New(conn)
	if mine, err := lock.TryTelegramNoticesLock(ctx); err != nil {
		return fmt.Errorf("notices: lock: %w", err)
	} else if !mine {
		return nil
	}
	defer func() {
		ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), afterwards)
		defer cancel()
		if err := lock.ReleaseTelegramNoticesLock(ctx); err != nil {
			conn.Conn().Close(ctx) // the lock goes with the connection
		}
	}()
	return s.run(ctx)
}

func (s *Service) run(ctx context.Context) error {
	q := store.New(s.Pool)
	if _, err := q.EndTelegramNotices(ctx); err != nil {
		return fmt.Errorf("notices: end the late ones: %w", err)
	}
	if !s.On(ctx) {
		return nil
	}
	kinds := s.Kinds(ctx)
	for _, c := range []struct {
		on      bool
		what    string
		collect func(context.Context) (int64, error)
	}{
		{kinds.NewSignIn, "sign-ins", q.CollectSignInNotices},
		{kinds.Premium, "payments", q.CollectPaymentNotices},
		{kinds.Premium, "ends of Premium", q.CollectPremiumEndNotices},
		{kinds.GarmentAnalysis, "analyses", q.CollectAnalysisNotices},
		{kinds.MorningOutfit, "morning outfits", q.CollectMorningNotices},
	} {
		if !c.on {
			continue
		}
		if _, err := c.collect(ctx); err != nil {
			return fmt.Errorf("notices: collect the %s: %w", c.what, err)
		}
	}
	outlet, err := s.Outlets.Outlet(ctx)
	if err != nil || outlet == nil {
		return err
	}
	due, err := q.DueTelegramNotices(ctx, perRun)
	if err != nil {
		return fmt.Errorf("notices: what is due: %w", err)
	}
	if len(due) > 0 {
		return s.sendAll(ctx, outlet, due)
	}
	return nil
}

// errStop ends a run: nothing more can be sent in it.
var errStop = errors.New("notices: nothing more can be sent now")

// sendAll sends the messages in their order, one a Pace, until RunTime is
// over or Telegram takes no more. One that fails does not stop the others.
func (s *Service) sendAll(ctx context.Context, outlet *telegram.Outlet, due []int64) error {
	picking, stop := context.WithTimeout(ctx, RunTime)
	defer stop()
	pace := time.NewTicker(Pace)
	defer pace.Stop()
	var sent, failed atomic.Int64
	var g errgroup.Group
	g.SetLimit(senders)
	for _, id := range due {
		if picking.Err() != nil || !s.On(picking) {
			break
		}
		g.Go(func() error {
			ok, err := s.send(picking, outlet, id, pace.C)
			switch {
			case errors.Is(err, errStop):
				stop()
			case err != nil && picking.Err() == nil:
				failed.Add(1)
				s.Log.WarnContext(ctx, "telegram: a notification could not be sent", "noticeId", id, "err", err.Error())
			case ok:
				sent.Add(1)
			}
			return nil
		})
	}
	_ = g.Wait() // no sender returns an error
	s.Log.InfoContext(ctx, "telegram: notifications", "due", len(due), "sent", sent.Load(), "failed", failed.Load())
	return nil
}

// send sends one message, unless there is no reason to any more; ok: it
// arrived.
func (s *Service) send(ctx context.Context, outlet *telegram.Outlet, id int64, pace <-chan time.Time) (ok bool, err error) {
	q := store.New(s.Pool)
	n, err := q.TelegramNoticeToSend(ctx, id)
	if errors.Is(err, pgx.ErrNoRows) {
		// Unlinked meanwhile, or the account is deleted.
		return false, q.DropTelegramNotice(ctx, id)
	} else if err != nil {
		return false, fmt.Errorf("read: %w", err)
	}
	text, err := s.text(ctx, n)
	if err != nil {
		return false, err // it waits for the next run, until it is too late
	}
	if text == "" {
		return false, q.DropTelegramNotice(ctx, id)
	}
	select {
	case <-pace:
	case <-ctx.Done():
		return false, ctx.Err()
	}
	to, err := q.ClaimTelegramNotice(ctx, id)
	if errors.Is(err, pgx.ErrNoRows) {
		return false, q.DropTelegramNotice(ctx, id)
	} else if err != nil {
		return false, fmt.Errorf("claim: %w", err)
	}
	// From here on the run's end stops nothing: the message is on its way.
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 2*afterwards)
	defer cancel()
	err = outlet.Send(ctx, to.TelegramId, text)
	finish := func(state string) error {
		return errors.Join(err, q.FinishTelegramNotice(ctx, store.FinishTelegramNoticeParams{ID: id, State: state}))
	}
	again := func(after time.Duration) error {
		return q.ReturnTelegramNotice(ctx, store.ReturnTelegramNoticeParams{ID: id, Seconds: after.Seconds()})
	}
	var later *telegram.LaterError
	switch {
	case err == nil:
		return true, finish("sent")
	case errors.Is(err, telegram.ErrChat):
		// The user blocked the bot, or never started it: nothing is wrong.
		err = q.MarkTelegramBlocked(ctx, store.MarkTelegramBlockedParams{TelegramID: to.TelegramId, NotStarted: errors.Is(err, telegram.ErrNotStarted)})
		return false, finish("dropped")
	case errors.As(err, &later):
		return false, errors.Join(errStop, again(later.After))
	case errors.Is(err, telegram.ErrToken):
		return false, errors.Join(errStop, again(0))
	case errors.Is(err, telegram.ErrNotTaken):
		return false, errors.Join(err, again(time.Minute<<min(to.Tries-1, 4)))
	case errors.Is(err, telegram.ErrRefused):
		return false, finish("dropped")
	}
	return false, finish("unsure")
}

// facts are what a notice keeps: At is the time it is about (UTC).
type facts struct {
	At     string `json:"at"`
	Added  int    `json:"added"`
	Failed int    `json:"failed"`
}

// text is the message in the account's language; "": it is not sent (its
// kind is switched off, the account is held at the consent step, or what it
// would say is no longer so).
func (s *Service) text(ctx context.Context, n store.TelegramNoticeToSendRow) (string, error) {
	kinds := s.Kinds(ctx)
	if on := map[string]bool{
		"linked": true, "unlinked": true, "sign_in": kinds.NewSignIn, "payment": kinds.Premium, "premium_end": kinds.Premium,
		"analysis": kinds.GarmentAnalysis, "morning": kinds.MorningOutfit,
	}[n.Kind]; !on {
		return "", nil
	}
	standing, err := s.Standing(ctx, n.UserId)
	if err != nil {
		return "", err
	}
	if standing.ConsentRequired {
		return "", nil
	}
	var f facts
	if err := json.Unmarshal(n.Data, &f); err != nil {
		return "", fmt.Errorf("the facts of a notice: %w", err)
	}
	var at time.Time
	if n.Kind != "linked" && n.Kind != "unlinked" {
		if at, err = time.Parse("2006-01-02T15:04:05", f.At); err != nil {
			return "", fmt.Errorf("the time of a notice: %w", err)
		}
	}
	lang := i18n.Lang(n.Language)
	switch n.Kind {
	case "linked":
		return textLinked.In(lang), nil
	case "unlinked":
		return textUnlinked.In(lang), nil
	case "sign_in":
		return textSignIn.Format(clock(at)).In(lang), nil
	case "payment":
		return textPayment.Format(date(at)).In(lang), nil
	case "premium_end":
		return s.premiumEnd(ctx, n.UserId, at, lang)
	case "analysis":
		return analysed(f.Added, f.Failed).In(lang), nil
	}
	return s.morning(ctx, n, at, lang)
}

// premiumEnd is said when Premium still ends then and does not renew itself.
func (s *Service) premiumEnd(ctx context.Context, userID string, end time.Time, lang i18n.Lang) (string, error) {
	status, err := s.Premium(ctx, userID)
	if err != nil {
		return "", err
	}
	if !status.Premium || status.AutoRenew || status.EndsAt == nil || !status.EndsAt.Truncate(time.Millisecond).Equal(end.Truncate(time.Millisecond)) {
		return "", nil
	}
	return textPremiumEnd.Format(clock(end)).In(lang), nil
}

// morning is the outfit of the day; nothing when none can be made of the
// wardrobe. Without the weather it goes without it.
func (s *Service) morning(ctx context.Context, n store.TelegramNoticeToSendRow, day time.Time, lang i18n.Lang) (string, error) {
	if n.MorningCity == nil {
		return "", nil // switched off meanwhile
	}
	city, ok := weather.CityByID(*n.MorningCity)
	if !ok {
		return "", fmt.Errorf("the city %q is not known", *n.MorningCity)
	}
	var now *weather.Current
	switch report, err := s.Weather(ctx, weatherSubject, city.Lat, city.Lon); {
	case err == nil:
		now = &report.Current
	case ctx.Err() != nil:
		return "", ctx.Err()
	default:
		s.Log.InfoContext(ctx, "telegram: a morning outfit is made without the weather", "err", err.Error())
	}
	items, err := s.Morning(ctx, n.UserId, day, now)
	if err != nil || len(items) == 0 {
		return "", err
	}
	return morningText(city, now, items, lang), nil
}
