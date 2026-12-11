//go:build integration

package wardrobe_test

import (
	"context"
	"log/slog"
	"slices"
	"testing"
	"time"

	"lookly/internal/wardrobe"
)

// A rejected upload is kept a week for its user to see why; then the
// cleanup removes it and its files. Uploads analysing or failed stay,
// however old: they may still become items.
func TestRejectedUploadsAreRemovedAfterAWeek(t *testing.T) {
	t.Parallel()
	w := newSweepWorld(t)
	if wardrobe.RejectedUploadsKept != 7*24*time.Hour {
		t.Fatalf("kept %s", wardrobe.RejectedUploadsKept)
	}
	var files [][]string
	for n := 1; n <= 5; n++ {
		f := []string{key("u_one", n, ".jpg"), key("u_one", n, "_display.webp"), key("u_one", n, "_thumb.webp")}
		for _, k := range f {
			w.file(k, time.Hour)
		}
		w.upload("u_one", f[0], f[1], f[2])
		files = append(files, f)
	}
	// upload1 and upload2 rejected 8 days ago, upload3 6 days and 23 hours
	// ago; upload4 failed and upload5 analysing for a month.
	w.exec(`UPDATE "WardrobeUpload" SET state = 'rejected', reason = 'no_garment', "updatedAt" = atlas_now() - interval '8 days' WHERE id IN ('upload1', 'upload2')`)
	w.exec(`UPDATE "WardrobeUpload" SET state = 'rejected', reason = 'unclear', "updatedAt" = atlas_now() - interval '6 days 23 hours' WHERE id = 'upload3'`)
	w.exec(`UPDATE "WardrobeUpload" SET state = 'failed', reason = 'ai_unavailable', "updatedAt" = atlas_now() - interval '30 days' WHERE id = 'upload4'`)
	w.exec(`UPDATE "WardrobeUpload" SET "updatedAt" = atlas_now() - interval '30 days' WHERE id = 'upload5'`)
	svc := wardrobe.New(w.pool, w.images, slog.New(slog.NewJSONHandler(w.log, nil)))

	// At most as many as asked for at a time, the oldest first.
	removed, err := svc.RemoveRejected(context.Background(), 1)
	if err != nil || removed != 1 {
		t.Fatalf("removed %d, %v", removed, err)
	}
	removed, err = svc.RemoveRejected(context.Background(), 500)
	if err != nil || removed != 1 {
		t.Fatalf("removed %d, %v", removed, err)
	}
	if removed, err = svc.RemoveRejected(context.Background(), 500); err != nil || removed != 0 {
		t.Fatalf("a third run removed %d, %v", removed, err)
	}
	var left []string
	rows, err := w.pool.Query(context.Background(), `SELECT id FROM "WardrobeUpload" ORDER BY id`)
	if err != nil {
		t.Fatal(err)
	}
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			t.Fatal(err)
		}
		left = append(left, id)
	}
	if err := rows.Err(); err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(left, []string{"upload3", "upload4", "upload5"}) {
		t.Errorf("uploads left %v", left)
	}
	want := slices.Concat(files[2], files[3], files[4])
	slices.Sort(want)
	if got := w.stored(); !slices.Equal(got, want) {
		t.Errorf("files left %v, want %v", got, want)
	}
}
