//go:build integration

package store_test

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"lookly/internal/dbtest"
	"lookly/internal/store"
	"lookly/migrations"
)

// The queries that change or read rows by their id also name the user, so
// a caller that forgot its own ownership check still cannot reach another
// user's rows: the services check first, and these are the second wall.
func TestQueriesByIdReachOnlyTheUsersOwnRows(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(ctx, pool); err != nil {
		t.Fatal(err)
	}
	exec := func(sql string, args ...any) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql, args...); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	for _, u := range []string{"u_owner", "u_other"} {
		exec(`INSERT INTO "User" ("id","email","passwordHash","updatedAt") VALUES ($1, $1 || '@test.local', 'x', now())`, u)
	}
	exec(`INSERT INTO "WardrobeItem" ("id","userId","category","updatedAt") VALUES ('item_1','u_owner','shirt',now())`)
	exec(`INSERT INTO "WardrobeImage" ("id","wardrobeItemId","storageKey") VALUES ('img_1','item_1','users/u_owner/a.jpg')`)
	exec(`INSERT INTO "AiConversation" ("id","userId","updatedAt") VALUES ('conv_1','u_owner',now())`)
	exec(`INSERT INTO "AiMessage" ("id","conversationId","role","content","replyState") VALUES ('msg_0','conv_1','user','salom','answered')`)
	exec(`INSERT INTO "AiMessage" ("id","conversationId","role","content","createdAt") VALUES ('msg_1','conv_1','assistant','salom',now() + interval '1 second')`)
	q := store.New(pool)

	t.Run("images", func(t *testing.T) {
		other, err := q.WardrobeImagesOfItems(ctx, store.WardrobeImagesOfItemsParams{UserID: "u_other", ItemIds: []string{"item_1"}})
		if err != nil || len(other) != 0 {
			t.Fatalf("another user's images: %v, %v", other, err)
		}
		own, err := q.WardrobeImagesOfItems(ctx, store.WardrobeImagesOfItemsParams{UserID: "u_owner", ItemIds: []string{"item_1"}})
		if err != nil || len(own) != 1 || own[0].ID != "img_1" {
			t.Fatalf("the owner's images: %v, %v", own, err)
		}
	})

	t.Run("messages", func(t *testing.T) {
		if asked, err := q.AskedMessageOfUser(ctx, store.AskedMessageOfUserParams{UserID: "u_other", ID: "msg_0"}); !errors.Is(err, pgx.ErrNoRows) {
			t.Fatalf("another user's message: %v, %v; want no rows", asked, err)
		}
		if _, err := q.LockAskedMessageOfUser(ctx, store.LockAskedMessageOfUserParams{UserID: "u_other", ID: "msg_0"}); !errors.Is(err, pgx.ErrNoRows) {
			t.Fatalf("another user locked the message: %v; want no rows", err)
		}
		shown, err := q.MessagesOfConversation(ctx, store.MessagesOfConversationParams{ConversationID: "conv_1", UserID: "u_other", RowLimit: 10})
		if err != nil || len(shown) != 0 {
			t.Fatalf("messages for another user: %v, %v", shown, err)
		}
		own, err := q.MessagesOfConversation(ctx, store.MessagesOfConversationParams{ConversationID: "conv_1", UserID: "u_owner", RowLimit: 10})
		if err != nil || len(own) != 2 {
			t.Fatalf("the owner's messages: %v, %v", own, err)
		}
		asked, err := q.AskedMessageOfUser(ctx, store.AskedMessageOfUserParams{UserID: "u_owner", ID: "msg_0"})
		if err != nil || asked.ID != "msg_0" || asked.Last == nil || *asked.Last {
			t.Fatalf("the owner's message (not its conversation's last): %+v, %v", asked, err)
		}
	})

	t.Run("message metadata", func(t *testing.T) {
		changed, err := q.SetMessageMetadata(ctx, store.SetMessageMetadataParams{ID: "msg_1", UserID: "u_other", MetadataJson: `{"x":1}`})
		if err != nil || changed != 0 {
			t.Fatalf("another user changed %d rows: %v", changed, err)
		}
		changed, err = q.SetMessageMetadata(ctx, store.SetMessageMetadataParams{ID: "msg_1", UserID: "u_owner", MetadataJson: `{"x":2}`})
		if err != nil || changed != 1 {
			t.Fatalf("the owner changed %d rows: %v", changed, err)
		}
		var meta string
		if err := pool.QueryRow(ctx, `SELECT "metadataJson" FROM "AiMessage" WHERE "id" = 'msg_1'`).Scan(&meta); err != nil || meta != `{"x":2}` {
			t.Fatalf("metadata %q, %v", meta, err)
		}
	})

	t.Run("item correction and deletion", func(t *testing.T) {
		at := time.Date(2026, 12, 10, 9, 0, 0, 0, time.UTC)
		if _, err := q.UpdateWardrobeItem(ctx, store.UpdateWardrobeItemParams{ID: "item_1", UserID: "u_other", SetCategory: true, Category: "dress", CorrectionLog: "[]", UpdatedAt: at}); !errors.Is(err, pgx.ErrNoRows) {
			t.Fatalf("another user's correction: %v, want no rows", err)
		}
		deleted, err := q.DeleteWardrobeItem(ctx, store.DeleteWardrobeItemParams{ID: "item_1", UserID: "u_other"})
		if err != nil || deleted != 0 {
			t.Fatalf("another user deleted %d items: %v", deleted, err)
		}
		var category string
		if err := pool.QueryRow(ctx, `SELECT "category" FROM "WardrobeItem" WHERE "id" = 'item_1'`).Scan(&category); err != nil || category != "shirt" {
			t.Fatalf("after another user's attempts the item is %q: %v", category, err)
		}
		row, err := q.UpdateWardrobeItem(ctx, store.UpdateWardrobeItemParams{ID: "item_1", UserID: "u_owner", SetCategory: true, Category: "dress", CorrectionLog: "[]", UpdatedAt: at})
		if err != nil || row.Category != "dress" {
			t.Fatalf("the owner's correction: %v, %v", row.Category, err)
		}
		deleted, err = q.DeleteWardrobeItem(ctx, store.DeleteWardrobeItemParams{ID: "item_1", UserID: "u_owner"})
		if err != nil || deleted != 1 {
			t.Fatalf("the owner deleted %d items: %v", deleted, err)
		}
	})
}
