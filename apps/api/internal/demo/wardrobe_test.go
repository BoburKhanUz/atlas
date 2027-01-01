package demo_test

import (
	"os"
	"path/filepath"
	"testing"

	"lookly/internal/demo"
	"lookly/internal/imaging"
)

// The wardrobe kept in the repository for the store reviewers' accounts
// (deploy/demo/wardrobe) is one demo-seed takes, and an outfit can be made
// from it: a top, trousers and shoes.
func TestTheReadyWardrobeIsValid(t *testing.T) {
	t.Parallel()
	dir := filepath.Join(filepath.Dir(exampleFile), "wardrobe")
	raw, err := os.ReadFile(filepath.Join(dir, "manifest.json"))
	if err != nil {
		t.Fatal(err)
	}
	manifest, err := demo.ParseManifest(raw)
	if err != nil {
		t.Fatal(err)
	}
	photos, err := demo.OpenPhotos(dir)
	if err != nil {
		t.Fatal(err)
	}
	defer photos.Close()
	if err := demo.Check(t.Context(), imaging.NewProcessor(1), photos, manifest); err != nil {
		t.Fatal(err)
	}
	if got, want := manifest.Summary(), "10 items (outerwear 2, shirt 2, pants 2, shoes 2, bag 2)"; got != want {
		t.Errorf("the wardrobe is %q, want %q", got, want)
	}
}
