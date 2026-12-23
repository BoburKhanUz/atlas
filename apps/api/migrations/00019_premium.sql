-- B11, Premium subscriptions (docs/plan/B11.md, owner decisions of
-- 2026-12-23):
-- * "Subscription": one grant of Premium to a user: a trial, a website
--   payment (Click or Payme) or a store subscription (Google Play, App
--   Store). Premium now = an active grant whose period holds the current
--   time. "externalId" names what paid for it: the order (click, payme),
--   the purchase token (google_play) or the original transaction id
--   (app_store); one purchase belongs to one grant, so to one user (the
--   unique index). A trial is taken once per account (the partial unique
--   index). "storeSignedAt" is when the store said what the row holds: an
--   older word from the store changes nothing.
-- * "SubscriptionAccount": the token the app gives the store with a
--   purchase (Google's obfuscatedAccountId, Apple's appAccountToken), so a
--   purchase names the account it was made for.
-- * "SubscriptionEvent": the history of a user's grants (the admin card).
-- * "PaymentOrder" and "PaymentTransaction": the website's payments. An
--   order is what the user chose to pay (plan, amount in tiyin, provider);
--   a transaction is the provider's attempt to pay it, in the states the
--   Payme protocol names (1 created, 2 performed, -1 cancelled, -2
--   cancelled after it was performed), Click's mapped onto them. An order
--   has at most one live transaction (state 1 or 2). Times the providers
--   read back are kept as they were sent (milliseconds since 1970).
--   Payment records outlive the account (the providers' statements and the
--   accounts need them): the order's user becomes empty.
-- Times are on the database clock (atlas_now(), UTC); money is integer
-- tiyin.

-- +goose Up
CREATE TABLE public."Subscription" (
    id text NOT NULL,
    "userId" text NOT NULL,
    source text NOT NULL,
    plan text NOT NULL,
    state text NOT NULL,
    "startsAt" timestamp with time zone NOT NULL,
    "endsAt" timestamp with time zone NOT NULL,
    "autoRenew" boolean NOT NULL DEFAULT false,
    "externalId" text,
    "productId" text,
    "storeState" text,
    "storeSignedAt" timestamp with time zone,
    "revokedAt" timestamp with time zone,
    "createdAt" timestamp with time zone NOT NULL,
    "updatedAt" timestamp with time zone NOT NULL,
    CONSTRAINT "Subscription_pkey" PRIMARY KEY (id),
    CONSTRAINT "Subscription_source_check" CHECK (source IN ('trial', 'click', 'payme', 'google_play', 'app_store')),
    CONSTRAINT "Subscription_plan_check" CHECK ((source = 'trial') = (plan = 'trial') AND plan IN ('trial', 'monthly', 'yearly')),
    CONSTRAINT "Subscription_state_check" CHECK (state IN ('active', 'revoked') AND ((state = 'revoked') = ("revokedAt" IS NOT NULL))),
    CONSTRAINT "Subscription_period_check" CHECK ("endsAt" > "startsAt"),
    CONSTRAINT "Subscription_externalId_check" CHECK ((source = 'trial') = ("externalId" IS NULL) AND ("externalId" IS NULL OR char_length("externalId") BETWEEN 1 AND 512)),
    CONSTRAINT "Subscription_store_check" CHECK (source IN ('google_play', 'app_store') OR ("productId" IS NULL AND "storeState" IS NULL AND "storeSignedAt" IS NULL AND NOT "autoRenew")),
    CONSTRAINT "Subscription_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE UNIQUE INDEX "Subscription_source_externalId_key" ON public."Subscription" USING btree (source, "externalId") WHERE ("externalId" IS NOT NULL);
CREATE UNIQUE INDEX "Subscription_trial_key" ON public."Subscription" USING btree ("userId") WHERE (source = 'trial');
CREATE INDEX "Subscription_userId_endsAt_idx" ON public."Subscription" USING btree ("userId", "endsAt" DESC);
-- The admin list, newest change first.
CREATE INDEX "Subscription_updatedAt_id_idx" ON public."Subscription" USING btree ("updatedAt" DESC, id DESC);

CREATE TABLE public."SubscriptionAccount" (
    "userId" text NOT NULL,
    "storeToken" uuid NOT NULL,
    "createdAt" timestamp with time zone NOT NULL,
    CONSTRAINT "SubscriptionAccount_pkey" PRIMARY KEY ("userId"),
    CONSTRAINT "SubscriptionAccount_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE UNIQUE INDEX "SubscriptionAccount_storeToken_key" ON public."SubscriptionAccount" USING btree ("storeToken");

CREATE TABLE public."SubscriptionEvent" (
    id text NOT NULL,
    "userId" text NOT NULL,
    "subscriptionId" text,
    kind text NOT NULL,
    source text NOT NULL,
    "endsAt" timestamp with time zone,
    at timestamp with time zone NOT NULL,
    CONSTRAINT "SubscriptionEvent_pkey" PRIMARY KEY (id),
    CONSTRAINT "SubscriptionEvent_kind_check" CHECK (kind IN ('trial_started', 'purchased', 'renewed', 'expired', 'refunded', 'revoked', 'restored', 'renewal_off', 'renewal_on')),
    CONSTRAINT "SubscriptionEvent_source_check" CHECK (source IN ('trial', 'click', 'payme', 'google_play', 'app_store')),
    CONSTRAINT "SubscriptionEvent_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT "SubscriptionEvent_subscriptionId_fkey" FOREIGN KEY ("subscriptionId") REFERENCES public."Subscription"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE INDEX "SubscriptionEvent_userId_at_idx" ON public."SubscriptionEvent" USING btree ("userId", at DESC, id DESC);
CREATE INDEX "SubscriptionEvent_subscriptionId_idx" ON public."SubscriptionEvent" USING btree ("subscriptionId");

CREATE TABLE public."PaymentOrder" (
    id text NOT NULL,
    "userId" text,
    plan text NOT NULL,
    provider text NOT NULL,
    "amountTiyin" bigint NOT NULL,
    state text NOT NULL,
    "subscriptionId" text,
    "createdAt" timestamp with time zone NOT NULL,
    "expiresAt" timestamp with time zone NOT NULL,
    "paidAt" timestamp with time zone,
    "cancelledAt" timestamp with time zone,
    CONSTRAINT "PaymentOrder_pkey" PRIMARY KEY (id),
    CONSTRAINT "PaymentOrder_plan_check" CHECK (plan IN ('monthly', 'yearly')),
    CONSTRAINT "PaymentOrder_provider_check" CHECK (provider IN ('click', 'payme')),
    CONSTRAINT "PaymentOrder_amount_check" CHECK ("amountTiyin" > 0),
    CONSTRAINT "PaymentOrder_state_check" CHECK (
        (state = 'pending' AND "paidAt" IS NULL AND "cancelledAt" IS NULL)
        OR (state = 'paid' AND "paidAt" IS NOT NULL AND "cancelledAt" IS NULL)
        OR (state = 'cancelled' AND "cancelledAt" IS NOT NULL)),
    CONSTRAINT "PaymentOrder_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT "PaymentOrder_subscriptionId_fkey" FOREIGN KEY ("subscriptionId") REFERENCES public."Subscription"(id) ON UPDATE CASCADE ON DELETE SET NULL
);
CREATE INDEX "PaymentOrder_userId_createdAt_idx" ON public."PaymentOrder" USING btree ("userId", "createdAt");
CREATE INDEX "PaymentOrder_pending_createdAt_idx" ON public."PaymentOrder" USING btree ("createdAt") WHERE (state = 'pending');

CREATE TABLE public."PaymentTransaction" (
    id bigint GENERATED ALWAYS AS IDENTITY,
    provider text NOT NULL,
    "externalId" text NOT NULL,
    "orderId" text NOT NULL,
    "amountTiyin" bigint NOT NULL,
    state smallint NOT NULL,
    "providerTime" bigint,
    "createTime" bigint NOT NULL,
    "performTime" bigint,
    "cancelTime" bigint,
    reason integer,
    CONSTRAINT "PaymentTransaction_pkey" PRIMARY KEY (id),
    CONSTRAINT "PaymentTransaction_provider_check" CHECK (provider IN ('click', 'payme')),
    CONSTRAINT "PaymentTransaction_externalId_check" CHECK (char_length("externalId") BETWEEN 1 AND 64),
    CONSTRAINT "PaymentTransaction_amount_check" CHECK ("amountTiyin" > 0),
    CONSTRAINT "PaymentTransaction_state_check" CHECK (
        (state = 1 AND "performTime" IS NULL AND "cancelTime" IS NULL)
        OR (state = 2 AND "performTime" IS NOT NULL AND "cancelTime" IS NULL)
        OR (state = -1 AND "performTime" IS NULL AND "cancelTime" IS NOT NULL)
        OR (state = -2 AND "performTime" IS NOT NULL AND "cancelTime" IS NOT NULL)),
    CONSTRAINT "PaymentTransaction_orderId_fkey" FOREIGN KEY ("orderId") REFERENCES public."PaymentOrder"(id) ON UPDATE CASCADE ON DELETE RESTRICT
);
CREATE UNIQUE INDEX "PaymentTransaction_provider_externalId_key" ON public."PaymentTransaction" USING btree (provider, "externalId");
-- One live attempt per order: a second payment of the same order is refused.
CREATE UNIQUE INDEX "PaymentTransaction_live_orderId_key" ON public."PaymentTransaction" USING btree ("orderId") WHERE (state IN (1, 2));
CREATE INDEX "PaymentTransaction_orderId_idx" ON public."PaymentTransaction" USING btree ("orderId");
-- Payme's GetStatement reads the transactions by Payme's own time.
CREATE INDEX "PaymentTransaction_payme_time_idx" ON public."PaymentTransaction" USING btree ("providerTime") WHERE (provider = 'payme');

-- +goose Down
-- Drops every subscription and payment record: never run in production
-- without a fresh backup and the owner's approval (ADR 0007).
DROP TABLE public."PaymentTransaction";
DROP TABLE public."PaymentOrder";
DROP TABLE public."SubscriptionEvent";
DROP TABLE public."SubscriptionAccount";
DROP TABLE public."Subscription";
