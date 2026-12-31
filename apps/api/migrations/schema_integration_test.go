//go:build integration

package migrations_test

import (
	"context"
	"fmt"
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
	// 00004_admin: the admin panel's accounts, sessions and audit log, the AI
	// call records, and the user's block mark (B8).
	maps.Copy(want, map[string]string{
		`column public."AdminAuditLog"."adminEmail"`:                         `text not null`,
		`column public."AdminAuditLog"."adminId"`:                            `text`,
		`column public."AdminAuditLog"."targetId"`:                           `text`,
		`column public."AdminAuditLog"."targetLabel"`:                        `text`,
		`column public."AdminAuditLog"."targetType"`:                         `text`,
		`column public."AdminAuditLog".action`:                               `text not null`,
		`column public."AdminAuditLog".at`:                                   `timestamp with time zone not null default now()`,
		`column public."AdminAuditLog".details`:                              `jsonb not null default '{}'::jsonb`,
		`column public."AdminAuditLog".id`:                                   `bigint not null identity a`,
		`column public."AdminAuditLog".ip`:                                   `text`,
		`column public."AdminSession"."adminId"`:                             `text not null`,
		`column public."AdminSession"."codeAttempts"`:                        `integer not null default 0`,
		`column public."AdminSession"."createdAt"`:                           `timestamp with time zone not null default now()`,
		`column public."AdminSession"."expiresAt"`:                           `timestamp with time zone not null`,
		`column public."AdminSession"."lastSeenAt"`:                          `timestamp with time zone not null default now()`,
		`column public."AdminSession"."revokedAt"`:                           `timestamp with time zone`,
		`column public."AdminSession"."tokenHash"`:                           `bytea not null`,
		`column public."AdminSession".id`:                                    `text not null`,
		`column public."AdminSession".ip`:                                    `text`,
		`column public."AdminSession".stage`:                                 `text not null`,
		`column public."AdminUser"."createdAt"`:                              `timestamp with time zone not null default now()`,
		`column public."AdminUser"."disabledAt"`:                             `timestamp with time zone`,
		`column public."AdminUser"."inviteExpiresAt"`:                        `timestamp with time zone`,
		`column public."AdminUser"."inviteHash"`:                             `bytea`,
		`column public."AdminUser"."lastLoginAt"`:                            `timestamp with time zone`,
		`column public."AdminUser"."passwordHash"`:                           `text`,
		`column public."AdminUser"."totpConfirmedAt"`:                        `timestamp with time zone`,
		`column public."AdminUser"."totpLastStep"`:                           `bigint`,
		`column public."AdminUser"."totpSecret"`:                             `bytea`,
		`column public."AdminUser".email`:                                    `text not null`,
		`column public."AdminUser".id`:                                       `text not null`,
		`column public."AdminUser".name`:                                     `text not null`,
		`column public."AdminUser".role`:                                     `text not null`,
		`column public."AiCall"."costUsd"`:                                   `numeric(14,6)`,
		`column public."AiCall"."errorCode"`:                                 `text`,
		`column public."AiCall"."inputTokens"`:                               `integer`,
		`column public."AiCall"."latencyMs"`:                                 `integer not null`,
		`column public."AiCall"."outputTokens"`:                              `integer`,
		`column public."AiCall".at`:                                          `timestamp with time zone not null default now()`,
		`column public."AiCall".feature`:                                     `text not null`,
		`column public."AiCall".id`:                                          `bigint not null identity a`,
		`column public."AiCall".model`:                                       `text not null`,
		`column public."AiCall".outcome`:                                     `text not null`,
		`column public."AiCall".provider`:                                    `text not null`,
		`column public."User"."blockedAt"`:                                   `timestamp with time zone`,
		`column public."User"."blockedBy"`:                                   `text`,
		`column public."User"."blockedNote"`:                                 `text`,
		`column public."User"."blockedReason"`:                               `text`,
		`constraint public."AdminAuditLog"."AdminAuditLog_adminId_fkey"`:     `FOREIGN KEY ("adminId") REFERENCES "AdminUser"(id) ON UPDATE CASCADE ON DELETE SET NULL`,
		`constraint public."AdminAuditLog"."AdminAuditLog_details_check"`:    `CHECK ((jsonb_typeof(details) = 'object'::text))`,
		`constraint public."AdminAuditLog"."AdminAuditLog_pkey"`:             `PRIMARY KEY (id)`,
		`constraint public."AdminSession"."AdminSession_adminId_fkey"`:       `FOREIGN KEY ("adminId") REFERENCES "AdminUser"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."AdminSession"."AdminSession_codeAttempts_check"`: `CHECK (("codeAttempts" >= 0))`,
		`constraint public."AdminSession"."AdminSession_pkey"`:               `PRIMARY KEY (id)`,
		`constraint public."AdminSession"."AdminSession_stage_check"`:        `CHECK ((stage = ANY (ARRAY['code'::text, 'enrol'::text, 'active'::text])))`,
		`constraint public."AdminUser"."AdminUser_email_check"`:              `CHECK (((email = lower(email)) AND ((length(email) >= 3) AND (length(email) <= 254))))`,
		`constraint public."AdminUser"."AdminUser_invite_check"`:             `CHECK ((("inviteHash" IS NULL) = ("inviteExpiresAt" IS NULL)))`,
		`constraint public."AdminUser"."AdminUser_name_check"`:               `CHECK (((length(name) >= 1) AND (length(name) <= 100)))`,
		`constraint public."AdminUser"."AdminUser_pkey"`:                     `PRIMARY KEY (id)`,
		`constraint public."AdminUser"."AdminUser_role_check"`:               `CHECK ((role = ANY (ARRAY['super_admin'::text, 'admin'::text])))`,
		`constraint public."AdminUser"."AdminUser_totp_check"`:               `CHECK ((("totpConfirmedAt" IS NULL) OR ("totpSecret" IS NOT NULL)))`,
		`constraint public."AiCall"."AiCall_costUsd_check"`:                  `CHECK ((("costUsd" IS NULL) OR ("costUsd" >= (0)::numeric)))`,
		`constraint public."AiCall"."AiCall_latencyMs_check"`:                `CHECK (("latencyMs" >= 0))`,
		`constraint public."AiCall"."AiCall_pkey"`:                           `PRIMARY KEY (id)`,
		`constraint public."AiCall"."AiCall_tokens_check"`:                   `CHECK (((("inputTokens" IS NULL) OR ("inputTokens" >= 0)) AND (("outputTokens" IS NULL) OR ("outputTokens" >= 0))))`,
		`constraint public."User"."User_block_check"`:                        `CHECK (((("blockedAt" IS NULL) AND ("blockedReason" IS NULL) AND ("blockedNote" IS NULL) AND ("blockedBy" IS NULL)) OR (("blockedAt" IS NOT NULL) AND ("blockedReason" IS NOT NULL) AND ("blockedReason" = ANY (ARRAY['spam'::text, 'abuse'::text, 'security'::text, 'other'::text])) AND (("blockedNote" IS NULL) OR (length("blockedNote") <= 500)))))`,
		`constraint public."User"."User_blockedBy_fkey"`:                     `FOREIGN KEY ("blockedBy") REFERENCES "AdminUser"(id) ON UPDATE CASCADE ON DELETE SET NULL`,
		`index public."AdminAuditLog_action_at_idx"`:                         `CREATE INDEX "AdminAuditLog_action_at_idx" ON public."AdminAuditLog" USING btree (action, at DESC)`,
		`index public."AdminAuditLog_adminId_at_idx"`:                        `CREATE INDEX "AdminAuditLog_adminId_at_idx" ON public."AdminAuditLog" USING btree ("adminId", at DESC)`,
		`index public."AdminAuditLog_at_idx"`:                                `CREATE INDEX "AdminAuditLog_at_idx" ON public."AdminAuditLog" USING btree (at DESC, id DESC)`,
		`index public."AdminAuditLog_pkey"`:                                  `CREATE UNIQUE INDEX "AdminAuditLog_pkey" ON public."AdminAuditLog" USING btree (id)`,
		`index public."AdminAuditLog_targetLabel_idx"`:                       `CREATE INDEX "AdminAuditLog_targetLabel_idx" ON public."AdminAuditLog" USING btree ("targetLabel")`,
		`index public."AdminSession_adminId_idx"`:                            `CREATE INDEX "AdminSession_adminId_idx" ON public."AdminSession" USING btree ("adminId")`,
		`index public."AdminSession_expiresAt_idx"`:                          `CREATE INDEX "AdminSession_expiresAt_idx" ON public."AdminSession" USING btree ("expiresAt")`,
		`index public."AdminSession_pkey"`:                                   `CREATE UNIQUE INDEX "AdminSession_pkey" ON public."AdminSession" USING btree (id)`,
		`index public."AdminSession_tokenHash_key"`:                          `CREATE UNIQUE INDEX "AdminSession_tokenHash_key" ON public."AdminSession" USING btree ("tokenHash")`,
		`index public."AdminUser_email_key"`:                                 `CREATE UNIQUE INDEX "AdminUser_email_key" ON public."AdminUser" USING btree (email)`,
		`index public."AdminUser_inviteHash_key"`:                            `CREATE UNIQUE INDEX "AdminUser_inviteHash_key" ON public."AdminUser" USING btree ("inviteHash")`,
		`index public."AdminUser_pkey"`:                                      `CREATE UNIQUE INDEX "AdminUser_pkey" ON public."AdminUser" USING btree (id)`,
		`index public."AiCall_at_idx"`:                                       `CREATE INDEX "AiCall_at_idx" ON public."AiCall" USING btree (at)`,
		`index public."AiCall_pkey"`:                                         `CREATE UNIQUE INDEX "AiCall_pkey" ON public."AiCall" USING btree (id)`,
		`rows public."AdminAuditLog"`:                                        `0`,
		`rows public."AdminSession"`:                                         `0`,
		`rows public."AdminUser"`:                                            `0`,
		`rows public."AiCall"`:                                               `0`,
		`table public."AdminAuditLog"`:                                       `r`,
		`table public."AdminAuditLog_id_seq"`:                                `S`,
		`table public."AdminSession"`:                                        `r`,
		`table public."AdminUser"`:                                           `r`,
		`table public."AiCall"`:                                              `r`,
		`table public."AiCall_id_seq"`:                                       `S`,
	})
	// 00005_ai_call_failures_index: the AI centre's last failed calls.
	maps.Copy(want, map[string]string{
		`index public."AiCall_failed_at_idx"`: `CREATE INDEX "AiCall_failed_at_idx" ON public."AiCall" USING btree (at DESC, id DESC) WHERE (outcome <> 'ok'::text)`,
	})
	// 00006_outfit_generations: a record of each outfit generation, and the
	// stylist conversations found by their user.
	maps.Copy(want, map[string]string{
		`column public."OutfitGeneration"."userId"`:                             `text not null`,
		`column public."OutfitGeneration".at`:                                   `timestamp with time zone not null default now()`,
		`column public."OutfitGeneration".id`:                                   `bigint not null identity a`,
		`column public."OutfitGeneration".occasion`:                             `text`,
		`column public."OutfitGeneration".outfits`:                              `integer not null`,
		`constraint public."OutfitGeneration"."OutfitGeneration_outfits_check"`: `CHECK ((outfits >= 0))`,
		`constraint public."OutfitGeneration"."OutfitGeneration_pkey"`:          `PRIMARY KEY (id)`,
		`constraint public."OutfitGeneration"."OutfitGeneration_userId_fkey"`:   `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`index public."AiConversation_userId_idx"`:                              `CREATE INDEX "AiConversation_userId_idx" ON public."AiConversation" USING btree ("userId")`,
		`index public."OutfitGeneration_at_idx"`:                                `CREATE INDEX "OutfitGeneration_at_idx" ON public."OutfitGeneration" USING btree (at)`,
		`index public."OutfitGeneration_pkey"`:                                  `CREATE UNIQUE INDEX "OutfitGeneration_pkey" ON public."OutfitGeneration" USING btree (id)`,
		`index public."OutfitGeneration_userId_idx"`:                            `CREATE INDEX "OutfitGeneration_userId_idx" ON public."OutfitGeneration" USING btree ("userId")`,
		`rows public."OutfitGeneration"`:                                        `0`,
		`table public."OutfitGeneration"`:                                       `r`,
		`table public."OutfitGeneration_id_seq"`:                                `S`,
	})
	// 00007_dashboard_indexes: the dashboard's counts by creation time.
	maps.Copy(want, map[string]string{
		`index public."AiMessage_createdAt_idx"`:    `CREATE INDEX "AiMessage_createdAt_idx" ON public."AiMessage" USING btree ("createdAt")`,
		`index public."Outfit_createdAt_idx"`:       `CREATE INDEX "Outfit_createdAt_idx" ON public."Outfit" USING btree ("createdAt")`,
		`index public."Session_createdAt_idx"`:      `CREATE INDEX "Session_createdAt_idx" ON public."Session" USING btree ("createdAt")`,
		`index public."User_createdAt_idx"`:         `CREATE INDEX "User_createdAt_idx" ON public."User" USING btree ("createdAt")`,
		`index public."WardrobeItem_createdAt_idx"`: `CREATE INDEX "WardrobeItem_createdAt_idx" ON public."WardrobeItem" USING btree ("createdAt")`,
	})
	// 00008_active_days_saved_at: the active days, when an outfit was
	// saved; the creation-time indexes of "Session" and "Outfit" go.
	delete(want, `index public."Session_createdAt_idx"`)
	delete(want, `index public."Outfit_createdAt_idx"`)
	maps.Copy(want, map[string]string{
		`column public."Outfit"."savedAt"`:                              `timestamp with time zone`,
		`column public."UserActiveDay"."firstAt"`:                       `timestamp with time zone not null`,
		`column public."UserActiveDay"."userId"`:                        `text not null`,
		`column public."UserActiveDay".day`:                             `date not null`,
		`constraint public."Outfit"."Outfit_savedAt_check"`:             `CHECK (("isSaved" = ("savedAt" IS NOT NULL)))`,
		`constraint public."UserActiveDay"."UserActiveDay_pkey"`:        `PRIMARY KEY ("userId", day)`,
		`constraint public."UserActiveDay"."UserActiveDay_userId_fkey"`: `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`index public."Outfit_savedAt_idx"`:                             `CREATE INDEX "Outfit_savedAt_idx" ON public."Outfit" USING btree ("savedAt")`,
		`index public."UserActiveDay_day_idx"`:                          `CREATE INDEX "UserActiveDay_day_idx" ON public."UserActiveDay" USING btree (day)`,
		`index public."UserActiveDay_firstAt_idx"`:                      `CREATE INDEX "UserActiveDay_firstAt_idx" ON public."UserActiveDay" USING btree ("firstAt")`,
		`index public."UserActiveDay_pkey"`:                             `CREATE UNIQUE INDEX "UserActiveDay_pkey" ON public."UserActiveDay" USING btree ("userId", day)`,
		`rows public."UserActiveDay"`:                                   `0`,
		`table public."UserActiveDay"`:                                  `r`,
	})
	// 00009_feedback_index: the outfit statistics' feedback by time.
	want[`index public."OutfitFeedback_createdAt_idx"`] = `CREATE INDEX "OutfitFeedback_createdAt_idx" ON public."OutfitFeedback" USING btree ("createdAt")`
	// 00010_client_error: the stored client error reports.
	maps.Copy(want, map[string]string{
		`column public."ClientError"."appVersion"`:                     `text not null`,
		`column public."ClientError"."errorType"`:                      `text not null`,
		`column public."ClientError"."occurredAt"`:                     `timestamp with time zone`,
		`column public."ClientError"."osVersion"`:                      `text`,
		`column public."ClientError".at`:                               `timestamp with time zone not null default now()`,
		`column public."ClientError".fatal`:                            `boolean not null`,
		`column public."ClientError".id`:                               `bigint not null identity a`,
		`column public."ClientError".kind`:                             `text not null`,
		`column public."ClientError".message`:                          `text not null`,
		`column public."ClientError".platform`:                         `text not null`,
		`column public."ClientError".route`:                            `text`,
		`constraint public."ClientError"."ClientError_pkey"`:           `PRIMARY KEY (id)`,
		`constraint public."ClientError"."ClientError_platform_check"`: `CHECK ((platform = ANY (ARRAY['android'::text, 'ios'::text, 'web'::text])))`,
		`index public."ClientError_at_idx"`:                            `CREATE INDEX "ClientError_at_idx" ON public."ClientError" USING btree (at)`,
		`index public."ClientError_pkey"`:                              `CREATE UNIQUE INDEX "ClientError_pkey" ON public."ClientError" USING btree (id)`,
		`rows public."ClientError"`:                                    `0`,
		`table public."ClientError"`:                                   `r`,
		`table public."ClientError_id_seq"`:                            `S`,
	})
	// 00011_phone_sign_in: phone-only accounts (no e-mail, no password) and
	// the SMS codes (B9).
	maps.Copy(want, map[string]string{
		`column public."User".email`:                               `text`,
		`column public."User"."passwordHash"`:                      `text`,
		`column public."User".phone`:                               `text`,
		`constraint public."User"."User_identity_check"`:           `CHECK (((email IS NOT NULL) OR (phone IS NOT NULL)))`,
		`constraint public."User"."User_password_check"`:           `CHECK (((email IS NULL) = ("passwordHash" IS NULL)))`,
		`constraint public."User"."User_phone_check"`:              `CHECK ((phone ~ '^\+998[0-9]{9}$'::text))`,
		`index public."User_phone_key"`:                            `CREATE UNIQUE INDEX "User_phone_key" ON public."User" USING btree (phone)`,
		`column public."PhoneCode"."codeHash"`:                     `text not null`,
		`column public."PhoneCode"."expiresAt"`:                    `timestamp(3) without time zone not null`,
		`column public."PhoneCode"."sentAt"`:                       `timestamp(3) without time zone not null`,
		`column public."PhoneCode"."userId"`:                       `text`,
		`column public."PhoneCode".attempts`:                       `integer not null default 0`,
		`column public."PhoneCode".id`:                             `text not null`,
		`column public."PhoneCode".ip`:                             `text`,
		`column public."PhoneCode".phone`:                          `text not null`,
		`column public."PhoneCode".purpose`:                        `text not null`,
		`constraint public."PhoneCode"."PhoneCode_attempts_check"`: `CHECK ((attempts >= 0))`,
		`constraint public."PhoneCode"."PhoneCode_phone_check"`:    `CHECK ((phone ~ '^\+998[0-9]{9}$'::text))`,
		`constraint public."PhoneCode"."PhoneCode_pkey"`:           `PRIMARY KEY (id)`,
		`constraint public."PhoneCode"."PhoneCode_purpose_check"`:  `CHECK ((purpose = ANY (ARRAY['sign_in'::text, 'link'::text])))`,
		`constraint public."PhoneCode"."PhoneCode_userId_fkey"`:    `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."PhoneCode"."PhoneCode_user_check"`:     `CHECK (((purpose = 'link'::text) = ("userId" IS NOT NULL)))`,
		`index public."PhoneCode_expiresAt_idx"`:                   `CREATE INDEX "PhoneCode_expiresAt_idx" ON public."PhoneCode" USING btree ("expiresAt")`,
		`index public."PhoneCode_link_key"`:                        `CREATE UNIQUE INDEX "PhoneCode_link_key" ON public."PhoneCode" USING btree ("userId") WHERE (purpose = 'link'::text)`,
		`index public."PhoneCode_pkey"`:                            `CREATE UNIQUE INDEX "PhoneCode_pkey" ON public."PhoneCode" USING btree (id)`,
		`index public."PhoneCode_sign_in_key"`:                     `CREATE UNIQUE INDEX "PhoneCode_sign_in_key" ON public."PhoneCode" USING btree (phone) WHERE (purpose = 'sign_in'::text)`,
		`rows public."PhoneCode"`:                                  `0`,
		`table public."PhoneCode"`:                                 `r`,
	})
	// 00012_outfit_calendar: the outfit calendar, one outfit per user and
	// day (G3).
	maps.Copy(want, map[string]string{
		`column public."OutfitDay"."outfitId"`:                    `text not null`,
		`column public."OutfitDay"."updatedAt"`:                   `timestamp(3) without time zone not null default atlas_now()`,
		`column public."OutfitDay"."userId"`:                      `text not null`,
		`column public."OutfitDay".day`:                           `date not null`,
		`column public."OutfitDay".worn`:                          `boolean not null`,
		`constraint public."OutfitDay"."OutfitDay_outfitId_fkey"`: `FOREIGN KEY ("outfitId") REFERENCES "Outfit"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."OutfitDay"."OutfitDay_pkey"`:          `PRIMARY KEY ("userId", day)`,
		`constraint public."OutfitDay"."OutfitDay_userId_fkey"`:   `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`index public."OutfitDay_outfitId_idx"`:                   `CREATE INDEX "OutfitDay_outfitId_idx" ON public."OutfitDay" USING btree ("outfitId")`,
		`index public."OutfitDay_pkey"`:                           `CREATE UNIQUE INDEX "OutfitDay_pkey" ON public."OutfitDay" USING btree ("userId", day)`,
		`rows public."OutfitDay"`:                                 `0`,
		`table public."OutfitDay"`:                                `r`,
	})
	// 00013_wardrobe_owner_indexes: one user's items in the list's order and
	// in the engine's (F1.2).
	maps.Copy(want, map[string]string{
		`index public."WardrobeItem_userId_createdAt_id_idx"`: `CREATE INDEX "WardrobeItem_userId_createdAt_id_idx" ON public."WardrobeItem" USING btree ("userId", "createdAt", id)`,
		`index public."WardrobeItem_userId_id_idx"`:           `CREATE INDEX "WardrobeItem_userId_id_idx" ON public."WardrobeItem" USING btree ("userId", id)`,
	})
	// 00014_wardrobe_upload: an accepted upload until its analysis is done
	// (B12 part 1).
	maps.Copy(want, map[string]string{
		`column public."WardrobeUpload"."chargedDay"`:                        `date`,
		`column public."WardrobeUpload"."createdAt"`:                         `timestamp(3) without time zone not null default atlas_now()`,
		`column public."WardrobeUpload"."displayKey"`:                        `text not null`,
		`column public."WardrobeUpload"."hintName"`:                          `text not null`,
		`column public."WardrobeUpload"."mimeType"`:                          `text not null`,
		`column public."WardrobeUpload"."storageKey"`:                        `text not null`,
		`column public."WardrobeUpload"."thumbnailKey"`:                      `text not null`,
		`column public."WardrobeUpload"."updatedAt"`:                         `timestamp(3) without time zone not null default atlas_now()`,
		`column public."WardrobeUpload"."userId"`:                            `text not null`,
		`column public."WardrobeUpload".bytes`:                               `integer not null`,
		`column public."WardrobeUpload".height`:                              `integer not null`,
		`column public."WardrobeUpload".id`:                                  `text not null`,
		`column public."WardrobeUpload".reason`:                              `text`,
		`column public."WardrobeUpload".sample`:                              `bytea not null`,
		`column public."WardrobeUpload".sha256`:                              `text not null`,
		`column public."WardrobeUpload".state`:                               `text not null`,
		`column public."WardrobeUpload".width`:                               `integer not null`,
		`constraint public."WardrobeUpload"."WardrobeUpload_hintName_check"`: `CHECK ((char_length("hintName") <= 255))`,
		`constraint public."WardrobeUpload"."WardrobeUpload_pkey"`:           `PRIMARY KEY (id)`,
		`constraint public."WardrobeUpload"."WardrobeUpload_sample_check"`:   `CHECK ((octet_length(sample) = 3072))`,
		`constraint public."WardrobeUpload"."WardrobeUpload_reason_check"`:   `CHECK ((((state = 'analysing'::text) AND (reason IS NULL)) OR ((state = 'failed'::text) AND (reason IS NOT NULL) AND (reason = 'ai_unavailable'::text)) OR ((state = 'rejected'::text) AND (reason IS NOT NULL) AND (reason = ANY (ARRAY['multiple_garments'::text, 'no_garment'::text, 'unclear'::text, 'image_rejected'::text])))))`,
		`constraint public."WardrobeUpload"."WardrobeUpload_state_check"`:    `CHECK ((state = ANY (ARRAY['analysing'::text, 'failed'::text, 'rejected'::text])))`,
		`constraint public."WardrobeUpload"."WardrobeUpload_userId_fkey"`:    `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`index public."WardrobeUpload_pkey"`:                                 `CREATE UNIQUE INDEX "WardrobeUpload_pkey" ON public."WardrobeUpload" USING btree (id)`,
		`index public."WardrobeUpload_rejected_updatedAt_idx"`:               `CREATE INDEX "WardrobeUpload_rejected_updatedAt_idx" ON public."WardrobeUpload" USING btree ("updatedAt") WHERE (state = 'rejected'::text)`,
		`index public."WardrobeUpload_userId_createdAt_id_idx"`:              `CREATE INDEX "WardrobeUpload_userId_createdAt_id_idx" ON public."WardrobeUpload" USING btree ("userId", "createdAt", id)`,
		`rows public."WardrobeUpload"`:                                       `0`,
		`table public."WardrobeUpload"`:                                      `r`,
	})
	// 00015_stylist_reply: the state of the stylist's answer to a user's
	// message, prepared by a job (B12 part 2).
	maps.Copy(want, map[string]string{
		`column public."AiMessage"."askedAt"`:                        `timestamp(3) without time zone`,
		`column public."AiMessage"."chargedDay"`:                     `date`,
		`column public."AiMessage"."replyReason"`:                    `text`,
		`column public."AiMessage"."replyState"`:                     `text`,
		`constraint public."AiMessage"."AiMessage_replyState_check"`: `CHECK ((((role = 'user'::text) AND ("replyState" IS NOT NULL) AND ((("replyState" = 'answering'::text) AND ("replyReason" IS NULL) AND ("askedAt" IS NOT NULL)) OR (("replyState" = 'answered'::text) AND ("replyReason" IS NULL) AND ("chargedDay" IS NULL)) OR (("replyState" = 'failed'::text) AND ("replyReason" IS NOT NULL) AND ("replyReason" = ANY (ARRAY['ai_unavailable'::text, 'stylist_disabled'::text])) AND ("chargedDay" IS NULL)))) OR ((role <> 'user'::text) AND ("replyState" IS NULL) AND ("replyReason" IS NULL) AND ("chargedDay" IS NULL) AND ("askedAt" IS NULL))))`,
		`index public."AiMessage_answering_askedAt_idx"`:             `CREATE INDEX "AiMessage_answering_askedAt_idx" ON public."AiMessage" USING btree ("askedAt") WHERE ("replyState" = 'answering'::text)`,
	})
	// 00016_outfit_pick: the stylist's choice among a generation's outfits,
	// asked by a job (B12 part 2).
	maps.Copy(want, map[string]string{
		`column public."OutfitGeneration"."chargedDay"`:                      `date`,
		`column public."OutfitGeneration"."pickAsk"`:                         `jsonb`,
		`column public."OutfitGeneration"."pickExplanation"`:                 `text`,
		`column public."OutfitGeneration"."pickId"`:                          `text`,
		`column public."OutfitGeneration"."pickReason"`:                      `text`,
		`column public."OutfitGeneration"."pickState"`:                       `text`,
		`column public."OutfitGeneration"."pickTempId"`:                      `text`,
		`constraint public."OutfitGeneration"."OutfitGeneration_pick_check"`: pickCheck,
		`index public."OutfitGeneration_pending_at_idx"`:                     `CREATE INDEX "OutfitGeneration_pending_at_idx" ON public."OutfitGeneration" USING btree (at) WHERE ("pickState" = 'pending'::text)`,
		`index public."OutfitGeneration_pickId_key"`:                         `CREATE UNIQUE INDEX "OutfitGeneration_pickId_key" ON public."OutfitGeneration" USING btree ("pickId")`,
		`index public."OutfitGeneration_pick_ended_at_idx"`:                  `CREATE INDEX "OutfitGeneration_pick_ended_at_idx" ON public."OutfitGeneration" USING btree (at) WHERE ("pickState" = ANY (ARRAY['done'::text, 'none'::text]))`,
	})
	// 00017_email_code: the e-mail codes and the confirmed address (B9,
	// docs/plan/B9-email.md).
	maps.Copy(want, map[string]string{
		`column public."User"."emailVerifiedAt"`:                   `timestamp(3) without time zone`,
		`constraint public."User"."User_emailVerifiedAt_check"`:    `CHECK ((("emailVerifiedAt" IS NULL) OR (email IS NOT NULL)))`,
		`column public."EmailCode"."codeHash"`:                     `text`,
		`column public."EmailCode"."createdAt"`:                    `timestamp(3) without time zone not null default atlas_now()`,
		`column public."EmailCode"."expiresAt"`:                    `timestamp(3) without time zone not null`,
		`column public."EmailCode"."sentAt"`:                       `timestamp(3) without time zone`,
		`column public."EmailCode"."userId"`:                       `text`,
		`column public."EmailCode".attempts`:                       `integer not null default 0`,
		`column public."EmailCode".email`:                          `text not null`,
		`column public."EmailCode".id`:                             `text not null`,
		`column public."EmailCode".ip`:                             `text`,
		`column public."EmailCode".purpose`:                        `text not null`,
		`constraint public."EmailCode"."EmailCode_attempts_check"`: `CHECK ((attempts >= 0))`,
		`constraint public."EmailCode"."EmailCode_email_check"`:    `CHECK (((email <> ''::text) AND (email = lower(btrim(email)))))`,
		`constraint public."EmailCode"."EmailCode_pkey"`:           `PRIMARY KEY (id)`,
		`constraint public."EmailCode"."EmailCode_purpose_check"`:  `CHECK ((purpose = ANY (ARRAY['register'::text, 'reset'::text])))`,
		`constraint public."EmailCode"."EmailCode_userId_fkey"`:    `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."EmailCode"."EmailCode_user_check"`:     `CHECK (((purpose = 'reset'::text) = ("userId" IS NOT NULL)))`,
		`index public."EmailCode_expiresAt_idx"`:                   `CREATE INDEX "EmailCode_expiresAt_idx" ON public."EmailCode" USING btree ("expiresAt")`,
		`index public."EmailCode_pkey"`:                            `CREATE UNIQUE INDEX "EmailCode_pkey" ON public."EmailCode" USING btree (id)`,
		`index public."EmailCode_purpose_email_key"`:               `CREATE UNIQUE INDEX "EmailCode_purpose_email_key" ON public."EmailCode" USING btree (purpose, email)`,
		`index public."EmailCode_userId_idx"`:                      `CREATE INDEX "EmailCode_userId_idx" ON public."EmailCode" USING btree ("userId")`,
		`rows public."EmailCode"`:                                  `0`,
		`table public."EmailCode"`:                                 `r`,
	})
	// 00018_ai_report: the AI content reports and the outfits' stylist mark
	// (R4, docs/plan/R4.md).
	maps.Copy(want, map[string]string{
		`column public."Outfit"."stylistSource"`:                  `text`,
		`column public."Outfit"."stylistSourceId"`:                `text`,
		`constraint public."Outfit"."Outfit_stylistSource_check"`: `CHECK (((("stylistSource" IS NULL) AND ("stylistSourceId" IS NULL)) OR (("stylistSource" IS NOT NULL) AND ("stylistSource" = ANY (ARRAY['stylist_answer'::text, 'outfit_choice'::text])) AND ("stylistSourceId" IS NOT NULL) AND ((char_length("stylistSourceId") >= 1) AND (char_length("stylistSourceId") <= 64)))))`,
		`column public."AiReport"."createdAt"`:                    `timestamp with time zone not null`,
		`column public."AiReport"."objectId"`:                     `text not null`,
		`column public."AiReport"."reviewedAt"`:                   `timestamp with time zone`,
		`column public."AiReport"."reviewedBy"`:                   `text`,
		`column public."AiReport"."subjectAt"`:                    `timestamp(3) without time zone`,
		`column public."AiReport"."subjectId"`:                    `text not null`,
		`column public."AiReport"."subjectKind"`:                  `text not null`,
		`column public."AiReport"."userId"`:                       `text not null`,
		`column public."AiReport".content`:                        `jsonb not null`,
		`column public."AiReport".id`:                             `text not null`,
		`column public."AiReport".kind`:                           `text not null`,
		`column public."AiReport".note`:                           `text`,
		`column public."AiReport".reason`:                         `text not null`,
		`constraint public."AiReport"."AiReport_content_check"`:   `CHECK (((jsonb_typeof(content) = 'object'::text) AND ((content ->> 'kind'::text) = kind)))`,
		`constraint public."AiReport"."AiReport_ids_check"`:       `CHECK ((((char_length("objectId") >= 1) AND (char_length("objectId") <= 64)) AND ((char_length("subjectId") >= 1) AND (char_length("subjectId") <= 64))))`,
		`constraint public."AiReport"."AiReport_kind_check"`:      `CHECK ((((kind = 'stylist_answer'::text) AND ("subjectKind" = 'stylist_answer'::text)) OR ((kind = 'outfit_choice'::text) AND ("subjectKind" = 'outfit_choice'::text)) OR ((kind = 'saved_outfit'::text) AND ("subjectKind" = ANY (ARRAY['stylist_answer'::text, 'outfit_choice'::text]))) OR ((kind = 'color_profile'::text) AND ("subjectKind" = 'color_profile'::text))))`,
		`constraint public."AiReport"."AiReport_note_check"`:      `CHECK (((note IS NULL) OR ((char_length(note) >= 1) AND (char_length(note) <= 500))))`,
		`constraint public."AiReport"."AiReport_pkey"`:            `PRIMARY KEY (id)`,
		`constraint public."AiReport"."AiReport_reason_check"`:    `CHECK ((reason = ANY (ARRAY['offensive'::text, 'dangerous'::text, 'wrong'::text, 'other'::text])))`,
		`constraint public."AiReport"."AiReport_review_check"`:    `CHECK ((("reviewedAt" IS NOT NULL) OR ("reviewedBy" IS NULL)))`,
		`constraint public."AiReport"."AiReport_reviewedBy_fkey"`: `FOREIGN KEY ("reviewedBy") REFERENCES "AdminUser"(id) ON UPDATE CASCADE ON DELETE SET NULL`,
		`constraint public."AiReport"."AiReport_subjectAt_check"`: `CHECK ((("subjectKind" = 'color_profile'::text) = ("subjectAt" IS NOT NULL)))`,
		`constraint public."AiReport"."AiReport_userId_fkey"`:     `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`index public."AiReport_createdAt_id_idx"`:                `CREATE INDEX "AiReport_createdAt_id_idx" ON public."AiReport" USING btree ("createdAt" DESC, id DESC)`,
		`index public."AiReport_open_createdAt_id_idx"`:           `CREATE INDEX "AiReport_open_createdAt_id_idx" ON public."AiReport" USING btree ("createdAt" DESC, id DESC) WHERE ("reviewedAt" IS NULL)`,
		`index public."AiReport_pkey"`:                            `CREATE UNIQUE INDEX "AiReport_pkey" ON public."AiReport" USING btree (id)`,
		`index public."AiReport_reviewedAt_idx"`:                  `CREATE INDEX "AiReport_reviewedAt_idx" ON public."AiReport" USING btree ("reviewedAt") WHERE ("reviewedAt" IS NOT NULL)`,
		`index public."AiReport_subject_key"`:                     `CREATE UNIQUE INDEX "AiReport_subject_key" ON public."AiReport" USING btree ("userId", "subjectKind", "subjectId", "subjectAt") NULLS NOT DISTINCT`,
		`index public."AiReport_userId_createdAt_idx"`:            `CREATE INDEX "AiReport_userId_createdAt_idx" ON public."AiReport" USING btree ("userId", "createdAt")`,
		`rows public."AiReport"`:                                  `0`,
		`table public."AiReport"`:                                 `r`,
	})
	// 00019_user_language: the three languages of the app (B10,
	// docs/plan/B10.md).
	maps.Copy(want, map[string]string{
		`constraint public."UserPreferences"."UserPreferences_language_check"`: `CHECK ((language = ANY (ARRAY['uz'::text, 'en'::text, 'ru'::text])))`,
	})
	// 00020_premium: subscriptions, store accounts, their history, the website's
	// orders and the providers' transactions (B11, docs/plan/B11.md).
	maps.Copy(want, map[string]string{
		`column public."PaymentOrder"."amountTiyin"`:                                    `bigint not null`,
		`column public."PaymentOrder"."cancelledAt"`:                                    `timestamp with time zone`,
		`column public."PaymentOrder"."createdAt"`:                                      `timestamp with time zone not null`,
		`column public."PaymentOrder"."expiresAt"`:                                      `timestamp with time zone not null`,
		`column public."PaymentOrder"."paidAt"`:                                         `timestamp with time zone`,
		`column public."PaymentOrder"."subscriptionId"`:                                 `text`,
		`column public."PaymentOrder"."userId"`:                                         `text`,
		`column public."PaymentOrder".id`:                                               `text not null`,
		`column public."PaymentOrder".plan`:                                             `text not null`,
		`column public."PaymentOrder".provider`:                                         `text not null`,
		`column public."PaymentOrder".state`:                                            `text not null`,
		`column public."PaymentTransaction"."amountTiyin"`:                              `bigint not null`,
		`column public."PaymentTransaction"."cancelTime"`:                               `bigint`,
		`column public."PaymentTransaction"."createTime"`:                               `bigint not null`,
		`column public."PaymentTransaction"."externalId"`:                               `text not null`,
		`column public."PaymentTransaction"."orderId"`:                                  `text not null`,
		`column public."PaymentTransaction"."performTime"`:                              `bigint`,
		`column public."PaymentTransaction"."providerTime"`:                             `bigint`,
		`column public."PaymentTransaction".id`:                                         `bigint not null identity a`,
		`column public."PaymentTransaction".provider`:                                   `text not null`,
		`column public."PaymentTransaction".reason`:                                     `integer`,
		`column public."PaymentTransaction".state`:                                      `smallint not null`,
		`column public."Subscription"."autoRenew"`:                                      `boolean not null default false`,
		`column public."Subscription"."createdAt"`:                                      `timestamp with time zone not null`,
		`column public."Subscription"."endsAt"`:                                         `timestamp with time zone not null`,
		`column public."Subscription"."externalId"`:                                     `text`,
		`column public."Subscription"."productId"`:                                      `text`,
		`column public."Subscription"."revokedAt"`:                                      `timestamp with time zone`,
		`column public."Subscription"."startsAt"`:                                       `timestamp with time zone not null`,
		`column public."Subscription"."storeSignedAt"`:                                  `timestamp with time zone`,
		`column public."Subscription"."storeState"`:                                     `text`,
		`column public."Subscription"."updatedAt"`:                                      `timestamp with time zone not null`,
		`column public."Subscription"."userId"`:                                         `text not null`,
		`column public."Subscription".id`:                                               `text not null`,
		`column public."Subscription".plan`:                                             `text not null`,
		`column public."Subscription".source`:                                           `text not null`,
		`column public."Subscription".state`:                                            `text not null`,
		`column public."SubscriptionAccount"."createdAt"`:                               `timestamp with time zone not null`,
		`column public."SubscriptionAccount"."storeToken"`:                              `uuid not null`,
		`column public."SubscriptionAccount"."userId"`:                                  `text not null`,
		`column public."SubscriptionEvent"."endsAt"`:                                    `timestamp with time zone`,
		`column public."SubscriptionEvent"."subscriptionId"`:                            `text`,
		`column public."SubscriptionEvent"."userId"`:                                    `text not null`,
		`column public."SubscriptionEvent".charge`:                                      `text`,
		`column public."SubscriptionEvent".paid`:                                        `boolean not null default false`,
		`column public."SubscriptionEvent".at`:                                          `timestamp with time zone not null`,
		`column public."SubscriptionEvent".id`:                                          `text not null`,
		`column public."SubscriptionEvent".kind`:                                        `text not null`,
		`column public."SubscriptionEvent".source`:                                      `text not null`,
		`constraint public."PaymentOrder"."PaymentOrder_amount_check"`:                  `CHECK (("amountTiyin" > 0))`,
		`constraint public."PaymentOrder"."PaymentOrder_pkey"`:                          `PRIMARY KEY (id)`,
		`constraint public."PaymentOrder"."PaymentOrder_plan_check"`:                    `CHECK ((plan = ANY (ARRAY['monthly'::text, 'yearly'::text])))`,
		`constraint public."PaymentOrder"."PaymentOrder_provider_check"`:                `CHECK ((provider = ANY (ARRAY['click'::text, 'payme'::text])))`,
		`constraint public."PaymentOrder"."PaymentOrder_state_check"`:                   `CHECK ((((state = 'pending'::text) AND ("paidAt" IS NULL) AND ("cancelledAt" IS NULL)) OR ((state = 'paid'::text) AND ("paidAt" IS NOT NULL) AND ("cancelledAt" IS NULL)) OR ((state = 'cancelled'::text) AND ("cancelledAt" IS NOT NULL))))`,
		`constraint public."PaymentOrder"."PaymentOrder_subscriptionId_fkey"`:           `FOREIGN KEY ("subscriptionId") REFERENCES "Subscription"(id) ON UPDATE CASCADE ON DELETE SET NULL`,
		`constraint public."PaymentOrder"."PaymentOrder_userId_fkey"`:                   `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE SET NULL`,
		`constraint public."PaymentTransaction"."PaymentTransaction_amount_check"`:      `CHECK (("amountTiyin" > 0))`,
		`constraint public."PaymentTransaction"."PaymentTransaction_externalId_check"`:  `CHECK (((char_length("externalId") >= 1) AND (char_length("externalId") <= 64)))`,
		`constraint public."PaymentTransaction"."PaymentTransaction_orderId_fkey"`:      `FOREIGN KEY ("orderId") REFERENCES "PaymentOrder"(id) ON UPDATE CASCADE ON DELETE RESTRICT`,
		`constraint public."PaymentTransaction"."PaymentTransaction_pkey"`:              `PRIMARY KEY (id)`,
		`constraint public."PaymentTransaction"."PaymentTransaction_provider_check"`:    `CHECK ((provider = ANY (ARRAY['click'::text, 'payme'::text])))`,
		`constraint public."PaymentTransaction"."PaymentTransaction_state_check"`:       `CHECK ((((state = 1) AND ("performTime" IS NULL) AND ("cancelTime" IS NULL)) OR ((state = 2) AND ("performTime" IS NOT NULL) AND ("cancelTime" IS NULL)) OR ((state = '-1'::integer) AND ("performTime" IS NULL) AND ("cancelTime" IS NOT NULL)) OR ((state = '-2'::integer) AND ("performTime" IS NOT NULL) AND ("cancelTime" IS NOT NULL))))`,
		`constraint public."Subscription"."Subscription_externalId_check"`:              `CHECK ((((source = 'trial'::text) = ("externalId" IS NULL)) AND (("externalId" IS NULL) OR ((char_length("externalId") >= 1) AND (char_length("externalId") <= 512)))))`,
		`constraint public."Subscription"."Subscription_period_check"`:                  `CHECK (("endsAt" > "startsAt"))`,
		`constraint public."Subscription"."Subscription_pkey"`:                          `PRIMARY KEY (id)`,
		`constraint public."Subscription"."Subscription_plan_check"`:                    `CHECK ((((source = 'trial'::text) = (plan = 'trial'::text)) AND (plan = ANY (ARRAY['trial'::text, 'monthly'::text, 'yearly'::text]))))`,
		`constraint public."Subscription"."Subscription_source_check"`:                  `CHECK ((source = ANY (ARRAY['trial'::text, 'click'::text, 'payme'::text, 'google_play'::text, 'app_store'::text])))`,
		`constraint public."Subscription"."Subscription_state_check"`:                   `CHECK (((state = ANY (ARRAY['active'::text, 'revoked'::text])) AND ((state = 'revoked'::text) = ("revokedAt" IS NOT NULL))))`,
		`constraint public."Subscription"."Subscription_store_check"`:                   `CHECK (((source = ANY (ARRAY['google_play'::text, 'app_store'::text])) OR (("productId" IS NULL) AND ("storeState" IS NULL) AND ("storeSignedAt" IS NULL) AND (NOT "autoRenew"))))`,
		`constraint public."Subscription"."Subscription_userId_fkey"`:                   `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."SubscriptionAccount"."SubscriptionAccount_pkey"`:            `PRIMARY KEY ("userId")`,
		`constraint public."SubscriptionAccount"."SubscriptionAccount_userId_fkey"`:     `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."SubscriptionEvent"."SubscriptionEvent_kind_check"`:          `CHECK ((kind = ANY (ARRAY['trial_started'::text, 'purchased'::text, 'renewed'::text, 'expired'::text, 'refunded'::text, 'revoked'::text, 'restored'::text, 'renewal_off'::text, 'renewal_on'::text])))`,
		`constraint public."SubscriptionEvent"."SubscriptionEvent_pkey"`:                `PRIMARY KEY (id)`,
		`constraint public."SubscriptionEvent"."SubscriptionEvent_source_check"`:        `CHECK ((source = ANY (ARRAY['trial'::text, 'click'::text, 'payme'::text, 'google_play'::text, 'app_store'::text])))`,
		`constraint public."SubscriptionEvent"."SubscriptionEvent_subscriptionId_fkey"`: `FOREIGN KEY ("subscriptionId") REFERENCES "Subscription"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."SubscriptionEvent"."SubscriptionEvent_userId_fkey"`:         `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`index public."PaymentOrder_pending_createdAt_idx"`:                             `CREATE INDEX "PaymentOrder_pending_createdAt_idx" ON public."PaymentOrder" USING btree ("createdAt") WHERE (state = 'pending'::text)`,
		`index public."PaymentOrder_pkey"`:                                              `CREATE UNIQUE INDEX "PaymentOrder_pkey" ON public."PaymentOrder" USING btree (id)`,
		`index public."PaymentOrder_userId_createdAt_idx"`:                              `CREATE INDEX "PaymentOrder_userId_createdAt_idx" ON public."PaymentOrder" USING btree ("userId", "createdAt")`,
		`index public."PaymentTransaction_live_orderId_key"`:                            `CREATE UNIQUE INDEX "PaymentTransaction_live_orderId_key" ON public."PaymentTransaction" USING btree ("orderId") WHERE (state = ANY (ARRAY[1, 2]))`,
		`index public."PaymentTransaction_orderId_idx"`:                                 `CREATE INDEX "PaymentTransaction_orderId_idx" ON public."PaymentTransaction" USING btree ("orderId")`,
		`index public."PaymentTransaction_payme_time_idx"`:                              `CREATE INDEX "PaymentTransaction_payme_time_idx" ON public."PaymentTransaction" USING btree ("providerTime") WHERE (provider = 'payme'::text)`,
		`index public."PaymentTransaction_pkey"`:                                        `CREATE UNIQUE INDEX "PaymentTransaction_pkey" ON public."PaymentTransaction" USING btree (id)`,
		`index public."PaymentTransaction_provider_externalId_key"`:                     `CREATE UNIQUE INDEX "PaymentTransaction_provider_externalId_key" ON public."PaymentTransaction" USING btree (provider, "externalId")`,
		`index public."SubscriptionAccount_pkey"`:                                       `CREATE UNIQUE INDEX "SubscriptionAccount_pkey" ON public."SubscriptionAccount" USING btree ("userId")`,
		`index public."SubscriptionAccount_storeToken_key"`:                             `CREATE UNIQUE INDEX "SubscriptionAccount_storeToken_key" ON public."SubscriptionAccount" USING btree ("storeToken")`,
		`index public."SubscriptionEvent_pkey"`:                                         `CREATE UNIQUE INDEX "SubscriptionEvent_pkey" ON public."SubscriptionEvent" USING btree (id)`,
		`index public."SubscriptionEvent_subscriptionId_idx"`:                           `CREATE INDEX "SubscriptionEvent_subscriptionId_idx" ON public."SubscriptionEvent" USING btree ("subscriptionId")`,
		`index public."SubscriptionEvent_userId_at_idx"`:                                `CREATE INDEX "SubscriptionEvent_userId_at_idx" ON public."SubscriptionEvent" USING btree ("userId", at DESC, id DESC)`,
		`index public."Subscription_pkey"`:                                              `CREATE UNIQUE INDEX "Subscription_pkey" ON public."Subscription" USING btree (id)`,
		`index public."Subscription_source_externalId_key"`:                             `CREATE UNIQUE INDEX "Subscription_source_externalId_key" ON public."Subscription" USING btree (source, "externalId") WHERE ("externalId" IS NOT NULL)`,
		`index public."Subscription_trial_key"`:                                         `CREATE UNIQUE INDEX "Subscription_trial_key" ON public."Subscription" USING btree ("userId") WHERE (source = 'trial'::text)`,
		`index public."Subscription_updatedAt_id_idx"`:                                  `CREATE INDEX "Subscription_updatedAt_id_idx" ON public."Subscription" USING btree ("updatedAt" DESC, id DESC)`,
		`index public."Subscription_userId_endsAt_idx"`:                                 `CREATE INDEX "Subscription_userId_endsAt_idx" ON public."Subscription" USING btree ("userId", "endsAt" DESC)`,
		`rows public."PaymentOrder"`:                                                    `0`,
		`rows public."PaymentTransaction"`:                                              `0`,
		`rows public."Subscription"`:                                                    `0`,
		`rows public."SubscriptionAccount"`:                                             `0`,
		`rows public."SubscriptionEvent"`:                                               `0`,
		`table public."PaymentOrder"`:                                                   `r`,
		`table public."PaymentTransaction"`:                                             `r`,
		`table public."PaymentTransaction_id_seq"`:                                      `S`,
		`table public."Subscription"`:                                                   `r`,
		`table public."SubscriptionAccount"`:                                            `r`,
		`table public."SubscriptionEvent"`:                                              `r`,
	})
	// 00021_purchase_check: the buying advisor's purchase checks (BA2,
	// docs/plan/BA2.md).
	maps.Copy(want, map[string]string{
		`column public."PurchaseCheck"."addedItemId"`:                          `text`,
		`column public."PurchaseCheck"."analysisModel"`:                        `text`,
		`column public."PurchaseCheck"."analysisProvider"`:                     `text`,
		`column public."PurchaseCheck"."analysisRawConfidences"`:               `text`,
		`column public."PurchaseCheck"."analysisVersion"`:                      `text`,
		`column public."PurchaseCheck"."analyzedAt"`:                           `timestamp(3) without time zone`,
		`column public."PurchaseCheck"."boughtAt"`:                             `timestamp(3) without time zone`,
		`column public."PurchaseCheck"."chargedDay"`:                           `date`,
		`column public."PurchaseCheck"."correctionLog"`:                        `text not null default '[]'::text`,
		`column public."PurchaseCheck"."createdAt"`:                            `timestamp(3) without time zone not null default atlas_now()`,
		`column public."PurchaseCheck"."displayKey"`:                           `text not null`,
		`column public."PurchaseCheck"."hintName"`:                             `text not null`,
		`column public."PurchaseCheck"."mimeType"`:                             `text not null`,
		`column public."PurchaseCheck"."sleeveLength"`:                         `text`,
		`column public."PurchaseCheck"."storageKey"`:                           `text not null`,
		`column public."PurchaseCheck"."thumbnailKey"`:                         `text not null`,
		`column public."PurchaseCheck"."updatedAt"`:                            `timestamp(3) without time zone not null default atlas_now()`,
		`column public."PurchaseCheck"."userId"`:                               `text not null`,
		`column public."PurchaseCheck"."wasCorrected"`:                         `boolean not null default false`,
		`column public."PurchaseCheck".bytes`:                                  `integer not null`,
		`column public."PurchaseCheck".category`:                               `text`,
		`column public."PurchaseCheck".colors`:                                 `text not null default '[]'::text`,
		`column public."PurchaseCheck".confidences`:                            `text not null default '{}'::text`,
		`column public."PurchaseCheck".fit`:                                    `text`,
		`column public."PurchaseCheck".formality`:                              `text`,
		`column public."PurchaseCheck".gender`:                                 `text`,
		`column public."PurchaseCheck".height`:                                 `integer not null`,
		`column public."PurchaseCheck".id`:                                     `text not null`,
		`column public."PurchaseCheck".material`:                               `text`,
		`column public."PurchaseCheck".pattern`:                                `text`,
		`column public."PurchaseCheck".reason`:                                 `text`,
		`column public."PurchaseCheck".sample`:                                 `bytea not null`,
		`column public."PurchaseCheck".season`:                                 `text not null default '[]'::text`,
		`column public."PurchaseCheck".sha256`:                                 `text not null`,
		`column public."PurchaseCheck".state`:                                  `text not null`,
		`column public."PurchaseCheck".style`:                                  `text`,
		`column public."PurchaseCheck".subcategory`:                            `text`,
		`column public."PurchaseCheck".width`:                                  `integer not null`,
		`constraint public."PurchaseCheck"."PurchaseCheck_addedItemId_fkey"`:   `FOREIGN KEY ("addedItemId") REFERENCES "WardrobeItem"(id) ON UPDATE CASCADE ON DELETE SET NULL`,
		`constraint public."PurchaseCheck"."PurchaseCheck_bought_check"`:       `CHECK ((("boughtAt" IS NOT NULL) OR ("addedItemId" IS NULL)))`,
		`constraint public."PurchaseCheck"."PurchaseCheck_bought_ready_check"`: `CHECK ((("boughtAt" IS NULL) OR (state = 'ready'::text)))`,
		`constraint public."PurchaseCheck"."PurchaseCheck_charged_check"`:      `CHECK ((("chargedDay" IS NULL) OR (state = 'analysing'::text)))`,
		`constraint public."PurchaseCheck"."PurchaseCheck_hintName_check"`:     `CHECK ((char_length("hintName") <= 255))`,
		`constraint public."PurchaseCheck"."PurchaseCheck_pkey"`:               `PRIMARY KEY (id)`,
		`constraint public."PurchaseCheck"."PurchaseCheck_ready_check"`:        `CHECK (((state <> 'ready'::text) OR ((category IS NOT NULL) AND ("analyzedAt" IS NOT NULL))))`,
		`constraint public."PurchaseCheck"."PurchaseCheck_reason_check"`:       `CHECK ((((state = ANY (ARRAY['analysing'::text, 'ready'::text])) AND (reason IS NULL)) OR ((state = 'failed'::text) AND (reason IS NOT NULL) AND (reason = 'ai_unavailable'::text)) OR ((state = 'rejected'::text) AND (reason IS NOT NULL) AND (reason = ANY (ARRAY['multiple_garments'::text, 'no_garment'::text, 'unclear'::text, 'image_rejected'::text])))))`,
		`constraint public."PurchaseCheck"."PurchaseCheck_sample_check"`:       `CHECK ((octet_length(sample) = 3072))`,
		`constraint public."PurchaseCheck"."PurchaseCheck_state_check"`:        `CHECK ((state = ANY (ARRAY['analysing'::text, 'ready'::text, 'failed'::text, 'rejected'::text])))`,
		`constraint public."PurchaseCheck"."PurchaseCheck_userId_fkey"`:        `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`index public."PurchaseCheck_addedItemId_idx"`:                         `CREATE INDEX "PurchaseCheck_addedItemId_idx" ON public."PurchaseCheck" USING btree ("addedItemId") WHERE ("addedItemId" IS NOT NULL)`,
		`index public."PurchaseCheck_createdAt_idx"`:                           `CREATE INDEX "PurchaseCheck_createdAt_idx" ON public."PurchaseCheck" USING btree ("createdAt")`,
		`index public."PurchaseCheck_pkey"`:                                    `CREATE UNIQUE INDEX "PurchaseCheck_pkey" ON public."PurchaseCheck" USING btree (id)`,
		`index public."PurchaseCheck_userId_createdAt_id_idx"`:                 `CREATE INDEX "PurchaseCheck_userId_createdAt_id_idx" ON public."PurchaseCheck" USING btree ("userId", "createdAt", id)`,
		`rows public."PurchaseCheck"`:                                          `0`,
		`table public."PurchaseCheck"`:                                         `r`,
	})
	// 00022_worker_heartbeat: the worker's beat, one row at most (P0-A,
	// docs/plan/H1-P0.md).
	maps.Copy(want, map[string]string{
		`column public."WorkerHeartbeat"."beatAt"`:                            `timestamp(3) without time zone not null`,
		`column public."WorkerHeartbeat".id`:                                  `smallint not null default 1`,
		`column public."WorkerHeartbeat".version`:                             `text not null`,
		`constraint public."WorkerHeartbeat"."WorkerHeartbeat_id_check"`:      `CHECK ((id = 1))`,
		`constraint public."WorkerHeartbeat"."WorkerHeartbeat_pkey"`:          `PRIMARY KEY (id)`,
		`constraint public."WorkerHeartbeat"."WorkerHeartbeat_version_check"`: `CHECK ((char_length(version) <= 100))`,
		`index public."WorkerHeartbeat_pkey"`:                                 `CREATE UNIQUE INDEX "WorkerHeartbeat_pkey" ON public."WorkerHeartbeat" USING btree (id)`,
		`rows public."WorkerHeartbeat"`:                                       `0`,
		`table public."WorkerHeartbeat"`:                                      `r`,
		// 00025: the Telegram bot and the updates handled.
		`column public."TelegramBot"."botId"`:                                   `bigint not null`,
		`column public."TelegramBot"."connectedAt"`:                             `timestamp(3) without time zone not null default atlas_now()`,
		`column public."TelegramBot"."lastUpdateAt"`:                            `timestamp(3) without time zone`,
		`column public."TelegramBot"."testChatId"`:                              `bigint`,
		`column public."TelegramBot"."testChatName"`:                            `text`,
		`column public."TelegramBot"."testCodeExpiresAt"`:                       `timestamp(3) without time zone`,
		`column public."TelegramBot"."testCodeHash"`:                            `bytea`,
		`column public."TelegramBot"."webhookSecretHash"`:                       `bytea not null`,
		`column public."TelegramBot"."webhookSecret"`:                           `text not null`,
		`column public."TelegramBot".id`:                                        `smallint not null default 1`,
		`column public."TelegramBot".name`:                                      `text not null`,
		`column public."TelegramBot".token`:                                     `text not null`,
		`column public."TelegramBot".username`:                                  `text not null`,
		`column public."TelegramUpdate"."botId"`:                                `bigint not null`,
		`column public."TelegramUpdate"."receivedAt"`:                           `timestamp(3) without time zone not null default atlas_now()`,
		`column public."TelegramUpdate"."updateId"`:                             `bigint not null`,
		`constraint public."TelegramBot"."TelegramBot_botId_check"`:             `CHECK (("botId" > 0))`,
		`constraint public."TelegramBot"."TelegramBot_id_check"`:                `CHECK ((id = 1))`,
		`constraint public."TelegramBot"."TelegramBot_name_check"`:              `CHECK ((char_length(name) <= 200))`,
		`constraint public."TelegramBot"."TelegramBot_pkey"`:                    `PRIMARY KEY (id)`,
		`constraint public."TelegramBot"."TelegramBot_testChat_check"`:          `CHECK (((("testChatId" IS NULL) = ("testChatName" IS NULL)) AND (("testChatName" IS NULL) OR (char_length("testChatName") <= 200))))`,
		`constraint public."TelegramBot"."TelegramBot_testCode_check"`:          `CHECK (((("testCodeHash" IS NULL) = ("testCodeExpiresAt" IS NULL)) AND (("testCodeHash" IS NULL) OR (octet_length("testCodeHash") = 32))))`,
		`constraint public."TelegramBot"."TelegramBot_token_check"`:             `CHECK (((token ~~ 'v1.%'::text) AND (char_length(token) <= 1000)))`,
		`constraint public."TelegramBot"."TelegramBot_username_check"`:          `CHECK ((username ~ '^[A-Za-z0-9_]{4,32}$'::text))`,
		`constraint public."TelegramBot"."TelegramBot_webhookSecretHash_check"`: `CHECK ((octet_length("webhookSecretHash") = 32))`,
		`constraint public."TelegramBot"."TelegramBot_webhookSecret_check"`:     `CHECK ((("webhookSecret" ~~ 'v1.%'::text) AND (char_length("webhookSecret") <= 1000)))`,
		`constraint public."TelegramUpdate"."TelegramUpdate_pkey"`:              `PRIMARY KEY ("botId", "updateId")`,
		`index public."TelegramBot_pkey"`:                                       `CREATE UNIQUE INDEX "TelegramBot_pkey" ON public."TelegramBot" USING btree (id)`,
		`index public."TelegramUpdate_pkey"`:                                    `CREATE UNIQUE INDEX "TelegramUpdate_pkey" ON public."TelegramUpdate" USING btree ("botId", "updateId")`,
		`index public."TelegramUpdate_receivedAt_idx"`:                          `CREATE INDEX "TelegramUpdate_receivedAt_idx" ON public."TelegramUpdate" USING btree ("receivedAt")`,
		`rows public."TelegramBot"`:                                             `0`,
		`rows public."TelegramUpdate"`:                                          `0`,
		`table public."TelegramBot"`:                                            `r`,
		`table public."TelegramUpdate"`:                                         `r`,
	})
	// 00023_subscription_environment: where a grant's money came from, and
	// a purchase known by it too (P1-D, docs/plan/H1-P1.md).
	delete(want, `index public."Subscription_source_externalId_key"`)
	maps.Copy(want, map[string]string{
		`column public."Subscription".environment`:                          `text not null default 'production'::text`,
		`constraint public."Subscription"."Subscription_environment_check"`: `CHECK (((environment = 'production'::text) OR ((environment = 'sandbox'::text) AND (source = ANY (ARRAY['google_play'::text, 'app_store'::text])))))`,
		`index public."Subscription_source_environment_externalId_key"`:     `CREATE UNIQUE INDEX "Subscription_source_environment_externalId_key" ON public."Subscription" USING btree (source, environment, "externalId") WHERE ("externalId" IS NOT NULL)`,
	})
	// 00024_adults_and_consents: a row for each consent given, and the
	// block reason "underage" (A1, docs/plan/A1-adults-and-consents.md).
	maps.Copy(want, map[string]string{
		`column public."UserConsent"."grantedAppVersion"`:                `text`,
		`column public."UserConsent"."grantedAt"`:                        `timestamp(3) without time zone not null default atlas_now()`,
		`column public."UserConsent"."grantedVia"`:                       `text not null`,
		`column public."UserConsent"."replacedAt"`:                       `timestamp(3) without time zone`,
		`column public."UserConsent"."userId"`:                           `text not null`,
		`column public."UserConsent"."withdrawnAppVersion"`:              `text`,
		`column public."UserConsent"."withdrawnAt"`:                      `timestamp(3) without time zone`,
		`column public."UserConsent"."withdrawnVia"`:                     `text`,
		`column public."UserConsent".id`:                                 `text not null`,
		`column public."UserConsent".kind`:                               `text not null`,
		`column public."UserConsent".version`:                            `text not null`,
		`constraint public."User"."User_block_check"`:                    `CHECK (((("blockedAt" IS NULL) AND ("blockedReason" IS NULL) AND ("blockedNote" IS NULL) AND ("blockedBy" IS NULL)) OR (("blockedAt" IS NOT NULL) AND ("blockedReason" IS NOT NULL) AND ("blockedReason" = ANY (ARRAY['spam'::text, 'abuse'::text, 'security'::text, 'underage'::text, 'other'::text])) AND (("blockedNote" IS NULL) OR (length("blockedNote") <= 500)))))`,
		`constraint public."UserConsent"."UserConsent_ended_once_check"`: `CHECK ((("withdrawnAt" IS NULL) OR ("replacedAt" IS NULL)))`,
		`constraint public."UserConsent"."UserConsent_granted_check"`:    `CHECK ((("grantedVia" = ANY (ARRAY['web'::text, 'android'::text, 'ios'::text, 'mobile'::text, 'server'::text])) AND (("grantedAppVersion" IS NULL) OR (char_length("grantedAppVersion") <= 40))))`,
		`constraint public."UserConsent"."UserConsent_kind_check"`:       `CHECK ((kind = ANY (ARRAY['ai_processing'::text, 'cross_border'::text])))`,
		`constraint public."UserConsent"."UserConsent_pkey"`:             `PRIMARY KEY (id)`,
		`constraint public."UserConsent"."UserConsent_userId_fkey"`:      `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."UserConsent"."UserConsent_version_check"`:    `CHECK (((char_length(version) >= 1) AND (char_length(version) <= 40)))`,
		`constraint public."UserConsent"."UserConsent_withdrawn_check"`:  `CHECK (((("withdrawnAt" IS NULL) = ("withdrawnVia" IS NULL)) AND (("withdrawnVia" IS NULL) OR ("withdrawnVia" = ANY (ARRAY['web'::text, 'android'::text, 'ios'::text, 'mobile'::text, 'server'::text]))) AND (("withdrawnAppVersion" IS NULL) OR (("withdrawnAt" IS NOT NULL) AND (char_length("withdrawnAppVersion") <= 40)))))`,
		`index public."UserConsent_open_key"`:                            `CREATE UNIQUE INDEX "UserConsent_open_key" ON public."UserConsent" USING btree ("userId", kind) WHERE (("withdrawnAt" IS NULL) AND ("replacedAt" IS NULL))`,
		`index public."UserConsent_pkey"`:                                `CREATE UNIQUE INDEX "UserConsent_pkey" ON public."UserConsent" USING btree (id)`,
		`index public."UserConsent_userId_kind_grantedAt_idx"`:           `CREATE INDEX "UserConsent_userId_kind_grantedAt_idx" ON public."UserConsent" USING btree ("userId", kind, "grantedAt")`,
		`rows public."UserConsent"`:                                      `0`,
		`table public."UserConsent"`:                                     `r`,
	})
	// 00027_ended_acceptances: since when an acceptance no longer counts.
	maps.Copy(want, map[string]string{
		`column public."LegalConsent"."endedAt"`: `timestamp(3) without time zone`,
	})
	// 00026_email_sign_in: an e-mail without a password, and the codes that
	// sign in and that link an address (AU, docs/plan/AU-one-sign-in.md).
	maps.Copy(want, map[string]string{
		`constraint public."User"."User_password_check"`:          `CHECK ((("passwordHash" IS NULL) OR (email IS NOT NULL)))`,
		`constraint public."EmailCode"."EmailCode_purpose_check"`: `CHECK ((purpose = ANY (ARRAY['register'::text, 'reset'::text, 'sign_in'::text, 'link'::text])))`,
		`constraint public."EmailCode"."EmailCode_user_check"`:    `CHECK (((purpose = ANY (ARRAY['reset'::text, 'link'::text])) = ("userId" IS NOT NULL)))`,
		`index public."EmailCode_link_key"`:                       `CREATE UNIQUE INDEX "EmailCode_link_key" ON public."EmailCode" USING btree ("userId") WHERE (purpose = 'link'::text)`,
		`index public."EmailCode_purpose_email_key"`:              `CREATE UNIQUE INDEX "EmailCode_purpose_email_key" ON public."EmailCode" USING btree (purpose, email) WHERE (purpose <> 'link'::text)`,
	})
	// 00028_telegram_sign_in: the Telegram accounts linked, the attempts, and
	// whether the bot works (TG2, docs/plan/TG-telegram-bot.md).
	maps.Copy(want, map[string]string{
		`column public."User"."phoneProven"`:                                     `boolean not null default true`,
		`column public."TelegramAccount"."linkedAt"`:                             `timestamp(3) without time zone not null default atlas_now()`,
		`column public."TelegramAccount"."telegramId"`:                           `bigint not null`,
		`column public."TelegramAccount"."userId"`:                               `text not null`,
		`column public."TelegramBot"."webhookWorks"`:                             `boolean not null default false`,
		`column public."TelegramSignIn"."codeExpiresAt"`:                         `timestamp(3) without time zone`,
		`column public."TelegramSignIn"."openUntil"`:                             `timestamp(3) without time zone not null`,
		`column public."TelegramSignIn"."provenUntil"`:                           `timestamp(3) without time zone`,
		`column public."TelegramSignIn"."secretHash"`:                            `bytea not null`,
		`column public."TelegramSignIn"."smsAttempts"`:                           `integer not null default 0`,
		`column public."TelegramSignIn"."smsCodeHash"`:                           `text`,
		`column public."TelegramSignIn"."smsExpiresAt"`:                          `timestamp(3) without time zone`,
		`column public."TelegramSignIn"."startHash"`:                             `bytea not null`,
		`column public."TelegramSignIn"."telegramId"`:                            `bigint`,
		`column public."TelegramSignIn".attempts`:                                `integer not null default 0`,
		`column public."TelegramSignIn".id`:                                      `text not null`,
		`column public."TelegramSignIn".language`:                                `text not null`,
		`column public."TelegramSignIn".phone`:                                   `text`,
		`constraint public."TelegramAccount"."TelegramAccount_pkey"`:             `PRIMARY KEY ("telegramId")`,
		`constraint public."TelegramAccount"."TelegramAccount_telegramId_check"`: `CHECK (("telegramId" > 0))`,
		`constraint public."TelegramAccount"."TelegramAccount_userId_fkey"`:      `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."TelegramSignIn"."TelegramSignIn_hashes_check"`:       `CHECK (((octet_length("startHash") = 32) AND (octet_length("secretHash") = 32)))`,
		`constraint public."TelegramSignIn"."TelegramSignIn_language_check"`:     `CHECK ((language = ANY (ARRAY['uz'::text, 'en'::text, 'ru'::text])))`,
		`constraint public."TelegramSignIn"."TelegramSignIn_phone_check"`:        `CHECK ((phone ~ '^\+998[0-9]{9}$'::text))`,
		`constraint public."TelegramSignIn"."TelegramSignIn_pkey"`:               `PRIMARY KEY (id)`,
		`constraint public."TelegramSignIn"."TelegramSignIn_steps_check"`:        `CHECK ((((phone IS NULL) OR ("codeExpiresAt" IS NOT NULL)) AND (("codeExpiresAt" IS NULL) OR ("telegramId" IS NOT NULL)) AND (("provenUntil" IS NULL) OR (phone IS NOT NULL)) AND (("smsCodeHash" IS NULL) OR ("provenUntil" IS NOT NULL)) AND (("smsCodeHash" IS NULL) = ("smsExpiresAt" IS NULL))))`,
		`index public."TelegramAccount_pkey"`:                                    `CREATE UNIQUE INDEX "TelegramAccount_pkey" ON public."TelegramAccount" USING btree ("telegramId")`,
		`index public."TelegramAccount_userId_key"`:                              `CREATE UNIQUE INDEX "TelegramAccount_userId_key" ON public."TelegramAccount" USING btree ("userId")`,
		`index public."TelegramSignIn_pkey"`:                                     `CREATE UNIQUE INDEX "TelegramSignIn_pkey" ON public."TelegramSignIn" USING btree (id)`,
		`index public."TelegramSignIn_startHash_key"`:                            `CREATE UNIQUE INDEX "TelegramSignIn_startHash_key" ON public."TelegramSignIn" USING btree ("startHash")`,
		`index public."TelegramSignIn_telegramId_idx"`:                           `CREATE INDEX "TelegramSignIn_telegramId_idx" ON public."TelegramSignIn" USING btree ("telegramId")`,
		`rows public."TelegramAccount"`:                                          `0`,
		`rows public."TelegramSignIn"`:                                           `0`,
		`table public."TelegramAccount"`:                                         `r`,
		`table public."TelegramSignIn"`:                                          `r`,
	})
	// 00029_telegram_notifications: what a linked user chose to receive, the
	// attempts to link in the profile, and the messages to send (TG3).
	maps.Copy(want, map[string]string{
		`column public."TelegramAccount"."blockedAt"`:                               `timestamp(3) without time zone`,
		`column public."TelegramAccount"."byNumber"`:                                `boolean not null default true`,
		`column public."TelegramAccount"."garmentAnalysis"`:                         `boolean not null default false`,
		`column public."TelegramAccount"."morningCity"`:                             `text`,
		`column public."TelegramAccount"."morningMinute"`:                           `integer not null default 480`,
		`column public."TelegramAccount"."morningOutfit"`:                           `boolean not null default false`,
		`column public."TelegramAccount"."newSignIn"`:                               `boolean not null default true`,
		`column public."TelegramAccount".premium`:                                   `boolean not null default true`,
		`column public."TelegramBot"."sendAfter"`:                                   `timestamp(3) without time zone`,
		`column public."TelegramLink"."codeExpiresAt"`:                              `timestamp(3) without time zone`,
		`column public."TelegramLink"."familyId"`:                                   `text not null`,
		`column public."TelegramLink"."openUntil"`:                                  `timestamp(3) without time zone not null`,
		`column public."TelegramLink"."startHash"`:                                  `bytea not null`,
		`column public."TelegramLink"."telegramId"`:                                 `bigint`,
		`column public."TelegramLink"."userId"`:                                     `text not null`,
		`column public."TelegramLink".attempts`:                                     `integer not null default 0`,
		`column public."TelegramLink".id`:                                           `text not null`,
		`column public."TelegramLink".language`:                                     `text not null`,
		`column public."TelegramNotice"."createdAt"`:                                `timestamp(3) without time zone not null default atlas_now()`,
		`column public."TelegramNotice"."dueAt"`:                                    `timestamp(3) without time zone not null default atlas_now()`,
		`column public."TelegramNotice"."endedAt"`:                                  `timestamp(3) without time zone`,
		`column public."TelegramNotice"."expiresAt"`:                                `timestamp(3) without time zone not null`,
		`column public."TelegramAccount"."notStarted"`:                              `boolean not null default false`,
		`constraint public."TelegramAccount"."TelegramAccount_notStarted_check"`:    `CHECK (((NOT "notStarted") OR ("blockedAt" IS NOT NULL)))`,
		`column public."TelegramNotice"."telegramId"`:                               `bigint`,
		`constraint public."TelegramNotice"."TelegramNotice_telegramId_check"`:      `CHECK ((("telegramId" IS NULL) OR ("endedAt" IS NULL)))`,
		`column public."TelegramNotice"."userId"`:                                   `text not null`,
		`column public."TelegramNotice".data`:                                       `jsonb not null default '{}'::jsonb`,
		`column public."TelegramNotice".id`:                                         `bigint not null identity a`,
		`column public."TelegramNotice".key`:                                        `text not null`,
		`column public."TelegramNotice".kind`:                                       `text not null`,
		`column public."TelegramNotice".state`:                                      `text not null default 'waiting'::text`,
		`column public."TelegramNotice".tries`:                                      `integer not null default 0`,
		`constraint public."TelegramAccount"."TelegramAccount_morningCity_check"`:   `CHECK (("morningOutfit" = ("morningCity" IS NOT NULL)))`,
		`constraint public."TelegramAccount"."TelegramAccount_morningMinute_check"`: `CHECK (((("morningMinute" >= 300) AND ("morningMinute" <= 720)) AND (("morningMinute" % 30) = 0)))`,
		`constraint public."TelegramLink"."TelegramLink_code_check"`:                `CHECK ((("telegramId" IS NULL) = ("codeExpiresAt" IS NULL)))`,
		`constraint public."TelegramLink"."TelegramLink_language_check"`:            `CHECK ((language = ANY (ARRAY['uz'::text, 'en'::text, 'ru'::text])))`,
		`constraint public."TelegramLink"."TelegramLink_pkey"`:                      `PRIMARY KEY ("userId")`,
		`constraint public."TelegramLink"."TelegramLink_startHash_check"`:           `CHECK ((octet_length("startHash") = 32))`,
		`constraint public."TelegramLink"."TelegramLink_userId_fkey"`:               `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."TelegramNotice"."TelegramNotice_kind_check"`:            `CHECK ((kind = ANY (ARRAY['linked'::text, 'unlinked'::text, 'sign_in'::text, 'payment'::text, 'premium_end'::text, 'morning'::text, 'analysis'::text])))`,
		`constraint public."TelegramNotice"."TelegramNotice_pkey"`:                  `PRIMARY KEY (id)`,
		`constraint public."TelegramNotice"."TelegramNotice_state_check"`:           `CHECK (((state = ANY (ARRAY['waiting'::text, 'sending'::text, 'sent'::text, 'dropped'::text, 'unsure'::text])) AND (("endedAt" IS NULL) = (state = ANY (ARRAY['waiting'::text, 'sending'::text])))))`,
		`constraint public."TelegramNotice"."TelegramNotice_userId_fkey"`:           `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`index public."SessionFamily_createdAt_idx"`:                                `CREATE INDEX "SessionFamily_createdAt_idx" ON public."SessionFamily" USING btree ("createdAt")`,
		`index public."SubscriptionEvent_at_idx"`:                                   `CREATE INDEX "SubscriptionEvent_at_idx" ON public."SubscriptionEvent" USING btree (at)`,
		`index public."TelegramLink_id_key"`:                                        `CREATE UNIQUE INDEX "TelegramLink_id_key" ON public."TelegramLink" USING btree (id)`,
		`index public."TelegramLink_pkey"`:                                          `CREATE UNIQUE INDEX "TelegramLink_pkey" ON public."TelegramLink" USING btree ("userId")`,
		`index public."TelegramLink_startHash_key"`:                                 `CREATE UNIQUE INDEX "TelegramLink_startHash_key" ON public."TelegramLink" USING btree ("startHash")`,
		`index public."WardrobeUpload_ended_updatedAt_idx"`:                         `CREATE INDEX "WardrobeUpload_ended_updatedAt_idx" ON public."WardrobeUpload" USING btree ("updatedAt") WHERE (state <> 'analysing'::text)`,
		`index public."TelegramNotice_endedAt_idx"`:                                 `CREATE INDEX "TelegramNotice_endedAt_idx" ON public."TelegramNotice" USING btree ("endedAt") WHERE ("endedAt" IS NOT NULL)`,
		`index public."TelegramNotice_open_dueAt_idx"`:                              `CREATE INDEX "TelegramNotice_open_dueAt_idx" ON public."TelegramNotice" USING btree ("dueAt") WHERE ("endedAt" IS NULL)`,
		`index public."TelegramNotice_pkey"`:                                        `CREATE UNIQUE INDEX "TelegramNotice_pkey" ON public."TelegramNotice" USING btree (id)`,
		`index public."TelegramNotice_userId_key_key"`:                              `CREATE UNIQUE INDEX "TelegramNotice_userId_key_key" ON public."TelegramNotice" USING btree ("userId", key)`,
		`rows public."TelegramLink"`:                                                `0`,
		`rows public."TelegramNotice"`:                                              `0`,
		`table public."TelegramLink"`:                                               `r`,
		`table public."TelegramNotice"`:                                             `r`,
		`table public."TelegramNotice_id_seq"`:                                      `S`,
	})
	// 00030_store_order_and_refused_answers: which App Store transaction a
	// grant is of, and work whose job got an answer the server refused.
	maps.Copy(want, map[string]string{
		`column public."Subscription"."storePurchasedAt"`:       `timestamp with time zone`,
		`column public."Subscription"."storeOrderedAt"`:         `timestamp with time zone`,
		`column public."Subscription"."storePurchasedSignedAt"`: `timestamp with time zone`,
		`column public."AiMessage"."refusedAnswer"`:             `boolean not null default false`,
		`column public."OutfitGeneration"."refusedAnswer"`:      `boolean not null default false`,
	})
	// 00031_account_protection: when a session proved a way to sign in, the
	// codes for that, and the mails about a change (AP).
	maps.Copy(want, map[string]string{
		`column public."AccountMail"."createdAt"`:                        `timestamp(3) without time zone not null default atlas_now()`,
		`column public."AccountMail"."sendTo"`:                           `text not null`,
		`column public."AccountMail"."userId"`:                           `text not null`,
		`column public."AccountMail"."telegramUnlinked"`:                 `boolean not null default false`,
		`column public."AccountMail".detail`:                             `text`,
		`column public."AccountMail".id`:                                 `text not null`,
		`column public."AccountMail".kind`:                               `text not null`,
		`column public."MethodProof"."codeHash"`:                         `text`,
		`column public."MethodProof"."expiresAt"`:                        `timestamp(3) without time zone not null`,
		`column public."MethodProof"."familyId"`:                         `text not null`,
		`column public."MethodProof"."sentTo"`:                           `text not null`,
		`column public."MethodProof".attempts`:                           `integer not null default 0`,
		`column public."MethodProof".channel`:                            `text not null`,
		`column public."MethodProof".id`:                                 `text not null`,
		`column public."SessionFamily"."provenAt"`:                       `timestamp(3) without time zone`,
		`constraint public."AccountMail"."AccountMail_kind_check"`:       `CHECK ((kind = ANY (ARRAY['phone_added'::text, 'phone_changed'::text, 'email_changed'::text, 'telegram_linked'::text, 'telegram_unlinked'::text])))`,
		`constraint public."AccountMail"."AccountMail_pkey"`:             `PRIMARY KEY (id)`,
		`constraint public."AccountMail"."AccountMail_userId_fkey"`:      `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."MethodProof"."MethodProof_channel_check"`:    `CHECK ((channel = ANY (ARRAY['phone'::text, 'email'::text])))`,
		`constraint public."MethodProof"."MethodProof_familyId_fkey"`:    `FOREIGN KEY ("familyId") REFERENCES "SessionFamily"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`constraint public."MethodProof"."MethodProof_pkey"`:             `PRIMARY KEY ("familyId")`,
		`constraint public."TelegramNotice"."TelegramNotice_kind_check"`: `CHECK ((kind = ANY (ARRAY['linked'::text, 'unlinked'::text, 'email_added'::text, 'email_changed'::text, 'sign_in'::text, 'payment'::text, 'premium_end'::text, 'morning'::text, 'analysis'::text])))`,
		`index public."AccountMail_pkey"`:                                `CREATE UNIQUE INDEX "AccountMail_pkey" ON public."AccountMail" USING btree (id)`,
		`index public."AccountMail_userId_idx"`:                          `CREATE INDEX "AccountMail_userId_idx" ON public."AccountMail" USING btree ("userId")`,
		`index public."MethodProof_id_key"`:                              `CREATE UNIQUE INDEX "MethodProof_id_key" ON public."MethodProof" USING btree (id)`,
		`index public."MethodProof_pkey"`:                                `CREATE UNIQUE INDEX "MethodProof_pkey" ON public."MethodProof" USING btree ("familyId")`,
		`rows public."AccountMail"`:                                      `0`,
		`rows public."MethodProof"`:                                      `0`,
		`table public."AccountMail"`:                                     `r`,
		`table public."MethodProof"`:                                     `r`,
	})
	// 00032_sms_gateway: the SMS gateway connected in the admin panel (SP).
	maps.Copy(want, map[string]string{
		`column public."SmsGateway"."connectedAt"`:                 `timestamp(3) without time zone not null default atlas_now()`,
		`column public."SmsGateway"."perDay"`:                      `integer not null`,
		`column public."SmsGateway".id`:                            `smallint not null default 1`,
		`column public."SmsGateway".key`:                           `text not null`,
		`constraint public."SmsGateway"."SmsGateway_id_check"`:     `CHECK ((id = 1))`,
		`constraint public."SmsGateway"."SmsGateway_key_check"`:    `CHECK (((key ~~ 'v1.%'::text) AND (char_length(key) <= 1000)))`,
		`constraint public."SmsGateway"."SmsGateway_perDay_check"`: `CHECK ((("perDay" >= 1) AND ("perDay" <= 1000000)))`,
		`constraint public."SmsGateway"."SmsGateway_pkey"`:         `PRIMARY KEY (id)`,
		`index public."SmsGateway_pkey"`:                           `CREATE UNIQUE INDEX "SmsGateway_pkey" ON public."SmsGateway" USING btree (id)`,
		`rows public."SmsGateway"`:                                 `0`,
		`table public."SmsGateway"`:                                `r`,
	})
	// 00033_payment_keys: the payment ways connected in the admin panel, and
	// PayX (PX).
	maps.Copy(want, map[string]string{
		`column public."PaymentKeys"."connectedAt"`:                                  `timestamp(3) without time zone not null default atlas_now()`,
		`column public."PaymentKeys".keys`:                                           `text not null`,
		`column public."PaymentKeys".provider`:                                       `text not null`,
		`column public."PaymentTransaction"."checkTime"`:                             `bigint`,
		`constraint public."PaymentKeys"."PaymentKeys_keys_check"`:                   `CHECK (((keys ~~ 'v1.%'::text) AND (char_length(keys) <= 4000)))`,
		`constraint public."PaymentKeys"."PaymentKeys_pkey"`:                         `PRIMARY KEY (provider)`,
		`constraint public."PaymentKeys"."PaymentKeys_provider_check"`:               `CHECK ((provider = ANY (ARRAY['click'::text, 'payme'::text, 'payx'::text])))`,
		`constraint public."PaymentOrder"."PaymentOrder_provider_check"`:             `CHECK ((provider = ANY (ARRAY['click'::text, 'payme'::text, 'payx'::text])))`,
		`constraint public."PaymentTransaction"."PaymentTransaction_provider_check"`: `CHECK ((provider = ANY (ARRAY['click'::text, 'payme'::text, 'payx'::text])))`,
		`constraint public."Subscription"."Subscription_source_check"`:               `CHECK ((source = ANY (ARRAY['trial'::text, 'click'::text, 'payme'::text, 'payx'::text, 'google_play'::text, 'app_store'::text])))`,
		`constraint public."SubscriptionEvent"."SubscriptionEvent_source_check"`:     `CHECK ((source = ANY (ARRAY['trial'::text, 'click'::text, 'payme'::text, 'payx'::text, 'google_play'::text, 'app_store'::text])))`,
		`index public."PaymentKeys_pkey"`:                                            `CREATE UNIQUE INDEX "PaymentKeys_pkey" ON public."PaymentKeys" USING btree (provider)`,
		`index public."PaymentTransaction_payx_open_idx"`:                            `CREATE INDEX "PaymentTransaction_payx_open_idx" ON public."PaymentTransaction" USING btree ("createTime") WHERE ((provider = 'payx'::text) AND (state = 1))`,
		`rows public."PaymentKeys"`:                                                  `0`,
		`table public."PaymentKeys"`:                                                 `r`,
	})
	// 00034_demo_account: the store reviewers' demo accounts (RV).
	maps.Copy(want, map[string]string{
		`column public."DemoAccount"."createdAt"`:                          `timestamp(3) without time zone not null default atlas_now()`,
		`column public."DemoAccount"."passwordHash"`:                       `text not null`,
		`column public."DemoAccount"."userId"`:                             `text not null`,
		`constraint public."DemoAccount"."DemoAccount_passwordHash_check"`: `CHECK (("passwordHash" ~~ '$2%'::text))`,
		`constraint public."DemoAccount"."DemoAccount_pkey"`:               `PRIMARY KEY ("userId")`,
		`constraint public."DemoAccount"."DemoAccount_userId_fkey"`:        `FOREIGN KEY ("userId") REFERENCES "User"(id) ON UPDATE CASCADE ON DELETE CASCADE`,
		`index public."DemoAccount_pkey"`:                                  `CREATE UNIQUE INDEX "DemoAccount_pkey" ON public."DemoAccount" USING btree ("userId")`,
		`rows public."DemoAccount"`:                                        `0`,
		`table public."DemoAccount"`:                                       `r`,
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

// 00004 adds the admin tables and the block mark to a database that already
// holds accounts: they read as not blocked; a block needs its time and one of
// the four reasons, and an unblocked account carries no reason or note; an
// admin's e-mail is stored in lower case and the role is one of the two;
// rolling back leaves the schema of 00003 and the accounts.
func TestTheAdminMigrationKeepsTheAccountsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 3)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now())`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 4); err != nil {
		t.Fatalf("migrate up to 4: %v", err)
	}
	var blocked *time.Time
	if err := pool.QueryRow(ctx, `SELECT "blockedAt" FROM "User" WHERE id = 'u1'`).Scan(&blocked); err != nil || blocked != nil {
		t.Errorf("the existing account reads blockedAt %v (%v), want none", blocked, err)
	}
	for _, c := range []struct{ name, sql, constraint string }{
		{"a reason without a time", `UPDATE "User" SET "blockedReason" = 'spam' WHERE id = 'u1'`, "User_block_check"},
		{"a time without a reason", `UPDATE "User" SET "blockedAt" = now() WHERE id = 'u1'`, "User_block_check"},
		{"an unknown reason", `UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'boredom' WHERE id = 'u1'`, "User_block_check"},
		{"a note over 500 characters", `UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'other', "blockedNote" = repeat('a', 501) WHERE id = 'u1'`, "User_block_check"},
		{"an e-mail in capitals", `INSERT INTO "AdminUser" (id, email, name, role) VALUES ('a1', 'Boss@test.local', 'Boss', 'admin')`, "AdminUser_email_check"},
		{"a third role", `INSERT INTO "AdminUser" (id, email, name, role) VALUES ('a1', 'boss@test.local', 'Boss', 'owner')`, "AdminUser_role_check"},
		{"an invite without its expiry", `INSERT INTO "AdminUser" (id, email, name, role, "inviteHash") VALUES ('a1', 'boss@test.local', 'Boss', 'admin', '\x01')`, "AdminUser_invite_check"},
		{"a confirmed code without its secret", `INSERT INTO "AdminUser" (id, email, name, role, "totpConfirmedAt") VALUES ('a1', 'boss@test.local', 'Boss', 'admin', now())`, "AdminUser_totp_check"},
	} {
		if _, err := pool.Exec(ctx, c.sql); err == nil || !strings.Contains(err.Error(), c.constraint) {
			t.Errorf("%s: err %v, want %s to refuse it", c.name, err, c.constraint)
		}
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "AdminUser" (id, email, name, role) VALUES ('a1', 'boss@test.local', 'Boss', 'super_admin');
		UPDATE "User" SET "blockedAt" = now(), "blockedBy" = 'a1', "blockedReason" = 'spam', "blockedNote" = repeat('a', 500) WHERE id = 'u1';
		UPDATE "User" SET "blockedAt" = NULL, "blockedBy" = NULL, "blockedReason" = NULL, "blockedNote" = NULL WHERE id = 'u1'`); err != nil {
		t.Errorf("a valid block and unblock refused: %v", err)
	}
	if _, err := p.DownTo(ctx, 3); err != nil {
		t.Fatalf("roll back to 00003: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 3))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	var n int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "User"`).Scan(&n); err != nil || n != 1 {
		t.Errorf("after the roll back: %d accounts (%v), want 1", n, err)
	}
}

// 00006 adds the outfit generation records: an account keeps its data; a
// record goes with its account; a negative count is refused; rolling back
// leaves the schema of 00005.
func TestTheOutfitGenerationMigrationKeepsTheAccountsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 5)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now()), ('u2', 'two@test.local', 'x', now())`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 6); err != nil {
		t.Fatalf("migrate up to 6: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "OutfitGeneration" ("userId", occasion, outfits) VALUES ('u1', 'work', 3), ('u1', NULL, 0), ('u2', 'date', 2)`); err != nil {
		t.Fatalf("valid records refused: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "OutfitGeneration" ("userId", outfits) VALUES ('u1', -1)`); err == nil || !strings.Contains(err.Error(), "OutfitGeneration_outfits_check") {
		t.Errorf("a negative count: err %v, want OutfitGeneration_outfits_check to refuse it", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "OutfitGeneration" ("userId", outfits) VALUES ('nobody', 1)`); err == nil || !strings.Contains(err.Error(), "OutfitGeneration_userId_fkey") {
		t.Errorf("an unknown user: err %v, want OutfitGeneration_userId_fkey to refuse it", err)
	}
	if _, err := pool.Exec(ctx, `DELETE FROM "User" WHERE id = 'u1'`); err != nil {
		t.Fatal(err)
	}
	var left []string
	rows, err := pool.Query(ctx, `SELECT "userId" FROM "OutfitGeneration" ORDER BY id`)
	if err != nil {
		t.Fatal(err)
	}
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			t.Fatal(err)
		}
		left = append(left, id)
	}
	if err := rows.Err(); err != nil || !slices.Equal(left, []string{"u2"}) {
		t.Errorf("after deleting u1 the records of %v are left (%v), want u2's only", left, err)
	}
	if _, err := p.DownTo(ctx, 5); err != nil {
		t.Fatalf("roll back to 00005: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 5))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	var n int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "User"`).Scan(&n); err != nil || n != 1 {
		t.Errorf("after the roll back: %d accounts (%v), want 1", n, err)
	}
}

// 00007 adds indexes only: the rows stay, and rolling back leaves the
// schema of 00006.
func TestTheDashboardIndexMigrationKeepsTheRowsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 6)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now())`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 7); err != nil {
		t.Fatalf("migrate up to 7: %v", err)
	}
	var n int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "User"`).Scan(&n); err != nil || n != 1 {
		t.Errorf("after 00007: %d accounts (%v), want 1", n, err)
	}
	if _, err := p.DownTo(ctx, 6); err != nil {
		t.Fatalf("roll back to 00006: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 6))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "User"`).Scan(&n); err != nil || n != 1 {
		t.Errorf("after the roll back: %d accounts (%v), want 1", n, err)
	}
}

// 00008 starts the active days from the sessions (one per user and
// Tashkent day, with its first time) and gives the saved outfits the time
// they were stored; rolling back leaves the schema of 00007 and the rows.
func TestTheActiveDaysMigrationStartsFromTheSessionsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 7)
	exec := func(sql string, args ...any) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql, args...); err != nil {
			t.Fatal(err)
		}
	}
	exec(`INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'one@test.local', 'x', now()), ('u2', 'two@test.local', 'x', now())`)
	exec(`INSERT INTO "SessionFamily" (id, "userId", "createdAt", "absoluteExpiresAt") VALUES ('f1', 'u1', now(), now() + interval '90 days'), ('f2', 'u2', now(), now() + interval '90 days')`)
	// u1: 18:00 and 20:00 UTC on 1 November are 23:00 on the 1st and 01:00
	// on the 2nd in Tashkent; 21:00 is later on the 2nd. u2: once.
	exec(`INSERT INTO "Session" (id, "userId", "familyId", "tokenHash", "createdAt", "expiresAt") VALUES
		('s1', 'u1', 'f1', 'h1', '2026-11-01 18:00', now()), ('s2', 'u1', 'f1', 'h2', '2026-11-01 21:00', now()),
		('s3', 'u1', 'f1', 'h3', '2026-11-01 20:00', now()), ('s4', 'u2', 'f2', 'h4', '2026-11-03 06:00', now())`)
	exec(`INSERT INTO "Outfit" (id, "userId", "isSaved", "createdAt", "updatedAt") VALUES
		('o1', 'u1', true, '2026-10-20 08:00', now()), ('o2', 'u1', false, '2026-10-21 08:00', now())`)
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 8); err != nil {
		t.Fatalf("migrate up to 8: %v", err)
	}
	var days, saved string
	if err := pool.QueryRow(ctx, `SELECT string_agg("userId" || ' ' || day::text || ' ' || to_char("firstAt" AT TIME ZONE 'UTC', 'HH24:MI'), ', ' ORDER BY "userId", day) FROM "UserActiveDay"`).Scan(&days); err != nil {
		t.Fatal(err)
	}
	if want := "u1 2026-11-01 18:00, u1 2026-11-02 20:00, u2 2026-11-03 06:00"; days != want {
		t.Errorf("active days %q, want %q", days, want)
	}
	if err := pool.QueryRow(ctx, `SELECT string_agg(id || ' ' || COALESCE(to_char("savedAt" AT TIME ZONE 'UTC', 'MM-DD HH24:MI'), '-'), ', ' ORDER BY id) FROM "Outfit"`).Scan(&saved); err != nil {
		t.Fatal(err)
	}
	if want := "o1 10-20 08:00, o2 -"; saved != want {
		t.Errorf("save times %q, want %q", saved, want)
	}
	if _, err := p.DownTo(ctx, 7); err != nil {
		t.Fatalf("roll back to 00007: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 7))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	var n int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "Outfit"`).Scan(&n); err != nil || n != 2 {
		t.Errorf("after the roll back: %d outfits (%v), want 2", n, err)
	}
}

// 00009 adds an index only: the feedback stays, and rolling back leaves
// the schema of 00008.
func TestTheFeedbackIndexMigrationKeepsTheRowsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 8)
	for _, sql := range []string{
		`INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now())`,
		`INSERT INTO "Outfit" (id, "userId", "updatedAt") VALUES ('o1', 'u1', now())`,
		`INSERT INTO "OutfitFeedback" (id, "userId", "outfitId", feedback) VALUES ('f1', 'u1', 'o1', 'liked')`,
	} {
		if _, err := pool.Exec(ctx, sql); err != nil {
			t.Fatal(err)
		}
	}
	feedback := func(when string) {
		t.Helper()
		var n int
		if err := pool.QueryRow(ctx, `SELECT count(*) FROM "OutfitFeedback"`).Scan(&n); err != nil || n != 1 {
			t.Errorf("%s: %d feedback rows (%v), want 1", when, n, err)
		}
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 9); err != nil {
		t.Fatalf("migrate up to 9: %v", err)
	}
	feedback("after 00009")
	if _, err := p.DownTo(ctx, 8); err != nil {
		t.Fatalf("roll back to 00008: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 8))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	feedback("after the roll back")
}

// 00010 adds a table only: the accounts stay, and rolling back leaves the
// schema of 00009.
func TestTheClientErrorMigrationKeepsTheRowsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 9)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now())`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 10); err != nil {
		t.Fatalf("migrate up to 10: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "ClientError" (platform, kind, fatal, "appVersion", "errorType", message) VALUES ('android', 'flutter', false, '1.0.0', 'StateError', 'm')`); err != nil {
		t.Fatalf("store a report: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "ClientError" (platform, kind, fatal, "appVersion", "errorType", message) VALUES ('windows', 'flutter', false, '1.0.0', 'StateError', 'm')`); err == nil {
		t.Error("a report of an unknown platform was stored")
	}
	if _, err := p.DownTo(ctx, 9); err != nil {
		t.Fatalf("roll back to 00009: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 9))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	var n int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "User"`).Scan(&n); err != nil || n != 1 {
		t.Errorf("after the roll back: %d accounts (%v), want 1", n, err)
	}
}

// 00011 makes the e-mail and the password optional together and adds the
// phone number and the SMS codes: the existing accounts keep their e-mail
// and password; the checks refuse an account with neither identity, an
// e-mail without a password, a malformed or duplicate number and a code of
// an unknown purpose; rolling back leaves the schema of 00010, and refuses
// while a phone-only account exists.
func TestThePhoneMigrationKeepsTheAccountsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 10)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now())`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 11); err != nil {
		t.Fatalf("migrate up to 11: %v", err)
	}
	var email, hash string
	var phone *string
	if err := pool.QueryRow(ctx, `SELECT email, "passwordHash", phone FROM "User" WHERE id = 'u1'`).Scan(&email, &hash, &phone); err != nil {
		t.Fatal(err)
	}
	if email != "old@test.local" || hash != "x" || phone != nil {
		t.Errorf("the existing account reads %q %q %v", email, hash, phone)
	}
	for _, c := range []struct{ sql, constraint string }{
		{`INSERT INTO "User" (id, "updatedAt") VALUES ('n1', now())`, "User_identity_check"},
		{`INSERT INTO "User" (id, email, "updatedAt") VALUES ('n2', 'a@test.local', now())`, "User_password_check"},
		{`INSERT INTO "User" (id, phone, "passwordHash", "updatedAt") VALUES ('n3', '+998901234567', 'x', now())`, "User_password_check"},
		{`INSERT INTO "User" (id, phone, "updatedAt") VALUES ('n4', '998901234567', now())`, "User_phone_check"},
		{`INSERT INTO "User" (id, phone, "updatedAt") VALUES ('n5', '+99890123456', now())`, "User_phone_check"},
		{`INSERT INTO "PhoneCode" (id, purpose, phone, "codeHash", "sentAt", "expiresAt") VALUES ('c1', 'reset', '+998901234567', 'h', now(), now())`, "PhoneCode_purpose_check"},
		{`INSERT INTO "PhoneCode" (id, purpose, phone, "codeHash", "sentAt", "expiresAt") VALUES ('c2', 'link', '+998901234567', 'h', now(), now())`, "PhoneCode_user_check"},
		{`INSERT INTO "PhoneCode" (id, purpose, phone, "userId", "codeHash", "sentAt", "expiresAt") VALUES ('c3', 'sign_in', '+998901234567', 'u1', 'h', now(), now())`, "PhoneCode_user_check"},
	} {
		if _, err := pool.Exec(ctx, c.sql); err == nil || !strings.Contains(err.Error(), c.constraint) {
			t.Errorf("%s: err %v, want %s", c.sql, err, c.constraint)
		}
	}
	// A phone-only account, and a number on an e-mail account.
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, phone, "updatedAt") VALUES ('p1', '+998901234567', now());
		UPDATE "User" SET phone = '+998935550011' WHERE id = 'u1'`); err != nil {
		t.Fatalf("phone accounts: %v", err)
	}
	if _, err := pool.Exec(ctx, `UPDATE "User" SET phone = '+998901234567' WHERE id = 'u1'`); err == nil || !strings.Contains(err.Error(), "User_phone_key") {
		t.Errorf("a duplicate number: %v", err)
	}
	// One sign-in code per number, one link code per account.
	if _, err := pool.Exec(ctx, `INSERT INTO "PhoneCode" (id, purpose, phone, "codeHash", "sentAt", "expiresAt") VALUES ('s1', 'sign_in', '+998901234567', 'h', now(), now());
		INSERT INTO "PhoneCode" (id, purpose, phone, "userId", "codeHash", "sentAt", "expiresAt") VALUES ('l1', 'link', '+998901234567', 'u1', 'h', now(), now())`); err != nil {
		t.Fatalf("codes: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "PhoneCode" (id, purpose, phone, "codeHash", "sentAt", "expiresAt") VALUES ('s2', 'sign_in', '+998901234567', 'h', now(), now())`); err == nil || !strings.Contains(err.Error(), "PhoneCode_sign_in_key") {
		t.Errorf("a second sign-in code: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "PhoneCode" (id, purpose, phone, "userId", "codeHash", "sentAt", "expiresAt") VALUES ('l2', 'link', '+998935550011', 'u1', 'h', now(), now())`); err == nil || !strings.Contains(err.Error(), "PhoneCode_link_key") {
		t.Errorf("a second link code: %v", err)
	}

	// Rolling back is refused while the phone-only account exists, and
	// changes nothing.
	if _, err := p.DownTo(ctx, 10); err == nil {
		t.Fatal("rolled back over a phone-only account")
	}
	var n int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "PhoneCode"`).Scan(&n); err != nil || n != 2 {
		t.Errorf("after the refused roll back: %d codes (%v), want 2", n, err)
	}
	if _, err := pool.Exec(ctx, `DELETE FROM "User" WHERE id = 'p1'`); err != nil {
		t.Fatal(err)
	}
	if _, err := p.DownTo(ctx, 10); err != nil {
		t.Fatalf("roll back to 00010: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 10))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	if err := pool.QueryRow(ctx, `SELECT email, "passwordHash" FROM "User" WHERE id = 'u1'`).Scan(&email, &hash); err != nil || email != "old@test.local" || hash != "x" {
		t.Errorf("after the roll back: %q %q (%v)", email, hash, err)
	}
}

// 00012 adds a table only: the accounts and outfits stay, a day goes with
// its outfit, and rolling back leaves the schema of 00011.
func TestTheOutfitCalendarMigrationKeepsTheRowsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 11)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now());
		INSERT INTO "Outfit" (id, "userId", "isSaved", "savedAt", "updatedAt") VALUES ('o1', 'u1', true, now(), now()), ('o2', 'u1', true, now(), now())`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 12); err != nil {
		t.Fatalf("migrate up to 12: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "OutfitDay" ("userId", day, "outfitId", worn) VALUES ('u1', '2026-12-10', 'o1', false), ('u1', '2026-12-11', 'o2', true)`); err != nil {
		t.Fatalf("store two days: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "OutfitDay" ("userId", day, "outfitId", worn) VALUES ('u1', '2026-12-10', 'o2', false)`); err == nil {
		t.Error("a second outfit was stored on a day")
	}
	if _, err := pool.Exec(ctx, `DELETE FROM "Outfit" WHERE id = 'o1'`); err != nil {
		t.Fatal(err)
	}
	var days int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "OutfitDay"`).Scan(&days); err != nil || days != 1 {
		t.Errorf("after deleting an outfit: %d days (%v), want 1", days, err)
	}
	if _, err := p.DownTo(ctx, 11); err != nil {
		t.Fatalf("roll back to 00011: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 11))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	var n int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "Outfit"`).Scan(&n); err != nil || n != 1 {
		t.Errorf("after the roll back: %d outfits (%v), want 1", n, err)
	}
}

// 00013 adds two indexes only: the items stay, and rolling back leaves the
// schema of 00012.
func TestTheWardrobeOwnerIndexMigrationKeepsTheRowsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 12)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now());
		INSERT INTO "WardrobeItem" (id, "userId", category, "updatedAt") VALUES ('i1', 'u1', 'shirt', now()), ('i2', 'u1', 'pants', now())`); err != nil {
		t.Fatal(err)
	}
	items := func(when string) {
		t.Helper()
		var n int
		if err := pool.QueryRow(ctx, `SELECT count(*) FROM "WardrobeItem"`).Scan(&n); err != nil || n != 2 {
			t.Errorf("%s: %d items (%v), want 2", when, n, err)
		}
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 13); err != nil {
		t.Fatalf("migrate up to 13: %v", err)
	}
	items("after 00013")
	if _, err := p.DownTo(ctx, 12); err != nil {
		t.Fatalf("roll back to 00012: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 12))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	items("after the roll back")
}

// 00014 adds the upload record: a state and its reason go together, the row
// goes with its account, and rolling back leaves the schema of 00013.
func TestTheWardrobeUploadMigrationHoldsItsRulesAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 13)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now())`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 14); err != nil {
		t.Fatalf("migrate up to 14: %v", err)
	}
	sample := make([]byte, 32*32*3)
	insertWith := func(id, state string, reason any, sample []byte, hint string) error {
		_, err := pool.Exec(ctx, `INSERT INTO "WardrobeUpload" (id, "userId", state, reason, "storageKey", "displayKey", "thumbnailKey", width, height, "mimeType", bytes, sha256, sample, "hintName")
			VALUES ($1, 'u1', $2, $3, 'users/u1/a.jpg', 'users/u1/a_display.webp', 'users/u1/a_thumb.webp', 800, 600, 'image/jpeg', 1000, 'ab', $4, $5)`, id, state, reason, sample, hint)
		return err
	}
	insert := func(id, state string, reason any) error { return insertWith(id, state, reason, sample, "shirt.jpg") }
	// The mock's inputs: a sample of exactly 32x32 RGB, a name of at most
	// 255 characters (counted in characters, not bytes).
	if err := insertWith("s1", "analysing", nil, sample, strings.Repeat("ʻ", 255)); err != nil {
		t.Errorf("a 255-character name: %v", err)
	}
	for name, bad := range map[string]func() error{
		"a short sample":       func() error { return insertWith("s2", "analysing", nil, sample[1:], "a.jpg") },
		"a long sample":        func() error { return insertWith("s3", "analysing", nil, append(sample, 0), "a.jpg") },
		"a 256-character name": func() error { return insertWith("s4", "analysing", nil, sample, strings.Repeat("a", 256)) },
		"no sample":            func() error { return insertWith("s5", "analysing", nil, nil, "a.jpg") },
	} {
		if bad() == nil {
			t.Errorf("stored %s", name)
		}
	}
	for _, ok := range []struct {
		id, state string
		reason    any
	}{{"a1", "analysing", nil}, {"f1", "failed", "ai_unavailable"}, {"r1", "rejected", "no_garment"}, {"r2", "rejected", "image_rejected"}} {
		if err := insert(ok.id, ok.state, ok.reason); err != nil {
			t.Errorf("%s %v: %v", ok.state, ok.reason, err)
		}
	}
	for _, bad := range []struct {
		id, state string
		reason    any
	}{{"x1", "done", nil}, {"x2", "analysing", "no_garment"}, {"x3", "failed", nil}, {"x4", "failed", "no_garment"}, {"x5", "rejected", "ai_unavailable"}, {"x6", "rejected", nil}} {
		if err := insert(bad.id, bad.state, bad.reason); err == nil {
			t.Errorf("stored %s with reason %v", bad.state, bad.reason)
		}
	}
	if _, err := pool.Exec(ctx, `DELETE FROM "User" WHERE id = 'u1'`); err != nil {
		t.Fatal(err)
	}
	var n int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "WardrobeUpload"`).Scan(&n); err != nil || n != 0 {
		t.Errorf("after deleting the account: %d uploads (%v), want 0", n, err)
	}
	if _, err := p.DownTo(ctx, 13); err != nil {
		t.Fatalf("roll back to 00013: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 13))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
}

// 00015 adds the state of the stylist's answer: the messages already stored
// read as answered, a state goes with its reason, its unit and its time, an
// assistant's message has none, and rolling back leaves the schema of 00014.
func TestTheStylistReplyMigrationHoldsItsRulesAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 14)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now());
		INSERT INTO "AiConversation" (id, "userId", "updatedAt") VALUES ('c1', 'u1', now());
		INSERT INTO "AiMessage" (id, "conversationId", role, content) VALUES ('old-user', 'c1', 'user', 'Salom'), ('old-assistant', 'c1', 'assistant', 'Assalomu alaykum')`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 15); err != nil {
		t.Fatalf("migrate up to 15: %v", err)
	}
	stateOf := func(id string) string {
		var state *string
		if err := pool.QueryRow(ctx, `SELECT "replyState" FROM "AiMessage" WHERE id = $1`, id).Scan(&state); err != nil {
			t.Fatal(err)
		}
		if state == nil {
			return "null"
		}
		return *state
	}
	if got := stateOf("old-user"); got != "answered" {
		t.Errorf("an older user's message reads %s, want answered", got)
	}
	if got := stateOf("old-assistant"); got != "null" {
		t.Errorf("an older answer reads %s, want null", got)
	}
	type row struct {
		role, state, reason, day, asked any
	}
	insert := func(id string, r row) error {
		_, err := pool.Exec(ctx, `INSERT INTO "AiMessage" (id, "conversationId", role, content, "replyState", "replyReason", "chargedDay", "askedAt")
			VALUES ($1, 'c1', $2, 'x', $3, $4, $5::date, $6::timestamp(3))`, id, r.role, r.state, r.reason, r.day, r.asked)
		return err
	}
	day, asked := "2026-12-13", "2026-12-13 10:00:00"
	for name, ok := range map[string]row{
		"answering with a unit":          {"user", "answering", nil, day, asked},
		"answering by the mock":          {"user", "answering", nil, nil, asked},
		"answered":                       {"user", "answered", nil, nil, asked},
		"failed, the AI unavailable":     {"user", "failed", "ai_unavailable", nil, asked},
		"failed, the stylist turned off": {"user", "failed", "stylist_disabled", nil, nil},
		"an answer":                      {"assistant", nil, nil, nil, nil},
	} {
		if err := insert("ok-"+strings.ReplaceAll(name, " ", "-"), ok); err != nil {
			t.Errorf("%s: %v", name, err)
		}
	}
	for name, bad := range map[string]row{
		"a user's message without a state": {"user", nil, nil, nil, nil},
		"an unknown state":                 {"user", "done", nil, nil, asked},
		"answering without a time":         {"user", "answering", nil, day, nil},
		"answering with a reason":          {"user", "answering", "ai_unavailable", day, asked},
		"answered holding a unit":          {"user", "answered", nil, day, asked},
		"answered with a reason":           {"user", "answered", "ai_unavailable", nil, asked},
		"failed without a reason":          {"user", "failed", nil, nil, asked},
		"failed with an unknown reason":    {"user", "failed", "no_garment", nil, asked},
		"failed holding a unit":            {"user", "failed", "ai_unavailable", day, asked},
		"an answer with a state":           {"assistant", "answered", nil, nil, nil},
		"an answer with a unit":            {"assistant", nil, nil, day, nil},
		"an answer with a time":            {"assistant", nil, nil, nil, asked},
		"an answer with a reason":          {"assistant", nil, "ai_unavailable", nil, nil},
	} {
		if insert("bad-"+strings.ReplaceAll(name, " ", "-"), bad) == nil {
			t.Errorf("stored %s", name)
		}
	}
	if _, err := p.DownTo(ctx, 14); err != nil {
		t.Fatalf("roll back to 00014: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 14))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
}

// pickCheck is OutfitGeneration_pick_check as PostgreSQL prints it; the
// first run of the schema test shows it when it differs.
const pickCheck = `CHECK (((("pickId" IS NULL) AND ("pickState" IS NULL) AND ("pickReason" IS NULL) AND ("pickTempId" IS NULL) AND ("pickExplanation" IS NULL) AND ("pickAsk" IS NULL) AND ("chargedDay" IS NULL)) OR (("pickId" IS NOT NULL) AND ("pickState" IS NOT NULL) AND ((("pickState" = 'pending'::text) AND ("pickReason" IS NULL) AND ("pickTempId" IS NULL) AND ("pickExplanation" IS NULL) AND ("pickAsk" IS NOT NULL) AND ("chargedDay" IS NOT NULL)) OR (("pickState" = 'done'::text) AND ("pickReason" IS NULL) AND ("pickTempId" IS NOT NULL) AND ("pickAsk" IS NULL) AND ("chargedDay" IS NULL)) OR (("pickState" = 'none'::text) AND ("pickReason" IS NOT NULL) AND ("pickReason" = ANY (ARRAY['ai_unavailable'::text, 'outfit_disabled'::text])) AND ("pickTempId" IS NULL) AND ("pickExplanation" IS NULL) AND ("pickAsk" IS NULL) AND ("chargedDay" IS NULL))))))`

// 00016 adds the stylist's choice to a generation's record: the records
// already there asked for none; a choice holds a unit only while pending.
func TestTheOutfitPickMigrationHoldsItsRulesAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 15)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now());
		INSERT INTO "OutfitGeneration" ("userId", occasion, outfits) VALUES ('u1', 'work', 3)`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 16); err != nil {
		t.Fatalf("migrate up to 16: %v", err)
	}
	var older int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "OutfitGeneration" WHERE "pickId" IS NULL AND "pickState" IS NULL AND outfits = 3`).Scan(&older); err != nil || older != 1 {
		t.Errorf("the older record: %d, %v", older, err)
	}
	type row struct {
		id, state, reason, tempID, explanation, ask, day any
	}
	n := 0
	insert := func(r row) error {
		n++
		_, err := pool.Exec(ctx, `INSERT INTO "OutfitGeneration" ("userId", outfits, "pickId", "pickState", "pickReason", "pickTempId", "pickExplanation", "pickAsk", "chargedDay")
			VALUES ('u1', 3, $1, $2, $3, $4, $5, $6::jsonb, $7::date)`, r.id, r.state, r.reason, r.tempID, r.explanation, r.ask, r.day)
		return err
	}
	id := func() string { return fmt.Sprintf("pick-%d", n) }
	day, ask := "2026-12-13", `{"context":"x","tempIds":["a"]}`
	for name, ok := range map[string]row{
		"no choice":                   {nil, nil, nil, nil, nil, nil, nil},
		"pending with its unit":       {"", "pending", nil, nil, nil, ask, day},
		"done with an explanation":    {"", "done", nil, "a", "Shu obraz.", nil, nil},
		"done without an explanation": {"", "done", nil, "a", nil, nil, nil},
		"none, the AI unavailable":    {"", "none", "ai_unavailable", nil, nil, nil, nil},
		"none, the AI switched off":   {"", "none", "outfit_disabled", nil, nil, nil, nil},
	} {
		if ok.id == "" {
			ok.id = id()
		}
		if err := insert(ok); err != nil {
			t.Errorf("%s: %v", name, err)
		}
	}
	for name, bad := range map[string]row{
		"a state without an id":         {nil, "pending", nil, nil, nil, ask, day},
		"an id without a state":         {"", nil, nil, nil, nil, nil, nil},
		"an unknown state":              {"", "answered", nil, nil, nil, nil, nil},
		"pending without what to ask":   {"", "pending", nil, nil, nil, nil, day},
		"pending without a unit":        {"", "pending", nil, nil, nil, ask, nil},
		"pending with a choice":         {"", "pending", nil, "a", nil, ask, day},
		"done without the outfit":       {"", "done", nil, nil, "Shu obraz.", nil, nil},
		"done holding a unit":           {"", "done", nil, "a", nil, nil, day},
		"done keeping what was asked":   {"", "done", nil, "a", nil, ask, nil},
		"done with a reason":            {"", "done", "ai_unavailable", "a", nil, nil, nil},
		"none without a reason":         {"", "none", nil, nil, nil, nil, nil},
		"none with an unknown reason":   {"", "none", "stylist_disabled", nil, nil, nil, nil},
		"none with an outfit":           {"", "none", "ai_unavailable", "a", nil, nil, nil},
		"none holding a unit":           {"", "none", "ai_unavailable", nil, nil, nil, day},
		"no choice holding a unit":      {nil, nil, nil, nil, nil, nil, day},
		"no choice with what to ask":    {nil, nil, nil, nil, nil, ask, nil},
		"no choice with an explanation": {nil, nil, nil, nil, "Shu obraz.", nil, nil},
	} {
		if bad.id == "" {
			bad.id = id()
		}
		if insert(bad) == nil {
			t.Errorf("stored %s", name)
		}
	}
	twice := `INSERT INTO "OutfitGeneration" ("userId", outfits, "pickId", "pickState", "pickTempId") VALUES ('u1', 3, 'pick-twice', 'done', 'b')`
	if _, err := pool.Exec(ctx, twice); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, twice); err == nil {
		t.Error("stored a second record with the same pick id")
	}
	if _, err := p.DownTo(ctx, 15); err != nil {
		t.Fatalf("roll back to 00015: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 15))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
}

// 00017 adds the e-mail codes and the confirmed address: the accounts
// already there have none confirmed; a code row holds its rules; a reset
// code goes with its account; rolling back leaves the schema of 00016.
func TestTheEmailCodeMigrationHoldsItsRulesAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 16)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now());
		INSERT INTO "User" (id, phone, "updatedAt") VALUES ('u2', '+998901234567', now())`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 17); err != nil {
		t.Fatalf("migrate up to 17: %v", err)
	}
	var unconfirmed int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "User" WHERE "emailVerifiedAt" IS NULL`).Scan(&unconfirmed); err != nil || unconfirmed != 2 {
		t.Errorf("accounts without a confirmed address: %d, %v", unconfirmed, err)
	}
	if _, err := pool.Exec(ctx, `UPDATE "User" SET "emailVerifiedAt" = atlas_now() WHERE id = 'u1'`); err != nil {
		t.Errorf("an account with an e-mail confirmed: %v", err)
	}
	if _, err := pool.Exec(ctx, `UPDATE "User" SET "emailVerifiedAt" = atlas_now() WHERE id = 'u2'`); err == nil {
		t.Error("an account without an e-mail has a confirmed address")
	}
	n := 0
	insert := func(purpose, email string, userID any) error {
		n++
		_, err := pool.Exec(ctx, `INSERT INTO "EmailCode" (id, purpose, email, "userId", "expiresAt") VALUES ($1, $2, $3, $4, atlas_now())`,
			fmt.Sprintf("ec%d", n), purpose, email, userID)
		return err
	}
	for name, err := range map[string]error{
		"a registration code":            insert("register", "new@test.local", nil),
		"a reset code of its account":    insert("reset", "old@test.local", "u1"),
		"the same address, two purposes": insert("register", "old@test.local", nil),
	} {
		if err != nil {
			t.Errorf("%s: %v", name, err)
		}
	}
	for name, err := range map[string]error{
		"a second registration code":    insert("register", "new@test.local", nil),
		"a registration code of a user": insert("register", "other@test.local", "u1"),
		"a reset code of nobody":        insert("reset", "nobody@test.local", nil),
		"an unknown purpose":            insert("sign_in", "x@test.local", nil),
		"an address not lower case":     insert("register", "New@test.local", nil),
		"an address with spaces":        insert("register", " new2@test.local", nil),
		"an empty address":              insert("register", "", nil),
		"a code of an unknown account":  insert("reset", "ghost@test.local", "nobody"),
	} {
		if err == nil {
			t.Errorf("stored %s", name)
		}
	}
	if _, err := pool.Exec(ctx, `UPDATE "EmailCode" SET attempts = -1 WHERE id = 'ec1'`); err == nil {
		t.Error("stored a negative count of tries")
	}
	if _, err := pool.Exec(ctx, `DELETE FROM "User" WHERE id = 'u1'`); err != nil {
		t.Fatal(err)
	}
	var left int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "EmailCode" WHERE purpose = 'reset'`).Scan(&left); err != nil || left != 0 {
		t.Errorf("reset codes left after the account went: %d, %v", left, err)
	}
	if _, err := p.DownTo(ctx, 16); err != nil {
		t.Fatalf("roll back to 00016: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 16))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
}

// 00026 lets an account have an e-mail and no password, and adds the codes
// that sign in with an address and that link one (AU,
// docs/plan/AU-one-sign-in.md): what was there stays; a sign-in code is one
// per address, a link code one per account whatever its address; rolling
// back is refused while an account the old schema cannot hold exists, and
// otherwise removes only the codes it cannot hold.
func TestTheEmailSignInMigrationHoldsItsRulesAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 25)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'old@test.local', 'x', now());
		INSERT INTO "User" (id, phone, "updatedAt") VALUES ('u2', '+998901234567', now());
		INSERT INTO "EmailCode" (id, purpose, email, "userId", "expiresAt") VALUES ('old-reset', 'reset', 'old@test.local', 'u1', atlas_now()), ('old-register', 'register', 'new@test.local', NULL, atlas_now())`); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `UPDATE "User" SET "passwordHash" = NULL WHERE id = 'u1'`); err == nil {
		t.Fatal("before 00026 an account with an e-mail could already lose its password: this test shows nothing")
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 26); err != nil {
		t.Fatalf("migrate up to 26: %v", err)
	}
	ids := func(sql string) string {
		t.Helper()
		var out string
		if err := pool.QueryRow(ctx, sql).Scan(&out); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
		return out
	}
	const codes = `SELECT coalesce(string_agg(id, ' ' ORDER BY id), '') FROM "EmailCode"`
	if got := ids(codes); got != "old-register old-reset" {
		t.Errorf("the codes after the migration: %q", got)
	}
	if got := ids(`SELECT string_agg(concat_ws(':', id, email, phone, "passwordHash"), ' ' ORDER BY id) FROM "User"`); got != "u1:old@test.local:x u2:+998901234567" {
		t.Errorf("the accounts after the migration: %q", got)
	}

	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "emailVerifiedAt", "updatedAt") VALUES ('u3', 'mail-only@test.local', now(), now())`); err != nil {
		t.Errorf("an account with an e-mail and no password: %v", err)
	}
	if _, err := pool.Exec(ctx, `UPDATE "User" SET "passwordHash" = 'x' WHERE id = 'u2'`); err == nil || !strings.Contains(err.Error(), "User_password_check") {
		t.Errorf("a password without an e-mail: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, "updatedAt") VALUES ('u4', now())`); err == nil || !strings.Contains(err.Error(), "User_identity_check") {
		t.Errorf("an account without an e-mail and a number: %v", err)
	}

	insert := func(id, purpose, email string, userID any) error {
		_, err := pool.Exec(ctx, `INSERT INTO "EmailCode" (id, purpose, email, "userId", "expiresAt") VALUES ($1, $2, $3, $4, atlas_now())`, id, purpose, email, userID)
		return err
	}
	for _, ok := range []struct {
		id, purpose, email string
		userID             any
	}{
		{"s1", "sign_in", "old@test.local", nil},
		{"s2", "sign_in", "free@test.local", nil},
		{"l1", "link", "free@test.local", "u1"},
		{"l2", "link", "free@test.local", "u2"}, // two accounts may ask for one address
	} {
		if err := insert(ok.id, ok.purpose, ok.email, ok.userID); err != nil {
			t.Errorf("%s of %s for %v: %v", ok.purpose, ok.email, ok.userID, err)
		}
	}
	for _, bad := range []struct {
		name, purpose, email string
		userID               any
		constraint           string
	}{
		{"a second sign-in code", "sign_in", "old@test.local", nil, "EmailCode_purpose_email_key"},
		{"a second registration code", "register", "new@test.local", nil, "EmailCode_purpose_email_key"},
		{"a second reset code", "reset", "old@test.local", "u1", "EmailCode_purpose_email_key"},
		{"a second link code of an account", "link", "other@test.local", "u1", "EmailCode_link_key"},
		{"a sign-in code of an account", "sign_in", "x@test.local", "u1", "EmailCode_user_check"},
		{"a link code of nobody", "link", "x@test.local", nil, "EmailCode_user_check"},
		{"an unknown purpose", "other", "x@test.local", nil, "EmailCode_"},
	} {
		if err := insert("bad", bad.purpose, bad.email, bad.userID); err == nil || !strings.Contains(err.Error(), bad.constraint) {
			t.Errorf("%s: %v, want %s", bad.name, err, bad.constraint)
		}
	}
	if _, err := pool.Exec(ctx, `DELETE FROM "User" WHERE id = 'u2'`); err != nil {
		t.Fatal(err)
	}
	if got := ids(codes); got != "l1 old-register old-reset s1 s2" {
		t.Errorf("the codes after u2 went: %q", got)
	}

	// The old schema cannot hold an e-mail without a password: rolling back
	// is refused, and changes nothing.
	if _, err := p.DownTo(ctx, 25); err == nil || !strings.Contains(err.Error(), "User_password_check") {
		t.Fatalf("roll back over an account without a password: %v", err)
	}
	if got := ids(codes); got != "l1 old-register old-reset s1 s2" {
		t.Errorf("the codes after the refused roll back: %q", got)
	}
	if got := ids(`SELECT string_agg(id, ' ' ORDER BY id) FROM "User"`); got != "u1 u3" {
		t.Errorf("the accounts after the refused roll back: %q", got)
	}
	if _, err := pool.Exec(ctx, `DELETE FROM "User" WHERE id = 'u3'`); err != nil {
		t.Fatal(err)
	}
	if _, err := p.DownTo(ctx, 25); err != nil {
		t.Fatalf("roll back to 00025: %v", err)
	}
	if got := ids(codes); got != "old-register old-reset" {
		t.Errorf("the codes after the roll back: %q", got)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 25))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	if _, err := p.UpTo(ctx, 26); err != nil {
		t.Fatalf("migrate up to 26 again: %v", err)
	}
}

// 00018 adds the AI content reports and the outfits' stylist mark (R4,
// docs/plan/R4.md): an outfit an answer names is marked as saved from it
// when its explanation is the answer's text, whole or cut where the save
// cut it (2000 UTF-16 units, whole characters), and only then; a report
// row holds its rules, one per text and user, and goes with its account;
// rolling back leaves the schema of 00017.
func TestTheAiReportMigrationMarksOutfitsAndHoldsItsRulesAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 17)
	exec := func(sql string, args ...any) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql, args...); err != nil {
			t.Fatalf("%v\n%s", err, sql)
		}
	}
	exec(`INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'one@test.local', 'x', now()), ('u2', 'two@test.local', 'x', now());
		INSERT INTO "AiConversation" (id, "userId", title, "contextJson", "updatedAt") VALUES ('c1', 'u1', 'Savol', '{}', now()), ('c2', 'u2', 'Savol', '{}', now())`)
	// A character past U+FFFF is two UTF-16 units: a cut never splits it.
	astral := strings.Repeat("a", 1999) + "😀" + " davomi"
	exact := strings.Repeat("b", 2000) + "c"
	type saved struct {
		outfit, user, explanation   string
		message, conversation, role string
		content, metadata           string
		marked                      bool
	}
	meta := func(outfit string) string { return `{"referencedItemIds":["x"],"savedOutfitId":"` + outfit + `"}` }
	cases := []saved{
		{"o-whole", "u1", "Oq futbolka va ko‘k jinsi.", "m1", "c1", "assistant", "Oq futbolka va ko‘k jinsi.", meta("o-whole"), true},
		{"o-astral", "u1", strings.Repeat("a", 1999), "m2", "c1", "assistant", astral, meta("o-astral"), true},
		{"o-exact", "u1", strings.Repeat("b", 2000), "m3", "c1", "assistant", exact, meta("o-exact"), true},
		{"o-short", "u1", strings.Repeat("b", 1999), "m4", "c1", "assistant", exact, meta("o-short"), false},
		{"o-prefix", "u1", "Oq futbolka", "m5", "c1", "assistant", "Oq futbolka va ko‘k jinsi.", meta("o-prefix"), false},
		{"o-other-text", "u1", "Engine matni.", "m6", "c1", "assistant", "Stilist matni.", meta("o-other-text"), false},
		{"o-other-user", "u1", "Bir xil matn.", "m7", "c2", "assistant", "Bir xil matn.", meta("o-other-user"), false},
		{"o-user-message", "u1", "Mening savolim.", "m8", "c1", "user", "Mening savolim.", meta("o-user-message"), false},
		{"o-unreadable", "u1", "Buzuq.", "m9", "c1", "assistant", "Buzuq.", `{"savedOutfitId":`, false},
		{"o-no-explanation", "u1", "", "m10", "c1", "assistant", "Javob.", meta("o-no-explanation"), false},
	}
	for i, c := range cases {
		var explanation any = c.explanation
		if c.outfit == "o-no-explanation" {
			explanation = nil
		}
		exec(`INSERT INTO "Outfit" (id, "userId", explanation, "isSaved", "savedAt", "updatedAt") VALUES ($1, $2, $3, true, now(), now())`, c.outfit, c.user, explanation)
		replyState := any(nil)
		if c.role == "user" {
			replyState = "answered"
		}
		exec(`INSERT INTO "AiMessage" (id, "conversationId", role, content, "metadataJson", "replyState", "createdAt") VALUES ($1, $2, $3, $4, $5, $6, now() + $7 * interval '1 second')`,
			c.message, c.conversation, c.role, c.content, c.metadata, replyState, i)
	}
	exec(`INSERT INTO "Outfit" (id, "userId", explanation, "isSaved", "savedAt", "updatedAt") VALUES ('o-unnamed', 'u1', 'Hech kim nomlamagan.', true, now(), now())`)

	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 18); err != nil {
		t.Fatalf("migrate up to 18: %v", err)
	}
	for _, c := range append(cases, saved{outfit: "o-unnamed"}) {
		var source, sourceID *string
		if err := pool.QueryRow(ctx, `SELECT "stylistSource", "stylistSourceId" FROM "Outfit" WHERE id = $1`, c.outfit).Scan(&source, &sourceID); err != nil {
			t.Fatal(err)
		}
		switch {
		case c.marked && (source == nil || *source != "stylist_answer" || sourceID == nil || *sourceID != c.message):
			t.Errorf("%s: marked %v %v, want stylist_answer %s", c.outfit, source, sourceID, c.message)
		case !c.marked && (source != nil || sourceID != nil):
			t.Errorf("%s: marked %s %s, want none", c.outfit, *source, *sourceID)
		}
	}

	for name, sql := range map[string]string{
		"a mark without its source": `UPDATE "Outfit" SET "stylistSource" = 'stylist_answer' WHERE id = 'o-unnamed'`,
		"a source without its kind": `UPDATE "Outfit" SET "stylistSourceId" = 'm1' WHERE id = 'o-unnamed'`,
		"an unknown source kind":    `UPDATE "Outfit" SET "stylistSource" = 'engine', "stylistSourceId" = 'm1' WHERE id = 'o-unnamed'`,
		"an empty source id":        `UPDATE "Outfit" SET "stylistSource" = 'outfit_choice', "stylistSourceId" = '' WHERE id = 'o-unnamed'`,
	} {
		if _, err := pool.Exec(ctx, sql); err == nil {
			t.Errorf("stored %s", name)
		}
	}
	if _, err := pool.Exec(ctx, `UPDATE "Outfit" SET "stylistSource" = 'outfit_choice', "stylistSourceId" = 'pick-1' WHERE id = 'o-unnamed'`); err != nil {
		t.Errorf("a choice's mark: %v", err)
	}

	type report struct {
		user, kind, object, subjectKind, subject string
		subjectAt, reason, note, content         any
		reviewedAt, reviewedBy                   any
	}
	n := 0
	insert := func(r report) error {
		n++
		if r.content == nil {
			r.content = `{"kind":"` + r.kind + `"}`
		}
		_, err := pool.Exec(ctx, `INSERT INTO "AiReport" (id, "userId", kind, "objectId", "subjectKind", "subjectId", "subjectAt", reason, note, content, "createdAt", "reviewedAt", "reviewedBy")
			VALUES ($1, $2, $3, $4, $5, $6, $7::timestamp, $8, $9, $10::jsonb, now(), $11::timestamptz, $12)`,
			fmt.Sprintf("r%d", n), r.user, r.kind, r.object, r.subjectKind, r.subject, r.subjectAt, r.reason, r.note, r.content, r.reviewedAt, r.reviewedBy)
		return err
	}
	at := "2026-12-23 09:00:00.123"
	exec(`INSERT INTO "AdminUser" (id, email, name, role) VALUES ('a1', 'admin@lookly.uz', 'Admin', 'admin')`)
	for name, r := range map[string]report{
		"an answer":                       {"u1", "stylist_answer", "m1", "stylist_answer", "m1", nil, "offensive", nil, nil, nil, nil},
		"a choice":                        {"u1", "outfit_choice", "pick-1", "outfit_choice", "pick-1", nil, "dangerous", "Izoh.", nil, nil, nil},
		"an outfit saved from an answer":  {"u1", "saved_outfit", "o-whole", "stylist_answer", "m2", nil, "wrong", nil, nil, nil, nil},
		"an outfit saved from a choice":   {"u1", "saved_outfit", "o-unnamed", "outfit_choice", "pick-2", nil, "other", nil, nil, nil, nil},
		"a colour profile":                {"u1", "color_profile", "cp1", "color_profile", "cp1", at, "wrong", nil, nil, nil, nil},
		"the same profile analysed again": {"u1", "color_profile", "cp1", "color_profile", "cp1", "2026-12-24 09:00:00", "wrong", nil, nil, nil, nil},
		"the same answer by another user": {"u2", "stylist_answer", "m1", "stylist_answer", "m1", nil, "offensive", nil, nil, nil, nil},
		"a reviewed report":               {"u2", "stylist_answer", "m7", "stylist_answer", "m7", nil, "offensive", nil, nil, "2026-12-23T10:00:00Z", "a1"},
		"reviewed by an admin since gone": {"u2", "outfit_choice", "pick-9", "outfit_choice", "pick-9", nil, "other", nil, nil, "2026-12-23T10:00:00Z", nil},
	} {
		if err := insert(r); err != nil {
			t.Errorf("%s: %v", name, err)
		}
	}
	for name, r := range map[string]report{
		"the same answer twice":                 {"u1", "stylist_answer", "m1", "stylist_answer", "m1", nil, "wrong", nil, nil, nil, nil},
		"the same text through an outfit":       {"u1", "saved_outfit", "o-astral", "stylist_answer", "m1", nil, "wrong", nil, nil, nil, nil},
		"the same analysis twice":               {"u1", "color_profile", "cp1", "color_profile", "cp1", at, "other", nil, nil, nil, nil},
		"an unknown kind":                       {"u1", "engine_text", "x", "stylist_answer", "x", nil, "wrong", nil, nil, nil, nil},
		"an answer naming a choice":             {"u1", "stylist_answer", "x", "outfit_choice", "x", nil, "wrong", nil, nil, nil, nil},
		"an outfit naming a profile":            {"u1", "saved_outfit", "x", "color_profile", "x", at, "wrong", nil, nil, nil, nil},
		"a profile without its time":            {"u1", "color_profile", "cp2", "color_profile", "cp2", nil, "wrong", nil, nil, nil, nil},
		"an answer with a time":                 {"u1", "stylist_answer", "m3", "stylist_answer", "m3", at, "wrong", nil, nil, nil, nil},
		"an unknown reason":                     {"u1", "stylist_answer", "m4", "stylist_answer", "m4", nil, "spam", nil, nil, nil, nil},
		"an empty note":                         {"u1", "stylist_answer", "m4", "stylist_answer", "m4", nil, "wrong", "", nil, nil, nil},
		"a note of 501 characters":              {"u1", "stylist_answer", "m4", "stylist_answer", "m4", nil, "wrong", strings.Repeat("x", 501), nil, nil, nil},
		"content that is no object":             {"u1", "stylist_answer", "m4", "stylist_answer", "m4", nil, "wrong", nil, `["x"]`, nil, nil},
		"content of another kind":               {"u1", "stylist_answer", "m4", "stylist_answer", "m4", nil, "wrong", nil, `{"kind":"outfit_choice"}`, nil, nil},
		"a reviewer without a review":           {"u1", "stylist_answer", "m4", "stylist_answer", "m4", nil, "wrong", nil, nil, nil, "a1"},
		"an empty object id":                    {"u1", "stylist_answer", "", "stylist_answer", "m4", nil, "wrong", nil, nil, nil, nil},
		"a report of an unknown account":        {"nobody", "stylist_answer", "m4", "stylist_answer", "m4", nil, "wrong", nil, nil, nil, nil},
		"a review by an unknown admin":          {"u1", "stylist_answer", "m5", "stylist_answer", "m5", nil, "wrong", nil, nil, "2026-12-23T10:00:00Z", "nobody"},
		"an object id of 65 characters":         {"u1", "stylist_answer", strings.Repeat("i", 65), "stylist_answer", "m6", nil, "wrong", nil, nil, nil, nil},
		"an outfit naming an unknown text kind": {"u1", "saved_outfit", "o-whole", "engine", "m6", nil, "wrong", nil, nil, nil, nil},
	} {
		if insert(r) == nil {
			t.Errorf("stored %s", name)
		}
	}
	exec(`DELETE FROM "AdminUser" WHERE id = 'a1'`)
	var reviewed int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "AiReport" WHERE "reviewedAt" IS NOT NULL AND "reviewedBy" IS NULL`).Scan(&reviewed); err != nil || reviewed != 2 {
		t.Errorf("reviews left after their admin went: %d, %v", reviewed, err)
	}
	exec(`DELETE FROM "User" WHERE id = 'u1'`)
	var left []string
	rows, err := pool.Query(ctx, `SELECT "userId" FROM "AiReport" ORDER BY "userId"`)
	if err != nil {
		t.Fatal(err)
	}
	for rows.Next() {
		var u string
		if err := rows.Scan(&u); err != nil {
			t.Fatal(err)
		}
		left = append(left, u)
	}
	if rows.Err() != nil || strings.Join(left, ",") != "u2,u2,u2" {
		t.Errorf("reports left after u1's account went: %v, %v", left, rows.Err())
	}

	if _, err := p.DownTo(ctx, 17); err != nil {
		t.Fatalf("roll back to 00017: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 17))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
}

// 00019 keeps the user's language to the app's three (B10,
// docs/plan/B10.md): a stored value outside them becomes uz, the three stay,
// the CHECK refuses another, and rolling back leaves the schema of 00018.
func TestTheUserLanguageMigrationKeepsTheThreeLanguagesAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 18)
	stored := map[string]string{"u-uz": "uz", "u-en": "en", "u-ru": "ru", "u-de": "de", "u-upper": "RU", "u-empty": "", "u-region": "en-US"}
	want := map[string]string{"u-uz": "uz", "u-en": "en", "u-ru": "ru", "u-de": "uz", "u-upper": "uz", "u-empty": "uz", "u-region": "uz"}
	for user, language := range stored {
		if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ($1, $1 || '@test.local', 'x', now())`, user); err != nil {
			t.Fatal(err)
		}
		if _, err := pool.Exec(ctx, `INSERT INTO "UserPreferences" (id, "userId", language, "updatedAt") VALUES ('p-' || $1, $1, $2, now())`, user, language); err != nil {
			t.Fatal(err)
		}
	}
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 19); err != nil {
		t.Fatalf("migrate up to 19: %v", err)
	}
	for user, language := range want {
		var got string
		if err := pool.QueryRow(ctx, `SELECT language FROM "UserPreferences" WHERE "userId" = $1`, user).Scan(&got); err != nil || got != language {
			t.Errorf("%s: %q, %v; want %q", user, got, err, language)
		}
	}
	for _, language := range []string{"de", "", "EN", "uz-UZ"} {
		if _, err := pool.Exec(ctx, `UPDATE "UserPreferences" SET language = $1 WHERE "userId" = 'u-uz'`, language); err == nil {
			t.Errorf("stored the language %q", language)
		}
	}
	if _, err := p.DownTo(ctx, 18); err != nil {
		t.Fatalf("roll back to 00018: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 18))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
}

// 00020 adds Premium (B11, docs/plan/B11.md): the grants, the store
// accounts, their history, the website's orders and the providers'
// transactions. Each table holds its rules; a trial is taken once per
// account; one purchase belongs to one grant; an order has at most one live
// transaction; an account's grants and history go with it while its orders
// and transactions stay (the providers' statements need them); rolling back
// leaves the schema of 00019.
func TestThePremiumMigrationHoldsItsRulesAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 19)
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 20); err != nil {
		t.Fatalf("migrate up to 20: %v", err)
	}
	exec := func(sql string, args ...any) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql, args...); err != nil {
			t.Fatalf("%v\n%s", err, sql)
		}
	}
	exec(`INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'one@test.local', 'x', now()), ('u2', 'two@test.local', 'x', now())`)
	exec(`INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "createdAt", "updatedAt")
		VALUES ('t1', 'u1', 'trial', 'trial', 'active', now(), now() + interval '7 days', now(), now())`)
	exec(`INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "externalId", "productId", "storeState", "storeSignedAt", "autoRenew", "createdAt", "updatedAt")
		VALUES ('g1', 'u1', 'google_play', 'monthly', 'active', now(), now() + interval '1 month', 'token-1', 'lookly_premium', 'active', now(), true, now(), now())`)
	exec(`INSERT INTO "SubscriptionAccount" ("userId", "storeToken", "createdAt") VALUES ('u1', gen_random_uuid(), now())`)
	exec(`INSERT INTO "SubscriptionEvent" (id, "userId", "subscriptionId", kind, source, "endsAt", at) VALUES ('e1', 'u1', 'g1', 'purchased', 'google_play', now() + interval '1 month', now())`)
	exec(`INSERT INTO "PaymentOrder" (id, "userId", plan, provider, "amountTiyin", state, "createdAt", "expiresAt") VALUES ('o1', 'u1', 'monthly', 'click', 4900000, 'pending', now(), now() + interval '1 day')`)
	exec(`INSERT INTO "PaymentTransaction" (provider, "externalId", "orderId", "amountTiyin", state, "createTime") VALUES ('click', '1001', 'o1', 4900000, 1, 1)`)

	for name, sql := range map[string]string{
		"a second trial":                 `INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "createdAt", "updatedAt") VALUES ('t2', 'u1', 'trial', 'trial', 'active', now(), now() + interval '7 days', now(), now())`,
		"a purchase for a second grant":  `INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "externalId", "createdAt", "updatedAt") VALUES ('g2', 'u2', 'google_play', 'monthly', 'active', now(), now() + interval '1 month', 'token-1', now(), now())`,
		"a trial with a purchase":        `INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "externalId", "createdAt", "updatedAt") VALUES ('t3', 'u2', 'trial', 'trial', 'active', now(), now() + interval '7 days', 'x', now(), now())`,
		"a paid grant without a payment": `INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "createdAt", "updatedAt") VALUES ('c1', 'u2', 'click', 'monthly', 'active', now(), now() + interval '1 month', now(), now())`,
		"a paid grant on the trial plan": `INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "externalId", "createdAt", "updatedAt") VALUES ('c2', 'u2', 'click', 'trial', 'active', now(), now() + interval '1 month', 'o9', now(), now())`,
		"an empty period":                `INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "createdAt", "updatedAt") VALUES ('t4', 'u2', 'trial', 'trial', 'active', now(), now(), now(), now())`,
		"a revoked grant without a time": `UPDATE "Subscription" SET state = 'revoked' WHERE id = 'g1'`,
		"store fields on a website one":  `INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "externalId", "autoRenew", "createdAt", "updatedAt") VALUES ('c3', 'u2', 'payme', 'yearly', 'active', now(), now() + interval '1 year', 'o8', true, now(), now())`,
		"an unknown event":               `INSERT INTO "SubscriptionEvent" (id, "userId", kind, source, at) VALUES ('e2', 'u1', 'paused', 'trial', now())`,
		"a free order":                   `INSERT INTO "PaymentOrder" (id, "userId", plan, provider, "amountTiyin", state, "createdAt", "expiresAt") VALUES ('o2', 'u1', 'monthly', 'click', 0, 'pending', now(), now())`,
		"a paid order without a time":    `UPDATE "PaymentOrder" SET state = 'paid' WHERE id = 'o1'`,
		"an unknown provider":            `INSERT INTO "PaymentOrder" (id, "userId", plan, provider, "amountTiyin", state, "createdAt", "expiresAt") VALUES ('o3', 'u1', 'monthly', 'uzcard', 100, 'pending', now(), now())`,
		"a second live transaction":      `INSERT INTO "PaymentTransaction" (provider, "externalId", "orderId", "amountTiyin", state, "createTime") VALUES ('click', '1002', 'o1', 4900000, 1, 2)`,
		"a provider's id twice":          `INSERT INTO "PaymentTransaction" (provider, "externalId", "orderId", "amountTiyin", state, "createTime", "cancelTime") VALUES ('click', '1001', 'o1', 4900000, -1, 2, 3)`,
		"a performed one without a time": `UPDATE "PaymentTransaction" SET state = 2 WHERE "externalId" = '1001'`,
		"an order with its transactions": `DELETE FROM "PaymentOrder" WHERE id = 'o1'`,
	} {
		if _, err := pool.Exec(ctx, sql); err == nil {
			t.Errorf("stored %s", name)
		}
	}
	// A cancelled attempt leaves room for a new one; the same id at the other provider is another payment.
	exec(`UPDATE "PaymentTransaction" SET state = -1, "cancelTime" = 5, reason = 2 WHERE "externalId" = '1001'`)
	exec(`INSERT INTO "PaymentTransaction" (provider, "externalId", "orderId", "amountTiyin", state, "createTime") VALUES ('click', '1002', 'o1', 4900000, 1, 6)`)
	exec(`INSERT INTO "PaymentTransaction" (provider, "externalId", "orderId", "amountTiyin", state, "createTime", "cancelTime") VALUES ('payme', '1001', 'o1', 4900000, -1, 7, 8)`)

	exec(`DELETE FROM "User" WHERE id = 'u1'`)
	var grants, accounts, events, orders, transactions int
	if err := pool.QueryRow(ctx, `SELECT (SELECT count(*) FROM "Subscription"), (SELECT count(*) FROM "SubscriptionAccount"), (SELECT count(*) FROM "SubscriptionEvent"),
		(SELECT count(*) FROM "PaymentOrder" WHERE "userId" IS NULL), (SELECT count(*) FROM "PaymentTransaction")`).Scan(&grants, &accounts, &events, &orders, &transactions); err != nil {
		t.Fatal(err)
	}
	if grants != 0 || accounts != 0 || events != 0 || orders != 1 || transactions != 3 {
		t.Errorf("after the account went: %d grants, %d accounts, %d events, %d orders without a user, %d transactions; want 0, 0, 0, 1, 3", grants, accounts, events, orders, transactions)
	}

	if _, err := p.DownTo(ctx, 19); err != nil {
		t.Fatalf("roll back to 00019: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 19))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
}

// 00021 adds the buying advisor's purchase checks (BA2, docs/plan/BA2.md).
// The table holds its rules: a state and the reason it allows, a ready check
// with its attributes, a unit held only while analysing, "Sotib oldim" only
// of a ready check; a check goes with its account and outlives the item it
// was added as; rolling back leaves the schema of 00020.
func TestThePurchaseCheckMigrationHoldsItsRulesAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 20)
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 21); err != nil {
		t.Fatalf("migrate up to 21: %v", err)
	}
	exec := func(sql string, args ...any) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql, args...); err != nil {
			t.Fatalf("%v\n%s", err, sql)
		}
	}
	insert := func(id, columns, values string) string {
		return `INSERT INTO "PurchaseCheck" (id, "userId", "storageKey", "displayKey", "thumbnailKey", width, height, "mimeType", bytes, sha256, sample, "hintName"` + columns + `)
			VALUES ('` + id + `', 'u1', 'k', 'd', 't', 10, 10, 'image/png', 10, 'ab', decode(repeat('00', 3072), 'hex'), 'x'` + values + `)`
	}
	exec(`INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'one@test.local', 'x', now())`)
	exec(`INSERT INTO "WardrobeItem" (id, "userId", category, "updatedAt") VALUES ('i1', 'u1', 'shirt', now())`)
	exec(insert("c1", `, state, "chargedDay"`, `, 'analysing', current_date`))
	exec(insert("c2", `, state, category, "analyzedAt", "boughtAt", "addedItemId"`, `, 'ready', 'shirt', now(), now(), 'i1'`))
	exec(insert("c3", `, state, reason`, `, 'rejected', 'no_garment'`))

	for name, sql := range map[string]string{
		"an unknown state":                  insert("x1", `, state`, `, 'done'`),
		"a failed check without a reason":   insert("x2", `, state`, `, 'failed'`),
		"a rejection's reason on a failure": insert("x3", `, state, reason`, `, 'failed', 'no_garment'`),
		"a reason on a ready check":         insert("x4", `, state, reason, category, "analyzedAt"`, `, 'ready', 'unclear', 'shirt', now()`),
		"a ready check without a category":  insert("x5", `, state, "analyzedAt"`, `, 'ready', now()`),
		"a unit held once ready":            insert("x6", `, state, category, "analyzedAt", "chargedDay"`, `, 'ready', 'shirt', now(), current_date`),
		"an item without Sotib oldim":       insert("x7", `, state, category, "analyzedAt", "addedItemId"`, `, 'ready', 'shirt', now(), 'i1'`),
		"Sotib oldim while analysing":       insert("x8", `, state, "boughtAt"`, `, 'analysing', now()`),
		"a long name":                       insert("x9", `, state, "hintName"`, `, 'analysing', repeat('a', 256)`),
		"a short sample":                    `UPDATE "PurchaseCheck" SET sample = '\x00'::bytea WHERE id = 'c1'`,
		"another user's check":              `INSERT INTO "PurchaseCheck" (id, "userId", state, "storageKey", "displayKey", "thumbnailKey", width, height, "mimeType", bytes, sha256, sample, "hintName") SELECT 'x10', 'nobody', state, "storageKey", "displayKey", "thumbnailKey", width, height, "mimeType", bytes, sha256, sample, "hintName" FROM "PurchaseCheck" WHERE id = 'c3'`,
	} {
		if _, err := pool.Exec(ctx, sql); err == nil {
			t.Errorf("stored %s", name)
		}
	}
	// The item goes: the check stays, marked bought.
	exec(`DELETE FROM "WardrobeItem" WHERE id = 'i1'`)
	var added *string
	var bought bool
	if err := pool.QueryRow(ctx, `SELECT "addedItemId", "boughtAt" IS NOT NULL FROM "PurchaseCheck" WHERE id = 'c2'`).Scan(&added, &bought); err != nil || added != nil || !bought {
		t.Errorf("after the item went: %v, %v, %v", added, bought, err)
	}
	exec(`DELETE FROM "User" WHERE id = 'u1'`)
	var left int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "PurchaseCheck"`).Scan(&left); err != nil || left != 0 {
		t.Errorf("%d checks after the account went, %v", left, err)
	}

	if _, err := p.DownTo(ctx, 20); err != nil {
		t.Fatalf("roll back to 00020: %v", err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 20))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
}

func TestTheWorkerHeartbeatMigrationKeepsOneRowAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 21)
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 22); err != nil {
		t.Fatalf("migrate up to 22: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "WorkerHeartbeat" ("beatAt", version) VALUES (atlas_now(), 'v1')`); err != nil {
		t.Fatalf("the first beat: %v", err)
	}
	for name, sql := range map[string]string{
		"a second row":       `INSERT INTO "WorkerHeartbeat" (id, "beatAt", version) VALUES (2, atlas_now(), 'v1')`,
		"the same row again": `INSERT INTO "WorkerHeartbeat" ("beatAt", version) VALUES (atlas_now(), 'v1')`,
		"no time":            `UPDATE "WorkerHeartbeat" SET "beatAt" = NULL`,
		"no version":         `UPDATE "WorkerHeartbeat" SET version = NULL`,
		"a long version":     `UPDATE "WorkerHeartbeat" SET version = repeat('v', 101)`,
	} {
		if _, err := pool.Exec(ctx, sql); err == nil {
			t.Errorf("stored %s", name)
		}
	}
	var rows int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "WorkerHeartbeat"`).Scan(&rows); err != nil || rows != 1 {
		t.Errorf("%d rows, %v; want 1", rows, err)
	}

	if _, err := p.DownTo(ctx, 21); err != nil {
		t.Fatalf("roll back to 00021: %v", err)
	}
	if diff := dbtest.Diff(dbtest.Catalog(t, upTo(t, 21)), dbtest.Catalog(t, pool)); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	// And up again: the Up runs on the database it rolled back.
	if _, err := p.UpTo(ctx, 22); err != nil {
		t.Fatalf("migrate up to 22 again: %v", err)
	}
}

// One bot at most, its token only sealed, and nothing half stored; rolling
// back leaves nothing of it.
func TestTheTelegramBotMigrationKeepsOneBotAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 24)
	p := provider(t, pool)
	if _, err := p.UpTo(ctx, 25); err != nil {
		t.Fatalf("migrate up to 25: %v", err)
	}
	const insert = `INSERT INTO "TelegramBot" (id, "botId", username, name, token, "webhookSecretHash", "webhookSecret") VALUES `
	if _, err := pool.Exec(ctx, insert+`(1, 42, 'lookly_bot', 'Lookly', 'v1.a.b', sha256('s'), 'v1.c.d')`); err != nil {
		t.Fatalf("the bot: %v", err)
	}
	for name, sql := range map[string]string{
		"a second bot":                insert + `(2, 43, 'other_bot', 'Other', 'v1.a.b', sha256('s'), 'v1.c.d')`,
		"the same row again":          insert + `(1, 43, 'other_bot', 'Other', 'v1.a.b', sha256('s'), 'v1.c.d')`,
		"a token as Telegram gave it": `UPDATE "TelegramBot" SET token = '42:abcdef'`,
		"a username with an @":        `UPDATE "TelegramBot" SET username = '@lookly_bot'`,
		"a secret that is no hash":    `UPDATE "TelegramBot" SET "webhookSecretHash" = 'secret'`,
		"a secret in clear":           `UPDATE "TelegramBot" SET "webhookSecret" = 'secret'`,
		"a test code with no end":     `UPDATE "TelegramBot" SET "testCodeHash" = sha256('c')`,
		"a test chat with no name":    `UPDATE "TelegramBot" SET "testChatId" = 7`,
	} {
		if _, err := pool.Exec(ctx, sql); err == nil {
			t.Errorf("stored %s", name)
		}
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "TelegramUpdate" ("botId", "updateId") VALUES (42, 1), (43, 1), (42, 2)`); err != nil {
		t.Errorf("the updates of two bots: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "TelegramUpdate" ("botId", "updateId") VALUES (42, 1)`); err == nil {
		t.Error("stored one update twice")
	}

	if _, err := p.DownTo(ctx, 24); err != nil {
		t.Fatalf("roll back to 00024: %v", err)
	}
	if diff := dbtest.Diff(dbtest.Catalog(t, upTo(t, 24)), dbtest.Catalog(t, pool)); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	if _, err := p.UpTo(ctx, 25); err != nil {
		t.Fatalf("migrate up to 25 again: %v", err)
	}
}

// Every grant recorded before is a production one; only a store's purchase
// can be a test one; a test purchase and a real one may have the same id;
// rolling back removes the test grants, which would count as real ones.
func TestTheSubscriptionEnvironmentMigrationKeepsTheGrantsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 22)
	p := provider(t, pool)
	exec := func(sql string) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	grant := func(id, source, external, columns, values string) string {
		product, plan := "'uz.lookly.premium.monthly'", "'monthly'"
		if source == "trial" {
			product, plan = "NULL", "NULL"
		}
		if external != "NULL" {
			external = "'" + external + "'"
		}
		return `INSERT INTO "Subscription" (id, "userId", source, "externalId", "productId", plan, state, "startsAt", "endsAt", "createdAt", "updatedAt"` + columns + `)
			VALUES ('` + id + `', 'u1', '` + source + `', ` + external + `, ` + product + `, ` + plan + `, 'active', now(), now() + interval '1 month', now(), now()` + values + `)`
	}
	exec(`INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'u1@test.local', 'x', now())`)
	exec(grant("s1", "app_store", "100", "", ""))
	if _, err := p.UpTo(ctx, 23); err != nil {
		t.Fatalf("migrate up to 23: %v", err)
	}
	var environment string
	if err := pool.QueryRow(ctx, `SELECT environment FROM "Subscription" WHERE id = 's1'`).Scan(&environment); err != nil || environment != "production" {
		t.Errorf("the grant from before: %q, %v", environment, err)
	}
	exec(grant("s2", "app_store", "100", ", environment", ", 'sandbox'"))
	exec(grant("s3", "google_play", "token", ", environment", ", 'sandbox'"))
	for name, sql := range map[string]string{
		"a second real purchase of the id":  grant("x1", "app_store", "100", ", environment", ", 'production'"),
		"a second test purchase of the id":  grant("x2", "app_store", "100", ", environment", ", 'sandbox'"),
		"a test purchase of the website":    grant("x3", "click", "7", ", environment", ", 'sandbox'"),
		"a test trial":                      grant("x4", "trial", "NULL", ", environment", ", 'sandbox'"),
		"an unknown environment":            grant("x5", "app_store", "101", ", environment", ", 'Sandbox'"),
		"an environment left empty":         grant("x6", "app_store", "102", ", environment", ", ''"),
		"a real grant turned into a test's": `UPDATE "Subscription" SET environment = 'sandbox' WHERE id = 's1'`,
	} {
		if _, err := pool.Exec(ctx, sql); err == nil {
			t.Errorf("stored %s", name)
		}
	}

	if _, err := p.DownTo(ctx, 22); err != nil {
		t.Fatalf("roll back to 00022: %v", err)
	}
	var left []string
	if err := pool.QueryRow(ctx, `SELECT array_agg(id ORDER BY id) FROM "Subscription"`).Scan(&left); err != nil || !slices.Equal(left, []string{"s1"}) {
		t.Errorf("the grants after the roll back: %v, %v; want the real one", left, err)
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 22))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	// And up again: the Up runs on the database it rolled back.
	if _, err := p.UpTo(ctx, 23); err != nil {
		t.Fatalf("migrate up to 23 again: %v", err)
	}
}

// 00024 adds the consents, one row each, to a database that already holds
// accounts: nobody has given any, whatever they accepted before; a user has
// one open row of a kind, and a row says how it was given and how it ended;
// the rows go with the account. A block can say "underage"; rolling back
// keeps such an account blocked.
func TestTheConsentMigrationHoldsItsRulesAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 23)
	p := provider(t, pool)
	exec := func(sql string) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	number := func(sql string) (n int) {
		t.Helper()
		if err := pool.QueryRow(ctx, sql).Scan(&n); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
		return n
	}
	exec(`INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'u1@test.local', 'x', now()), ('u2', 'u2@test.local', 'x', now())`)
	exec(`INSERT INTO "LegalConsent" (id, "userId", version, "ageConfirmed") VALUES ('l1', 'u1', '2026-12-13.1-draft', true)`)
	if _, err := p.UpTo(ctx, 24); err != nil {
		t.Fatalf("migrate up to 24: %v", err)
	}
	if n := number(`SELECT count(*) FROM "UserConsent"`); n != 0 {
		t.Errorf("%d consents made up by the migration, want none", n)
	}
	consent := func(id, kind, columns, values string) string {
		return `INSERT INTO "UserConsent" (id, "userId", kind, version, "grantedVia"` + columns + `) VALUES ('` + id + `', 'u1', '` + kind + `', 'v1', 'android'` + values + `)`
	}
	exec(consent("c1", "ai_processing", `, "grantedAppVersion"`, `, '0.9.0+12'`))
	exec(consent("c2", "cross_border", `, "withdrawnAt", "withdrawnVia", "withdrawnAppVersion"`, `, now(), 'ios', '0.9.0'`))
	exec(consent("c3", "cross_border", `, "replacedAt"`, `, now()`))
	exec(consent("c4", "cross_border", "", "")) // after one withdrawn and one replaced
	for name, c := range map[string]struct{ sql, constraint string }{
		"a second open consent of the kind":    {consent("x1", "ai_processing", "", ""), "UserConsent_open_key"},
		"one consent for everything":           {consent("x2", "all", "", ""), "UserConsent_kind_check"},
		"an unknown channel":                   {`INSERT INTO "UserConsent" (id, "userId", kind, version, "grantedVia") VALUES ('x3', 'u2', 'ai_processing', 'v1', 'phone')`, "UserConsent_granted_check"},
		"no version":                           {`INSERT INTO "UserConsent" (id, "userId", kind, version, "grantedVia") VALUES ('x4', 'u2', 'ai_processing', '', 'web')`, "UserConsent_version_check"},
		"a withdrawal without its channel":     {`UPDATE "UserConsent" SET "withdrawnAt" = now() WHERE id = 'c1'`, "UserConsent_withdrawn_check"},
		"a withdrawal by an unknown channel":   {`UPDATE "UserConsent" SET "withdrawnAt" = now(), "withdrawnVia" = 'phone' WHERE id = 'c1'`, "UserConsent_withdrawn_check"},
		"the channel of no withdrawal":         {`UPDATE "UserConsent" SET "withdrawnVia" = 'web' WHERE id = 'c1'`, "UserConsent_withdrawn_check"},
		"the app version of no withdrawal":     {`UPDATE "UserConsent" SET "withdrawnAppVersion" = '1' WHERE id = 'c1'`, "UserConsent_withdrawn_check"},
		"withdrawn and replaced":               {`UPDATE "UserConsent" SET "withdrawnAt" = now(), "withdrawnVia" = 'web', "replacedAt" = now() WHERE id = 'c1'`, "UserConsent_ended_once_check"},
		"a consent of nobody":                  {`INSERT INTO "UserConsent" (id, "userId", kind, version, "grantedVia") VALUES ('x5', 'nobody', 'ai_processing', 'v1', 'web')`, "UserConsent_userId_fkey"},
		"a block for a reason not in the list": {`UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'boredom' WHERE id = 'u2'`, "User_block_check"},
	} {
		if _, err := pool.Exec(ctx, c.sql); err == nil || !strings.Contains(err.Error(), c.constraint) {
			t.Errorf("%s: err %v, want %s to refuse it", name, err, c.constraint)
		}
	}
	exec(`UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'underage' WHERE id = 'u2'`)
	exec(`DELETE FROM "User" WHERE id = 'u1'`)
	if n := number(`SELECT count(*) FROM "UserConsent"`); n != 0 {
		t.Errorf("%d consents left of the deleted account", n)
	}

	if _, err := p.DownTo(ctx, 23); err != nil {
		t.Fatalf("roll back to 00023: %v", err)
	}
	if n := number(`SELECT count(*) FROM "User" WHERE id = 'u2' AND "blockedAt" IS NOT NULL AND "blockedReason" = 'other'`); n != 1 {
		t.Error("the account blocked as underage is not blocked after the roll back")
	}
	schemaOf := func(catalog map[string]string) map[string]string {
		maps.DeleteFunc(catalog, func(key, _ string) bool { return strings.HasPrefix(key, "rows ") })
		return catalog
	}
	if diff := dbtest.Diff(schemaOf(dbtest.Catalog(t, upTo(t, 23))), schemaOf(dbtest.Catalog(t, pool))); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	// And up again: the Up runs on the database it rolled back.
	if _, err := p.UpTo(ctx, 24); err != nil {
		t.Fatalf("migrate up to 24 again: %v", err)
	}
}

// 00027 lets an acceptance of the texts end while its row stays (AU). What
// was accepted before counts on; rolling back keeps every row.
func TestTheEndedAcceptancesMigrationKeepsTheRecords(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 26)
	p := provider(t, pool)
	exec := func(sql string) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	number := func(sql string) (n int) {
		t.Helper()
		if err := pool.QueryRow(ctx, sql).Scan(&n); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
		return n
	}
	exec(`INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'u1@test.local', 'x', now());
		INSERT INTO "LegalConsent" (id, "userId", version, "ageConfirmed") VALUES ('c1', 'u1', 'v1', true)`)
	if _, err := p.UpTo(ctx, 27); err != nil {
		t.Fatalf("migrate up to 27: %v", err)
	}
	if n := number(`SELECT count(*) FROM "LegalConsent" WHERE "endedAt" IS NULL`); n != 1 {
		t.Error("an acceptance of before the migration ended with it")
	}
	exec(`UPDATE "LegalConsent" SET "endedAt" = now(); INSERT INTO "LegalConsent" (id, "userId", version, "ageConfirmed") VALUES ('c2', 'u1', 'v1', true)`)
	if _, err := p.DownTo(ctx, 26); err != nil {
		t.Fatalf("roll back to 26: %v", err)
	}
	if n := number(`SELECT count(*) FROM "LegalConsent"`); n != 2 {
		t.Errorf("%d acceptances after the roll back, want both records", n)
	}
	if _, err := p.UpTo(ctx, 27); err != nil {
		t.Fatalf("migrate up to 27 again: %v", err)
	}
}

// 00028 adds the links and the attempts of the sign-in through the Telegram
// bot (TG2). A Telegram account signs in one user and a user has one; an
// attempt's steps follow each other. A server from before the migration
// keeps connecting its bot, which counts as not checked yet.
func TestTheTelegramSignInMigrationKeepsOneLinkAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 27)
	p := provider(t, pool)
	exec := func(sql string) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	const bot = `INSERT INTO "TelegramBot" (id, "botId", username, name, token, "webhookSecretHash", "webhookSecret") VALUES (1, 42, 'lookly_bot', 'Lookly', 'v1.a.b', sha256('s'), 'v1.c.d')`
	exec(bot)
	exec(`INSERT INTO "User" (id, phone, "updatedAt") VALUES ('u1', '+998901234567', now()), ('u2', '+998901234568', now())`)
	if _, err := p.UpTo(ctx, 28); err != nil {
		t.Fatalf("migrate up to 28: %v", err)
	}
	works := func(when string) {
		t.Helper()
		var works bool
		if err := pool.QueryRow(ctx, `SELECT "webhookWorks" FROM "TelegramBot"`).Scan(&works); err != nil || works {
			t.Errorf("%s: works %v, %v", when, works, err)
		}
	}
	works("a bot connected before")
	exec(`INSERT INTO "User" (id, phone, "updatedAt") VALUES ('u0', '+998901234569', now())`) // as an older server makes it
	var unproven int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "User" WHERE NOT "phoneProven"`).Scan(&unproven); err != nil || unproven != 0 {
		t.Errorf("%d numbers that came by SMS count as unproven, %v", unproven, err)
	}
	exec(`DELETE FROM "TelegramBot"`)
	exec(bot) // as the server before this one writes it
	works("a bot connected by an older server")

	exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (7000000001, 'u1')`)
	const attempt = `INSERT INTO "TelegramSignIn" (id, "startHash", "secretHash", language, "openUntil"`
	exec(attempt + `) VALUES ('a1', sha256('1'), sha256('s'), 'uz', now())`)
	set := func(what string) string { return `UPDATE "TelegramSignIn" SET ` + what }
	for name, sql := range map[string]string{
		"a Telegram account of two users":   `INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (7000000001, 'u2')`,
		"a user with two Telegram accounts": `INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (7000000002, 'u1')`,
		"a link of nobody":                  `INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (7000000002, 'u3')`,
		"a chat that is no person's":        `INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (-5, 'u2')`,
		"two attempts of one link":          attempt + `) VALUES ('a2', sha256('1'), sha256('s'), 'uz', now())`,
		"a secret that is no hash":          attempt + `) VALUES ('a2', sha256('2'), 'secret', 'uz', now())`,
		"another language":                  attempt + `) VALUES ('a2', sha256('2'), sha256('s'), 'de', now())`,
		"a code nobody asked for":           set(`"codeExpiresAt" = now()`),
		"a number before its code":          set(`"telegramId" = 5, phone = '+998901234567'`),
		"a foreign number":                  set(`"telegramId" = 5, "codeExpiresAt" = now(), phone = '+77011234567'`),
		"a proof of no number":              set(`"telegramId" = 5, "codeExpiresAt" = now(), "provenUntil" = now()`),
		"an SMS code before the bot's":      set(`"telegramId" = 5, "codeExpiresAt" = now(), phone = '+998901234567', "smsCodeHash" = 'h', "smsExpiresAt" = now()`),
		"an SMS code with no end":           set(`"telegramId" = 5, "codeExpiresAt" = now(), phone = '+998901234567', "provenUntil" = now(), "smsCodeHash" = 'h'`),
	} {
		if _, err := pool.Exec(ctx, sql); err == nil {
			t.Errorf("stored %s", name)
		}
	}
	exec(set(`"telegramId" = 5, "codeExpiresAt" = now(), phone = '+998901234567', "provenUntil" = now(), "smsCodeHash" = 'h', "smsExpiresAt" = now()`))
	exec(`DELETE FROM "User" WHERE id = 'u1'`)
	var links int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "TelegramAccount"`).Scan(&links); err != nil || links != 0 {
		t.Errorf("%d links after the user is gone, %v", links, err)
	}

	exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (7000000001, 'u2')`)
	if _, err := p.DownTo(ctx, 27); err != nil {
		t.Fatalf("roll back to 27: %v", err)
	}
	exec(`DELETE FROM "TelegramBot"; DELETE FROM "User"`) // the test's own rows
	if diff := dbtest.Diff(dbtest.Catalog(t, upTo(t, 27)), dbtest.Catalog(t, pool)); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	if _, err := p.UpTo(ctx, 28); err != nil {
		t.Fatalf("migrate up to 28 again: %v", err)
	}
}

// The server goes on working while 00029 runs, and its transactions take the
// same tables in more than one order: the migration waits for none of them
// while it holds another.
func TestTheTelegramNotificationsMigrationDeadlocksWithNobody(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	const (
		user    = `UPDATE "User" SET name = 'x' WHERE id = 'u1'`
		link    = `UPDATE "TelegramAccount" SET "linkedAt" = now() WHERE "userId" = 'u1'`
		session = `INSERT INTO "SessionFamily" (id, "userId", "clientType", "createdAt", "absoluteExpiresAt") VALUES ('f1', 'u1', 'web', now(), now())`
		paid    = `INSERT INTO "SubscriptionEvent" (id, "userId", kind, source, at) VALUES ('e1', 'u1', 'trial_started', 'trial', now())`
	)
	for name, order := range map[string][]string{
		"the user first": {user, link, session, paid}, "the link first": {`SELECT 1 FROM "TelegramAccount"`, user, session}, "the session first": {session, user, link},
	} {
		for _, up := range []bool{true, false} {
			t.Run(fmt.Sprintf("%s, up %t", name, up), func(t *testing.T) {
				t.Parallel()
				from := map[bool]int64{true: 28, false: 29}[up]
				pool := upTo(t, from)
				p := provider(t, pool)
				if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, phone, "updatedAt") VALUES ('u1', '+998901234567', now()); INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (1, 'u1')`); err != nil {
					t.Fatal(err)
				}
				tx, err := pool.Begin(ctx)
				if err != nil {
					t.Fatal(err)
				}
				defer func() { _ = tx.Rollback(ctx) }()
				if _, err := tx.Exec(ctx, order[0]); err != nil {
					t.Fatal(err)
				}
				done := make(chan error, 1)
				go func() {
					var err error
					if up {
						_, err = p.UpTo(ctx, 29)
					} else {
						_, err = p.DownTo(ctx, 28)
					}
					done <- err
				}()
				for _, sql := range order[1:] {
					time.Sleep(200 * time.Millisecond) // the migration is at it
					if _, err := tx.Exec(ctx, sql); err != nil {
						t.Errorf("the server's transaction: %v", err)
						break
					}
				}
				if err := tx.Commit(ctx); err != nil {
					t.Error(err)
				}
				if err := <-done; err != nil {
					t.Errorf("the migration: %v", err)
				}
			})
		}
	}
}

// 00029 adds what a linked user chose to receive, the attempts to link in
// the profile and the messages to send (TG3). A server from before it keeps
// linking; the links made before get a new link's settings.
func TestTheTelegramNotificationsMigrationKeepsTheLinksAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 28)
	p := provider(t, pool)
	exec := func(sql string) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	number := func(sql string) (n int) {
		t.Helper()
		if err := pool.QueryRow(ctx, sql).Scan(&n); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
		return n
	}
	exec(`INSERT INTO "User" (id, phone, "updatedAt") VALUES ('u1', '+998901234567', now()), ('u2', '+998901234568', now())`)
	exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (7000000001, 'u1')`)
	if _, err := p.UpTo(ctx, 29); err != nil {
		t.Fatalf("migrate up to 29: %v", err)
	}
	exec(`INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (7000000002, 'u2')`) // as an older server links
	if n := number(`SELECT count(*) FROM "TelegramAccount" WHERE "newSignIn" AND premium AND NOT "garmentAnalysis" AND NOT "morningOutfit"
		AND "morningMinute" = 480 AND "morningCity" IS NULL AND "blockedAt" IS NULL AND "byNumber"`); n != 2 {
		t.Errorf("%d links have a new link's settings, want 2", n)
	}
	const notice = `INSERT INTO "TelegramNotice" ("userId", kind, key, "expiresAt") VALUES `
	exec(notice + `('u1', 'sign_in', 'sign-in:1', now()), ('u2', 'sign_in', 'sign-in:1', now())`)
	exec(`INSERT INTO "TelegramLink" ("userId", id, "familyId", "startHash", language, "openUntil") VALUES ('u1', 'l1', 'f1', sha256('1'), 'uz', now())`)
	set := func(what string) string { return `UPDATE "TelegramAccount" SET ` + what }
	for name, sql := range map[string]string{
		"a bot not started that can write":  set(`"notStarted" = true`),
		"a morning before five":             set(`"morningMinute" = 270`),
		"a morning after noon":              set(`"morningMinute" = 750`),
		"a morning between the half hours":  set(`"morningMinute" = 495`),
		"a morning outfit without its city": set(`"morningOutfit" = true`),
		"a city without a morning outfit":   set(`"morningCity" = 'tashkent'`),
		"one thing told twice":              notice + `('u1', 'sign_in', 'sign-in:1', now())`,
		"a kind there is not":               notice + `('u1', 'news', 'n', now())`,
		"a message of nobody":               notice + `('u3', 'sign_in', 's', now())`,
		"a message sent with no end":        `UPDATE "TelegramNotice" SET state = 'sent'`,
		"a message waiting after its end":   `UPDATE "TelegramNotice" SET "endedAt" = now()`,
		"whom it went to, after its end":    notice[:len(notice)-len(`"expiresAt") VALUES `)] + `"expiresAt", state, "endedAt", "telegramId") VALUES ('u1', 'unlinked', 'x', now(), 'sent', now(), 1)`,
		"two attempts of one user":          `INSERT INTO "TelegramLink" ("userId", id, "familyId", "startHash", language, "openUntil") VALUES ('u1', 'l2', 'f1', sha256('2'), 'uz', now())`,
		"a code to no Telegram account":     `UPDATE "TelegramLink" SET "codeExpiresAt" = now()`,
	} {
		if _, err := pool.Exec(ctx, sql); err == nil {
			t.Errorf("stored %s", name)
		}
	}
	exec(set(`"morningOutfit" = true, "morningCity" = 'tashkent', "morningMinute" = 720 WHERE "userId" = 'u1'`))
	exec(`DELETE FROM "User" WHERE id = 'u1'`)
	if n := number(`SELECT (SELECT count(*) FROM "TelegramNotice") * 10 + (SELECT count(*) FROM "TelegramLink")`); n != 10 {
		t.Errorf("after the user is gone: %d, want the other user's message only", n)
	}
	if _, err := p.DownTo(ctx, 28); err != nil {
		t.Fatalf("roll back to 28: %v", err)
	}
	if n := number(`SELECT count(*) FROM "TelegramAccount"`); n != 1 {
		t.Errorf("%d links after the roll back, want u2's", n)
	}
	exec(`DELETE FROM "User"`) // the test's own rows
	if diff := dbtest.Diff(dbtest.Catalog(t, upTo(t, 28)), dbtest.Catalog(t, pool)); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	if _, err := p.UpTo(ctx, 29); err != nil {
		t.Fatalf("migrate up to 29 again: %v", err)
	}
}

// 00030 adds when a grant's App Store transaction was bought and the mark of
// a refused answer. The grants there stay, a server from before it goes on recording, and it rolls back.
func TestTheStoreOrderMigrationKeepsTheGrantsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 29)
	p := provider(t, pool)
	grant := func(id string) {
		t.Helper()
		if _, err := pool.Exec(ctx, `INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "externalId", "createdAt", "updatedAt")
			VALUES ($1, 'u1', 'app_store', 'monthly', 'active', now(), now() + interval '1 day', $1, now(), now())`, id); err != nil {
			t.Fatal(err)
		}
	}
	count := func(where string) (n int) {
		t.Helper()
		if err := pool.QueryRow(ctx, `SELECT count(*) FROM "Subscription" WHERE `+where).Scan(&n); err != nil {
			t.Fatal(err)
		}
		return n
	}
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, phone, "updatedAt") VALUES ('u1', '+998901234567', now())`); err != nil {
		t.Fatal(err)
	}
	grant("before")
	if _, err := p.UpTo(ctx, 30); err != nil {
		t.Fatalf("migrate up to 30: %v", err)
	}
	grant("by-an-older-server")
	if n := count(`"storePurchasedAt" IS NULL`); n != 2 {
		t.Errorf("%d grants without the transaction's time, want 2", n)
	}
	if _, err := p.DownTo(ctx, 29); err != nil {
		t.Fatalf("roll back to 29: %v", err)
	}
	if n := count("true"); n != 2 {
		t.Errorf("%d grants after the roll back, want 2", n)
	}
	if _, err := pool.Exec(ctx, `DELETE FROM "User"`); err != nil { // the test's own rows
		t.Fatal(err)
	}
	if diff := dbtest.Diff(dbtest.Catalog(t, upTo(t, 29)), dbtest.Catalog(t, pool)); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	if _, err := p.UpTo(ctx, 30); err != nil {
		t.Fatalf("migrate up to 30 again: %v", err)
	}
}

// 00031 adds the proof of a session, its codes and the mails about a change
// (AP). A server from before it keeps signing in, and its sessions have
// proven nothing. The server's transactions go on while it runs, whichever of
// the tables they took first.
func TestTheAccountProtectionMigrationKeepsTheSessionsAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 30)
	p := provider(t, pool)
	exec := func(sql string) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	const (
		user    = `UPDATE "User" SET name = 'x' WHERE id = 'u1'`
		session = `UPDATE "SessionFamily" SET "revokeReason" = 'x' WHERE id = 'f1'`
		notice  = `INSERT INTO "TelegramNotice" ("userId", kind, key, "expiresAt") VALUES ('u1', 'sign_in', gen_random_uuid()::text, now())`
	)
	// whileItRuns moves the schema to a version while a transaction of the
	// server, which began first, works through the tables in that order.
	whileItRuns := func(move func() error, order ...string) {
		t.Helper()
		tx, err := pool.Begin(ctx)
		if err != nil {
			t.Fatal(err)
		}
		defer func() { _ = tx.Rollback(ctx) }()
		done := make(chan error, 1)
		for i, sql := range order {
			if _, err := tx.Exec(ctx, sql); err != nil {
				t.Fatalf("the server's transaction: %v", err)
			}
			if i == 0 {
				go func() { done <- move() }()
			}
			time.Sleep(200 * time.Millisecond) // the migration is at it
		}
		if err := tx.Commit(ctx); err != nil {
			t.Fatal(err)
		}
		if err := <-done; err != nil {
			t.Fatalf("the migration: %v", err)
		}
	}
	up := func() error { _, err := p.UpTo(ctx, 31); return err }
	down := func() error { _, err := p.DownTo(ctx, 30); return err }

	exec(`INSERT INTO "User" (id, email, "updatedAt") VALUES ('u1', 'a@test.local', now())`)
	const family = `INSERT INTO "SessionFamily" (id, "userId", "clientType", "createdAt", "absoluteExpiresAt") VALUES `
	exec(family + `('f1', 'u1', 'web', now(), now())`)
	whileItRuns(up, user, session, notice)
	exec(family + `('f2', 'u1', 'web', now(), now())`) // as an older server signs in
	var proven int
	if err := pool.QueryRow(ctx, `SELECT count("provenAt") FROM "SessionFamily"`).Scan(&proven); err != nil || proven != 0 {
		t.Errorf("%d sessions have proven something (%v)", proven, err)
	}
	const proof = `INSERT INTO "MethodProof" ("familyId", id, channel, "sentTo", "expiresAt") VALUES `
	const mail = `INSERT INTO "AccountMail" (id, "userId", kind, "sendTo") VALUES `
	exec(proof + `('f1', 'p1', 'email', 'a@test.local', now())`)
	exec(mail + `('m1', 'u1', 'email_changed', 'a@test.local')`)
	exec(`INSERT INTO "TelegramNotice" ("userId", kind, key, "expiresAt") VALUES ('u1', 'email_changed', 'e', now())`)
	for name, sql := range map[string]string{
		"two codes of a session":  proof + `('f1', 'p2', 'phone', '+998901234567', now())`,
		"a code of no session":    proof + `('f9', 'p3', 'phone', '+998901234567', now())`,
		"a code by another way":   proof + `('f2', 'p4', 'telegram', '1', now())`,
		"a mail about nothing":    mail + `('m2', 'u1', 'news', 'a@test.local')`,
		"a mail about no account": mail + `('m3', 'u9', 'email_changed', 'a@test.local')`,
	} {
		if _, err := pool.Exec(ctx, sql); err == nil {
			t.Errorf("stored %s", name)
		}
	}
	whileItRuns(down, notice, session, user)
	exec(`DELETE FROM "User"`) // the test's own rows
	if diff := dbtest.Diff(dbtest.Catalog(t, upTo(t, 30)), dbtest.Catalog(t, pool)); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	if err := up(); err != nil {
		t.Fatalf("migrate up again: %v", err)
	}
	exec(`INSERT INTO "User" (id, email, "updatedAt") VALUES ('u1', 'a@test.local', now())`)
	exec(family + `('f1', 'u1', 'web', now(), now())`)
	exec(proof + `('f1', 'p1', 'email', 'a@test.local', now())`)
	exec(mail + `('m1', 'u1', 'email_changed', 'a@test.local')`)
	exec(`DELETE FROM "User"`)
	var left int
	if err := pool.QueryRow(ctx, `SELECT (SELECT count(*) FROM "MethodProof") + (SELECT count(*) FROM "AccountMail")`).Scan(&left); err != nil || left != 0 {
		t.Errorf("%d rows left of a deleted account (%v)", left, err)
	}
}

// 00032 adds the SMS gateway connected in the admin panel (SP): at most one,
// its key only sealed.
func TestTheSmsGatewayMigrationKeepsOneRowAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 32)
	const put = `INSERT INTO "SmsGateway" (id, key, "perDay") VALUES `
	for name, sql := range map[string]string{
		"a key in the clear": put + `(1, 'sk_clear', 50)`,
		"no SMS a day":       put + `(1, 'v1.sealed', 0)`,
		"a second gateway":   put + `(2, 'v1.sealed', 50)`,
	} {
		if _, err := pool.Exec(ctx, sql); err == nil {
			t.Errorf("stored %s", name)
		}
	}
	if _, err := pool.Exec(ctx, put+`(1, 'v1.sealed', 50)`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.DownTo(ctx, 31); err != nil {
		t.Fatal(err)
	}
	if diff := dbtest.Diff(dbtest.Catalog(t, upTo(t, 31)), dbtest.Catalog(t, pool)); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	if _, err := p.UpTo(ctx, 32); err != nil {
		t.Fatalf("migrate up again: %v", err)
	}
}

func TestThePaymentKeysMigrationKeepsOneRowAWayAndRollsBack(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 33)
	exec := func(sql string) error {
		_, err := pool.Exec(ctx, sql)
		return err
	}
	const put = `INSERT INTO "PaymentKeys" (provider, keys) VALUES `
	if err := exec(put + `('payx', 'v1.sealed')`); err != nil {
		t.Fatal(err)
	}
	for name, sql := range map[string]string{
		"keys in the clear":  put + `('click', '{"secretKey":"clear"}')`,
		"an unknown way":     put + `('uzcard', 'v1.sealed')`,
		"a way's second row": put + `('payx', 'v1.sealed')`,
	} {
		if exec(sql) == nil {
			t.Errorf("stored %s", name)
		}
	}
	const order = `INSERT INTO "PaymentOrder" (id, plan, provider, "amountTiyin", state, "createdAt", "expiresAt") VALUES ('o1', 'monthly', 'payx', 4900000, 'pending', now(), now())`
	if err := exec(order); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	// A recorded payment way is never dropped to undo the migration.
	if _, err := p.DownTo(ctx, 32); err == nil {
		t.Fatal("rolled back over an order of PayX")
	}
	if err := exec(`SELECT 1 FROM "PaymentKeys"`); err != nil {
		t.Fatalf("a refused roll back changed something: %v", err)
	}
	if err := exec(`DELETE FROM "PaymentOrder"`); err != nil {
		t.Fatal(err)
	}
	if _, err := p.DownTo(ctx, 32); err != nil {
		t.Fatal(err)
	}
	if diff := dbtest.Diff(dbtest.Catalog(t, upTo(t, 32)), dbtest.Catalog(t, pool)); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	if _, err := p.UpTo(ctx, 33); err != nil {
		t.Fatalf("migrate up again: %v", err)
	}
}

func TestTheDemoAccountMigrationNeverMakesADemoAccountOrdinary(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := upTo(t, 34)
	exec := func(sql string) error {
		_, err := pool.Exec(ctx, sql)
		return err
	}
	if err := exec(`INSERT INTO "User" (id, email, "updatedAt") VALUES ('u1', 'demo@test.local', now())`); err != nil {
		t.Fatal(err)
	}
	const mark = `INSERT INTO "DemoAccount" ("userId", "passwordHash") VALUES `
	for name, sql := range map[string]string{
		"a password in the clear": mark + `('u1', 'store-reviewer-pass-1')`,
		"nobody's mark":           mark + `('u2', '$2a$12$hash')`,
	} {
		if exec(sql) == nil {
			t.Errorf("stored %s", name)
		}
	}
	if err := exec(mark + `('u1', '$2a$12$hash')`); err != nil {
		t.Fatal(err)
	}
	p := provider(t, pool)
	if _, err := p.DownTo(ctx, 33); err == nil {
		t.Fatal("rolled back over a demo account, which became an ordinary one")
	}
	// The account's deletion takes the mark with it.
	if err := exec(`DELETE FROM "User"`); err != nil {
		t.Fatal(err)
	}
	if _, err := p.DownTo(ctx, 33); err != nil {
		t.Fatal(err)
	}
	if diff := dbtest.Diff(dbtest.Catalog(t, upTo(t, 33)), dbtest.Catalog(t, pool)); diff != "" {
		t.Fatalf("rolling back left something behind:\n%s", diff)
	}
	if _, err := p.UpTo(ctx, 34); err != nil {
		t.Fatalf("migrate up again: %v", err)
	}
}
