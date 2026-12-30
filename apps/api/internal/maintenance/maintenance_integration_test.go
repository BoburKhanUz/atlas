//go:build integration

package maintenance_test

import (
	"context"
	"fmt"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/dbtest"
	"lookly/internal/maintenance"
	"lookly/internal/ratelimit"
	"lookly/migrations"
)

const day = 24 * time.Hour

type db struct {
	t    *testing.T
	pool *pgxpool.Pool
}

func newDB(t *testing.T) db {
	t.Helper()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(context.Background(), pool); err != nil {
		t.Fatal(err)
	}
	dbtest.InstallTestClock(t, pool)
	d := db{t, pool}
	d.exec(`INSERT INTO "User" ("id","email","passwordHash","updatedAt") VALUES ('mu','mu@test.local','x', now())`)
	return d
}

func (d db) exec(sql string, args ...any) {
	d.t.Helper()
	if _, err := d.pool.Exec(context.Background(), sql, args...); err != nil {
		d.t.Fatalf("%v\n%s", err, sql)
	}
}

func (d db) ids(sql string) string {
	d.t.Helper()
	var s *string
	if err := d.pool.QueryRow(context.Background(), sql).Scan(&s); err != nil {
		d.t.Fatalf("%v\n%s", err, sql)
	}
	if s == nil {
		return ""
	}
	return *s
}

func (d db) family(id string, created, absoluteExpires time.Time, revoked *time.Time) {
	d.t.Helper()
	d.exec(`INSERT INTO "SessionFamily" ("id","userId","createdAt","absoluteExpiresAt","revokedAt") VALUES ($1,'mu',$2,$3,$4)`,
		id, created, absoluteExpires, revoked)
}

// session inserts a row; rotated (with its successor and a ciphertext) or
// revoked (logout) when those are given.
func (d db) session(id, family string, created time.Time, revoked *time.Time, successor string) {
	d.t.Helper()
	var replacedBy, enc *string
	var rotated *time.Time
	if successor != "" {
		replacedBy, rotated = &successor, revoked
		c := "ciphertext-of-" + successor
		enc = &c
	}
	d.exec(`INSERT INTO "Session" ("id","userId","tokenHash","expiresAt","createdAt","revokedAt","replacedById","familyId","rotatedAt","successorTokenEnc")
		VALUES ($1,'mu',$1 || '-hash',$2,$3,$4,$5,$6,$7,$8)`,
		id, created.Add(30*day), created, revoked, replacedBy, family, rotated, enc)
}

// waitUntilBlockedOrDone returns once another session of this database
// waits for a lock, or done reports true. False after 10 s of neither.
func (d db) waitUntilBlockedOrDone(done func() bool) bool {
	d.t.Helper()
	deadline := time.Now().Add(10 * time.Second)
	for time.Now().Before(deadline) {
		if done() {
			return true
		}
		var waiting int
		if err := d.pool.QueryRow(context.Background(),
			`SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'`).Scan(&waiting); err != nil {
			d.t.Fatal(err)
		}
		if waiting > 0 {
			return true
		}
		time.Sleep(20 * time.Millisecond)
	}
	return false
}

func ptr(t time.Time) *time.Time { return &t }

func service(d db) *maintenance.Service { return maintenance.New(d.pool) }

// The scenario of the Node test CLEANUP-01 (session-maintenance.itest.ts),
// with the rows written directly: the expected counts are the same.
func TestCleanupRemovesOnlyWhatIsDead(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	t0 := time.Date(2026, 9, 1, 8, 0, 0, 0, time.UTC)
	at := func(offset time.Duration) time.Time { return t0.Add(offset) }

	// A live family rotated at Δ0, Δ25 and Δ50 days.
	d.family("f_live", at(0), at(90*day), nil)
	d.session("live", "f_live", at(0), ptr(at(0)), "l1")
	d.session("l1", "f_live", at(0), ptr(at(25*day)), "l2")
	d.session("l2", "f_live", at(25*day), ptr(at(50*day)), "l3")
	d.session("l3", "f_live", at(50*day), nil, "")
	// Logged out at Δ0 (61 days before the run) and at Δ40 (21 days before).
	d.family("f_old_out", at(0), at(90*day), ptr(at(0)))
	d.session("old_out", "f_old_out", at(0), ptr(at(0)), "")
	d.family("f_recent_out", at(40*day), at(130*day), ptr(at(40*day)))
	d.session("recent_out", "f_recent_out", at(40*day), ptr(at(40*day)), "")

	now := at(61 * day)
	dbtest.SetClock(t, d.pool, now)
	// Reset links: one expired a minute ago, one valid for 30 more minutes.
	d.exec(`INSERT INTO "PasswordResetToken" ("id","userId","tokenHash","expiresAt") VALUES
		('rt_old','mu','old',$1), ('rt_new','mu','new',$2)`, now.Add(-time.Minute), now.Add(30*time.Minute))
	// Idempotency keys and weather rows: expired exactly now, and 1 ms later.
	d.exec(`INSERT INTO "IdempotencyKey" ("id","userId","route","key","requestHash","status","expiresAt") VALUES
		('ik_old','mu','POST /wardrobe/items','k1','h','completed',$1), ('ik_new','mu','POST /wardrobe/items','k2','h','completed',$2)`,
		now, now.Add(time.Millisecond))
	d.exec(`INSERT INTO "WeatherCache" ("id","cacheKey","dataJson","expiresAt") VALUES
		('w_old','41.30,69.28','{}',$1), ('w_new','39.65,66.96','{}',$2)`, now, now.Add(time.Millisecond))
	// Rate-limit windows: ended exactly now (dead: the limiter starts a new
	// one from then on), and ending 1 ms later.
	d.exec(`INSERT INTO "RateLimitBucket" ("key","count","resetAt") VALUES ('rl_old',10,$1), ('rl_new',10,$2)`, now, now.Add(time.Millisecond))
	// Proof of consent and quota history, however old, are not cleanup's business.
	d.exec(`INSERT INTO "LegalConsent" ("id","userId","version","ageConfirmed","acceptedAt") VALUES ('lc','mu','2026-01-01',true,$1)`, at(-400*day))
	d.exec(`INSERT INTO "AiUsage" ("id","userId","feature","day","count","updatedAt") VALUES ('au','mu','stylist','2025-01-01',3,$1)`, at(-400*day))
	// Outfit generation records go with the account, never by age (B8.5).
	d.exec(`INSERT INTO "OutfitGeneration" (at, "userId", occasion, outfits) VALUES ($1, 'mu', NULL, 3)`, at(-400*day))

	report, err := service(d).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	want := maintenance.Report{
		SuccessorCiphertextsCleared: 3, // all three rotations are more than 60 s old
		RotatedSessionsDeleted:      2, // the rows rotated at Δ0 and Δ25
		FamiliesDeleted:             1, // f_old_out; f_recent_out was revoked 21 days ago
		FamilySessionsDeleted:       1,
		ExpiredResetLinksDeleted:    1,
		ExpiredIdempotencyKeys:      1,
		ExpiredWeatherRows:          1,
		ExpiredRateLimitBuckets:     1,
	}
	if report != want {
		t.Fatalf("report %+v\nwant   %+v", report, want)
	}

	if got := d.ids(`SELECT string_agg("key", ',' ORDER BY "key") FROM "RateLimitBucket"`); got != "rl_new" {
		t.Errorf("rate-limit buckets left: %s", got)
	}
	if got := d.ids(`SELECT string_agg("id", ',' ORDER BY "id") FROM "SessionFamily"`); got != "f_live,f_recent_out" {
		t.Errorf("families left: %s", got)
	}
	if got := d.ids(`SELECT string_agg("id", ',' ORDER BY "id") FROM "Session"`); got != "l2,l3,recent_out" {
		t.Errorf("sessions left: %s", got)
	}
	if got := d.ids(`SELECT string_agg("id", ',') FROM "Session" WHERE "successorTokenEnc" IS NOT NULL`); got != "" {
		t.Errorf("ciphertexts left on %s", got)
	}
	for table, want := range map[string]string{"PasswordResetToken": "rt_new", "IdempotencyKey": "ik_new", "WeatherCache": "w_new"} {
		if got := d.ids(`SELECT string_agg("id", ',') FROM "` + table + `"`); got != want {
			t.Errorf("%s left: %q, want %q", table, got, want)
		}
	}
	for table, want := range map[string]string{"LegalConsent": "lc", "AiUsage": "au"} {
		if got := d.ids(`SELECT string_agg("id", ',') FROM "` + table + `"`); got != want {
			t.Errorf("%s: %q left, want %q", table, got, want)
		}
	}
	if got := d.ids(`SELECT count(*)::text FROM "OutfitGeneration"`); got != "1" {
		t.Errorf("outfit generation records left: %s, want 1", got)
	}
	again, err := service(d).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if again != (maintenance.Report{}) {
		t.Errorf("a second run changed %+v", again)
	}
}

func TestBoundaries(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 11, 1, 12, 0, 0, 0, time.UTC)
	ms := time.Millisecond

	// Ciphertexts: rotated exactly 60 s ago stays, 60 s + 1 ms ago is cleared.
	d.family("f_live", now.Add(-10*day), now.Add(80*day), nil)
	d.session("keep_cipher", "f_live", now.Add(-10*day), ptr(now.Add(-60*time.Second)), "tail")
	d.session("clear_cipher", "f_live", now.Add(-10*day), ptr(now.Add(-60*time.Second-ms)), "keep_cipher")
	d.session("tail", "f_live", now.Add(-time.Minute), nil, "")
	// Families: revoked exactly 30 days ago stays, 30 days + 1 ms is deleted;
	// past the absolute limit by 30 days + 1 ms is deleted too.
	d.family("f_revoked_30d", now.Add(-40*day), now.Add(50*day), ptr(now.Add(-30*day)))
	d.family("f_revoked_30d1ms", now.Add(-40*day), now.Add(50*day), ptr(now.Add(-30*day-ms)))
	d.family("f_expired_30d", now.Add(-120*day), now.Add(-30*day), nil)
	d.family("f_expired_30d1ms", now.Add(-120*day), now.Add(-30*day-ms), nil)
	// Rotated sessions of a live family: exactly 30 days ago stays.
	d.family("f_old_live", now.Add(-60*day), now.Add(30*day), nil)
	d.session("rot_30d", "f_old_live", now.Add(-60*day), ptr(now.Add(-30*day)), "rot_tail")
	d.session("rot_30d1ms", "f_old_live", now.Add(-60*day), ptr(now.Add(-30*day-ms)), "rot_30d")
	d.session("rot_tail", "f_old_live", now.Add(-30*day), nil, "")
	// Revoked 40 days ago but never rotated (no successor): not a rotated row, stays.
	d.session("revoked_not_rotated", "f_old_live", now.Add(-60*day), ptr(now.Add(-40*day)), "")
	// A dead family's rotated rows go with the family, counted once.
	d.session("dead_rotated", "f_revoked_30d1ms", now.Add(-40*day), ptr(now.Add(-39*day)), "dead_tail")
	d.session("dead_tail", "f_revoked_30d1ms", now.Add(-39*day), ptr(now.Add(-30*day-ms)), "")
	// Reset links: expired exactly now is deleted, 1 ms later is kept.
	d.exec(`INSERT INTO "PasswordResetToken" ("id","userId","tokenHash","expiresAt") VALUES
		('rt_now','mu','a',$1), ('rt_later','mu','b',$2)`, now, now.Add(ms))
	dbtest.SetClock(t, d.pool, now)

	report, err := service(d).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if report.FamiliesDeleted != 2 || report.RotatedSessionsDeleted != 1 || report.FamilySessionsDeleted != 2 ||
		report.ExpiredResetLinksDeleted != 1 {
		t.Errorf("report %+v", report)
	}
	if got := d.ids(`SELECT string_agg("id", ',') FROM "PasswordResetToken"`); got != "rt_later" {
		t.Errorf("reset links left: %s", got)
	}
	if got := d.ids(`SELECT string_agg("id", ',' ORDER BY "id") FROM "SessionFamily"`); got != "f_expired_30d,f_live,f_old_live,f_revoked_30d" {
		t.Errorf("families left: %s", got)
	}
	if got := d.ids(`SELECT string_agg("id", ',' ORDER BY "id") FROM "Session" WHERE "successorTokenEnc" IS NOT NULL`); got != "keep_cipher" {
		t.Errorf("ciphertexts left on: %s", got)
	}
	if got := d.ids(`SELECT string_agg("id", ',' ORDER BY "id") FROM "Session" WHERE "familyId" = 'f_old_live'`); got != "revoked_not_rotated,rot_30d,rot_tail" {
		t.Errorf("sessions left in f_old_live: %s", got)
	}
}

// A table held by someone else makes the run give up within its lock
// timeout, and the whole run is undone (one transaction).
func TestALockedTableMakesTheRunGiveUpAndChangeNothing(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 11, 1, 12, 0, 0, 0, time.UTC)
	d.family("f", now.Add(-day), now.Add(89*day), nil)
	d.session("old", "f", now.Add(-day), ptr(now.Add(-time.Hour)), "tail")
	d.session("tail", "f", now.Add(-time.Hour), nil, "")
	d.exec(`INSERT INTO "PasswordResetToken" ("id","userId","tokenHash","expiresAt") VALUES ('rt','mu','h',$1)`, now.Add(-time.Hour))
	dbtest.SetClock(t, d.pool, now)

	ctx := context.Background()
	holder, err := d.pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	// Released below; this only covers an early t.Fatal (an error then is moot).
	defer func() { _ = holder.Rollback(ctx) }()
	if _, err := holder.Exec(ctx, `LOCK TABLE "PasswordResetToken" IN ACCESS EXCLUSIVE MODE`); err != nil {
		t.Fatal(err)
	}

	s := maintenance.New(d.pool, maintenance.WithLockTimeout(300*time.Millisecond))
	started := time.Now()
	_, err = s.Cleanup(ctx)
	if err == nil || !strings.Contains(err.Error(), "lock timeout") {
		t.Fatalf("err %v, want a lock timeout", err)
	}
	if took := time.Since(started); took > 3*time.Second {
		t.Errorf("gave up after %s; the lock timeout is 300ms", took)
	}
	if err := holder.Rollback(ctx); err != nil {
		t.Fatal(err)
	}
	if got := d.ids(`SELECT string_agg("id", ',') FROM "Session" WHERE "successorTokenEnc" IS NOT NULL`); got != "old" {
		t.Errorf("the earlier step was not undone: ciphertexts on %q", got)
	}
}

// The session protocol locks a family first, then its sessions. A refresh
// presenting an old token of a dead family (past its absolute limit, not yet
// revoked, with a stale ciphertext) while the cleanup runs must not deadlock:
// the cleanup takes the family locks before any session lock.
func TestCleanupAndARefreshOnTheSameFamilyDoNotDeadlock(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 11, 1, 12, 0, 0, 0, time.UTC)
	d.family("f_dead", now.Add(-130*day), now.Add(-31*day), nil)
	d.session("rotated", "f_dead", now.Add(-130*day), ptr(now.Add(-125*day)), "tail")
	d.session("tail", "f_dead", now.Add(-125*day), nil, "")
	dbtest.SetClock(t, d.pool, now)

	ctx := context.Background()
	refresh, err := d.pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = refresh.Rollback(ctx) }() // moot once committed
	if _, err := refresh.Exec(ctx, `SELECT "id" FROM "SessionFamily" WHERE "id" = 'f_dead' FOR UPDATE`); err != nil {
		t.Fatal(err)
	}

	type result struct {
		report maintenance.Report
		err    error
	}
	cleanup := make(chan result, 1)
	go func() {
		r, err := service(d).Cleanup(ctx)
		cleanup <- result{r, err}
	}()
	// The cleanup runs into the family lock (seen in PostgreSQL, not guessed
	// from a sleep).
	if !d.waitUntilBlockedOrDone(func() bool { return len(cleanup) > 0 }) {
		t.Fatal("the cleanup neither finished nor waited for a lock")
	}

	// The refresh presents the old (rotated) token: family first, then that
	// session (sessions.md), then it revokes the family's sessions.
	if _, err := refresh.Exec(ctx, `SELECT "id" FROM "Session" WHERE "id" = 'rotated' FOR UPDATE`); err != nil {
		t.Fatalf("the refresh failed: %v", err)
	}
	if _, err := refresh.Exec(ctx, `UPDATE "Session" SET "revokedAt" = $1 WHERE "familyId" = 'f_dead' AND "revokedAt" IS NULL`, now); err != nil {
		t.Fatalf("the refresh failed: %v", err)
	}
	if err := refresh.Commit(ctx); err != nil {
		t.Fatalf("the refresh failed: %v", err)
	}
	select {
	case r := <-cleanup:
		if r.err != nil {
			t.Fatalf("the cleanup failed: %v", r.err)
		}
		if r.report.FamiliesDeleted != 1 || r.report.FamilySessionsDeleted != 2 {
			t.Errorf("report %+v", r.report)
		}
	case <-time.After(10 * time.Second):
		t.Fatal("the cleanup did not finish")
	}
}

// The same race on a LIVE family: its stale ciphertexts are the cleanup's
// business, and a family revocation (reuse, logout, reset) clears every
// ciphertext in the family. The cleanup takes session rows only when nobody
// holds them (SKIP LOCKED), so it never waits for a row while holding
// another one.
func TestCleanupAndARevocationOnALiveFamilyDoNotDeadlock(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 11, 1, 12, 0, 0, 0, time.UTC)
	d.family("f_live", now.Add(-10*day), now.Add(80*day), nil)
	d.session("s1", "f_live", now.Add(-10*day), ptr(now.Add(-2*time.Hour)), "s2")
	d.session("s2", "f_live", now.Add(-2*time.Hour), ptr(now.Add(-time.Hour)), "s3")
	d.session("s3", "f_live", now.Add(-time.Hour), nil, "")
	dbtest.SetClock(t, d.pool, now)

	ctx := context.Background()
	refresh, err := d.pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = refresh.Rollback(ctx) }() // moot once committed
	// A replay of s2's token: family first, then that session.
	for _, lock := range []string{
		`SELECT "id" FROM "SessionFamily" WHERE "id" = 'f_live' FOR UPDATE`,
		`SELECT "id" FROM "Session" WHERE "id" = 's2' FOR UPDATE`,
	} {
		if _, err := refresh.Exec(ctx, lock); err != nil {
			t.Fatal(err)
		}
	}

	type result struct {
		report maintenance.Report
		err    error
	}
	cleanup := make(chan result, 1)
	go func() {
		r, err := service(d).Cleanup(ctx)
		cleanup <- result{r, err}
	}()
	if !d.waitUntilBlockedOrDone(func() bool { return len(cleanup) > 0 }) {
		t.Fatal("the cleanup neither finished nor waited for a lock")
	}

	// The refresh decides "reuse" and revokes the family: every session's
	// ciphertext is cleared, s1's included.
	if _, err := refresh.Exec(ctx, `UPDATE "Session" SET "successorTokenEnc" = NULL, "revokedAt" = coalesce("revokedAt", $1) WHERE "familyId" = 'f_live'`, now); err != nil {
		t.Fatalf("the refresh failed: %v", err)
	}
	if err := refresh.Commit(ctx); err != nil {
		t.Fatalf("the refresh failed: %v", err)
	}
	select {
	case r := <-cleanup:
		if r.err != nil {
			t.Fatalf("the cleanup failed: %v", r.err)
		}
		// s1 was free and is cleared; s2 was held by the refresh and left to it.
		if r.report.SuccessorCiphertextsCleared != 1 {
			t.Errorf("report %+v", r.report)
		}
	case <-time.After(10 * time.Second):
		t.Fatal("the cleanup did not finish")
	}
	if got := d.ids(`SELECT string_agg("id", ',') FROM "Session" WHERE "successorTokenEnc" IS NOT NULL`); got != "" {
		t.Errorf("ciphertexts left on %s", got)
	}
}

// Cleanups are not serialised by the job queue: several at once must all
// succeed, and together remove each thing exactly once.
func TestConcurrentCleanupsAreSafe(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 11, 1, 12, 0, 0, 0, time.UTC)
	for i := range 20 {
		id := string(rune('a' + i))
		d.family("dead_"+id, now.Add(-100*day), now.Add(-40*day), nil)
		d.session("dead_s_"+id, "dead_"+id, now.Add(-100*day), nil, "")
		d.family("live_"+id, now.Add(-50*day), now.Add(40*day), nil)
		d.session("rot_"+id, "live_"+id, now.Add(-50*day), ptr(now.Add(-40*day)), "tail_"+id)
		d.session("tail_"+id, "live_"+id, now.Add(-40*day), nil, "")
	}
	dbtest.SetClock(t, d.pool, now)

	const runs = 4
	reports := make(chan maintenance.Report, runs)
	errs := make(chan error, runs)
	for range runs {
		go func() {
			r, err := service(d).Cleanup(context.Background())
			reports <- r
			errs <- err
		}()
	}
	var total maintenance.Report
	for range runs {
		if err := <-errs; err != nil {
			t.Fatalf("a concurrent cleanup failed: %v", err)
		}
		r := <-reports
		total.FamiliesDeleted += r.FamiliesDeleted
		total.RotatedSessionsDeleted += r.RotatedSessionsDeleted
		total.SuccessorCiphertextsCleared += r.SuccessorCiphertextsCleared
	}
	if total.FamiliesDeleted != 20 || total.RotatedSessionsDeleted != 20 || total.SuccessorCiphertextsCleared != 20 {
		t.Errorf("together they removed %+v, want 20 of each", total)
	}
	if got := d.ids(`SELECT count(*)::text FROM "Session"`); got != "20" {
		t.Errorf("%s sessions left, want the 20 live tails", got)
	}
}

// The cleanup deletes ended rate-limit windows while sign-ins count attempts
// in the same buckets, several at a time. Neither waits for the other while
// holding a bucket: no deadlock, and no attempt fails.
func TestCleanupAndRateLimitedAttemptsDoNotDeadlock(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	dbtest.SetClock(t, d.pool, time.Date(2026, 11, 1, 12, 0, 0, 0, time.UTC))
	limiter := ratelimit.New(d.pool, []byte("cleanup-test-secret-cleanup-test-secret"))
	// A window of zero ends the moment it starts: every bucket is always
	// "ended", so the cleanup wants each one the attempts are using.
	rule := func(name string) ratelimit.Rule { return ratelimit.Rule{Name: name, Limit: 1_000_000, Window: 0} }
	hits := []ratelimit.Hit{rule("a").For("x"), rule("b").For("x"), rule("c").For("x"), rule("d").For("x")}

	ctx, stop := context.WithCancel(context.Background())
	var wg sync.WaitGroup
	fail := make(chan error, 16)
	for i := range 6 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for j := 0; ctx.Err() == nil; j++ {
				a, b := hits[(i+j)%len(hits)], hits[(i+2*j+1)%len(hits)]
				if _, err := limiter.Take(context.Background(), a, b); err != nil {
					fail <- fmt.Errorf("attempt: %w", err)
					return
				}
			}
		}()
	}
	deleted := int64(0)
	for range 150 {
		report, err := service(d).Cleanup(context.Background())
		if err != nil {
			fail <- fmt.Errorf("cleanup: %w", err)
			break
		}
		deleted += report.ExpiredRateLimitBuckets
	}
	stop()
	wg.Wait()
	close(fail)
	for err := range fail {
		t.Error(err)
	}
	if deleted == 0 {
		t.Error("the cleanup never deleted a bucket: the test did not exercise the race")
	}
}

// Active days are kept 62 Tashkent days, today included: at 00:30 on 2
// November in Tashkent (19:30 UTC on the 1st) the 2nd of September is the
// oldest kept, the 1st is deleted.
func TestOldActiveDaysAreDeleted(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 11, 1, 19, 30, 0, 0, time.UTC)
	d.exec(`INSERT INTO "UserActiveDay" ("userId", day, "firstAt") VALUES
		('mu', '2026-09-01', '2026-09-01T03:00:00Z'), ('mu', '2026-09-02', '2026-09-02T03:00:00Z'), ('mu', '2026-11-02', $1)`, now)
	dbtest.SetClock(t, d.pool, now)
	report, err := service(d).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if report.OldActiveDays != 1 {
		t.Errorf("report %+v", report)
	}
	if got := d.ids(`SELECT string_agg(day::text, ',' ORDER BY day) FROM "UserActiveDay"`); got != "2026-09-02,2026-11-02" {
		t.Errorf("active days left: %s", got)
	}
}

// SMS codes (B9) go a day after they expired: a code that expired exactly a
// day ago goes, one that expired a millisecond later stays, as does a code
// still valid.
func TestOldSMSCodesAreDeleted(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 12, 7, 10, 0, 0, 0, time.UTC)
	d.exec(`INSERT INTO "PhoneCode" (id, purpose, phone, "userId", "codeHash", "sentAt", "expiresAt") VALUES
		('pc_old', 'sign_in', '+998901234567', NULL, 'h', $1, $2),
		('pc_day', 'sign_in', '+998901234568', NULL, 'h', $1, $3),
		('pc_live', 'link', '+998901234569', 'mu', 'h', $4, $5)`,
		now.Add(-25*time.Hour), now.Add(-24*time.Hour), now.Add(-24*time.Hour+time.Millisecond), now, now.Add(5*time.Minute))
	dbtest.SetClock(t, d.pool, now)
	report, err := service(d).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if report.OldPhoneCodes != 1 {
		t.Errorf("report %+v", report)
	}
	if got := d.ids(`SELECT string_agg(id, ',' ORDER BY id) FROM "PhoneCode"`); got != "pc_day,pc_live" {
		t.Errorf("codes left: %s", got)
	}
}

// E-mail codes (B9, docs/plan/B9-email.md) go a day after they expired, as
// the SMS codes: a code that expired exactly a day ago goes, one that
// expired a millisecond later stays, as do a code still valid and a
// registration request still waiting for its job.
func TestOldEmailCodesAreDeleted(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 12, 22, 10, 0, 0, 0, time.UTC)
	d.exec(`INSERT INTO "EmailCode" (id, purpose, email, "userId", "codeHash", "sentAt", "expiresAt") VALUES
		('ec_old', 'register', 'old@test.local', NULL, 'h', $1, $2),
		('ec_day', 'register', 'day@test.local', NULL, 'h', $1, $3),
		('ec_reset', 'reset', 'mu@test.local', 'mu', NULL, $1, $2),
		('ec_live', 'reset', 'live@test.local', 'mu', 'h', $4, $5),
		('ec_waiting', 'register', 'wait@test.local', NULL, NULL, NULL, $4)`,
		now.Add(-25*time.Hour), now.Add(-24*time.Hour), now.Add(-24*time.Hour+time.Millisecond), now, now.Add(10*time.Minute))
	dbtest.SetClock(t, d.pool, now)
	report, err := service(d).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if report.OldEmailCodes != 2 {
		t.Errorf("report %+v", report)
	}
	if got := d.ids(`SELECT string_agg(id, ',' ORDER BY id) FROM "EmailCode"`); got != "ec_day,ec_live,ec_waiting" {
		t.Errorf("codes left: %s", got)
	}
}

// The admin panel's records (docs/plan/B8.md): audit entries are kept 2 years
// (owner decision D4), AI call records 13 months, client error reports 90 days
// (docs/plan/P1-admin-insights.md) and an admin session 30 days after it ended
// (revoked, or expired, whichever came first). On 1 December 2026 (UTC) the
// oldest kept are an entry of 1 December 2024, a record of 1 November 2025, a
// report of 2 September 2026 and a session that ended on 1 November 2026. The cleanup runs
// through a connection whose time zone is not UTC: the cutoffs must not move.
func TestOldAdminRecordsAreDeleted(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC)
	d.exec(`INSERT INTO "AdminUser" (id, email, name, role) VALUES ('ad', 'ad@test.local', 'Ad', 'super_admin')`)

	auditKept, auditGone := time.Date(2024, 12, 1, 0, 0, 0, 0, time.UTC), time.Date(2024, 11, 30, 23, 59, 59, 0, time.UTC)
	d.exec(`INSERT INTO "AdminAuditLog" (at, "adminId", "adminEmail", action) VALUES
		($1, 'ad', 'ad@test.local', 'kept'), ($2, 'ad', 'ad@test.local', 'gone'), ($3, NULL, 'server', 'recent')`,
		auditKept, auditGone, now.Add(-time.Hour))

	callKept, callGone := time.Date(2025, 11, 1, 0, 0, 0, 0, time.UTC), time.Date(2025, 10, 31, 23, 59, 59, 0, time.UTC)
	d.exec(`INSERT INTO "AiCall" (at, feature, provider, model, outcome, "latencyMs") VALUES
		($1, 'kept', 'openai', 'm', 'ok', 1), ($2, 'gone', 'openai', 'm', 'ok', 1), ($3, 'recent', 'openai', 'm', 'ok', 1)`,
		callKept, callGone, now.Add(-time.Hour))

	reportKept, reportGone := time.Date(2026, 9, 2, 0, 0, 0, 0, time.UTC), time.Date(2026, 9, 1, 23, 59, 59, 0, time.UTC)
	d.exec(`INSERT INTO "ClientError" (at, platform, kind, fatal, "appVersion", "errorType", message) VALUES
		($1, 'android', 'flutter', false, '1', 'kept', 'm'), ($2, 'android', 'flutter', false, '1', 'gone', 'm'), ($3, 'ios', 'dart', true, '1', 'recent', 'm')`,
		reportKept, reportGone, now.Add(-time.Hour))

	ago := func(days int) time.Time { return now.Add(-time.Duration(days) * day) }
	revoked := func(id string, at time.Time) {
		d.adminSession(id, "active", at.Add(-time.Hour), at.Add(11*time.Hour), &at)
	}
	expired := func(id, stage string, at time.Time, lasted time.Duration) {
		d.adminSession(id, stage, at.Add(-lasted), at, nil)
	}
	revoked("revoked-31-days-ago", ago(31))
	revoked("revoked-30-days-ago", ago(30))
	revoked("revoked-29-days-ago", ago(29))
	expired("expired-31-days-ago", "active", ago(31), 12*time.Hour)
	expired("expired-30-days-ago", "active", ago(30), 12*time.Hour)
	expired("expired-29-days-ago", "active", ago(29), 12*time.Hour)
	// A sign-in abandoned at its code step (5 minutes to answer).
	expired("sign-in-31-days-ago", "code", ago(31), 5*time.Minute)
	// Revoked by a later "sign out everywhere": it had ended when it expired.
	d.adminSession("expired-31-revoked-10-days-ago", "active", ago(31).Add(-12*time.Hour), ago(31), ptr(ago(10)))
	d.adminSession("live", "active", now.Add(-time.Hour), now.Add(11*time.Hour), nil)

	dbtest.SetClock(t, d.pool, now)
	report, err := maintenance.New(d.inZone("America/Los_Angeles")).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if report.OldAuditEntries != 1 || report.OldAICalls != 1 || report.OldClientErrors != 1 || report.EndedAdminSessions != 4 {
		t.Errorf("report %+v", report)
	}
	if got := d.ids(`SELECT string_agg(action, ',' ORDER BY action) FROM "AdminAuditLog"`); got != "kept,recent" {
		t.Errorf("audit entries left: %s", got)
	}
	if got := d.ids(`SELECT string_agg(feature, ',' ORDER BY feature) FROM "AiCall"`); got != "kept,recent" {
		t.Errorf("AI call records left: %s", got)
	}
	if got := d.ids(`SELECT string_agg("errorType", ',' ORDER BY "errorType") FROM "ClientError"`); got != "kept,recent" {
		t.Errorf("client error reports left: %s", got)
	}
	want := "expired-29-days-ago,expired-30-days-ago,live,revoked-29-days-ago,revoked-30-days-ago"
	if got := d.ids(`SELECT string_agg(id, ',' ORDER BY id) FROM "AdminSession"`); got != want {
		t.Errorf("admin sessions left: %s\nwant %s", got, want)
	}
	// The admin stays: admins are disabled, never deleted.
	if got := d.ids(`SELECT string_agg(id, ',') FROM "AdminUser"`); got != "ad" {
		t.Errorf("admins left: %s", got)
	}
}

// A revocation or a sign-in step may hold an ended admin session ("sign out
// everywhere" also updates sessions that had expired): the cleanup leaves that
// row to the next run instead of waiting for it.
func TestCleanupSkipsAnAdminSessionSomeoneHolds(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC)
	d.exec(`INSERT INTO "AdminUser" (id, email, name, role) VALUES ('ad', 'ad@test.local', 'Ad', 'admin')`)
	ended := now.Add(-31 * day)
	d.adminSession("held", "active", ended.Add(-12*time.Hour), ended, nil)
	d.adminSession("free", "active", ended.Add(-12*time.Hour), ended, nil)
	dbtest.SetClock(t, d.pool, now)

	ctx := context.Background()
	holder, err := d.pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	// Released below; this only covers an early t.Fatal (an error then is moot).
	defer func() { _ = holder.Rollback(ctx) }()
	if _, err := holder.Exec(ctx, `SELECT id FROM "AdminSession" WHERE id = 'held' FOR UPDATE`); err != nil {
		t.Fatal(err)
	}

	started := time.Now()
	report, err := maintenance.New(d.pool, maintenance.WithLockTimeout(300*time.Millisecond)).Cleanup(ctx)
	if err != nil {
		t.Fatalf("the cleanup waited for the held session: %v", err)
	}
	if took := time.Since(started); took > 3*time.Second {
		t.Errorf("took %s", took)
	}
	if report.EndedAdminSessions != 1 {
		t.Errorf("report %+v", report)
	}
	if err := holder.Rollback(ctx); err != nil {
		t.Fatal(err)
	}
	if got := d.ids(`SELECT string_agg(id, ',') FROM "AdminSession"`); got != "held" {
		t.Errorf("admin sessions left: %s", got)
	}
}

// adminSession inserts an admin session of 'ad' (its token hash is its id).
func (d db) adminSession(id, stage string, created, expires time.Time, revoked *time.Time) {
	d.t.Helper()
	d.exec(`INSERT INTO "AdminSession" (id, "adminId", "tokenHash", stage, "createdAt", "lastSeenAt", "expiresAt", "revokedAt")
		VALUES ($1, 'ad', convert_to($1, 'UTF8'), $2, $3, $3, $4, $5)`, id, stage, created, expires, revoked)
}

// inZone is a second pool on the same database whose sessions run in zone.
func (d db) inZone(zone string) *pgxpool.Pool {
	d.t.Helper()
	cfg, err := pgxpool.ParseConfig(dbtest.URL(d.pool))
	if err != nil {
		d.t.Fatal(err)
	}
	cfg.ConnConfig.RuntimeParams["timezone"] = zone
	pool, err := pgxpool.NewWithConfig(context.Background(), cfg)
	if err != nil {
		d.t.Fatal(err)
	}
	d.t.Cleanup(pool.Close)
	return pool
}

// The stylist's choice among a generation's outfits (B12 part 2) is read for
// a day: an ended choice (done or none) is cleared from a record generated
// more than a day ago, so the record again holds no text
// (docs/ai/privacy.md). The record itself stays; a choice generated exactly
// a day ago, a fresh one and a choice still pending (the guard's) are left.
func TestOldOutfitChoicesAreCleared(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 12, 10, 12, 0, 0, 0, time.UTC)
	dayAgo := now.Add(-day)
	d.exec(`INSERT INTO "OutfitGeneration" ("at", "userId", "outfits", "pickId", "pickState", "pickReason", "pickTempId", "pickExplanation", "pickAsk", "chargedDay") VALUES
		($1, 'mu', 3, 'p_old_done', 'done', NULL, 't1', 'Oq futbolka mos.', NULL, NULL),
		($2, 'mu', 3, 'p_old_none', 'none', 'ai_unavailable', NULL, NULL, NULL, NULL),
		($3, 'mu', 3, 'p_day_done', 'done', NULL, 't2', 'Bej shim mos.', NULL, NULL),
		($4, 'mu', 3, 'p_fresh', 'done', NULL, 't3', NULL, NULL, NULL),
		($2, 'mu', 3, 'p_pending', 'pending', NULL, NULL, NULL, '{"context":"c","tempIds":["t4"]}', '2026-12-09'),
		($2, 'mu', 2, NULL, NULL, NULL, NULL, NULL, NULL, NULL)`,
		dayAgo.Add(-time.Second), now.Add(-25*time.Hour), dayAgo, now.Add(-time.Hour))
	dbtest.SetClock(t, d.pool, now)
	report, err := maintenance.New(d.inZone("America/Los_Angeles")).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if report.OldOutfitPicksCleared != 2 {
		t.Errorf("report %+v", report)
	}
	got := d.ids(`SELECT string_agg(concat_ws(':', coalesce("pickId", '-'), coalesce("pickState", '-'), coalesce("pickTempId", '-'),
		coalesce("pickExplanation", '-')), ',' ORDER BY "at", "pickId" NULLS FIRST) FROM "OutfitGeneration"`)
	want := "-:-:-:-,-:-:-:-,p_pending:pending:-:-,-:-:-:-,p_day_done:done:t2:Bej shim mos.,p_fresh:done:t3:-"
	if got != want {
		t.Errorf("records:\n got %s\nwant %s", got, want)
	}
}

// A reviewed AI content report is deleted a year after its review
// (docs/plan/R4.md); one reviewed exactly a year ago, a fresher one and an
// open one, however old, are kept.
func TestReportsReviewedAYearAgoAreDeleted(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 12, 23, 12, 0, 0, 0, time.UTC)
	yearAgo := now.AddDate(-1, 0, 0)
	d.exec(`INSERT INTO "AiReport" (id, "userId", kind, "objectId", "subjectKind", "subjectId", reason, content, "createdAt", "reviewedAt") VALUES
		('r_old', 'mu', 'stylist_answer', 'm1', 'stylist_answer', 'm1', 'wrong', '{"kind":"stylist_answer"}', $1, $2),
		('r_year', 'mu', 'stylist_answer', 'm2', 'stylist_answer', 'm2', 'wrong', '{"kind":"stylist_answer"}', $1, $3),
		('r_fresh', 'mu', 'stylist_answer', 'm3', 'stylist_answer', 'm3', 'wrong', '{"kind":"stylist_answer"}', $1, $4),
		('r_open', 'mu', 'stylist_answer', 'm4', 'stylist_answer', 'm4', 'wrong', '{"kind":"stylist_answer"}', $1, NULL)`,
		yearAgo.AddDate(-1, 0, 0), yearAgo.Add(-time.Second), yearAgo, now.Add(-time.Hour))
	dbtest.SetClock(t, d.pool, now)
	report, err := maintenance.New(d.inZone("America/Los_Angeles")).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if report.OldAiReports != 1 {
		t.Errorf("report %+v", report)
	}
	if got := d.ids(`SELECT string_agg(id, ',' ORDER BY id) FROM "AiReport"`); got != "r_fresh,r_open,r_year" {
		t.Errorf("reports left: %s", got)
	}
}

// The numbers of Telegram's updates are kept for two days: Telegram sends
// an update again for one.
func TestTelegramUpdatesOlderThanTwoDaysAreDeleted(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 12, 29, 12, 0, 0, 0, time.UTC)
	edge := now.Add(-48 * time.Hour)
	d.exec(`INSERT INTO "TelegramUpdate" ("botId", "updateId", "receivedAt") VALUES (42, 1, $1), (42, 2, $2), (42, 3, $3)`,
		edge.Add(-time.Second), edge, now)
	dbtest.SetClock(t, d.pool, now)
	report, err := maintenance.New(d.inZone("America/Los_Angeles")).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if report.OldTelegramUpdates != 1 {
		t.Errorf("report %+v", report)
	}
	if got := d.ids(`SELECT string_agg("updateId"::text, ',' ORDER BY "updateId") FROM "TelegramUpdate"`); got != "2,3" {
		t.Errorf("updates left: %s", got)
	}
}

// An attempt to sign in through the Telegram bot is deleted once its time is
// over, the time of the step it is at; one that waits is kept.
func TestExpiredTelegramSignInsAreDeleted(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 12, 29, 12, 0, 0, 0, time.UTC)
	past, next := now.Add(-time.Millisecond), now.Add(time.Millisecond)
	d.exec(`INSERT INTO "TelegramSignIn" (id, "startHash", "secretHash", language, "openUntil", "telegramId", phone, "codeExpiresAt", "provenUntil")
		SELECT id, sha256(id::bytea), sha256('s'), 'uz', open, 5, CASE WHEN code IS NOT NULL THEN '+998901234567' END, code, proven
		  FROM (VALUES ('open', $2::timestamp, NULL::timestamp, NULL::timestamp), ('open_over', $3, NULL, NULL),
			('code', $1, $2, NULL), ('code_over', $2, $3, NULL),
			('proof', $1, $1, $2), ('proof_over', $2, $2, $3)) AS v (id, open, code, proven)`, past, next, now)
	dbtest.SetClock(t, d.pool, now)
	report, err := maintenance.New(d.inZone("America/Los_Angeles")).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if report.ExpiredTelegramSignIns != 3 {
		t.Errorf("report %+v", report)
	}
	if got := d.ids(`SELECT string_agg(id, ',' ORDER BY id) FROM "TelegramSignIn"`); got != "code,open,proof" {
		t.Errorf("attempts left: %s", got)
	}
}

// So is an attempt to link a Telegram account in the profile; and what was
// sent, or not sent, by the bot is kept a week for the count of the kinds.
func TestTheBotsLinksAndNoticesAreDeleted(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 12, 29, 12, 0, 0, 0, time.UTC)
	past, next := now.Add(-time.Millisecond), now.Add(time.Millisecond)
	for _, id := range []string{"open", "open_over", "code", "code_over"} {
		d.exec(`INSERT INTO "User" (id, email, name, "updatedAt") VALUES ($1, $1 || '@example.uz', 'N', now())`, id)
	}
	d.exec(`INSERT INTO "TelegramLink" ("userId", id, "familyId", "startHash", language, "openUntil", "telegramId", "codeExpiresAt")
		SELECT id, id, id, sha256(id::bytea), 'uz', open, CASE WHEN code IS NOT NULL THEN 5 END, code
		  FROM (VALUES ('open', $2::timestamp, NULL::timestamp), ('open_over', $3, NULL), ('code', $1, $2), ('code_over', $2, $3)) AS v (id, open, code)`, past, next, now)
	week := now.Add(-7 * 24 * time.Hour)
	d.exec(`INSERT INTO "TelegramNotice" ("userId", kind, key, "expiresAt", state, "endedAt")
		VALUES ('open', 'linked', 'old', $1, 'sent', $1), ('open', 'linked', 'new', $1, 'dropped', $2), ('open', 'linked', 'waiting', $1, 'waiting', NULL)`, week.Add(-time.Millisecond), week)
	dbtest.SetClock(t, d.pool, now)
	report, err := maintenance.New(d.inZone("America/Los_Angeles")).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if report.ExpiredTelegramLinks != 2 || report.OldTelegramNotices != 1 {
		t.Errorf("report %+v", report)
	}
	if got := d.ids(`SELECT string_agg(id, ',' ORDER BY id) FROM "TelegramLink"`); got != "code,open" {
		t.Errorf("attempts left: %s", got)
	}
	if got := d.ids(`SELECT string_agg(key, ',' ORDER BY key) FROM "TelegramNotice"`); got != "new,waiting" {
		t.Errorf("notices left: %s", got)
	}
}

// The codes that prove a way to sign in go an hour after they expired, and a
// mail about a change that could not be sent in a day goes too (AP).
func TestOldProofsAndUnsentAccountMailsAreDeleted(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	now := time.Date(2026, 12, 22, 10, 0, 0, 0, time.UTC)
	d.exec(`INSERT INTO "User" (id, email, "updatedAt") VALUES ('ap', 'ap@test.local', $1)`, now)
	d.exec(`INSERT INTO "SessionFamily" (id, "userId", "createdAt", "absoluteExpiresAt") SELECT f, 'ap', $1, $2 FROM unnest(ARRAY['f_old', 'f_new']) f`, now, now.Add(time.Hour))
	d.exec(`INSERT INTO "MethodProof" ("familyId", id, channel, "sentTo", "expiresAt") VALUES
		('f_old', 'p_old', 'email', 'ap@test.local', $1), ('f_new', 'p_new', 'email', 'ap@test.local', $2)`, now.Add(-time.Hour), now.Add(-time.Hour+time.Millisecond))
	d.exec(`INSERT INTO "AccountMail" (id, "userId", kind, "sendTo", "createdAt") VALUES
		('m_old', 'ap', 'telegram_linked', 'ap@test.local', $1), ('m_new', 'ap', 'telegram_linked', 'ap@test.local', $2)`, now.Add(-24*time.Hour), now.Add(-24*time.Hour+time.Millisecond))
	dbtest.SetClock(t, d.pool, now)
	report, err := service(d).Cleanup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if report.ExpiredMethodProofs != 1 || report.UnsentAccountMails != 1 {
		t.Errorf("report %+v", report)
	}
	if got := d.ids(`SELECT (SELECT string_agg(id, ',') FROM "MethodProof") || ',' || (SELECT string_agg(id, ',') FROM "AccountMail")`); got != "p_new,m_new" {
		t.Errorf("left: %s", got)
	}
}

// With PayX every checkout makes an invoice: one nobody paid goes a month
// later with its order; a paid one and Click's stay.
func TestUnpaidPayXInvoicesAMonthOldAreDeletedWithTheirOrders(t *testing.T) {
	t.Parallel()
	d := newDB(t)
	ctx := context.Background()
	add := func(id, provider, orderState string, state, days int) {
		t.Helper()
		d.exec(`INSERT INTO "PaymentOrder" (id, plan, provider, "amountTiyin", state, "createdAt", "expiresAt", "paidAt")
			SELECT $1, 'monthly', $2, 100, $3, atlas_now() - make_interval(days => $4), atlas_now(), CASE WHEN $3 = 'paid' THEN atlas_now() END`, id, provider, orderState, days)
		d.exec(`INSERT INTO "PaymentTransaction" (provider, "externalId", "orderId", "amountTiyin", state, "createTime", "performTime")
			SELECT $2, $1::text, $1::text, 100, $3::smallint, (extract(epoch FROM atlas_now() - make_interval(days => $4)) * 1000)::bigint, CASE WHEN $3::smallint = 2 THEN 5 END`, id, provider, state, days)
	}
	add("old", "payx", "pending", 1, 31)
	add("new", "payx", "pending", 1, 29)
	add("paid", "payx", "paid", 2, 31)
	add("click", "click", "pending", 1, 31)
	report, err := maintenance.New(d.pool).Cleanup(ctx)
	if err != nil || report.StalePayXTransactions != 1 || report.StalePaymentOrders != 1 {
		t.Fatalf("%v, %+v", err, report)
	}
	for _, table := range []string{`SELECT string_agg(id, ',' ORDER BY id) FROM "PaymentOrder"`, `SELECT string_agg("orderId", ',' ORDER BY "orderId") FROM "PaymentTransaction"`} {
		if got := d.ids(table); got != "click,new,paid" {
			t.Errorf("left %s", got)
		}
	}
}
