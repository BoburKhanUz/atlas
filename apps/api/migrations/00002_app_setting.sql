-- Settings of the app that the owner edits in the admin panel (B8) and the
-- API serves: for now the support contacts of the app's "About and help"
-- screen (GET /api/v1/app/support). Keys are fixed by the server
-- (internal/appsettings), values are validated when they are read.
-- Seeded with the contacts already public on the website: the support
-- address (apps/web/src/lib/contact.ts) and the landing page's FAQ. There is
-- no Telegram address yet: its row is added when the owner has one.

-- +goose Up
CREATE TABLE public."AppSetting" (
    key text NOT NULL,
    value text NOT NULL,
    "updatedAt" timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT "AppSetting_pkey" PRIMARY KEY (key)
);

INSERT INTO public."AppSetting" (key, value) VALUES
  ('support.email', 'support@lookly.uz'),
  ('support.faqUrl', 'https://lookly.uz/#savollar');

-- +goose Down
-- Drops the owner's edited values too: never run in production without a
-- fresh backup and the owner's approval (ADR 0007).
DROP TABLE public."AppSetting";
