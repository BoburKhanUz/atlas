-- Tables other tools own, declared here only so sqlc can type the queries
-- that read them (internal/store/queries/system_status.sql); this file is
-- never run. River's tables are made by `lookly migrate river`, goose's by
-- `lookly migrate`. Only the columns read are declared: the integration
-- tests run those queries against the real tables, so a column River or
-- goose renames fails there. river_job.state is River's enum river_job_state,
-- declared as text: compare it with literals, as River's own queries do (a
-- text parameter would not compare with the enum). sqlc also emits models
-- for these tables (RiverRiverJob, RiverRiverLeader, GooseDbVersion); no
-- code uses them.

CREATE SCHEMA river;

CREATE TABLE river.river_job (
    id bigint NOT NULL,
    state text NOT NULL,
    kind text NOT NULL,
    finalized_at timestamp with time zone
);

CREATE TABLE river.river_leader (
    elected_at timestamp with time zone NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    name text NOT NULL
);

CREATE TABLE public.goose_db_version (
    id integer NOT NULL,
    version_id bigint NOT NULL,
    is_applied boolean NOT NULL
);
