//go:build integration

package sms_test

import (
	"bytes"
	"context"
	"log/slog"
	"strings"
	"testing"
	"time"

	"lookly/internal/config"
	"lookly/internal/dbtest"
	"lookly/internal/sealing"
	"lookly/internal/sms"
	"lookly/migrations"
)

func TestTheGatewayInUse(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(ctx, pool); err != nil {
		t.Fatal(err)
	}
	old, active := bytes.Repeat([]byte{1}, 32), bytes.Repeat([]byte{2}, 32)
	now := time.Now()
	g := sms.NewGateway(sms.GatewayConfig{
		Pool: pool, Keys: sms.NewKeys(sealing.Keys{Active: active, DecryptOnly: [][]byte{old}}),
		Server: config.SMS{Provider: config.SMSFake, OutboxDir: t.TempDir(), PerDay: 7},
		Now:    func() time.Time { return now }, Log: slog.New(slog.DiscardHandler),
	})
	exec := func(sql string, args ...any) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql, args...); err != nil {
			t.Fatal(err)
		}
	}
	is := func(when, from string, perDay int, key string) {
		t.Helper()
		c := g.Current(ctx)
		if c.From != from || c.PerDay != perDay {
			t.Errorf("%s: %s with %d a day, want %s with %d", when, c.From, c.PerDay, from, perDay)
		}
		if og, ok := c.Sender.(*sms.OnlineGroup); (ok && og.APIKey != key) || ok != (key != "") {
			t.Errorf("%s: another sender: %T", when, c.Sender)
		}
	}
	is("with the server's setting alone", sms.FromServer, 7, "")

	// The panel's comes first; what was read is used for 15 seconds, or
	// until Refresh.
	exec(`INSERT INTO "SmsGateway" (key, "perDay") VALUES ($1, 50)`, sms.NewKeys(sealing.Keys{Active: old}).Seal("sk_one"))
	is("before it is read again", sms.FromServer, 7, "")
	now = now.Add(15 * time.Second)
	is("connected on another instance", sms.FromPanel, 50, "sk_one")
	// Read with a retiring session key, it was sealed again with the active one.
	var stored string
	if err := pool.QueryRow(ctx, `SELECT key FROM "SmsGateway"`).Scan(&stored); err != nil {
		t.Fatal(err)
	}
	if again := sms.NewKeys(sealing.Keys{Active: active}).Seal("x"); strings.Split(again, ".")[1] != strings.Split(stored, ".")[1] {
		t.Error("the key is still sealed with the retiring session key")
	}

	// Unreadable: what was read last goes on.
	exec(`ALTER TABLE "SmsGateway" RENAME TO "Away"`)
	g.Refresh(ctx)
	is("while it cannot be read", sms.FromPanel, 50, "sk_one")
	fresh := sms.NewGateway(sms.GatewayConfig{Pool: pool, Server: config.SMS{Provider: config.SMSFake, OutboxDir: t.TempDir(), PerDay: 7}, Log: slog.New(slog.DiscardHandler)})
	if c := fresh.Current(ctx); c.Sender != nil {
		t.Error("the server's setting stands in for a gateway that could not be read")
	}
	exec(`ALTER TABLE "Away" RENAME TO "SmsGateway"`)
	exec(`DELETE FROM "SmsGateway"`)
	g.Refresh(ctx)
	is("disconnected", sms.FromServer, 7, "")
}
