-- When the App Store transaction a grant's period comes from was bought
-- (docs/plan/B11.md). A subscription's renewals and changes of plan are
-- transactions of their own under one original id, and Apple may sign and
-- send any of them again, or refund it, at any time: only the newest one
-- bought says what the grant is. NULL for every other grant (Google Play
-- answers with the whole subscription, not a transaction), and for an App
-- Store grant until the next word about it.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."Subscription" ADD COLUMN "storePurchasedAt" timestamp with time zone;

-- +goose Down
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."Subscription" DROP COLUMN "storePurchasedAt";
