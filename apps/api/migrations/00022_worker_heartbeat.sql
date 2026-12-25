-- P0-A (docs/plan/H1-P0.md): the worker's heartbeat. `lookly worker`
-- writes this one row every 30 seconds from a goroutine of its own, apart
-- from River, with the database's clock (atlas_now()); `lookly health
-- --worker` (the worker container's health check) fails when the row is
-- missing or older than 120 seconds, and the admin panel's system status
-- shows its age. "version" is the build of the worker that wrote it. The
-- CHECK on id keeps it to one row. No personal data.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."WorkerHeartbeat" (
    id smallint DEFAULT 1 NOT NULL,
    "beatAt" timestamp(3) without time zone NOT NULL,
    version text NOT NULL,
    CONSTRAINT "WorkerHeartbeat_pkey" PRIMARY KEY (id),
    CONSTRAINT "WorkerHeartbeat_id_check" CHECK (id = 1),
    CONSTRAINT "WorkerHeartbeat_version_check" CHECK (char_length(version) <= 100)
);

-- +goose Down
-- Drops the last beat only: the next worker writes it again.
SET LOCAL lock_timeout = '5s';
DROP TABLE public."WorkerHeartbeat";
