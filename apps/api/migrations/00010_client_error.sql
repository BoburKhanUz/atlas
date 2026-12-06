-- P1.3, the client error statistics (docs/plan/P1-admin-insights.md; owner
-- decision of 2026-12-06: the reports are kept 90 days): the error reports
-- the apps send to POST /api/v1/client-errors, as the server scrubbed them,
-- for the admin panel. No user and no session (the route is public), no
-- stack (least data: it stays in the log line). The cleanup deletes reports
-- older than 90 days; "at" is when the server received the report.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."ClientError" (
    id bigint GENERATED ALWAYS AS IDENTITY,
    at timestamp with time zone DEFAULT now() NOT NULL,
    platform text NOT NULL,
    kind text NOT NULL,
    fatal boolean NOT NULL,
    "appVersion" text NOT NULL,
    "osVersion" text,
    "errorType" text NOT NULL,
    message text NOT NULL,
    route text,
    "occurredAt" timestamp with time zone,
    CONSTRAINT "ClientError_pkey" PRIMARY KEY (id),
    CONSTRAINT "ClientError_platform_check" CHECK (platform IN ('android', 'ios', 'web'))
);
CREATE INDEX "ClientError_at_idx" ON public."ClientError" USING btree (at);

-- +goose Down
-- Drops the stored client error reports (the admin panel loses them; the
-- log lines stay): never run in production without a fresh backup and the
-- owner's approval (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP TABLE public."ClientError";
