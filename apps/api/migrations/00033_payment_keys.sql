-- PX (docs/plan/PX-payment-keys.md): the keys of the website's payment ways,
-- as a Super Admin connects them in the admin panel, and PayX as a third way.
--
-- "PaymentKeys" has at most one row for each way: none until one is
-- connected. "keys" is all of the way's keys, sealed (internal/sealing) and
-- bound to the way: the database alone does not give them.
--
-- "checkTime" is when the server last asked PayX about an invoice of its own
-- (milliseconds, as the table's other times): how often it asks is counted
-- from it. Null for Click and Payme, which are never asked.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."PaymentKeys" (
    provider text NOT NULL,
    keys text NOT NULL,
    "connectedAt" timestamp(3) without time zone DEFAULT atlas_now() NOT NULL,
    CONSTRAINT "PaymentKeys_pkey" PRIMARY KEY (provider),
    CONSTRAINT "PaymentKeys_provider_check" CHECK (provider IN ('click', 'payme', 'payx')),
    CONSTRAINT "PaymentKeys_keys_check" CHECK (keys LIKE 'v1.%' AND char_length(keys) <= 4000)
);
ALTER TABLE public."Subscription"
    DROP CONSTRAINT "Subscription_source_check",
    ADD CONSTRAINT "Subscription_source_check" CHECK (source IN ('trial', 'click', 'payme', 'payx', 'google_play', 'app_store'));
ALTER TABLE public."SubscriptionEvent"
    DROP CONSTRAINT "SubscriptionEvent_source_check",
    ADD CONSTRAINT "SubscriptionEvent_source_check" CHECK (source IN ('trial', 'click', 'payme', 'payx', 'google_play', 'app_store'));
ALTER TABLE public."PaymentOrder"
    DROP CONSTRAINT "PaymentOrder_provider_check",
    ADD CONSTRAINT "PaymentOrder_provider_check" CHECK (provider IN ('click', 'payme', 'payx'));
ALTER TABLE public."PaymentTransaction"
    ADD COLUMN "checkTime" bigint,
    DROP CONSTRAINT "PaymentTransaction_provider_check",
    ADD CONSTRAINT "PaymentTransaction_provider_check" CHECK (provider IN ('click', 'payme', 'payx'));
-- The PayX invoices nobody is known to have paid yet: the worker asks about them.
CREATE INDEX "PaymentTransaction_payx_open_idx" ON public."PaymentTransaction" USING btree ("createTime") WHERE (provider = 'payx' AND state = 1);

-- +goose Down
-- The keys go with the table: each way is connected again after this. Fails,
-- changing nothing, while there is an order by PayX, paid or not: what was
-- paid is never dropped to undo a migration.
SET LOCAL lock_timeout = '5s';
DROP INDEX public."PaymentTransaction_payx_open_idx";
ALTER TABLE public."PaymentTransaction"
    DROP COLUMN "checkTime",
    DROP CONSTRAINT "PaymentTransaction_provider_check",
    ADD CONSTRAINT "PaymentTransaction_provider_check" CHECK (provider IN ('click', 'payme'));
ALTER TABLE public."PaymentOrder"
    DROP CONSTRAINT "PaymentOrder_provider_check",
    ADD CONSTRAINT "PaymentOrder_provider_check" CHECK (provider IN ('click', 'payme'));
ALTER TABLE public."SubscriptionEvent"
    DROP CONSTRAINT "SubscriptionEvent_source_check",
    ADD CONSTRAINT "SubscriptionEvent_source_check" CHECK (source IN ('trial', 'click', 'payme', 'google_play', 'app_store'));
ALTER TABLE public."Subscription"
    DROP CONSTRAINT "Subscription_source_check",
    ADD CONSTRAINT "Subscription_source_check" CHECK (source IN ('trial', 'click', 'payme', 'google_play', 'app_store'));
DROP TABLE public."PaymentKeys";
