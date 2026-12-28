-- A1 (docs/plan/A1-adults-and-consents.md, ADR 0024): one row for each
-- consent a user gives for one purpose. Nothing is copied from
-- "LegalConsent": accepting the terms was never a consent to these.
--
-- A row is open while neither "withdrawnAt" nor "replacedAt" is set; a user
-- has at most one open row of a kind. "replacedAt" ends a row because the
-- same consent was given to a newer version of the texts: the user withdrew
-- nothing. Rows are history: they go only with the account.
--
-- The kinds are listed in "UserConsent_kind_check" alone (and in Go in
-- legal.Kinds): a new one replaces that constraint and nothing else.
--
-- "grantedVia"/"withdrawnVia": web, android, ios, mobile (the app, when the
-- request names no platform) or server (the demo account the server makes).
--
-- And the block reason "underage": an account there is reason to believe is
-- of someone under 18.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."UserConsent" (
    id text NOT NULL,
    "userId" text NOT NULL,
    kind text NOT NULL,
    version text NOT NULL,
    "grantedAt" timestamp(3) without time zone DEFAULT atlas_now() NOT NULL,
    "grantedVia" text NOT NULL,
    "grantedAppVersion" text,
    "withdrawnAt" timestamp(3) without time zone,
    "withdrawnVia" text,
    "withdrawnAppVersion" text,
    "replacedAt" timestamp(3) without time zone,
    CONSTRAINT "UserConsent_pkey" PRIMARY KEY (id),
    CONSTRAINT "UserConsent_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT "UserConsent_kind_check" CHECK (kind IN ('ai_processing', 'cross_border')),
    CONSTRAINT "UserConsent_version_check" CHECK (char_length(version) BETWEEN 1 AND 40),
    CONSTRAINT "UserConsent_granted_check" CHECK ("grantedVia" IN ('web', 'android', 'ios', 'mobile', 'server')
        AND ("grantedAppVersion" IS NULL OR char_length("grantedAppVersion") <= 40)),
    CONSTRAINT "UserConsent_withdrawn_check" CHECK (("withdrawnAt" IS NULL) = ("withdrawnVia" IS NULL)
        AND ("withdrawnVia" IS NULL OR "withdrawnVia" IN ('web', 'android', 'ios', 'mobile', 'server'))
        AND ("withdrawnAppVersion" IS NULL OR ("withdrawnAt" IS NOT NULL AND char_length("withdrawnAppVersion") <= 40))),
    CONSTRAINT "UserConsent_ended_once_check" CHECK ("withdrawnAt" IS NULL OR "replacedAt" IS NULL)
);
CREATE UNIQUE INDEX "UserConsent_open_key" ON public."UserConsent" USING btree ("userId", kind)
    WHERE "withdrawnAt" IS NULL AND "replacedAt" IS NULL;
CREATE INDEX "UserConsent_userId_kind_grantedAt_idx" ON public."UserConsent" USING btree ("userId", kind, "grantedAt");

ALTER TABLE public."User" DROP CONSTRAINT "User_block_check";
ALTER TABLE public."User" ADD CONSTRAINT "User_block_check" CHECK (
    ("blockedAt" IS NULL AND "blockedReason" IS NULL AND "blockedNote" IS NULL AND "blockedBy" IS NULL)
    OR ("blockedAt" IS NOT NULL AND "blockedReason" IS NOT NULL
        AND "blockedReason" IN ('spam', 'abuse', 'security', 'underage', 'other')
        AND ("blockedNote" IS NULL OR length("blockedNote") <= 500))
);

-- +goose Down
-- A block stays a block: the reason the older schema does not know becomes
-- "other". The consents go with their table.
SET LOCAL lock_timeout = '5s';
UPDATE public."User" SET "blockedReason" = 'other' WHERE "blockedReason" = 'underage';
ALTER TABLE public."User" DROP CONSTRAINT "User_block_check";
ALTER TABLE public."User" ADD CONSTRAINT "User_block_check" CHECK (
    ("blockedAt" IS NULL AND "blockedReason" IS NULL AND "blockedNote" IS NULL AND "blockedBy" IS NULL)
    OR ("blockedAt" IS NOT NULL AND "blockedReason" IS NOT NULL
        AND "blockedReason" IN ('spam', 'abuse', 'security', 'other')
        AND ("blockedNote" IS NULL OR length("blockedNote") <= 500))
);
DROP TABLE public."UserConsent";
