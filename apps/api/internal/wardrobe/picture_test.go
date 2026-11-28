package wardrobe_test

import (
	"context"
	"testing"

	"lookly/internal/imaging"
	"lookly/internal/storage"
	"lookly/internal/wardrobe"
)

// memStore keeps objects in memory (Put and Delete; the other methods are
// not used here).
type memStore struct {
	storage.Store
	objects map[string][]byte
}

func (m *memStore) Put(_ context.Context, key string, data []byte) error {
	m.objects[key] = data
	return nil
}
func (m *memStore) Delete(_ context.Context, keys ...string) error {
	for _, k := range keys {
		delete(m.objects, k)
	}
	return nil
}

// Every stored picture's three files have names the storage sweep knows
// (storage.ValidKey): a name it did not know would never be removed.
func TestAPicturesFilesAreNamedAsTheSweepKnows(t *testing.T) {
	t.Parallel()
	variants := imaging.Variants{Ext: "jpg", Master: []byte("m"), Display: []byte("d"), Thumbnail: []byte("t"), MIMEType: "image/jpeg", Width: 300, Height: 400}
	p, err := wardrobe.NewPicture("cuser1234567890abcdefghi", []byte("original"), variants)
	if err != nil {
		t.Fatal(err)
	}
	for _, key := range []string{p.Master, p.Display, p.Thumbnail} {
		if !storage.ValidKey(key) {
			t.Errorf("%q is not a name the sweep knows", key)
		}
	}
	other, _ := wardrobe.NewPicture("cuser1234567890abcdefghi", []byte("original"), variants)
	if other.Master == p.Master {
		t.Error("two pictures got the same names")
	}

	m := &memStore{objects: map[string][]byte{}}
	if err := p.Put(context.Background(), m); err != nil || len(m.objects) != 3 || string(m.objects[p.Display]) != "d" {
		t.Fatalf("put: %v, %v", err, m.objects)
	}
	row := p.Row("item-1")
	if row.ItemID != "item-1" || row.ID == "" || row.StorageKey != p.Master || *row.DisplayKey != p.Display || *row.ThumbnailKey != p.Thumbnail ||
		*row.Bytes != int32(len("original")) || *row.Width != 300 || *row.MimeType != "image/jpeg" || len(*row.Sha256) != 64 {
		t.Errorf("row: %+v", row)
	}
	if p.Row("item-1").ID == row.ID {
		t.Error("two rows got the same id")
	}
	if err := p.Remove(context.Background(), m); err != nil || len(m.objects) != 0 {
		t.Errorf("remove: %v, %v", err, m.objects)
	}
}
