-- B8, the admin panel (docs/plan/B8.md; owner decisions of 2026-11-28,
-- 2026-12-03 and 2026-12-04):
-- * AdminUser: the panel's own accounts, apart from the users' (a user's
--   password or session never gives admin access). Two roles. The password
--   is set by the server command (the first Super Admin) or through an
--   e-mailed invite; the authenticator's secret is stored encrypted by the
--   server and confirmed at the first sign-in; the last accepted time step
--   stops a code from being used twice. Admins are disabled, never deleted:
--   the audit log refers to them.
-- * AdminSession: a sign-in in progress (the password was right, the code is
--   still to come) or a signed-in session. Only the SHA-256 of its random
--   token is stored. Ended by sign-out, expiry, a password change, a 2FA
--   reset, a role change and disabling the admin.
-- * AdminAuditLog: every admin action, append-only from the API (no route
--   changes or deletes an entry); kept 2 years (owner decision D4), then the
--   scheduled cleanup deletes older entries. The admin's e-mail and the
--   target's label are copied in, so an entry still reads after its target is
--   gone. No password, code, secret or token is ever written to it.
-- * AiCall: one row per AI provider call (time, part, provider, model,
--   outcome, error code, time taken, tokens, cost): the AI centre's and the
--   budget's figures. No user id and no text (least data); kept 13 months.
-- * User: the block mark (time, admin, reason, note). A blocked user cannot
--   sign in or use a session; the data stays.
-- The two log tables use an identity column: nothing refers to their rows,
-- and an ever-growing key orders them for paging.

-- +goose Up
SET LOCAL lock_timeout = '5s';

CREATE TABLE public."AdminUser" (
    id text NOT NULL,
    email text NOT NULL,
    name text NOT NULL,
    role text NOT NULL,
    "passwordHash" text,
    "totpSecret" bytea,
    "totpConfirmedAt" timestamp with time zone,
    "totpLastStep" bigint,
    "inviteHash" bytea,
    "inviteExpiresAt" timestamp with time zone,
    "disabledAt" timestamp with time zone,
    "createdAt" timestamp with time zone DEFAULT now() NOT NULL,
    "lastLoginAt" timestamp with time zone,
    CONSTRAINT "AdminUser_pkey" PRIMARY KEY (id),
    CONSTRAINT "AdminUser_role_check" CHECK (role IN ('super_admin', 'admin')),
    CONSTRAINT "AdminUser_email_check" CHECK (email = lower(email) AND length(email) BETWEEN 3 AND 254),
    CONSTRAINT "AdminUser_name_check" CHECK (length(name) BETWEEN 1 AND 100),
    CONSTRAINT "AdminUser_invite_check" CHECK (("inviteHash" IS NULL) = ("inviteExpiresAt" IS NULL)),
    CONSTRAINT "AdminUser_totp_check" CHECK ("totpConfirmedAt" IS NULL OR "totpSecret" IS NOT NULL)
);
CREATE UNIQUE INDEX "AdminUser_email_key" ON public."AdminUser" USING btree (email);
CREATE UNIQUE INDEX "AdminUser_inviteHash_key" ON public."AdminUser" USING btree ("inviteHash");

CREATE TABLE public."AdminSession" (
    id text NOT NULL,
    "adminId" text NOT NULL,
    "tokenHash" bytea NOT NULL,
    stage text NOT NULL,
    "codeAttempts" integer DEFAULT 0 NOT NULL,
    "createdAt" timestamp with time zone DEFAULT now() NOT NULL,
    "lastSeenAt" timestamp with time zone DEFAULT now() NOT NULL,
    "expiresAt" timestamp with time zone NOT NULL,
    "revokedAt" timestamp with time zone,
    ip text,
    CONSTRAINT "AdminSession_pkey" PRIMARY KEY (id),
    CONSTRAINT "AdminSession_adminId_fkey" FOREIGN KEY ("adminId") REFERENCES public."AdminUser"(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT "AdminSession_stage_check" CHECK (stage IN ('code', 'enrol', 'active')),
    CONSTRAINT "AdminSession_codeAttempts_check" CHECK ("codeAttempts" >= 0)
);
CREATE UNIQUE INDEX "AdminSession_tokenHash_key" ON public."AdminSession" USING btree ("tokenHash");
CREATE INDEX "AdminSession_adminId_idx" ON public."AdminSession" USING btree ("adminId");
CREATE INDEX "AdminSession_expiresAt_idx" ON public."AdminSession" USING btree ("expiresAt");

CREATE TABLE public."AdminAuditLog" (
    id bigint GENERATED ALWAYS AS IDENTITY,
    at timestamp with time zone DEFAULT now() NOT NULL,
    "adminId" text,
    "adminEmail" text NOT NULL,
    action text NOT NULL,
    "targetType" text,
    "targetId" text,
    "targetLabel" text,
    details jsonb DEFAULT '{}'::jsonb NOT NULL,
    ip text,
    CONSTRAINT "AdminAuditLog_pkey" PRIMARY KEY (id),
    CONSTRAINT "AdminAuditLog_adminId_fkey" FOREIGN KEY ("adminId") REFERENCES public."AdminUser"(id) ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT "AdminAuditLog_details_check" CHECK (jsonb_typeof(details) = 'object')
);
CREATE INDEX "AdminAuditLog_at_idx" ON public."AdminAuditLog" USING btree (at DESC, id DESC);
CREATE INDEX "AdminAuditLog_adminId_at_idx" ON public."AdminAuditLog" USING btree ("adminId", at DESC);
CREATE INDEX "AdminAuditLog_action_at_idx" ON public."AdminAuditLog" USING btree (action, at DESC);
CREATE INDEX "AdminAuditLog_targetLabel_idx" ON public."AdminAuditLog" USING btree ("targetLabel");

CREATE TABLE public."AiCall" (
    id bigint GENERATED ALWAYS AS IDENTITY,
    at timestamp with time zone DEFAULT now() NOT NULL,
    feature text NOT NULL,
    provider text NOT NULL,
    model text NOT NULL,
    outcome text NOT NULL,
    "errorCode" text,
    "latencyMs" integer NOT NULL,
    "inputTokens" integer,
    "outputTokens" integer,
    "costUsd" numeric(14,6),
    CONSTRAINT "AiCall_pkey" PRIMARY KEY (id),
    CONSTRAINT "AiCall_latencyMs_check" CHECK ("latencyMs" >= 0),
    CONSTRAINT "AiCall_tokens_check" CHECK (("inputTokens" IS NULL OR "inputTokens" >= 0) AND ("outputTokens" IS NULL OR "outputTokens" >= 0)),
    CONSTRAINT "AiCall_costUsd_check" CHECK ("costUsd" IS NULL OR "costUsd" >= 0)
);
CREATE INDEX "AiCall_at_idx" ON public."AiCall" USING btree (at);

ALTER TABLE public."User" ADD COLUMN "blockedAt" timestamp with time zone;
ALTER TABLE public."User" ADD COLUMN "blockedBy" text;
ALTER TABLE public."User" ADD COLUMN "blockedReason" text;
ALTER TABLE public."User" ADD COLUMN "blockedNote" text;
ALTER TABLE public."User" ADD CONSTRAINT "User_blockedBy_fkey" FOREIGN KEY ("blockedBy") REFERENCES public."AdminUser"(id) ON UPDATE CASCADE ON DELETE SET NULL;
ALTER TABLE public."User" ADD CONSTRAINT "User_block_check" CHECK (
    ("blockedAt" IS NULL AND "blockedReason" IS NULL AND "blockedNote" IS NULL AND "blockedBy" IS NULL)
    OR ("blockedAt" IS NOT NULL AND "blockedReason" IS NOT NULL AND "blockedReason" IN ('spam', 'abuse', 'security', 'other')
        AND ("blockedNote" IS NULL OR length("blockedNote") <= 500)));

-- +goose Down
-- Drops the admins, their audit log, the AI call records and every block:
-- never run in production without a fresh backup and the owner's approval
-- (ADR 0007).
ALTER TABLE public."User" DROP CONSTRAINT "User_block_check";
ALTER TABLE public."User" DROP CONSTRAINT "User_blockedBy_fkey";
ALTER TABLE public."User" DROP COLUMN "blockedNote";
ALTER TABLE public."User" DROP COLUMN "blockedReason";
ALTER TABLE public."User" DROP COLUMN "blockedBy";
ALTER TABLE public."User" DROP COLUMN "blockedAt";
DROP TABLE public."AiCall";
DROP TABLE public."AdminAuditLog";
DROP TABLE public."AdminSession";
DROP TABLE public."AdminUser";
