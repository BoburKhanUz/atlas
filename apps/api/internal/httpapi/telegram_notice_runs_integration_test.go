//go:build integration

package httpapi_test

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"testing"
	"time"
)

// logged is how many lines of the log at a level hold text.
func (w *noticeWorld) logged(level, text string) int {
	w.t.Helper()
	n := 0
	for line := range strings.Lines(w.logs()) {
		if strings.Contains(line, `"level":"`+level+`"`) && strings.Contains(line, text) {
			n++
		}
	}
	return n
}

// A run that ends while a message is being claimed loses none: each was sent
// or waits for the next run.
func TestARunThatEndsLosesNoMessage(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	const n = 20
	for i := range n {
		p := w.linked(1200 + i)
		w.at(time.Second)
		w.signsIn(p, fmt.Sprintf("end-%d", i))
		w.at(0)
	}
	w.at(time.Minute)
	// The claim is slow, and the database is past heeding a cancel.
	w.exec(`CREATE FUNCTION slowly() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN
		BEGIN PERFORM pg_sleep(0.3); EXCEPTION WHEN query_canceled THEN NULL; END;
		RETURN NEW; END $$`)
	w.exec(`CREATE TRIGGER slowly BEFORE UPDATE ON "TelegramNotice" FOR EACH ROW WHEN (NEW.state = 'sending') EXECUTE FUNCTION slowly()`)
	ctx, cancel := context.WithTimeout(context.Background(), 700*time.Millisecond)
	defer cancel()
	_ = w.service.Run(ctx)
	time.Sleep(time.Second) // what the database was still at
	sent := query[int](w.api, `SELECT count(*)::int FROM "TelegramNotice" WHERE state = 'sent'`)
	waiting := query[int](w.api, `SELECT count(*)::int FROM "TelegramNotice" WHERE state = 'waiting'`)
	if sent == 0 || waiting == 0 || sent+waiting != n {
		t.Errorf("%d sent, %d wait, of %d", sent, waiting, n)
	}
	w.exec(`DROP TRIGGER slowly ON "TelegramNotice"`)
	w.run()
	for i := range n {
		if got := w.got(1200 + i); len(got) != 1 {
			t.Errorf("%d got %d messages", 1200+i, len(got))
		}
	}
}

// Nothing is found, or made, for who blocked the bot.
func TestABlockedBotCostsNothing(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(-20 * time.Hour)
	p, q := w.linked(1230), w.linked(1231)
	w.exec(`UPDATE "TelegramAccount" SET "morningMinute" = 600`)
	w.dresses(p)
	w.dresses(q)
	w.at(-time.Minute)
	for _, u := range []person{p, q} {
		w.grant(u, "g"+u.id, "click", "production", "active", 48*time.Hour, false, "purchased")
		w.signsIn(u, "s"+u.id)
	}
	block := func(tg int) {
		w.exec(`UPDATE "TelegramAccount" SET "blockedAt" = atlas_now() WHERE "telegramId" = $1`, tg)
	}
	block(1230)
	w.exec(`UPDATE "TelegramBot" SET "webhookWorks" = false`)
	w.at(0)
	w.run()
	if n := query[int](w.api, `SELECT count(*)::int FROM "TelegramNotice" WHERE "userId" = $1`, p.id); n != 0 {
		t.Errorf("%d messages were found for who blocked the bot", n)
	}
	if n := query[int](w.api, `SELECT count(*)::int FROM "TelegramNotice" WHERE "userId" = $1`, q.id); n != 4 {
		t.Errorf("%d messages were found, want 4", n)
	}
	// Blocked between the finding and the sending: no weather is asked for.
	block(1231)
	w.exec(`UPDATE "TelegramBot" SET "webhookWorks" = true`)
	w.want("blocked meanwhile", 1231, 0)
	if w.sky.asked != 0 {
		t.Errorf("the weather was asked %d times", w.sky.asked)
	}
}

// dresses gives the user a wardrobe that makes an outfit.
func (w *noticeWorld) dresses(p person) {
	w.t.Helper()
	for _, g := range closet() {
		w.exec(`INSERT INTO "WardrobeItem" (id, "userId", category, subcategory, colors, style, formality, season, "updatedAt") VALUES ($1 || $2, $2, $3, $4, $5, $6, $7, $8, now())`,
			g.ID, p.id, g.Category, g.Subcategory, g.Colors, g.Style, g.Formality, g.Season)
	}
}

// Why a run stopped, and what was lost, is in the log: once a run, and
// without the token, an address or a Telegram id.
func TestTheLogSaysWhyMessagesDidNotGo(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(0)
	const n = 8
	for i := range n {
		p := w.linked(970001240 + i)
		w.at(time.Second)
		w.signsIn(p, fmt.Sprintf("why-%d", i))
		w.at(0)
	}
	answer := func(a string) {
		w.fake.set(func() {
			delete(w.fake.fail, "sendMessage")
			if a != "" {
				w.fake.fail["sendMessage"] = a
			}
		})
	}
	is := func(what, level, text string, want int) {
		t.Helper()
		if got := w.logged(level, text); got != want {
			t.Errorf("%s: %d lines %q, want %d:\n%s", what, got, text, want, w.logs())
		}
	}
	w.at(time.Minute)
	answer(`{"ok":false,"error_code":429,"description":"Too Many Requests"}`) // nobody says for how long
	w.run()
	is("refused each", "WARN", `"count":8`, 1)
	w.at(3 * time.Minute)
	answer(`{"ok":false,"error_code":429,"description":"Too Many Requests: retry after 90","parameters":{"retry_after":90}}`)
	w.run()
	is("asked to wait", "WARN", `"for":"1m30s"`, 1)

	// A message that could not be put back is tried again before it is given up.
	w.at(6 * time.Minute)
	w.exec(`CREATE SEQUENCE refusals`)
	w.exec(`CREATE FUNCTION refuses() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN IF nextval('refusals') = 1 THEN RAISE 'not now'; END IF; RETURN NEW; END $$`)
	w.exec(`CREATE TRIGGER refuses BEFORE UPDATE ON "TelegramNotice" FOR EACH ROW WHEN (OLD.state = 'sending' AND NEW.state = 'waiting') EXECUTE FUNCTION refuses()`)
	answer(`{"ok":false,"error_code":429,"description":"Too Many Requests"}`)
	w.run()
	if got := query[int](w.api, `SELECT count(*)::int FROM "TelegramNotice" WHERE state = 'waiting'`); got != n {
		t.Errorf("%d of %d wait", got, n)
	}

	w.at(20 * time.Minute)
	answer(`{"ok":false,"error_code":401,"description":"Unauthorized"}`)
	w.run()
	is("the token", "WARN", "the token is not valid", 1)

	// An hour later they are too late.
	w.at(2 * time.Hour)
	w.run()
	is("too late", "WARN", `"dropped":8`, 1)
	w.noSecrets()
	if strings.Contains(w.logs(), "9700012") {
		t.Error("a Telegram id is in the logs")
	}
}

// An outage of the weather costs one question a city and a while, not the
// hour's whole count; the mornings after it have their weather again.
func TestAnOutageOfTheWeatherIsNotAskedForEachMessage(t *testing.T) {
	t.Parallel()
	w := newNoticeWorld(t)
	w.at(-20 * time.Hour)
	const n = 35
	for i := range n {
		w.dresses(w.linked(1300 + i))
	}
	w.dresses(w.linked(1399))
	w.exec(`UPDATE "TelegramAccount" SET "morningMinute" = CASE "telegramId" WHEN 1399 THEN 630 ELSE 600 END`)
	w.sky.fail = errors.New("down")
	w.at(0)
	if got := w.want("in the outage", 1300, 1); strings.Contains(got, "°") {
		t.Errorf("in the outage: %q", got)
	}
	if w.sky.asked != 1 {
		t.Errorf("the weather was asked %d times in one run", w.sky.asked)
	}
	w.sky.fail = nil
	w.at(30 * time.Minute)
	w.clock = w.clock.Add(4 * time.Minute)
	if got := w.want("the minutes after it", 1399, 1); strings.Contains(got, "°") {
		t.Errorf("asked again at once: %q", got)
	}
	w.dresses(w.linked(1400))
	w.exec(`UPDATE "TelegramAccount" SET "morningMinute" = 600 WHERE "telegramId" = 1400`)
	w.clock = w.clock.Add(time.Minute)
	if got := w.want("after it", 1400, 1); !strings.Contains(got, "Samarqand: +4°") {
		t.Errorf("after the outage: %q", got)
	}
}
