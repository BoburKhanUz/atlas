package wardrobe

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"fmt"

	"github.com/jackc/pgx/v5/pgtype"

	"lookly/internal/imaging"
	"lookly/internal/platform"
	"lookly/internal/storage"
	"lookly/internal/store"
)

// Picture is an item's picture as storage and the database hold it: the
// three files every stored item has, under fresh keys of the user's (the
// names the sweep recognises), and the image row that points at them. The
// upload and the demo seed both store pictures through it.
type Picture struct {
	Master, Display, Thumbnail string
	variants                   imaging.Variants
	row                        store.InsertWardrobeImageParams
}

// NewPicture names the files of a processed picture for the user; original
// is the file as it came (its size and digest go in the row).
func NewPicture(userID string, original []byte, variants imaging.Variants) (Picture, error) {
	base, err := storage.NewBase(userID)
	if err != nil {
		return Picture{}, err
	}
	p := Picture{Master: base + "." + variants.Ext, Display: base + "_display.webp", Thumbnail: base + "_thumb.webp", variants: variants}
	digest := sha256.Sum256(original)
	p.row = store.InsertWardrobeImageParams{
		StorageKey: p.Master, DisplayKey: &p.Display, ThumbnailKey: &p.Thumbnail,
		Width: ptr(int32(variants.Width)), Height: ptr(int32(variants.Height)), MimeType: &variants.MIMEType,
		Bytes: ptr(int32(len(original))), Sha256: ptr(hex.EncodeToString(digest[:])),
	}
	return p, nil
}

// Put stores the three files. A failure may leave some of them: Remove
// deletes whatever is there.
func (p Picture) Put(ctx context.Context, images storage.Store) error {
	for _, object := range []struct {
		key  string
		data []byte
	}{{p.Master, p.variants.Master}, {p.Display, p.variants.Display}, {p.Thumbnail, p.variants.Thumbnail}} {
		if err := images.Put(ctx, object.key, object.data); err != nil {
			return fmt.Errorf("wardrobe: store the picture: %w", err)
		}
	}
	return nil
}

// Remove deletes the picture's files (those that exist).
func (p Picture) Remove(ctx context.Context, images storage.Store) error {
	return images.Delete(ctx, p.Master, p.Display, p.Thumbnail)
}

// Row is the image row of the item itemID, under a new id.
func (p Picture) Row(itemID string) store.InsertWardrobeImageParams {
	row := p.row
	row.ID, row.ItemID = platform.NewID(), itemID
	return row
}

// UploadRow is the row of the accepted upload id of the user's that holds
// the picture: with what the development mock reads (the picture's
// sample, the file's name) and the day of the unit it holds (none: the
// mock analyses it).
func (p Picture) UploadRow(id, userID, hintName string, chargedDay pgtype.Date) store.InsertWardrobeUploadParams {
	return store.InsertWardrobeUploadParams{
		ID: id, UserID: userID, StorageKey: p.Master, DisplayKey: p.Display, ThumbnailKey: p.Thumbnail,
		Width: *p.row.Width, Height: *p.row.Height, MimeType: *p.row.MimeType, Bytes: *p.row.Bytes, Sha256: *p.row.Sha256,
		Sample: p.variants.Sample, HintName: hintName, ChargedDay: chargedDay,
	}
}
