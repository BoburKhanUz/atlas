-- SP (docs/plan/SP-sms-panel.md): the SMS gateway, as a Super Admin connects
-- it in the admin panel. The CHECK on id keeps "SmsGateway" to one row: none
-- until one is connected, and the server's own setting (LOOKLY_SMS_PROVIDER)
-- is used while there is none.
--
-- "key" is the gateway's API key, sealed (internal/sealing): the database
-- alone does not give it. "perDay" is the most SMS the whole server sends in
-- a Tashkent day while this gateway sends them.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."SmsGateway" (
    id smallint DEFAULT 1 NOT NULL,
    key text NOT NULL,
    "perDay" integer NOT NULL,
    "connectedAt" timestamp(3) without time zone DEFAULT atlas_now() NOT NULL,
    CONSTRAINT "SmsGateway_pkey" PRIMARY KEY (id),
    CONSTRAINT "SmsGateway_id_check" CHECK (id = 1),
    CONSTRAINT "SmsGateway_key_check" CHECK (key LIKE 'v1.%' AND char_length(key) <= 1000),
    CONSTRAINT "SmsGateway_perDay_check" CHECK ("perDay" >= 1 AND "perDay" <= 1000000)
);

-- +goose Down
-- The gateway must be connected again after this: its key goes with the table.
SET LOCAL lock_timeout = '5s';
DROP TABLE public."SmsGateway";
