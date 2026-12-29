//go:build integration

package legal_test

import (
	"context"
	"errors"
	"slices"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/dbtest"
	"lookly/internal/legal"
	"lookly/internal/store"
)

func day(y int, m time.Month, d int) *time.Time {
	t := time.Date(y, m, d, 0, 0, 0, 0, time.UTC)
	return &t
}

// inForceKinds are the kinds the service says are in force.
func inForceKinds(consents []legal.Consent) []legal.Kind {
	out := []legal.Kind{}
	for _, c := range consents {
		if c.Granted {
			out = append(out, c.Kind)
		}
	}
	return out
}

func allowed(t *testing.T, s *legal.Service, user string) bool {
	t.Helper()
	ok, err := s.AIAllowed(context.Background(), user)
	if err != nil {
		t.Fatal(err)
	}
	return ok
}

func accept(t *testing.T, pool *pgxpool.Pool, user string) {
	t.Helper()
	if err := legal.NewService(pool).Accept(context.Background(), within(pool), user, legal.Acceptance{Version: legal.Version, Box: legal.Box{AgeConfirmed: true}}); err != nil {
		t.Fatal(err)
	}
}

// Each consent is given and withdrawn on its own; accepting the texts gives
// neither; the AI needs both.
func TestEachConsentStandsAlone(t *testing.T) {
	t.Parallel()
	pool := database(t)
	addUser(t, pool, "u1")
	addUser(t, pool, "u2")
	s := legal.NewService(pool)
	ctx := context.Background()
	android := legal.Channel{Via: legal.ViaAndroid, AppVersion: "1.4.0"}
	web := legal.Channel{Via: legal.ViaWeb}

	// Not before the consent step.
	if _, err := s.Grant(ctx, within(pool), "u1", legal.AIProcessing, android); !errors.Is(err, legal.ErrStepDue) {
		t.Fatalf("before the consent step: %v, want ErrStepDue", err)
	}
	accept(t, pool, "u1")
	accept(t, pool, "u2")
	list, err := s.Consents(ctx, "u1")
	if err != nil || len(list) != len(legal.Kinds) || len(inForceKinds(list)) != 0 || list[0].Version != nil || list[0].GrantedAt != nil {
		t.Fatalf("after accepting the texts: %+v, %v; want none given", list, err)
	}

	for _, kind := range legal.Kinds {
		if allowed(t, s, "u1") {
			t.Errorf("the AI is allowed before %s is given", kind)
		}
		if list, err = s.Grant(ctx, within(pool), "u1", kind, android); err != nil {
			t.Fatal(err)
		}
	}
	if !slices.Equal(inForceKinds(list), legal.Kinds) || !allowed(t, s, "u1") {
		t.Errorf("both given: %+v, allowed %v", list, allowed(t, s, "u1"))
	}
	if allowed(t, s, "u2") {
		t.Error("another user's consents opened the AI for u2")
	}

	// Either one withdrawn stops the AI and leaves the other.
	for _, kind := range legal.Kinds {
		if list, err = s.Withdraw(ctx, within(pool), "u1", kind, web); err != nil {
			t.Fatal(err)
		}
		if got := inForceKinds(list); len(got) != len(legal.Kinds)-1 || slices.Contains(got, kind) || allowed(t, s, "u1") {
			t.Errorf("%s withdrawn: in force %v, allowed %v", kind, got, allowed(t, s, "u1"))
		}
		if _, err = s.Grant(ctx, within(pool), "u1", kind, android); err != nil {
			t.Fatal(err)
		}
	}
	// The history: two given and withdrawn, two open, each with its channels.
	if n := count(t, pool, `SELECT count(*) FROM "UserConsent" WHERE "userId" = 'u1' AND "version" = $1 AND "grantedVia" = 'android' AND "grantedAppVersion" = '1.4.0'
		AND "withdrawnAt" >= "grantedAt" AND "withdrawnVia" = 'web' AND "withdrawnAppVersion" IS NULL`, legal.Version); n != 2 {
		t.Errorf("%d withdrawn records, want 2", n)
	}
	if n := count(t, pool, `SELECT count(*) FROM "UserConsent" WHERE "withdrawnAt" IS NULL AND "replacedAt" IS NULL`); n != 2 {
		t.Errorf("%d open records, want 2", n)
	}
}

func TestARepeatedConsentChangeRecordsNothing(t *testing.T) {
	t.Parallel()
	pool := database(t)
	addUser(t, pool, "u1")
	s := legal.NewService(pool)
	accept(t, pool, "u1")
	ctx := context.Background()
	via := legal.Channel{Via: legal.ViaIOS}
	// Withdrawing what was never given is no error and leaves no record.
	if _, err := s.Withdraw(ctx, within(pool), "u1", legal.CrossBorder, via); err != nil {
		t.Fatal(err)
	}
	// Eight at once give one consent.
	var wg sync.WaitGroup
	for range 8 {
		wg.Go(func() {
			if _, err := s.Grant(ctx, within(pool), "u1", legal.AIProcessing, via); err != nil {
				t.Error(err)
			}
		})
	}
	wg.Wait()
	if n := count(t, pool, `SELECT count(*) FROM "UserConsent"`); n != 1 {
		t.Errorf("%d records, want 1", n)
	}
	for range 2 {
		if _, err := s.Withdraw(ctx, within(pool), "u1", legal.AIProcessing, via); err != nil {
			t.Fatal(err)
		}
	}
	if n := count(t, pool, `SELECT count(*) FROM "UserConsent" WHERE "withdrawnAt" IS NOT NULL`); n != 1 {
		t.Errorf("%d withdrawn records, want 1", n)
	}
	for _, do := range []func() ([]legal.Consent, error){
		func() ([]legal.Consent, error) { return s.Grant(ctx, within(pool), "nobody", legal.AIProcessing, via) },
		func() ([]legal.Consent, error) {
			return s.Withdraw(ctx, within(pool), "nobody", legal.AIProcessing, via)
		},
	} {
		if _, err := do(); !errors.Is(err, legal.ErrNoUser) {
			t.Errorf("an account that is gone: %v, want ErrNoUser", err)
		}
	}
}

// A consent given to texts that no longer count is not in force; given
// again, it is a new record, and the old one is replaced, not withdrawn.
func TestAConsentToOutdatedTexts(t *testing.T) {
	t.Parallel()
	pool := database(t)
	addUser(t, pool, "u1")
	s := legal.NewService(pool)
	accept(t, pool, "u1")
	for i, kind := range legal.Kinds {
		exec(t, pool, `INSERT INTO "UserConsent" ("id","userId","kind","version","grantedAt","grantedVia") VALUES ($1, 'u1', $2, '2020-01-01.1', now() - interval '1 year', 'web')`, string(rune('a'+i)), string(kind))
	}
	ctx := context.Background()
	list, err := s.Consents(ctx, "u1")
	if err != nil || len(inForceKinds(list)) != 0 || list[0].Version == nil || *list[0].Version != "2020-01-01.1" || list[0].WithdrawnAt != nil || allowed(t, s, "u1") {
		t.Fatalf("outdated consents: %+v, %v, allowed %v", list, err, allowed(t, s, "u1"))
	}
	if _, err := s.Grant(ctx, within(pool), "u1", legal.AIProcessing, legal.Channel{Via: legal.ViaWeb}); err != nil {
		t.Fatal(err)
	}
	if n := count(t, pool, `SELECT count(*) FROM "UserConsent" WHERE "id" = 'a' AND "replacedAt" IS NOT NULL AND "withdrawnAt" IS NULL`); n != 1 {
		t.Error("the outdated consent was not replaced")
	}
	if list, _ = s.Consents(ctx, "u1"); !slices.Equal(inForceKinds(list), []legal.Kind{legal.AIProcessing}) || *list[0].Version != legal.Version {
		t.Errorf("given again: %+v", list)
	}
}

// Nothing of a user's goes to the AI service unless the account is an
// adult's and not blocked, whatever its consents say.
func TestTheAIIsForAdultsThatAreNotBlocked(t *testing.T) {
	t.Parallel()
	pool := database(t)
	addUser(t, pool, "u1")
	s := legal.NewService(pool)
	s.SetClock(func() time.Time { return time.Date(2026, 12, 28, 12, 0, 0, 0, time.UTC) })
	accept(t, pool, "u1")
	for _, kind := range legal.Kinds {
		if _, err := s.Grant(context.Background(), within(pool), "u1", kind, legal.Channel{Via: legal.ViaWeb}); err != nil {
			t.Fatal(err)
		}
	}
	for _, c := range []struct {
		name, change string
		want         bool
	}{
		{"an adult", `UPDATE "User" SET "birthDate" = '2008-12-28'`, true},
		{"seventeen", `UPDATE "User" SET "birthDate" = '2008-12-29'`, false},
		{"no birth date", `UPDATE "User" SET "birthDate" = NULL`, false},
		{"blocked", `UPDATE "User" SET "birthDate" = '1990-01-01', "blockedAt" = now(), "blockedReason" = 'underage'`, false},
		{"unblocked", `UPDATE "User" SET "blockedAt" = NULL, "blockedReason" = NULL`, true},
		{"deleted", `DELETE FROM "User"`, false},
	} {
		exec(t, pool, c.change)
		if got := allowed(t, s, "u1"); got != c.want {
			t.Errorf("%s: allowed %v, want %v", c.name, got, c.want)
		}
	}
	if n := count(t, pool, `SELECT count(*) FROM "UserConsent"`); n != 0 {
		t.Errorf("%d consents outlived their account", n)
	}
	// No answer is not a yes.
	pool.Close()
	if ok, err := s.AIAllowed(context.Background(), "u1"); err == nil || ok {
		t.Errorf("with the database gone: %v, %v; want an error", ok, err)
	}
}

// The consent step holds an account to the age rule and records all of what
// it is given or nothing.
func TestTheConsentStepAsksForTheBirthDate(t *testing.T) {
	t.Parallel()
	now := time.Date(2026, 12, 28, 12, 0, 0, 0, time.UTC)
	for _, c := range []struct {
		name   string
		stored any
		given  *time.Time
		want   error
		after  legal.AgeStatus
	}{
		{"none, and none given", nil, nil, legal.ErrBirthDateMissing, legal.AgeMissing},
		{"none, an adult's given", nil, day(2008, 12, 28), nil, legal.AgeOK},
		{"none, a minor's given", nil, day(2008, 12, 29), legal.ErrUnderAge, legal.AgeMissing},
		{"an adult's, none given", "1990-05-17", nil, nil, legal.AgeOK},
		{"an adult's, the same given", "1990-05-17", day(1990, 5, 17), nil, legal.AgeOK},
		{"an adult's, another given", "1990-05-17", day(1990, 5, 18), legal.ErrBirthDateDiffers, legal.AgeOK},
		{"a minor's, none given", "2012-05-17", nil, legal.ErrUnderAge, legal.AgeUnder},
		{"a minor's, an adult's given", "2012-05-17", day(1990, 5, 17), legal.ErrUnderAge, legal.AgeUnder},
	} {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			pool := database(t)
			addUser(t, pool, "u1")
			exec(t, pool, `UPDATE "User" SET "birthDate" = $1::text::date`, c.stored)
			s := legal.NewService(pool)
			s.SetClock(func() time.Time { return now })
			err := s.Accept(context.Background(), within(pool), "u1", legal.Acceptance{
				Version: legal.Version, Box: legal.Box{AgeConfirmed: true}, BirthDate: c.given,
				Consents: legal.Given{AIProcessing: true, Channel: legal.Channel{Via: legal.ViaWeb}},
			})
			if !errors.Is(err, c.want) {
				t.Fatalf("err %v, want %v", err, c.want)
			}
			records := 1
			if c.want != nil {
				records = 0
			}
			if texts, consents := count(t, pool, `SELECT count(*) FROM "LegalConsent"`), count(t, pool, `SELECT count(*) FROM "UserConsent" WHERE "kind" = 'ai_processing'`); texts != records || consents != records {
				t.Errorf("%d acceptances and %d consents, want %d of each", texts, consents, records)
			}
			standing, err := s.Standing(context.Background(), "u1")
			if err != nil || standing.Age != c.after || standing.ConsentRequired != (c.want != nil) {
				t.Errorf("after: %+v, %v; want age %s, held %v", standing, err, c.after, c.want != nil)
			}
			if c.want == nil && c.given != nil && storedBirth(t, pool) != c.given.Format(time.DateOnly) {
				t.Errorf("stored %s, want %s", storedBirth(t, pool), c.given.Format(time.DateOnly))
			}
		})
	}
}

func storedBirth(t *testing.T, pool *pgxpool.Pool) string {
	t.Helper()
	var s string
	if err := pool.QueryRow(context.Background(), `SELECT "birthDate"::text FROM "User"`).Scan(&s); err != nil {
		t.Fatal(err)
	}
	return s
}

// An account that accepted the texts while the limit was 13 is held once its
// date says it is a minor's, and released on the eighteenth birthday.
func TestAnAcceptedAccountOfAMinorIsHeld(t *testing.T) {
	t.Parallel()
	pool := database(t)
	addUser(t, pool, "u1")
	s := legal.NewService(pool)
	accept(t, pool, "u1")
	exec(t, pool, `UPDATE "User" SET "birthDate" = '2010-03-01'`)
	for _, c := range []struct {
		now  time.Time
		want legal.Standing
	}{
		{time.Date(2028, 2, 29, 18, 59, 0, 0, time.UTC), legal.Standing{ConsentRequired: true, Age: legal.AgeUnder}},
		{time.Date(2028, 2, 29, 19, 0, 0, 0, time.UTC), legal.Standing{Age: legal.AgeOK}},
	} {
		s.SetClock(func() time.Time { return c.now })
		if got, err := s.Standing(context.Background(), "u1"); err != nil || got != c.want {
			t.Errorf("at %s: %+v, %v; want %+v", c.now, got, err, c.want)
		}
	}
}

// A withdrawal that waited for the account's row while a consent was given
// is dated after that consent: by the clock when it is written, not when its
// transaction began.
func TestAWithdrawalIsNeverDatedBeforeTheConsentItEnds(t *testing.T) {
	t.Parallel()
	pool := database(t)
	addUser(t, pool, "u1")
	s := legal.NewService(pool)
	accept(t, pool, "u1")
	ctx := context.Background()
	first, err := pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = first.Rollback(ctx) }()
	if _, err := first.Exec(ctx, `SELECT 1 FROM "User" WHERE "id" = 'u1' FOR UPDATE`); err != nil {
		t.Fatal(err)
	}
	done := make(chan error, 1)
	go func() {
		_, err := s.Withdraw(ctx, within(pool), "u1", legal.AIProcessing, legal.Channel{Via: legal.ViaWeb})
		done <- err
	}()
	for deadline := time.Now().Add(10 * time.Second); count(t, pool, `SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'`) == 0; {
		if time.Now().After(deadline) {
			t.Fatal("the withdrawal does not wait for the account's row")
		}
		time.Sleep(10 * time.Millisecond)
	}
	time.Sleep(50 * time.Millisecond)
	if _, err := first.Exec(ctx, `INSERT INTO "UserConsent" ("id","userId","kind","version","grantedAt","grantedVia")
		VALUES ('a', 'u1', 'ai_processing', $1, clock_timestamp() AT TIME ZONE 'UTC', 'android')`, legal.Version); err != nil {
		t.Fatal(err)
	}
	if err := first.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	if err := <-done; err != nil {
		t.Fatal(err)
	}
	if n := count(t, pool, `SELECT count(*) FROM "UserConsent" WHERE "withdrawnAt" >= "grantedAt"`); n != 1 {
		t.Error("the consent was withdrawn before it was given")
	}
}

// The times follow the database clock a test sets.
func TestTheConsentsAreDatedByTheDatabaseClock(t *testing.T) {
	t.Parallel()
	pool := database(t)
	dbtest.InstallTestClock(t, pool)
	addUser(t, pool, "u1")
	s := legal.NewService(pool)
	accept(t, pool, "u1")
	at := time.Date(2027, 3, 1, 10, 0, 0, 0, time.UTC)
	dbtest.SetClock(t, pool, at)
	list, err := s.Grant(context.Background(), within(pool), "u1", legal.AIProcessing, legal.Channel{Via: legal.ViaWeb})
	if err != nil {
		t.Fatal(err)
	}
	if got := *list[0].GrantedAt; got.Before(at) || got.After(at.Add(time.Minute)) {
		t.Errorf("given at %v, the clock said %v", got, at)
	}
}

type statements struct{ n atomic.Int32 }

func (s *statements) TraceQueryStart(ctx context.Context, _ *pgx.Conn, _ pgx.TraceQueryStartData) context.Context {
	s.n.Add(1)
	return ctx
}
func (*statements) TraceQueryEnd(context.Context, *pgx.Conn, pgx.TraceQueryEndData) {}

// Whether the AI is allowed is read in one statement: the account and both
// consents as they stood at one moment.
func TestTheAIIsDecidedOnOneSnapshot(t *testing.T) {
	t.Parallel()
	pool := database(t)
	addUser(t, pool, "u1")
	accept(t, pool, "u1")
	for _, kind := range legal.Kinds {
		if _, err := legal.NewService(pool).Grant(context.Background(), within(pool), "u1", kind, legal.Channel{Via: legal.ViaWeb}); err != nil {
			t.Fatal(err)
		}
	}
	seen := &statements{}
	config := pool.Config()
	config.ConnConfig.Tracer = seen
	traced, err := pgxpool.NewWithConfig(context.Background(), config)
	if err != nil {
		t.Fatal(err)
	}
	defer traced.Close()
	if err := traced.Ping(context.Background()); err != nil {
		t.Fatal(err)
	}
	seen.n.Store(0)
	if !allowed(t, legal.NewService(traced), "u1") || seen.n.Load() != 1 {
		t.Errorf("%d statements, want 1", seen.n.Load())
	}
}

// An account put back at the consent step accepts the same texts again, as a
// new record; a date of someone under age, which holds the account, stays.
func TestStartingOverAsksForEverythingAgain(t *testing.T) {
	t.Parallel()
	pool := database(t)
	addUser(t, pool, "u1")
	addUser(t, pool, "u2")
	s := legal.NewService(pool)
	ctx := context.Background()
	startOver := func(user string) {
		t.Helper()
		err := pgx.BeginFunc(ctx, pool, func(tx pgx.Tx) error { return legal.StartOver(ctx, store.New(tx), user, time.Now()) })
		if err != nil {
			t.Fatal(err)
		}
	}
	stands := func(user string, want legal.Standing) {
		t.Helper()
		if got, err := s.Standing(ctx, user); err != nil || got != want {
			t.Errorf("%s: %+v, %v; want %+v", user, got, err, want)
		}
	}
	for _, user := range []string{"u1", "u2"} {
		accept(t, pool, user)
		for _, kind := range legal.Kinds {
			if _, err := s.Grant(ctx, within(pool), user, kind, legal.Channel{Via: legal.ViaWeb}); err != nil {
				t.Fatal(err)
			}
		}
	}

	startOver("u1")
	stands("u1", legal.Standing{ConsentRequired: true, Age: legal.AgeMissing})
	stands("u2", legal.Standing{Age: legal.AgeOK, AIAllowed: true}) // nobody else's
	if allowed(t, s, "u1") || !allowed(t, s, "u2") {
		t.Error("the AI is allowed for the account that starts over, or not for the other")
	}
	startOver("u1") // nothing left to end: the first time stays the time
	if n := count(t, pool, `SELECT count(*) FROM "LegalConsent" WHERE "userId" = 'u1' AND "endedAt" IS NOT NULL`); n != 1 {
		t.Errorf("%d ended acceptances", n)
	}
	if n := count(t, pool, `SELECT count(*) FROM "UserConsent" WHERE "userId" = 'u1' AND "withdrawnVia" = 'server'`); n != len(legal.Kinds) {
		t.Errorf("%d withdrawn consents, want %d", n, len(legal.Kinds))
	}

	if err := s.Accept(ctx, within(pool), "u1", legal.Acceptance{Version: legal.Version, Box: legal.Box{AgeConfirmed: true}, BirthDate: day(1988, 1, 2)}); err != nil {
		t.Fatal(err)
	}
	stands("u1", legal.Standing{Age: legal.AgeOK})
	if n := count(t, pool, `SELECT count(*) FROM "LegalConsent" WHERE "userId" = 'u1'`); n != 2 {
		t.Errorf("%d acceptances recorded, want the ended one and the new one", n)
	}

	exec(t, pool, `UPDATE "User" SET "birthDate" = CURRENT_DATE - 3650 WHERE id = 'u2'`)
	startOver("u2")
	stands("u2", legal.Standing{ConsentRequired: true, Age: legal.AgeUnder})
}
