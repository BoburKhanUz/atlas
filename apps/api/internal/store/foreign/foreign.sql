-- Tables other tools own, declared here only so sqlc can type the queries
-- that read them (internal/store/queries/system_status.sql); this file is
-- never run. River's tables are made by `lookly migrate river`, goose's by
-- `lookly migrate`. Only the columns read are declared: the integration
-- tests run those queries against the real tables, so a column River or
-- goose renames fails there.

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
