package imaging

import (
	"bytes"
	"context"
	"errors"
	"image"
	"image/color"
	"image/draw"
	"image/jpeg"
	"math"
	"slices"
	"strings"
	"sync/atomic"
	"testing"

	"github.com/gen2brain/webp"
	xdraw "golang.org/x/image/draw"
	xwebp "golang.org/x/image/webp"
)

// Halving averages each 2×2 block, rounded half up; values worked out by
// hand.
func TestHalvingAveragesEachBlock(t *testing.T) {
	t.Run("grey; an odd last column is left out", func(t *testing.T) {
		src := image.NewGray(image.Rect(0, 0, 5, 2))
		copy(src.Pix, []uint8{
			0, 4, 8, 12, 200,
			2, 6, 10, 14, 200,
		})
		got := halve(src).(*image.Gray)
		if got.Rect != image.Rect(0, 0, 2, 1) || !slices.Equal(got.Pix[:2], []uint8{3, 11}) {
			t.Errorf("got %v %v, want 2×1 [3 11]", got.Rect, got.Pix)
		}
	})

	t.Run("colours are weighted by how opaque each pixel is", func(t *testing.T) {
		src := image.NewNRGBA(image.Rect(0, 0, 2, 2))
		src.SetNRGBA(0, 0, color.NRGBA{255, 0, 0, 255})
		for _, p := range []image.Point{{1, 0}, {0, 1}, {1, 1}} {
			src.SetNRGBA(p.X, p.Y, color.NRGBA{0, 0, 255, 0}) // transparent blue
		}
		got := halve(src).(*image.NRGBA).NRGBAAt(0, 0)
		if want := (color.NRGBA{255, 0, 0, 64}); got != want {
			t.Errorf("got %v, want %v: an invisible colour bled in", got, want)
		}
		transparent := image.NewNRGBA(image.Rect(0, 0, 2, 2))
		if got := halve(transparent).(*image.NRGBA).NRGBAAt(0, 0); got != (color.NRGBA{}) {
			t.Errorf("a transparent block: %v", got)
		}
	})

	t.Run("YCbCr 4:2:0: every plane, chroma clamped at an odd edge", func(t *testing.T) {
		src := image.NewYCbCr(image.Rect(0, 0, 6, 2), image.YCbCrSubsampleRatio420)
		copy(src.Y, []uint8{
			10, 20, 30, 40, 50, 60,
			30, 40, 50, 60, 70, 80,
		})
		copy(src.Cb, []uint8{100, 110, 200}) // 3×1 chroma
		copy(src.Cr, []uint8{50, 60, 7})
		got := halve(src).(*image.YCbCr)
		if got.Rect != image.Rect(0, 0, 3, 1) || got.SubsampleRatio != image.YCbCrSubsampleRatio420 {
			t.Fatalf("got %v %v", got.Rect, got.SubsampleRatio)
		}
		// Y: (10+20+30+40+2)/4 = 25, (30+40+50+60+2)/4 = 45, (50+60+70+80+2)/4 = 65.
		// Chroma 2×1 of the 3×1: (100+110)/2 = 105 and 200 alone; 55 and 7.
		if !slices.Equal(got.Y[:3], []uint8{25, 45, 65}) || !slices.Equal(got.Cb[:2], []uint8{105, 200}) || !slices.Equal(got.Cr[:2], []uint8{55, 7}) {
			t.Errorf("Y %v Cb %v Cr %v", got.Y[:3], got.Cb[:2], got.Cr[:2])
		}
	})

	t.Run("YCbCr 4:2:0: the chroma of a left-out column is left out too", func(t *testing.T) {
		// 7 wide: the luma keeps columns 0–5 (3 pixels); the chroma has 4
		// columns, the last one (pixel 6's) belongs to the dropped column.
		src := image.NewYCbCr(image.Rect(0, 0, 7, 2), image.YCbCrSubsampleRatio420)
		copy(src.Cb, []uint8{10, 20, 30, 40})
		copy(src.Cr, []uint8{1, 2, 3, 250})
		got := halve(src).(*image.YCbCr)
		// Output chroma 0 covers source chroma 0–1: (10+20+10+20+2)/4 = 15,
		// (1+2+1+2+2)/4 = 2; output chroma 1 covers source chroma 2 only.
		if got.Rect != image.Rect(0, 0, 3, 1) || !slices.Equal(got.Cb[:2], []uint8{15, 30}) || !slices.Equal(got.Cr[:2], []uint8{2, 3}) {
			t.Errorf("got %v Cb %v Cr %v, want Cb [15 30] Cr [2 3]", got.Rect, got.Cb[:2], got.Cr[:2])
		}
	})

	t.Run("RGBA (an opaque PNG), not at the origin", func(t *testing.T) {
		parent := image.NewRGBA(image.Rect(0, 0, 5, 3))
		for i := range parent.Pix {
			parent.Pix[i] = 255 // outside the picture: must not count
		}
		for _, p := range []struct {
			x, y int
			c    color.RGBA
		}{
			{0, 0, color.RGBA{10, 20, 30, 40}}, {1, 0, color.RGBA{50, 60, 70, 80}},
			{2, 0, color.RGBA{1, 2, 3, 4}}, {3, 0, color.RGBA{5, 6, 7, 8}},
			{0, 1, color.RGBA{12, 22, 32, 42}}, {1, 1, color.RGBA{52, 62, 72, 82}},
			{2, 1, color.RGBA{9, 9, 9, 9}}, {3, 1, color.RGBA{200, 200, 200, 255}},
		} {
			parent.SetRGBA(p.x+1, p.y+1, p.c)
		}
		got := halve(parent.SubImage(image.Rect(1, 1, 5, 3))).(*image.RGBA)
		// (10+50+12+52+2)/4 = 31, (20+60+22+62+2)/4 = 41, (30+70+32+72+2)/4 = 51,
		// (40+80+42+82+2)/4 = 61; (1+5+9+200+2)/4 = 54, (2+6+9+200+2)/4 = 54,
		// (3+7+9+200+2)/4 = 55, (4+8+9+255+2)/4 = 69.
		want := []uint8{31, 41, 51, 61, 54, 54, 55, 69}
		if got.Rect != image.Rect(0, 0, 2, 1) || !slices.Equal(got.Pix[:8], want) {
			t.Errorf("got %v %v, want 2×1 %v", got.Rect, got.Pix, want)
		}
	})

	t.Run("a picture not at the origin", func(t *testing.T) {
		big := image.NewGray(image.Rect(0, 0, 4, 4))
		copy(big.Pix, []uint8{
			9, 9, 9, 9,
			9, 4, 8, 9,
			9, 4, 8, 9,
			9, 9, 9, 9,
		})
		got := halve(big.SubImage(image.Rect(1, 1, 3, 3))).(*image.Gray)
		if got.Rect != image.Rect(0, 0, 1, 1) || got.Pix[0] != 6 {
			t.Errorf("got %v %v, want 1×1 [6]", got.Rect, got.Pix)
		}
	})

	t.Run("a pixel type it does not halve", func(t *testing.T) {
		if halve(image.NewRGBA64(image.Rect(0, 0, 4, 4))) != nil {
			t.Error("a 16-bit picture was halved; it goes to the scaler as it is")
		}
	})
}

// inParallel runs every step and returns the first failure; a step's panic
// is raised again in the caller, with its own value, after every step ran.
func TestInParallel(t *testing.T) {
	var ran atomic.Int32
	failure := errors.New("step failed")
	if err := inParallel(
		func() error { ran.Add(1); return nil },
		func() error { ran.Add(1); return failure },
	); !errors.Is(err, failure) || ran.Load() != 2 {
		t.Errorf("err %v after %d of 2 steps", err, ran.Load())
	}
	if err := inParallel(func() error { return nil }, func() error { return nil }); err != nil {
		t.Errorf("no failure: %v", err)
	}

	ran.Store(0)
	finished := make(chan struct{})
	func() {
		defer func() {
			r, _ := recover().(*StepPanic)
			if r == nil || r.Value != "encoder fell over" || !strings.Contains(string(r.Stack), "TestInParallel.func") {
				t.Errorf("recovered %#v in the caller; the step's own stack must come with it", r)
			}
		}()
		_ = inParallel(
			func() error { ran.Add(1); panic("encoder fell over") },
			func() error { <-finished; ran.Add(1); return failure },
			func() error { close(finished); ran.Add(1); return nil },
		)
		t.Error("a panic became an answer")
	}()
	if ran.Load() != 3 {
		t.Errorf("the panic was raised before every step was done: %d of 3", ran.Load())
	}

	// Steps within steps: the panic keeps the stack where it happened, not
	// the stack of the step that re-raised it.
	func() {
		defer func() {
			r, _ := recover().(*StepPanic)
			if r == nil || r.Value != "deep" || !strings.Contains(string(r.Stack), "deepStep") {
				t.Errorf("recovered %#v; want the innermost step's value and stack", r)
			}
		}()
		_ = inParallel(func() error { return inParallel(deepStep) })
		t.Error("a panic became an answer")
	}()
}

func deepStep() error { panic("deep") }

// photoLike is a deterministic picture with what photos have: smooth
// shading, hard edges and fine texture.
func photoLike(w, h int) *image.NRGBA {
	img := image.NewNRGBA(image.Rect(0, 0, w, h))
	seed := uint32(7)
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			seed = seed*1664525 + 1013904223
			grain := int(seed>>27) - 16
			v := 40 + 150*x/w + grain
			if (x/97+y/71)%2 == 0 {
				v += 40
			}
			c := func(d int) uint8 { return uint8(max(0, min(255, v+d))) }
			img.SetNRGBA(x, y, color.NRGBA{c(20), c(0), c(-30), uint8(255 * y / h)})
		}
	}
	return img
}

// psnrOf compares two pictures of one size as they are seen (premultiplied).
func psnrOf(t *testing.T, a, b image.Image) float64 {
	t.Helper()
	if a.Bounds().Size() != b.Bounds().Size() {
		t.Fatalf("sizes %v and %v", a.Bounds(), b.Bounds())
	}
	var se float64
	n := 0
	ab, bb := a.Bounds(), b.Bounds()
	for y := 0; y < ab.Dy(); y++ {
		for x := 0; x < ab.Dx(); x++ {
			r1, g1, b1, a1 := a.At(ab.Min.X+x, ab.Min.Y+y).RGBA()
			r2, g2, b2, a2 := b.At(bb.Min.X+x, bb.Min.Y+y).RGBA()
			for _, d := range [4]float64{
				float64(r1>>8) - float64(r2>>8), float64(g1>>8) - float64(g2>>8),
				float64(b1>>8) - float64(b2>>8), float64(a1>>8) - float64(a2>>8),
			} {
				se += d * d
			}
			n += 4
		}
	}
	if se == 0 {
		return 99
	}
	return 10 * math.Log10(255*255/(se/float64(n)))
}

// Halving first changes how long scaling takes, not what it gives: the
// result stays within what the eye can tell (PSNR 34 dB and more) of
// Catmull-Rom over the whole picture, for every pixel type it halves, at
// odd sizes, and down to the thumbnail and the blur canvas.
func TestScalingKeepsThePicture(t *testing.T) {
	for _, c := range []struct {
		w, h  int
		sides []int
	}{
		// Odd sizes: halving stops early and Catmull-Rom does the rest.
		{2017, 1513, []int{1600, 999, 400, 320, 37}},
		// A 4:3 photo whose thumbnail (and half) is reached by halving alone.
		{1600, 1200, []int{800, 400}},
		// An 8-megapixel phone photo: halved once on the way to the display
		// and the vision picture, more often to the thumbnail and canvas.
		{3264, 2448, []int{1600, 1024, 400, 320}},
	} {
		for _, k := range pixelKinds(photoLike(c.w, c.h)) {
			for _, side := range c.sides {
				w, h := fitSize(c.w, c.h, side)
				direct := image.NewNRGBA(image.Rect(0, 0, w, h))
				xdraw.CatmullRom.Scale(direct, direct.Rect, k.src, k.src.Bounds(), xdraw.Src, nil)
				got := scaleTo(k.src, w, h)
				if got.Bounds() != direct.Rect {
					t.Errorf("%s %d×%d to %d: %v, want %v", k.name, c.w, c.h, side, got.Bounds(), direct.Rect)
					continue
				}
				if p := psnrOf(t, direct, got); p < 34 {
					t.Errorf("%s %d×%d to %d: PSNR %.1f dB against the direct scaling", k.name, c.w, c.h, side, p)
				}
			}
		}
	}
}

// pixelKinds is the picture in each pixel type halving handles.
func pixelKinds(base *image.NRGBA) []struct {
	name string
	src  image.Image
} {
	opaque := image.NewNRGBA(base.Rect)
	copy(opaque.Pix, base.Pix)
	for i := 3; i < len(opaque.Pix); i += 4 {
		opaque.Pix[i] = 255
	}
	gray := image.NewGray(base.Rect)
	draw.Draw(gray, gray.Rect, opaque, image.Point{}, draw.Src)
	rgba := image.NewRGBA(base.Rect)
	draw.Draw(rgba, rgba.Rect, opaque, image.Point{}, draw.Src)
	ycc := image.NewYCbCr(base.Rect, image.YCbCrSubsampleRatio420)
	for y := 0; y < base.Rect.Dy(); y++ {
		for x := 0; x < base.Rect.Dx(); x++ {
			c := opaque.NRGBAAt(x, y)
			yy, cb, cr := color.RGBToYCbCr(c.R, c.G, c.B)
			ycc.Y[ycc.YOffset(x, y)] = yy
			ycc.Cb[ycc.COffset(x, y)], ycc.Cr[ycc.COffset(x, y)] = cb, cr
		}
	}
	return []struct {
		name string
		src  image.Image
	}{{"YCbCr 4:2:0 (a JPEG)", ycc}, {"NRGBA with transparency", base}, {"RGBA (an opaque PNG)", rgba}, {"grey", gray}}
}

// The display and thumbnail variants keep the picture: decoded, each is as
// close to the picture scaled straight to its size as libwebp's default
// effort gets (within half a decibel), and no larger than at that effort by
// more than a tenth.
func TestTheWebPVariantsKeepThePicture(t *testing.T) {
	src := photoLike(2400, 1800)
	for i := 3; i < len(src.Pix); i += 4 {
		src.Pix[i] = 255 // a photo: opaque
	}
	var in bytes.Buffer
	if err := jpeg.Encode(&in, src, &jpeg.Options{Quality: 95}); err != nil {
		t.Fatal(err)
	}
	v, err := NewProcessor(1).Process(context.Background(), in.Bytes())
	if err != nil {
		t.Fatal(err)
	}
	decoded, err := jpeg.Decode(bytes.NewReader(in.Bytes()))
	if err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct {
		name    string
		bytes   []byte
		side    int
		quality int
	}{{"display", v.Display, DisplayMaxSide, displayWebPQuality}, {"thumbnail", v.Thumbnail, ThumbMaxSide, thumbWebPQuality}} {
		got, err := xwebp.Decode(bytes.NewReader(c.bytes))
		if err != nil {
			t.Fatalf("%s: %v", c.name, err)
		}
		w, h := fitSize(2400, 1800, c.side)
		want := image.NewNRGBA(image.Rect(0, 0, w, h))
		xdraw.CatmullRom.Scale(want, want.Rect, decoded, decoded.Bounds(), xdraw.Src, nil)
		p := psnrOf(t, want, got)
		var def bytes.Buffer
		if err := webp.Encode(&def, want, webp.Options{Quality: c.quality, Method: webp.DefaultMethod}); err != nil {
			t.Fatal(err)
		}
		atDefault, err := xwebp.Decode(bytes.NewReader(def.Bytes()))
		if err != nil {
			t.Fatal(err)
		}
		pDef := psnrOf(t, want, atDefault)
		t.Logf("%s: PSNR %.2f dB (default effort %.2f), %d bytes (default effort %d)", c.name, p, pDef, len(c.bytes), def.Len())
		if p < pDef-0.5 {
			t.Errorf("%s: PSNR %.2f dB, %.2f at the default effort", c.name, p, pDef)
		}
		if len(c.bytes) > def.Len()*11/10 {
			t.Errorf("%s: %d bytes, %d at the default effort", c.name, len(c.bytes), def.Len())
		}
	}
}
