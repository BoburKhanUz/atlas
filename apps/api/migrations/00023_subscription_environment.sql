-- P1-D (docs/plan/H1-P1.md, ADR 0023): where a grant's money came from.
-- "sandbox" is a store's test purchase (Apple's Sandbox, Google's test
-- purchase): it gives Premium only while its account is one of the test
-- accounts, and never counts in the admin panel's numbers. Everything
-- recorded before is "production": no server ever recorded a purchase (the
-- payments switch was never on). The server names it on every insert; the
-- default is for the version of the server that runs while this migration
-- is applied, which knows no test purchase.
--
-- A purchase is known by its store, its environment and its id: Apple
-- numbers the transactions of its two environments apart from each other,
-- so a test purchase can never stand in for, or change, a real one.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."Subscription"
    ADD COLUMN environment text DEFAULT 'production' NOT NULL,
    ADD CONSTRAINT "Subscription_environment_check"
        CHECK (environment = 'production' OR (environment = 'sandbox' AND source IN ('google_play', 'app_store')));
DROP INDEX public."Subscription_source_externalId_key";
CREATE UNIQUE INDEX "Subscription_source_environment_externalId_key" ON public."Subscription"
    USING btree (source, environment, "externalId") WHERE ("externalId" IS NOT NULL);

-- +goose Down
-- A test grant would count as a real one without the column: they go first.
SET LOCAL lock_timeout = '5s';
DELETE FROM public."Subscription" WHERE environment = 'sandbox';
DROP INDEX public."Subscription_source_environment_externalId_key";
ALTER TABLE public."Subscription" DROP COLUMN environment;
CREATE UNIQUE INDEX "Subscription_source_externalId_key" ON public."Subscription" USING btree (source, "externalId") WHERE ("externalId" IS NOT NULL);
