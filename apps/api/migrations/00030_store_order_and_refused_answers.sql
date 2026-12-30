-- "Subscription"."storePurchasedAt": when the App Store transaction a
-- grant's period comes from was bought (docs/plan/B11.md). A subscription's
-- renewals and changes of plan are transactions of their own under one
-- original id, and Apple may sign and send any of them again, or refund it,
-- at any time: only the newest one bought says what the grant is. NULL for
-- every other grant (Google Play answers with the whole subscription, not a
-- transaction), and for an App Store grant until the next word about it.
-- "storePurchasedSignedAt" is the "storeSignedAt" it was recorded with. An
-- older server moves "storeSignedAt" and knows neither column, so when the
-- two differ the purchase time is another transaction's and is not used.
--
-- "refusedAnswer" on a stylist's message and on a generation's choice: an
-- attempt of its job got an answer the server refused, so the unit it holds
-- goes back within the day's bound (quota.RefusedRefunds) however the job
-- ends. It means nothing once the work has ended.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."Subscription" ADD COLUMN "storePurchasedAt" timestamp with time zone,
    ADD COLUMN "storePurchasedSignedAt" timestamp with time zone;
ALTER TABLE public."AiMessage" ADD COLUMN "refusedAnswer" boolean DEFAULT false NOT NULL;
ALTER TABLE public."OutfitGeneration" ADD COLUMN "refusedAnswer" boolean DEFAULT false NOT NULL;

-- +goose Down
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."OutfitGeneration" DROP COLUMN "refusedAnswer";
ALTER TABLE public."AiMessage" DROP COLUMN "refusedAnswer";
ALTER TABLE public."Subscription" DROP COLUMN "storePurchasedSignedAt", DROP COLUMN "storePurchasedAt";
