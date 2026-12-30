//go:build integration

package httpapi_test

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/dbtest"
	"lookly/internal/legal"
	"lookly/internal/notices"
	"lookly/internal/outfits"
	"lookly/internal/weather"
)

// The bot's notifications (docs/plan/TG-telegram-bot.md, TG3 design), against
// the stand-in for Telegram.

const (
	noticesOffUz = "\n\nBu xabarlarni o‘chirish: Lookly ilovasida Profil → Telegram."
	linkedWord   = "Bu Telegram Lookly hisobiga ulandi."
)

// noticeWorld is a world whose clock the test sets, from ten in the morning
// (Tashkent) of tomorrow.
type noticeWorld struct {
	*tgWorld
	ten     time.Time // UTC
	service *notices.Service
	sky     *sky
	clock   time.Time // the server's own, for the pause after a weather failure
}

// sky is a weather provider that can fail and counts the questions.
type sky struct {
	mu    sync.Mutex
	fail  error
	asked int
}

func (s *sky) Name() string { return "sky" }

func (s *sky) Current(ctx context.Context, cell weather.Cell) (weather.Current, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.asked++
	if s.fail != nil {
		return weather.Current{}, s.fail
	}
	now, err := weather.Mock{}.Current(ctx, cell)
	now.Temperature, now.FeelsLike, now.Condition, now.ConditionLabel = 4, 1, "cloudy", "Bulutli"
	return now, err
}

func newNoticeWorld(t *testing.T) *noticeWorld {
	t.Helper()
	return newNoticeWorldWith(t, apiOptions{})
}

func newNoticeWorldWith(t *testing.T, o apiOptions) *noticeWorld {
	t.Helper()
	w := &noticeWorld{tgWorld: newLinkWorld(t, o), sky: &sky{}, clock: time.Now()}
	w.ten = time.Now().UTC().Truncate(24*time.Hour).AddDate(0, 0, 1).Add(5 * time.Hour)
	w.service = w.notifier()
	return w
}

// notifier is another worker's.
func (w *noticeWorld) notifier() *notices.Service {
	log := slog.New(slog.NewJSONHandler(lockedWriter{w.logMu, w.log}, nil))
	forecasts := weather.New(w.pool, w.sky, w.limiter, log)
	return notices.New(notices.Config{
		Pool: w.pool, Outlets: w.messenger, On: w.policy.TelegramNotificationsOn, Kinds: w.policy.TelegramNotices,
		Standing: legal.NewService(w.pool).Standing, Premium: w.subs.StatusOfUser, Weather: forecasts.Current,
		Morning: outfits.New(w.pool, forecasts, nil, nil, nil, log).Morning, Log: log, Now: func() time.Time { return w.clock },
	})
}

func (w *noticeWorld) at(d time.Duration) { w.t.Helper(); dbtest.SetClock(w.t, w.pool, w.ten.Add(d)) }

func (w *noticeWorld) run() {
	w.t.Helper()
	if err := w.service.Run(context.Background()); err != nil {
		w.t.Fatal(err)
	}
}

// got are the texts a Telegram account has been sent.
func (w *noticeWorld) got(tg int) []string {
	w.t.Helper()
	w.fake.mu.Lock()
	defer w.fake.mu.Unlock()
	out := []string{}
	for _, m := range w.fake.sent {
		if m["chat_id"] == float64(tg) {
			out = append(out, m["text"].(string))
		}
	}
	return out
}

// want runs and checks how many messages the account has got in all; the
// last one.
func (w *noticeWorld) want(what string, tg, n int) string {
	w.t.Helper()
	w.run()
	got := w.got(tg)
	if len(got) != n {
		w.t.Errorf("%s: %d messages, want %d: %q", what, len(got), n, got)
	}
	if len(got) == 0 {
		return ""
	}
	return got[len(got)-1]
}

func (w *noticeWorld) state(user, key string) string {
	w.t.Helper()
	return query[string](w.api, `SELECT coalesce((SELECT state FROM "TelegramNotice" WHERE "userId" = $1 AND key LIKE $2 || '%'), '')`, user, key)
}

// linked is a user with a confirmed adult's standing and a Telegram account
// linked now, every kind chosen.
func (w *noticeWorld) linked(tg int) person {
	w.t.Helper()
	p, _ := w.withEmail()
	w.exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId", "byNumber", "garmentAnalysis", "morningOutfit", "morningMinute", "morningCity")
		VALUES ($1, $2, false, true, true, 720, 'samarkand')`, tg, p.id)
	return p
}

// signsIn begins a session of the user now.
func (w *noticeWorld) signsIn(p person, id string) {
	w.t.Helper()
	w.exec(`INSERT INTO "SessionFamily" (id, "userId", "clientType", "createdAt", "absoluteExpiresAt") VALUES ($1, $2, 'mobile', atlas_now(), atlas_now() + interval '30 days')`, id, p.id)
}

func TestANewSignInIsTold(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	p := w.withPhone(testPhone)
	w.at(0)
	w.proves(p.id)
	w.links(p, 900)
	codes := len(w.got(900))
	// The Telegram account is told that it is linked, once; the session it
	// was linked in, and those before, are not news.
	if got := w.want("linked", 900, codes+1); !strings.HasPrefix(got, linkedWord) {
		t.Errorf("linked: %q", got)
	}
	w.want("again", 900, codes+1)
	w.at(5 * time.Minute)
	w.phoneSignIn(w.sms, testPhone)
	got := w.want("signed in", 900, codes+2)
	if want := "Lookly hisobingizga kirildi: " + w.ten.Format("02.01.2006") + ", 10:05 (Toshkent vaqti).\n\nBu siz bo‘lsangiz, hech narsa qilish shart emas. Bu siz bo‘lmasangiz, Lookly ilovasida profilingizni tekshiring va qo‘llab-quvvatlash xizmatiga yozing: /help" + noticesOffUz; got != want {
		t.Errorf("signed in: %q\nwant %q", got, want)
	}
	w.want("again", 900, codes+2)
	// Signing in through the bot is a sign-in too.
	w.at(10 * time.Minute)
	at, code := w.codeFor(900, "")
	w.is(w.post(tgVerify, at.with(code)), http.StatusOK, "")
	w.want("signed in through the bot", 900, codes+4)
	// A client's name for itself is not repeated, and nothing of the user's.
	for _, text := range w.got(900) {
		if strings.Contains(text, testPhone[4:]) || strings.Contains(text, "@") {
			t.Errorf("a message holds something of the user's: %q", text)
		}
	}
	// Late: more than an hour ago.
	w.signsIn(p, "late")
	w.at(71 * time.Minute)
	w.want("an hour late", 900, codes+4)
}

// Two workers at once, and again: one message each, and no more than the
// pace lets out.
func TestNoMessageComesTwice(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	const n = 12
	for i := range n {
		p := w.linked(1000 + i)
		w.at(time.Second)
		w.signsIn(p, fmt.Sprintf("family-%d", i))
		w.at(0)
	}
	w.at(time.Minute)
	began := time.Now()
	var wg sync.WaitGroup
	for range 4 {
		other := w.notifier()
		wg.Go(func() {
			for range 3 {
				if err := other.Run(context.Background()); err != nil {
					t.Error(err)
				}
			}
		})
	}
	wg.Wait()
	if took := time.Since(began); took < (n-1)*notices.Pace {
		t.Errorf("%d messages in %s", n, took)
	}
	for i := range n {
		if got := w.got(1000 + i); len(got) != 1 {
			t.Errorf("%d got %d messages", 1000+i, len(got))
		}
	}
}

func (w *noticeWorld) grant(p person, id, source, environment, state string, ends time.Duration, renews bool, event string) {
	w.t.Helper()
	external := &id
	plan := "monthly"
	if source == "trial" {
		external, plan = nil, "trial"
	}
	w.exec(`INSERT INTO "Subscription" (id, "userId", source, plan, state, "revokedAt", "startsAt", "endsAt", "autoRenew", "externalId", environment, "createdAt", "updatedAt")
		SELECT $1, $2, $3, $4, $5::text, CASE WHEN $5::text = 'revoked' THEN now END, now - interval '1 day', now + make_interval(secs => $6), $7, $8, $9, now, now
		  FROM (SELECT atlas_now() AT TIME ZONE 'UTC' AS now) n`, id, p.id, source, plan, state, ends.Seconds(), renews, external, environment)
	if event != "" {
		w.exec(`INSERT INTO "SubscriptionEvent" (id, "userId", "subscriptionId", kind, source, at, paid) VALUES ('e-' || $1, $2, $1, $3, $4, atlas_now() AT TIME ZONE 'UTC', $3 IN ('purchased', 'renewed'))`, id, p.id, event, source)
	}
}

func TestAPaymentIsTold(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	month := 30 * 24 * time.Hour
	users := make([]person, 8)
	for i := range users {
		users[i] = w.linked(910 + i)
	}
	w.at(-time.Hour)
	w.grant(users[5], "before", "click", "production", "active", month, false, "purchased") // before the link
	w.at(time.Minute)
	w.grant(users[0], "click", "click", "production", "active", month, false, "purchased")
	w.grant(users[1], "google", "google_play", "production", "active", month, true, "renewed")
	w.grant(users[2], "sandbox", "app_store", "sandbox", "active", month, true, "purchased")
	w.grant(users[3], "refunded", "payme", "production", "revoked", month, false, "purchased")
	w.grant(users[4], "trial", "trial", "production", "active", 7*24*time.Hour, false, "trial_started")
	w.grant(users[6], "off", "google_play", "production", "active", month, true, "renewal_off")
	w.exec(`UPDATE "TelegramAccount" SET premium = false WHERE "telegramId" = 917`)
	w.grant(users[7], "declined", "click", "production", "active", month, false, "purchased")
	before := query[string](w.api, `SELECT string_agg(s::text, '|' ORDER BY id) FROM "Subscription" s`)
	want := "Lookly Premium uchun to‘lov qabul qilindi. Rahmat! Premium " + w.ten.Add(time.Minute).Add(month).Format("02.01.2006") + " gacha amal qiladi." + noticesOffUz
	for range 2 {
		for i := range users {
			n := 0
			if i < 2 {
				n = 1
			}
			if got := w.want(fmt.Sprintf("user %d", i), 910+i, n); n == 1 && got != want {
				t.Errorf("user %d: %q\nwant %q", i, got, want)
			}
		}
	}
	if after := query[string](w.api, `SELECT string_agg(s::text, '|' ORDER BY id) FROM "Subscription" s`); after != before {
		t.Error("the subscriptions changed")
	}
}

func TestTheEndOfPremiumIsToldInTheDay(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	day := 24 * time.Hour
	w.at(-day)
	ends, renews, longer, bought, trial := w.linked(920), w.linked(921), w.linked(922), w.linked(923), w.linked(924)
	w.grant(ends, "ends", "click", "production", "active", 4*day, false, "") // three days from ten
	w.grant(renews, "renews", "google_play", "production", "active", 3*day, true, "")
	w.grant(longer, "longer", "click", "production", "active", 4*day+time.Minute, false, "")
	w.grant(bought, "first", "click", "production", "active", 3*day, false, "")
	w.grant(trial, "trial", "trial", "production", "active", 3*day+12*time.Hour, false, "") // from ten in the evening on
	w.want("four days before", 920, 0)
	w.at(-time.Hour - time.Minute) // 08:59
	w.want("before nine", 924, 0)
	w.at(-time.Hour)
	w.want("at nine", 924, 1)
	w.at(0)
	got := w.want("three days before", 920, 1)
	if want := "Lookly Premium tez orada tugaydi: " + w.ten.Add(3*day).Format("02.01.2006") + ", 10:00 (Toshkent vaqti). U o‘zi uzaytirilmaydi. Davom ettirish uchun ilovada Premium sahifasini oching." + noticesOffUz; got != want {
		t.Errorf("%q\nwant %q", got, want)
	}
	w.want("it renews itself", 921, 0)
	w.want("longer than three days", 922, 0)
	w.want("the first", 923, 1)
	// Paid on: nothing about the old end; near the new one, once more.
	w.grant(bought, "second", "click", "production", "active", 32*day, false, "")
	w.at(day)
	w.want("the next day", 920, 1)
	w.want("paid on", 923, 1)
	w.at(30 * day)
	w.want("the new end", 923, 2)

	// Collected in the evening after nine, or while it could not be sent, and
	// paid meanwhile: what it would say is no longer so.
	w.at(11*time.Hour - time.Millisecond) // 20:59
	late := w.linked(925)
	w.grant(late, "late", "click", "production", "active", 2*day, false, "")
	turned := w.linked(926)
	w.grant(turned, "turned", "google_play", "production", "active", 2*day, false, "")
	w.at(11 * time.Hour)
	w.want("at 21:00", 925, 0)
	if s := w.state(late.id, "premium-end:"); s != "waiting" {
		t.Errorf("in the night it is %q", s)
	}
	w.exec(`UPDATE "Subscription" SET "autoRenew" = true WHERE id = 'turned'`)
	w.grant(late, "late2", "click", "production", "active", 32*day, false, "")
	w.at(23 * time.Hour)
	w.want("paid in the night", 925, 0)
	w.want("renewal turned on in the night", 926, 0)
	if s := w.state(late.id, "premium-end:"); s != "dropped" {
		t.Errorf("paid in the night: %q", s)
	}
}

func (w *noticeWorld) upload(p person, id, state, reason string) {
	w.t.Helper()
	base := "users/" + p.id + "/" + id + "aaaaaaa-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
	w.exec(`INSERT INTO "WardrobeUpload" (id, "userId", state, reason, "storageKey", "displayKey", "thumbnailKey", width, height, "mimeType", bytes, sha256, sample, "hintName")
		VALUES ($1, $2, $3, nullif($4, ''), $5 || '.png', $5 || '_display.webp', $5 || '_thumb.webp', 10, 10, 'image/png', 10, repeat('a', 64), decode(repeat('00', 3072), 'hex'), 'x')`,
		id+p.id, p.id, state, reason, base)
}

// analysed adds a garment as a finished analysis does.
func (w *noticeWorld) analysed(p person, id string) {
	w.t.Helper()
	w.exec(`INSERT INTO "WardrobeItem" (id, "userId", category, "createdAt", "updatedAt", "analyzedAt") VALUES ($1, $2, 'shirt', atlas_now(), atlas_now(), atlas_now())`, id+p.id, p.id)
}

func TestAnalysedPhotosAreToldTogether(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	p, off := w.linked(930), w.linked(931)
	w.exec(`UPDATE "TelegramAccount" SET "garmentAnalysis" = false WHERE "telegramId" = 931`)
	w.at(time.Minute)
	w.analysed(p, "a")
	w.analysed(off, "a")
	w.upload(p, "b", "analysing", "")
	w.at(5 * time.Minute)
	w.want("one is being analysed", 930, 0)
	w.exec(`UPDATE "WardrobeUpload" SET state = 'rejected', reason = 'no_garment', "updatedAt" = atlas_now()`)
	w.analysed(p, "c")
	w.upload(p, "d", "failed", "ai_unavailable")
	// Bought after a purchase check: analysed before it became a garment.
	w.exec(`INSERT INTO "WardrobeItem" (id, "userId", category, "createdAt", "updatedAt", "analyzedAt") VALUES ('bought', $1, 'shirt', atlas_now(), atlas_now(), atlas_now() - interval '1 minute')`, p.id)
	w.at(6*time.Minute - time.Millisecond)
	w.want("less than a minute ago", 930, 0)
	w.at(6 * time.Minute)
	got := w.want("done", 930, 1)
	if want := "Kiyim rasmlari tahlil qilindi. Garderobga 2 ta kiyim qo‘shildi. 2 ta rasm qo‘shilmadi: sababini ilovada ko‘ring." + noticesOffUz; got != want {
		t.Errorf("%q\nwant %q", got, want)
	}
	w.want("again", 930, 1)
	w.want("the user did not choose it", 931, 0)
	// The next ones are counted from there.
	w.at(20 * time.Minute)
	w.analysed(p, "e")
	w.at(21 * time.Minute)
	if got := w.want("one more", 930, 2); !strings.HasPrefix(got, "Kiyim rasmlari tahlil qilindi. Garderobga 1 ta kiyim qo‘shildi."+noticesOffUz) {
		t.Errorf("one more: %q", got)
	}
}

func TestTheMorningOutfit(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(-20 * time.Hour)
	rich, poor, planned := w.linked(940), w.linked(941), w.linked(942)
	w.exec(`UPDATE "TelegramAccount" SET "morningMinute" = 480`)
	for _, p := range []person{rich, planned} {
		for _, g := range closet() {
			w.exec(`INSERT INTO "WardrobeItem" (id, "userId", category, subcategory, colors, style, formality, season, "updatedAt") VALUES ($1 || $2, $2, $3, $4, $5, $6, $7, $8, now())`,
				g.ID, p.id, g.Category, g.Subcategory, g.Colors, g.Style, g.Formality, g.Season)
		}
	}
	w.exec(`INSERT INTO "WardrobeItem" (id, "userId", category, subcategory, colors, "updatedAt") VALUES ('only', $1, 'shirt', 'tshirt', '["white"]', now())`, poor.id)
	w.exec(`INSERT INTO "Outfit" (id, "userId", name, "isSaved", "savedAt", "updatedAt") VALUES ('plan', $1, 'Reja', true, now(), now())`, planned.id)
	w.exec(`INSERT INTO "OutfitItem" (id, "outfitId", "wardrobeItemId", role) VALUES ('p1', 'plan', 'c-boots' || $1, 'shoes')`, planned.id)
	w.exec(`INSERT INTO "OutfitDay" ("userId", day, "outfitId", worn) VALUES ($1, $2, 'plan', false)`, planned.id, w.ten.Format(time.DateOnly))
	quiet := func() string {
		t.Helper()
		return query[string](w.api, `SELECT concat_ws(' ', (SELECT count(*) FROM "Outfit"), (SELECT count(*) FROM "OutfitGeneration"), (SELECT count(*) FROM "AiCall"),
			(SELECT count(*) FROM "RateLimitBucket" WHERE key LIKE '%outfits-generate%'))`)
	}
	before := quiet()

	w.at(-2*time.Hour - time.Millisecond) // 07:59
	w.want("before its time", 940, 0)
	w.at(-2 * time.Hour)
	got := w.want("eight o'clock", 940, 1)
	lines := strings.Split(got, "\n")
	if lines[0] != "Xayrli tong! Bugungi obraz:" || strings.Count(got, "\n• ") < 3 || !strings.Contains(got, "\n\nSamarqand: +4°, bulutli\n\n") || !strings.HasSuffix(got, noticesOffUz) {
		t.Errorf("the outfit: %q", got)
	}
	w.want("too few garments", 941, 0)
	if s := w.state(poor.id, "morning:"); s != "dropped" {
		t.Errorf("too few garments: %q", s)
	}
	if got := w.want("planned", 942, 1); !strings.HasPrefix(got, "Xayrli tong! Bugungi obraz:\n• jigarrang ") || strings.Count(got, "\n• ") != 1 {
		t.Errorf("the planned outfit: %q", got)
	}
	if w.sky.asked != 1 {
		t.Errorf("the weather of one city was asked %d times", w.sky.asked)
	}
	// Once a day, whatever time is chosen meanwhile; and no unit, record or
	// outfit of the user's.
	w.exec(`UPDATE "TelegramAccount" SET "morningMinute" = 510`)
	w.at(-time.Hour)
	w.want("another time the same day", 940, 1)
	if after := quiet(); after != before {
		t.Errorf("something of the user's changed: %s, was %s", after, before)
	}
	// The next day, without the weather.
	w.sky.fail = errors.New("down")
	w.at(24*time.Hour - 90*time.Minute)
	if got := w.want("the next day", 940, 2); strings.Contains(got, "°") || strings.Count(got, "\n• ") < 3 {
		t.Errorf("without the weather: %q", got)
	}
	// Hours late, as after an outage: dropped, never sent.
	w.at(48 * time.Hour)
	w.want("ninety minutes late", 940, 2)
}

// What stops the messages, each between the collecting and the sending.
func TestWhatStopsTheMessages(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	stops := []struct {
		name string
		do   func(p person, tg int)
	}{
		{"nothing", func(person, int) {}},
		{"unlinked", func(p person, _ int) { w.exec(`DELETE FROM "TelegramAccount" WHERE "userId" = $1`, p.id) }},
		{"linked anew", func(p person, _ int) {
			w.exec(`UPDATE "TelegramAccount" SET "linkedAt" = atlas_now() + interval '1 second' WHERE "userId" = $1`, p.id)
		}},
		{"the user blocked the bot", func(_ person, tg int) {
			w.exec(`UPDATE "TelegramAccount" SET "blockedAt" = atlas_now() WHERE "telegramId" = $1`, tg)
		}},
		{"the account is blocked", func(p person, _ int) {
			w.exec(`UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'spam' WHERE id = $1`, p.id)
		}},
		{"no adult's birth date", func(p person, _ int) { w.exec(`UPDATE "User" SET "birthDate" = NULL WHERE id = $1`, p.id) }},
		{"too young", func(p person, _ int) {
			w.exec(`UPDATE "User" SET "birthDate" = (now() - interval '17 years')::date WHERE id = $1`, p.id)
		}},
		{"switched off by the user", func(p person, _ int) {
			w.exec(`UPDATE "TelegramAccount" SET "newSignIn" = false WHERE "userId" = $1`, p.id)
		}},
		{"the account is deleted", func(p person, _ int) { w.exec(`DELETE FROM "User" WHERE id = $1`, p.id) }},
	}
	people := make([]person, len(stops))
	for i := range stops {
		people[i] = w.linked(950 + i)
	}
	w.at(time.Minute)
	for i, p := range people {
		w.signsIn(p, fmt.Sprintf("f%d", i))
	}
	// Collected while the bot does not work, so nothing is sent yet.
	w.exec(`UPDATE "TelegramBot" SET "webhookWorks" = false`)
	w.run()
	if n := query[int](w.api, `SELECT count(*)::int FROM "TelegramNotice" WHERE state = 'waiting'`); n != len(stops) || len(w.fake.sent) != 0 {
		t.Fatalf("%d wait, %d sent", n, len(w.fake.sent))
	}
	for i, s := range stops {
		s.do(people[i], 950+i)
	}
	w.exec(`UPDATE "TelegramBot" SET "webhookWorks" = true`)
	w.run()
	for i, s := range stops {
		want := 0
		if s.name == "nothing" {
			want = 1
		}
		if got := w.got(950 + i); len(got) != want {
			t.Errorf("%s: %d messages", s.name, len(got))
		}
		if state := w.state(people[i].id, "sign-in:"); i > 0 && s.name != "the account is deleted" && state != "dropped" {
			t.Errorf("%s: %q", s.name, state)
		}
	}

	// Unblocking brings nothing old.
	w.exec(`UPDATE "TelegramAccount" SET "blockedAt" = NULL`)
	w.want("unblocked", 953, 0)

	// The owner's switches: a kind's own, and the main one.
	p := people[0]
	w.at(2 * time.Minute)
	w.signsIn(p, "g1")
	set := func(on, signIn bool) {
		t.Helper()
		w.is(w.bot(http.MethodPut, "/notifications", map[string]any{"enabled": on, "kinds": map[string]any{
			"newSignIn": signIn, "premium": true, "morningOutfit": true, "garmentAnalysis": true}}), http.StatusOK, "")
	}
	set(true, false)
	w.want("the kind is off", 950, 1)
	set(false, true)
	w.want("all is off", 950, 1)
	set(true, true)
	w.want("on again", 950, 2)
}

// The number that changes takes the link away, and the messages with it: the
// Telegram account only hears that it is linked no more.
func TestAChangedNumberStopsTheMessages(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	p := w.withPhone(testPhone)
	w.links(p, 960)
	before := len(w.got(960))
	const third = "+998901112233"
	w.is(w.as(p, http.MethodPost, linkCodePath, map[string]any{"phone": third}), http.StatusOK, "")
	w.is(w.as(p, http.MethodPost, linkVerifyPath, map[string]any{"phone": third, "code": w.sms.lastCode(t, third)}), http.StatusOK, "")
	if got := w.want("the number changed", 960, before+1); got != unlinkedUz {
		t.Errorf("the number changed: %q", got)
	}
}

func TestHowTelegramAnswersANotification(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	n := 0
	// told is a new sign-in to tell, with Telegram answering answer.
	told := func(answer string, lose bool) (person, int) {
		t.Helper()
		n++
		tg := 970000000 + n
		w.exec(`UPDATE "TelegramAccount" SET "blockedAt" = atlas_now()`) // the earlier ones stay out of it
		p := w.linked(tg)
		w.at(time.Duration(n) * time.Minute)
		w.signsIn(p, fmt.Sprintf("t%d", n))
		w.fake.set(func() {
			delete(w.fake.fail, "sendMessage")
			w.fake.lose = ""
			if answer != "" {
				w.fake.fail["sendMessage"] = answer
			}
			if lose {
				w.fake.lose = "sendMessage"
			}
		})
		w.run()
		return p, tg
	}
	heal := func() { w.fake.set(func() { delete(w.fake.fail, "sendMessage"); w.fake.lose = "" }) }

	p, tg := told(`{"ok":false,"error_code":403,"description":"Forbidden: bot was blocked by the user"}`, false)
	if w.state(p.id, "sign-in:") != "dropped" || w.profileOf(p).body["blocked"] != true {
		t.Error("a blocked chat is not marked")
	}
	heal()
	w.want("a blocked chat", tg, 0)

	// The answer was lost, or Telegram failed: it may have arrived.
	for _, c := range []struct {
		answer string
		lose   bool
		arrive int
	}{{"", true, 1}, {`{"ok":false,"error_code":500,"description":"Internal"}`, false, 0}} {
		p, tg = told(c.answer, c.lose)
		if s := w.state(p.id, "sign-in:"); s != "unsure" {
			t.Errorf("a lost answer: %q", s)
		}
		heal()
		w.want("a lost answer", tg, c.arrive)
	}
	// Refused for what it is: never again.
	p, tg = told(`{"ok":false,"error_code":400,"description":"Bad Request: message is too long"}`, false)
	heal()
	if w.want("refused", tg, 0); w.state(p.id, "sign-in:") != "dropped" {
		t.Error("a refused message waits")
	}
	// Too many, without a time: it waits a minute, then goes.
	p, tg = told(`{"ok":false,"error_code":429,"description":"Too Many Requests"}`, false)
	heal()
	w.want("a minute is not over", tg, 0)
	w.at(time.Duration(n+1) * time.Minute)
	w.want("a minute later", tg, 1)
	n++

	// Too many: nothing at all goes before the time Telegram gave.
	p, tg = told(`{"ok":false,"error_code":429,"description":"Too Many Requests: retry after 90","parameters":{"retry_after":90}}`, false)
	heal()
	q := w.linked(990)
	from := time.Duration(n) * time.Minute
	w.at(from + 89*time.Second)
	w.signsIn(q, "q")
	calls := len(w.fake.called())
	w.want("asked to wait", tg, 0)
	if len(w.fake.called()) != calls {
		t.Error("Telegram was called before its time")
	}
	w.at(from + 90*time.Second)
	w.want("the wait is over", tg, 1)
	if len(w.got(990)) != 1 || w.state(p.id, "sign-in:") != "sent" {
		t.Error("the others did not go on")
	}
	n += 2

	// A worker that died in the middle: it may have arrived.
	p, tg = told(`{"ok":false,"error_code":429,"description":"Too Many Requests"}`, false)
	heal()
	w.exec(`UPDATE "TelegramNotice" SET state = 'sending', "dueAt" = atlas_now() WHERE "userId" = $1`, p.id)
	w.at(time.Duration(n)*time.Minute + 119*time.Second)
	w.want("it may be on its way", tg, 0)
	if s := w.state(p.id, "sign-in:"); s != "sending" {
		t.Errorf("it is %q", s)
	}
	w.at(time.Duration(n)*time.Minute + 2*time.Minute)
	w.want("its worker is gone", tg, 0)
	if s := w.state(p.id, "sign-in:"); s != "unsure" {
		t.Errorf("its worker is gone: %q", s)
	}
	n += 3

	// The token is revoked: the run ends, what waits goes with the new one.
	w.fake.set(func() { delete(w.fake.bots, botToken) })
	p, tg = told("", false)
	if s := w.state(p.id, "sign-in:"); s != "waiting" {
		t.Errorf("without a token: %q", s)
	}
	if got := section(t, w.appAsks("android", "1.2.0", "/api/v1/app/version"), "features"); !strings.Contains(got, `"telegramNotifications":false`) {
		t.Errorf("offered with a dead token: %s", got)
	}
	w.is(w.connect("Lookly_Test_bot", botNewToken, w.code2()), http.StatusOK, "")
	w.want("a new token", tg, 1)
	w.noSecrets()
	if strings.Contains(w.logs(), "97000000") {
		t.Error("a Telegram id is in the logs")
	}
}

// Another bot is connected: who blocked the one before did not block it, and
// who never started it is not counted as one who blocked it.
func TestAnotherBotWasNotBlocked(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	p := w.linked(992)
	w.exec(`UPDATE "TelegramAccount" SET "blockedAt" = atlas_now()`)
	is := func(what string, blocked bool, counted int) {
		t.Helper()
		if got := w.profileOf(p).body["blocked"]; got != blocked {
			t.Errorf("%s: the app is told blocked %v", what, got)
		}
		if got := section(t, w.bot(http.MethodGet, "", nil), "notifications"); !strings.Contains(got, fmt.Sprintf(`"blockedAccounts":%d,`, counted)) {
			t.Errorf("%s: the panel: %s", what, got)
		}
	}
	is("the first bot", true, 1)
	w.is(w.connect("Lookly_Test_bot", botNewToken, w.code2()), http.StatusOK, "")
	is("a new token of the same bot", true, 1)
	w.is(w.connect("Other_Test_bot", otherBotToken, w.code2()), http.StatusOK, "")
	is("another bot", false, 0)
	w.at(time.Minute)
	w.signsIn(p, "f")
	w.fake.set(func() {
		w.fake.fail["sendMessage"] = `{"ok":false,"error_code":403,"description":"Forbidden: bot can't initiate conversation with a user"}`
	})
	w.want("never started", 992, 0)
	// No message comes, and Start ends it, as the app says for blocked.
	is("never started", true, 0)
}

// Told to wait, the run ends: the many that are due do not all ask.
func TestTooManyRequestsEndTheRun(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	const n = 30
	for i := range n {
		p := w.linked(1100 + i)
		w.at(time.Second)
		w.signsIn(p, fmt.Sprintf("many-%d", i))
		w.at(0)
	}
	w.at(time.Minute)
	w.fake.set(func() {
		w.fake.fail["sendMessage"] = `{"ok":false,"error_code":429,"description":"Too Many Requests: retry after 30","parameters":{"retry_after":30}}`
	})
	before := len(w.fake.called())
	w.run()
	if asked := len(w.fake.called()) - before; asked == 0 || asked > 6 {
		t.Errorf("Telegram was asked %d times", asked)
	}
	if waiting := query[int](w.api, `SELECT count(*)::int FROM "TelegramNotice" WHERE state = 'waiting'`); waiting != n {
		t.Errorf("%d of %d wait", waiting, n)
	}
}

// Without a bot nothing happens, and nothing breaks.
func TestWithoutABotNothingIsSent(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	p := w.linked(995)
	w.at(time.Second)
	w.signsIn(p, "f")
	w.is(w.bot(http.MethodPost, "/disconnect", map[string]any{"code": w.code2()}), http.StatusOK, "")
	w.run()
	if len(w.got(995)) != 0 {
		t.Error("sent without a bot")
	}
}

func TestTheMessagesAreInTheAccountsLanguage(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	en, ru := w.linked(996), w.linked(997)
	w.exec(`UPDATE "UserPreferences" SET language = CASE "userId" WHEN $1 THEN 'en' ELSE 'ru' END WHERE "userId" IN ($1, $2)`, en.id, ru.id)
	w.at(time.Minute)
	for _, p := range []person{en, ru} {
		w.signsIn(p, "f"+p.id)
		w.analysed(p, "a")
	}
	w.at(2 * time.Minute)
	w.run()
	for tg, want := range map[int][]string{
		996: {"Someone signed in to your Lookly account: ", "Your clothes’ photos have been analysed. 1 item was added to your wardrobe.\n\nTo turn these messages off: Profile → Telegram in the Lookly app."},
		997: {"В ваш аккаунт Lookly вошли: ", "Фото одежды проанализированы. В гардероб добавлена 1 вещь.\n\nОтключить эти сообщения: Профиль → Telegram в приложении Lookly."},
	} {
		got := w.got(tg)
		slices.Sort(got)
		slices.Sort(want)
		if len(got) != 2 || !strings.HasPrefix(got[0], want[0]) || !strings.HasPrefix(got[1], want[1]) {
			t.Errorf("%d got %q", tg, got)
		}
	}
}
