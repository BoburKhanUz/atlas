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
	"slices"
	"sync"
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
	// weatherSubject and a city's id are whose count the weather questions of
	// the morning outfits are taken from: no user's own, and no other city's.
	weatherSubject = "telegram-morning:"
	// weatherPause is how long a city's weather is not asked for after a
	// failure. An outage then costs a city at most 12 of its 30 questions an
	// hour, and all 13 cities about half of the 300 everyone shares.
	weatherPause = 5 * time.Minute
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
	// Now is the clock of the pause after a failure of the weather; nil: the
	// system's.
	Now func() time.Time
}

// Service sends the messages (the worker's side).
type Service struct {
	Config
	skies map[string]*sky // by the city's id
}

// sky is a city's weather: whether it is asked for.
type sky struct {
	mu    sync.Mutex
	until time.Time // not before then, after a failure
}

// New is a Service.
func New(c Config) *Service {
	if c.Now == nil {
		c.Now = time.Now
	}
	s := &Service{Config: c, skies: map[string]*sky{}}
	for _, city := range weather.Cities {
		s.skies[city.ID] = &sky{}
	}
	return s
}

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
	ended, err := q.EndTelegramNotices(ctx)
	if err != nil {
		return fmt.Errorf("notices: end the late ones: %w", err)
	}
	if ended.Dropped+ended.Unsure > 0 {
		// Many: more were due than a run lets out (about 1,100 a minute), or
		// Telegram took none for a while.
		s.Log.WarnContext(ctx, "telegram: notifications came too late, or their answer never came", "dropped", ended.Dropped, "unsure", ended.Unsure)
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
var errStop = errors.New("nothing more can be sent now")

// errStuck: a message Telegram did not take could not be put back, so it is
// not tried again.
var errStuck = errors.New("a message that was not taken could not be put back")

// outcome counts how a run's messages went, so that the log has a line for
// each kind of failure and not for each message.
type outcome struct {
	mu      sync.Mutex
	sent    int
	stopped error
	failed  map[string]*failure
}

type failure struct {
	count int
	first int64 // a notice's id
}

func (o *outcome) add(id int64, ok bool, err error) {
	o.mu.Lock()
	defer o.mu.Unlock()
	if ok {
		o.sent++
	}
	if errors.Is(err, errStop) && o.stopped == nil {
		o.stopped = err
	}
	if err == nil || (errors.Is(err, errStop) && !errors.Is(err, errStuck)) {
		return
	}
	f := o.failed[err.Error()]
	if f == nil {
		f = &failure{first: id}
		o.failed[err.Error()] = f
	}
	f.count++
}

func (o *outcome) log(ctx context.Context, log *slog.Logger, due int) {
	failed := 0
	for text, f := range o.failed {
		failed += f.count
		log.WarnContext(ctx, "telegram: notifications could not be sent", "count", f.count, "noticeId", f.first, "err", text)
	}
	if o.stopped != nil {
		attrs := []any{"err", o.stopped.Error()}
		if later := (*telegram.LaterError)(nil); errors.As(o.stopped, &later) {
			attrs = append(attrs, "for", later.After.String())
		}
		log.WarnContext(ctx, "telegram: the notifications stopped", attrs...)
	}
	log.InfoContext(ctx, "telegram: notifications", "due", due, "sent", o.sent, "failed", failed)
}

// sendAll sends the messages in their order, one a Pace, until RunTime is
// over or Telegram takes no more. One that fails does not stop the others.
func (s *Service) sendAll(ctx context.Context, outlet *telegram.Outlet, due []int64) error {
	picking, stop := context.WithTimeout(ctx, RunTime)
	defer stop()
	pace := time.NewTicker(Pace)
	defer pace.Stop()
	result := outcome{failed: map[string]*failure{}}
	var g errgroup.Group
	g.SetLimit(senders)
	for _, id := range due {
		if picking.Err() != nil || !s.On(picking) {
			break
		}
		g.Go(func() error {
			ok, err := s.send(picking, outlet, id, pace.C)
			if errors.Is(err, errStop) {
				stop()
			}
			result.add(id, ok, err)
			return nil
		})
	}
	_ = g.Wait() // no sender returns an error
	result.log(ctx, s.Log, len(due))
	return nil
}

// send sends one message, unless there is no reason to any more or the run
// ends before it is claimed; ok: it arrived.
func (s *Service) send(ctx context.Context, outlet *telegram.Outlet, id int64, pace <-chan time.Time) (ok bool, err error) {
	text, err := s.prepare(ctx, id)
	if ctx.Err() != nil {
		return false, nil // the run is over: it waits for the next one
	}
	if err != nil {
		return false, err // so it does, until it is too late
	}
	q := store.New(s.Pool)
	if text == "" {
		if err := q.DropTelegramNotice(ctx, id); ctx.Err() == nil {
			return false, err
		}
		return false, nil
	}
	select {
	case <-pace:
	case <-ctx.Done():
	}
	if ctx.Err() != nil {
		return false, nil
	}
	// From here on the run's end stops nothing: a claim that was cut off could
	// have been made, and then nobody would send the message.
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 2*afterwards)
	defer cancel()
	to, err := q.ClaimTelegramNotice(ctx, id)
	if errors.Is(err, pgx.ErrNoRows) {
		return false, q.DropTelegramNotice(ctx, id)
	} else if err != nil {
		return false, fmt.Errorf("claim: %w", err)
	}
	err = outlet.Send(ctx, to.TelegramId, text)
	finish := func(state string) error {
		return errors.Join(err, q.FinishTelegramNotice(ctx, store.FinishTelegramNoticeParams{ID: id, State: state}))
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
		return false, errors.Join(errStop, err, putBack(ctx, q, id, later.After))
	case errors.Is(err, telegram.ErrToken):
		return false, errors.Join(errStop, err, putBack(ctx, q, id, 0))
	case errors.Is(err, telegram.ErrNotTaken):
		return false, errors.Join(err, putBack(ctx, q, id, time.Minute<<min(to.Tries-1, 4)))
	case errors.Is(err, telegram.ErrRefused):
		return false, finish("dropped")
	}
	return false, finish("unsure")
}

// prepare is the text of a notice; "": it is not sent.
func (s *Service) prepare(ctx context.Context, id int64) (string, error) {
	n, err := store.New(s.Pool).TelegramNoticeToSend(ctx, id)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", nil // unlinked or blocked meanwhile, or the account is deleted
	} else if err != nil {
		return "", fmt.Errorf("read: %w", err)
	}
	return s.text(ctx, n)
}

// putBack has a message that Telegram did not take wait again. Tried more
// than once: a message left as it is would count as maybe sent, and be lost.
func putBack(ctx context.Context, q *store.Queries, id int64, after time.Duration) error {
	var err error
	for try := range 3 {
		if try > 0 {
			select {
			case <-time.After(time.Duration(try) * 500 * time.Millisecond):
			case <-ctx.Done():
				return errors.Join(errStuck, err)
			}
		}
		if err = q.ReturnTelegramNotice(ctx, store.ReturnTelegramNoticeParams{ID: id, Seconds: after.Seconds()}); err == nil {
			return nil
		}
	}
	return errors.Join(errStuck, err)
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
		"linked": true, "unlinked": true, "email_added": true, "email_changed": true, "sign_in": kinds.NewSignIn, "payment": kinds.Premium, "premium_end": kinds.Premium,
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
	if !slices.Contains([]string{"linked", "unlinked", "email_added", "email_changed"}, n.Kind) {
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
	case "email_added":
		return textEmailAdded.In(lang), nil
	case "email_changed":
		return textEmailChanged.In(lang), nil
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

// weatherOf is the weather in a city now; nil when it is not known.
func (s *Service) weatherOf(ctx context.Context, city weather.City) *weather.Current {
	sky := s.skies[city.ID]
	sky.mu.Lock()
	defer sky.mu.Unlock()
	if s.Now().Before(sky.until) {
		return nil
	}
	report, err := s.Weather(ctx, weatherSubject+city.ID, city.Lat, city.Lon)
	if err == nil {
		return &report.Current
	}
	if ctx.Err() == nil {
		sky.until = s.Now().Add(weatherPause)
		s.Log.WarnContext(ctx, "telegram: the morning outfits go without the weather for a while", "city", city.ID, "for", weatherPause.String(), "err", err.Error())
	}
	return nil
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
	now := s.weatherOf(ctx, city)
	if ctx.Err() != nil {
		return "", ctx.Err()
	}
	items, err := s.Morning(ctx, n.UserId, day, now)
	if err != nil || len(items) == 0 {
		return "", err
	}
	return morningText(city, now, items, lang), nil
}
