//go:build integration

package migrations_test

import (
	"context"
	"maps"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/jackc/pgx/v5/stdlib"
	"github.com/pressly/goose/v3"

	"lookly/internal/contracttest"
	"lookly/internal/dbtest"
	"lookly/migrations"
)

// prismaDatabase applies every Prisma migration, in order, each in one
// transaction (as `prisma migrate deploy` does), to a fresh database.
func prismaDatabase(t *testing.T) *pgxpool.Pool {
	t.Helper()
	pool := dbtest.Empty(t)
	dirs, err := filepath.Glob(contracttest.RepoPath("apps/api/testdata/prisma/migrations/*/migration.sql"))
	if err != nil || len(dirs) == 0 {
		t.Fatalf("no Prisma migrations found: %v", err)
	}
	slices.Sort(dirs)
	ctx := context.Background()
	for _, file := range dirs {
		sql, err := os.ReadFile(file)
		if err != nil {
			t.Fatal(err)
		}
		tx, err := pool.Begin(ctx)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := tx.Exec(ctx, string(sql)); err != nil {
			t.Fatalf("%s: %v", filepath.Base(filepath.Dir(file)), err)
		}
		if err := tx.Commit(ctx); err != nil {
			t.Fatal(err)
		}
	}
	return pool
}

func goDatabase(t *testing.T) *pgxpool.Pool {
	t.Helper()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(context.Background(), pool); err != nil {
		t.Fatalf("apply Go migrations: %v", err)
	}
	return pool
}

// provider runs the embedded migrations one version at a time.
func provider(t *testing.T, pool *pgxpool.Pool) *goose.Provider {
	t.Helper()
	db := stdlib.OpenDBFromPool(pool)
	t.Cleanup(func() { _ = db.Close() })
	p, err := goose.NewProvider(goose.DialectPostgres, db, migrations.Files)
	if err != nil {
		t.Fatal(err)
	}
	return p
}

// upTo is a fresh database with the migrations up to and including version.
func upTo(t *testing.T, version int64) *pgxpool.Pool {
	t.Helper()
	pool := dbtest.Empty(t)
	if _, err := provider(t, pool).UpTo(context.Background(), version); err != nil {
		t.Fatalf("migrate up to %d: %v", version, err)
	}
	return pool
}

// The baseline (00001) is the schema Prisma made (ADR 0007); the migrations
// after it change it on purpose, each checked by a test of its own below.
func TestTheBaselineEqualsThePrismaSchema(t *testing.T) {
	t.Parallel()
	prisma := dbtest.Catalog(t, prismaDatabase(t))
	golang := dbtest.Catalog(t, upTo(t, 1))
	if diff := dbtest.Diff(prisma, golang); diff != "" {
		t.Fatalf("the Go baseline differs from the Prisma schema (want = Prisma, got = Go):\n%s", diff)
	}
	// The comparison covers what matters, not an empty catalog.
	for _, want := range []string{
		`table public."Session"`,
		`column public."Session"."familyId"`,
		`index public."IdempotencyKey_userId_route_key_key"`,
		`constraint public."Session"."Session_familyId_fkey"`,
		`function public.atlas_now()`,
		`marker legacyCutoverAt`,
	} {
		if _, ok := golang[want]; !ok {
			t.Errorf("the catalog lacks %s", want)
		}
	}
}

func TestADifferenceIsCaught(t *testing.T) {
	t.Parallel()
	pool := goDatabase(t)
	before := dbtest.Catalog(t, pool)
	ctx := context.Background()
	if _, err := pool.Exec(ctx, `ALTER TABLE "User" ADD COLUMN "nickname" text;
		ALTER TABLE "Session" ALTER COLUMN "lastUsedAt" SET DEFAULT CURRENT_TIMESTAMP;
		CREATE INDEX "Outfit_name_idx" ON "Outfit" ("name");
		ALTER TABLE "Outfit" ADD CONSTRAINT "Outfit_name_check" CHECK (length("name") < 100);
		CREATE OR REPLACE FUNCTION public.atlas_now() RETURNS timestamp(3) LANGUAGE sql STABLE AS $$ SELECT now()::timestamp(3) $$;
		CREATE FUNCTION public.touch() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RETURN NEW; END $$;
		CREATE TRIGGER "User_touch" BEFORE UPDATE ON "User" FOR EACH ROW EXECUTE FUNCTION public.touch();
		INSERT INTO "SystemMarker" ("key", "value") VALUES ('extra', now())`); err != nil {
		t.Fatal(err)
	}
	diff := dbtest.Diff(before, dbtest.Catalog(t, pool))
	for _, want := range []string{
		`column public."User".nickname`, `column public."Session"."lastUsedAt"`, `index public."Outfit_name_idx"`,
		`constraint public."Outfit"."Outfit_name_check"`, `function public.atlas_now()`, `function public.touch()`,
		`trigger public."User"."User_touch"`, `rows public."SystemMarker"`, `marker extra`,
	} {
		if !strings.Contains(diff, want) {
			t.Errorf("diff does not name %s:\n%s", want, diff)
		}
	}
}

func TestApplyingTwiceChangesNothing(t *testing.T) {
	t.Parallel()
	pool := goDatabase(t)
	before := dbtest.Catalog(t, pool)
	if err := migrations.Apply(context.Background(), pool); err != nil {
		t.Fatal(err)
	}
	if diff := dbtest.Diff(before, dbtest.Catalog(t, pool)); diff != "" {
		t.Fatalf("second apply changed the schema:\n%s", diff)
	}
}

// The newest schema is the baseline plus exactly what the migrations after
// it add: nothing of the baseline changed, nothing unlisted appeared.
func TestTheMigrationsAfterTheBaselineAddOnlyWhatTheyDeclare(t *testing.T) {
	t.Parallel()
	want := dbtest.Catalog(t, upTo(t, 1))
	// 00002_app_setting: the settings the admin panel edits (B8), seeded
	// with the support e-mail and the FAQ link.
	maps.Copy(want, map[string]string{
		`table public."AppSetting"`:                        "r",
		`column public."AppSetting".key`:                   "text not null",
		`column public."AppSetting".value`:                 "text not null",
		`column public."AppSetting"."updatedAt"`:           "timestamp with time zone not null default now()",
		`constraint public."AppSetting"."AppSetting_pkey"`: "PRIMARY KEY (key)",
		`index public."AppSetting_pkey"`:                   `CREATE UNIQUE INDEX "AppSetting_pkey" ON public."AppSetting" USING btree (key)`,
		`rows public."AppSetting"`:                         "2",
	})
	// 00003_birth_date_guardian_consent: the optional birth date (no rows
	// change) and the consent box that covers a minor's guardian.
	maps.Copy(want, map[string]string{
		`column public."User"."birthDate"`:                "date",
		`constraint public."User"."User_birthDate_check"`: "CHECK (((\"birthDate\" >= '1900-01-01'::date) AND isfinite(\"birthDate\")))",
		`column public."LegalConsent"."guardianConsent"`:  "boolean not null default false",
	})
	if diff := dbtest.Diff(want, dbtest.Catalog(t, goDatabase(t))); diff != "" {
		t.Fatalf("the newest schema is not the baseline plus the declared changes (want = declared, got = Go):\n%s", diff)
	}
}

func TestTheAppSettingMigrationSeedsThePublicSupportContactsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 2)
	rows, err := pool.Query(ctx, `SELECT key, value, "updatedAt" > now() - interval '1 minute' FROM "AppSetting" ORDER BY key`)
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for rows.Next() {
		var key, value string
		var recent bool
		if err := rows.Scan(&key, &value, &recent); err != nil {
			t.Fatal(err)
		}
		if !recent {
			t.Errorf("%s: updatedAt is not the time of the migration", key)
		}
		got = append(got, key+"="+value)
	}
	if err := rows.Err(); err != nil {
		t.Fatal(err)
	}
	// Both are public on the website already (apps/web/src/lib/contact.ts,
	// the landing page's FAQ anchor); there is no Telegram address yet.
	if want := []string{"support.email=support@lookly.uz", "support.faqUrl=https://lookly.uz/#savollar"}; !slices.Equal(got, want) {
		t.Fatalf("seeded %v, want %v", got, want)
	}
	if _, err := provider(t, pool).DownTo(ctx, 1); err != nil {
		t.Fatalf("roll back to the baseline: %v", err)
	}
	if diff := dbtest.Diff(dbtest.Catalog(t, upTo(t, 1)), dbtest.Catalog(t, pool)); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
}

// 00003 adds the birth date and the guardian's consent to a database that
// already holds accounts and consents: they keep their data, read as "no
// birth date" and "not a guardian's consent"; the lower bound of the date
// holds; rolling back leaves the schema of 00002.
func TestTheBirthDateMigrationKeepsTheAccountsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 2)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now());
		INSERT INTO "LegalConsent" (id, "userId", version, "ageConfirmed") VALUES ('c1', 'u1', 'v1', true)`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 3); err != nil {
		t.Fatalf("migrate up to 3: %v", err)
	}
	var birthDate *time.Time
	var age, guardian bool
	if err := pool.QueryRow(ctx, `SELECT u."birthDate", c."ageConfirmed", c."guardianConsent" FROM "User" u JOIN "LegalConsent" c ON c."userId" = u.id WHERE u.id = 'u1'`).Scan(&birthDate, &age, &guardian); err != nil {
		t.Fatal(err)
	}
	if birthDate != nil || !age || guardian {
		t.Errorf("the existing account reads birthDate %v, ageConfirmed %v, guardianConsent %v; want none, true, false", birthDate, age, guardian)
	}
	if _, err := pool.Exec(ctx, `UPDATE "User" SET "birthDate" = '1900-01-01' WHERE id = 'u1'`); err != nil {
		t.Errorf("1900-01-01 refused: %v", err)
	}
	// 'infinity' is a date to PostgreSQL but not to Go: a row holding it
	// would fail every read of that profile.
	for _, bad := range []string{"1899-12-31", "infinity", "-infinity"} {
		if _, err := pool.Exec(ctx, `UPDATE "User" SET "birthDate" = $1::date WHERE id = 'u1'`, bad); err == nil || !strings.Contains(err.Error(), "User_birthDate_check") {
			t.Errorf("%s: err %v, want the check to refuse it", bad, err)
		}
	}
	if _, err := p.DownTo(ctx, 2); err != nil {
		t.Fatalf("roll back to 00002: %v", err)
	}
	// The schema only: this database holds an account more.
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 2))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	var n int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "User" JOIN "LegalConsent" ON "LegalConsent"."userId" = "User".id`).Scan(&n); err != nil || n != 1 {
		t.Errorf("after the roll back: %d accounts with their consent (%v), want 1", n, err)
	}
}
