-- RV (docs/plan/RV-store-reviewers.md, ADR 0028): the store reviewers' demo
-- accounts.
--
-- A row marks its user as a demo account and holds the password a reviewer
-- signs in with, apart from "User"."passwordHash", which stays null: the
-- reviewers' sign-in reads this table only, and the other sign-ins never do.
-- Only the server's own command (lookly demo-seed) writes it, in the
-- transaction that makes the account: an account is one from its first
-- moment or never.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."DemoAccount" (
    "userId" text NOT NULL,
    "passwordHash" text NOT NULL,
    "createdAt" timestamp(3) without time zone DEFAULT atlas_now() NOT NULL,
    CONSTRAINT "DemoAccount_pkey" PRIMARY KEY ("userId"),
    CONSTRAINT "DemoAccount_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT "DemoAccount_passwordHash_check" CHECK ("passwordHash" LIKE '$2%')
);

-- +goose Down
-- Fails, changing nothing, while there is a demo account: without its row it
-- would be an ordinary one, which can buy Premium. Delete the accounts first.
SET LOCAL lock_timeout = '5s';
-- +goose StatementBegin
DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM public."DemoAccount") THEN
        RAISE EXCEPTION 'there are demo accounts: delete them before undoing this migration';
    END IF;
END $$;
-- +goose StatementEnd
DROP TABLE public."DemoAccount";
