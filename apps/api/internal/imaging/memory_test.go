package imaging_test

import (
	"bytes"
	"context"
	"encoding/binary"
	"errors"
	"hash/crc32"
	"image"
	"image/color"
	"image/png"
	"math/rand/v2"
	"sync"
	"testing"
	"time"

	"lookly/internal/imaging"
)

// pngHeader is a PNG that ends after its header: what the size judgement
// reads.
func pngHeader(w, h uint32, depth, colour, interlace byte) []byte {
	b := binary.BigEndian.AppendUint32([]byte("\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR"), w)
	b = append(binary.BigEndian.AppendUint32(b, h), depth, colour, 0, 0, interlace)
	return binary.BigEndian.AppendUint32(b, crc32.ChecksumIEEE(b[12:]))
}

// jpegHeader is a JPEG that ends after its frame header: marker 0xc0 is
// baseline, 0xc2 progressive; sampling is each part's factors (0x22: 2×2).
func jpegHeader(w, h uint16, marker byte, orientation byte, sampling ...byte) []byte {
	b := []byte{0xff, 0xd8}
	if orientation != 0 {
		b = append(b, "\xff\xe1\x00\x22Exif\x00\x00MM\x00\x2a\x00\x00\x00\x08\x00\x01\x01\x12\x00\x03\x00\x00\x00\x01\x00"...)
		b = append(b, orientation, 0, 0, 0, 0, 0, 0)
	}
	b = append(b, 0xff, marker, 0, byte(8+3*len(sampling)), 8)
	b = binary.BigEndian.AppendUint16(b, h)
	b = append(binary.BigEndian.AppendUint16(b, w), byte(len(sampling)))
	for i, s := range sampling {
		b = append(b, byte(i+1), s, 0)
	}
	return append(b, 0xff, 0xda, 0, 2)
}

// vp8lFile is a lossless WebP that ends after its header, in the plain
// layout or behind a VP8X header that does not mention transparency.
func vp8lFile(w, h uint32, extended bool) []byte {
	b := []byte("RIFF\x00\x00\x00\x00WEBP")
	if extended {
		b = append(b, "VP8X\x0a\x00\x00\x00\x00\x00\x00\x00"...)
		b = append(b, byte(w-1), byte((w-1)>>8), 0, byte(h-1), byte((h-1)>>8), 0)
	}
	b = append(b, "VP8L\x05\x00\x00\x00\x2f"...)
	b = append(binary.LittleEndian.AppendUint32(b, w-1|(h-1)<<14), 0)
	binary.LittleEndian.PutUint32(b[4:], uint32(len(b)-8))
	return b
}

// overlong claims a longer image chunk than the file holds, which the
// decoder reads all the same.
func overlong(webp []byte) []byte {
	webp = bytes.Replace(webp, []byte("VP8L\x05"), []byte("VP8L\x7f"), 1)
	webp[4] += 0x7f
	return webp
}

// vp8File is a lossy WebP that ends after its frame header.
func vp8File(w, h uint16) []byte {
	b := []byte("RIFF\x16\x00\x00\x00WEBPVP8 \x0a\x00\x00\x00\x10\x00\x00\x9d\x01\x2a")
	return binary.LittleEndian.AppendUint16(binary.LittleEndian.AppendUint16(b, w), h)
}

// adobe is an APP14 segment that says how the colours are stored: 0 is RGB.
func adobe(transform byte) []byte {
	return append([]byte("\xff\xee\x00\x0eAdobe\x00\x64\x00\x00\x00\x00"), transform)
}

// after puts segments behind a JPEG's first two bytes.
func after(jpeg []byte, segments ...[]byte) []byte {
	return append(append([]byte{0xff, 0xd8}, bytes.Join(segments, nil)...), jpeg[2:]...)
}

// A picture that would take more memory than the server has is refused by
// its header, however small its file; what phones and the app send is not.
// The memory each takes at 8000×5000, measured (ADR 0009, 2026-12-27): 203 MB
// for a baseline photo, 583 MB for a 16-bit PNG, 599 MB for a progressive
// JPEG of full colour, 1093 MB for a progressive CMYK one.
func TestAPictureThatNeedsTooMuchMemoryIsRefused(t *testing.T) {
	t.Parallel()
	// "\xff\x00" is skipped as two bytes by the decoder. Read as a segment it
	// jumps over the real frame to a cheaper one.
	costly := jpegHeader(8000, 5000, 0xc2, 0, 0x11, 0x11, 0x11)
	costly = costly[2:] // to its scan, where the decoder stops looking for frames
	disguised := append([]byte{0xff, 0xd8, 0xff, 0x00}, costly...)
	disguised = append(disguised, make([]byte, 0xffc2-len(costly))...)
	disguised = append(disguised, jpegHeader(8000, 5000, 0xc0, 0, 0x22, 0x11, 0x11)[2:]...)
	// Turning keeps the picture as decoded, in RGBA and turned.
	exif := "eXIfMM\x00\x2a\x00\x00\x00\x08\x00\x01\x01\x12\x00\x03\x00\x00\x00\x01\x00\x06\x00\x00\x00\x00\x00\x00"
	sideways := append(pngHeader(8000, 5000, 8, 2, 0), 0, 0, 0, byte(len(exif)-4))
	sideways = binary.BigEndian.AppendUint32(append(sideways, exif...), crc32.ChecksumIEEE([]byte(exif)))
	for name, c := range map[string]struct {
		data []byte
		ok   bool
	}{
		"a photo of 40 megapixels":                   {jpegHeader(8000, 5000, 0xc0, 0, 0x22, 0x11, 0x11), true},
		"the same, held upright":                     {jpegHeader(8000, 5000, 0xc0, 6, 0x22, 0x11, 0x11), true},
		"a progressive photo of 40 megapixels":       {jpegHeader(8000, 5000, 0xc2, 0, 0x22, 0x11, 0x11), true},
		"a grey one":                                 {jpegHeader(8000, 5000, 0xc0, 0, 0x11), true},
		"the app's largest, progressive full colour": {jpegHeader(4096, 4096, 0xc2, 6, 0x11, 0x11, 0x11), true},
		"progressive full colour":                    {jpegHeader(8000, 5000, 0xc2, 0, 0x11, 0x11, 0x11), false},
		"full colour":                                {jpegHeader(8000, 5000, 0xc0, 0, 0x11, 0x11, 0x11), true},
		"full colour, nearly square":                 {jpegHeader(6400, 6250, 0xc0, 0, 0x11, 0x11, 0x11), false},
		"8-bit PNG, nearly square":                   {pngHeader(6400, 6250, 8, 6, 0), true},
		"a camera's 4:2:2 photo":                     {jpegHeader(7296, 5472, 0xc0, 0, 0x21, 0x11, 0x11), true},
		"full colour of 35 megapixels":               {jpegHeader(8000, 4400, 0xc0, 0, 0x11, 0x11, 0x11), true},
		"the same, progressive":                      {jpegHeader(8000, 4400, 0xc2, 0, 0x11, 0x11, 0x11), false},
		"progressive CMYK":                           {jpegHeader(8000, 5000, 0xc2, 0, 0x11, 0x11, 0x11, 0x11), false},
		"8-bit PNG":                                  {pngHeader(8000, 5000, 8, 6, 0), true},
		"a square 8-bit PNG":                         {pngHeader(2950, 2950, 8, 6, 0), true},
		"8-bit PNG, sideways":                        {sideways, false},
		"the app's cut-out":                          {pngHeader(2048, 2048, 8, 6, 0), true},
		"16-bit PNG":                                 {pngHeader(8000, 5000, 16, 6, 0), false},
		"16-bit PNG, interlaced":                     {pngHeader(8000, 5000, 16, 6, 1), false},
		"16-bit PNG of a phone photo's size":         {pngHeader(4032, 3024, 16, 6, 0), true},
		"16-bit interlaced PNG of that size":         {pngHeader(4032, 3024, 16, 6, 1), true},
		"a file that shows the header check one frame and the decoder another": {disguised, false},
		"8-bit PNG, interlaced":                                {pngHeader(8000, 5000, 8, 6, 1), true},
		"RGB JPEG, sideways":                                   {after(jpegHeader(8000, 5000, 0xc0, 6, 0x22, 0x11, 0x11), adobe(0)), false},
		"the same said to be YCbCr after all":                  {after(jpegHeader(8000, 5000, 0xc0, 6, 0x22, 0x11, 0x11), adobe(0), adobe(1)), true},
		"RGB behind a JFIF marker that a later one takes back": {after(jpegHeader(8000, 5000, 0xc0, 6, 0x22, 0x11, 0x11), []byte("\xff\xe0\x00\x07JFIF\x00"), []byte("\xff\xe0\x00\x07XXXXX"), adobe(0)), false},
		"lossy WebP":                            {vp8File(8000, 5000), true},
		"lossless WebP of a phone photo's size": {vp8lFile(4032, 3024, false), true},
		"lossless WebP":                         {vp8lFile(8000, 5000, false), true},
		"lossless WebP said to be lossy":        {vp8lFile(8000, 5000, true), true},
	} {
		err := imaging.Inspect(c.data)
		if c.ok && err != nil || !c.ok && !errors.Is(err, imaging.ErrDimensions) {
			t.Errorf("%s: %v, want accepted %v", name, err, c.ok)
		}
	}
}

// The pixels may not take more than the header they were judged by said: a
// JPEG can turn itself into RGBA in a segment after its frame.
func TestPixelsLargerThanTheHeaderSaidAreRefused(t *testing.T) {
	t.Parallel()
	photo := jpegHeader(400, 300, 0xc0, 0, 0x22, 0x11, 0x11)
	box := image.Rect(0, 0, 400, 300)
	camera := imaging.NewProcessorWithDecoders(1, nil, func([]byte) (image.Image, error) {
		return image.NewYCbCr(box, image.YCbCrSubsampleRatio422), nil
	})
	if _, err := camera.Process(context.Background(), jpegHeader(400, 300, 0xc0, 0, 0x21, 0x11, 0x11)); err != nil {
		t.Errorf("4:2:2 as said: %v", err)
	}
	for name, c := range map[string]struct {
		pixels image.Image
		ok     bool
	}{
		"as said":           {image.NewYCbCr(box, image.YCbCrSubsampleRatio420), true},
		"RGBA":              {image.NewRGBA(box), false},
		"4:2:2":             {image.NewYCbCr(box, image.YCbCrSubsampleRatio422), false},
		"full colour":       {image.NewYCbCr(box, image.YCbCrSubsampleRatio444), false},
		"one byte would do": {image.NewGray(box), true},
	} {
		p := imaging.NewProcessorWithDecoders(1, nil, func([]byte) (image.Image, error) { return c.pixels, nil })
		_, err := p.Process(context.Background(), photo)
		if c.ok && err != nil || !c.ok && !errors.Is(err, imaging.ErrInvalid) {
			t.Errorf("%s: %v, want accepted %v", name, err, c.ok)
		}
	}
}

// A picture made to compress only as it was uploaded is refused when its
// master passes the cap, and no more than the cap is written.
func TestAMasterThatGrowsPastItsCapIsRefused(t *testing.T) {
	t.Parallel()
	noise := image.NewNRGBA64(image.Rect(0, 0, 2300, 2300)) // 42 MB of pixels, 37 of them noise
	if _, err := rand.NewChaCha8([32]byte{1}).Read(noise.Pix); err != nil {
		t.Fatal(err)
	}
	for i := 6; i < len(noise.Pix); i += 8 { // not opaque, not clear: every byte is stored
		noise.Pix[i] = 0x80
	}
	p := imaging.NewProcessorWithDecoders(1, nil, func([]byte) (image.Image, error) { return noise, nil })
	if _, err := p.Process(context.Background(), pngHeader(2300, 2300, 16, 6, 0)); !errors.Is(err, imaging.ErrMasterTooLarge) || !errors.Is(err, imaging.ErrDimensions) {
		t.Errorf("%v, want ErrMasterTooLarge, an ErrDimensions", err)
	}
}

// A lossy WebP with transparency decodes to a type that image/png writes
// with 16 bits a sample: the worker would refuse the master of a picture
// the upload accepted.
func TestAMasterOfALossyWebPWithTransparencyHasEightBits(t *testing.T) {
	t.Parallel()
	pixels := image.NewNYCbCrA(image.Rect(0, 0, 400, 300), image.YCbCrSubsampleRatio420)
	for i := range pixels.A {
		pixels.Y[i], pixels.A[i] = 200, uint8(i)
	}
	p := imaging.NewProcessorWithDecoders(1, nil, func([]byte) (image.Image, error) { return pixels, nil })
	v, err := p.Process(context.Background(), pngHeader(400, 300, 8, 6, 0))
	if err != nil {
		t.Fatal(err)
	}
	cfg, err := png.DecodeConfig(bytes.NewReader(v.Master))
	if err != nil || cfg.ColorModel != color.NRGBAModel {
		t.Errorf("the master's pixels are %v (%v), want NRGBA with 8 bits", cfg.ColorModel, err)
	}
}

// A large picture with transparency is encoded step by step: the variants
// after the master, when the picture itself is gone.
func TestALargePictureWithTransparencyIsProcessed(t *testing.T) {
	t.Parallel()
	pixels := image.NewNRGBA(image.Rect(0, 0, 3000, 3000))
	for i := 0; i < len(pixels.Pix); i += 4 {
		pixels.Pix[i], pixels.Pix[i+3] = 200, 100
	}
	p := imaging.NewProcessorWithDecoders(1, nil, func([]byte) (image.Image, error) { return pixels, nil })
	v, err := p.Process(context.Background(), pngHeader(3000, 3000, 8, 6, 0))
	if err != nil {
		t.Fatal(err)
	}
	for name, c := range map[string]struct {
		format string
		data   []byte
		side   int
	}{"master": {"png", v.Master, 3000}, "display": {"webp", v.Display, 1600}, "thumbnail": {"webp", v.Thumbnail, 400}} {
		img := decode(t, c.format, c.data)
		if _, _, _, a := img.At(c.side/2, c.side/2).RGBA(); img.Bounds().Dx() != c.side || a>>8 != 100 {
			t.Errorf("the %s is %v with alpha %d, want %d wide with 100", name, img.Bounds(), a>>8, c.side)
		}
	}
	if len(v.Sample) != imaging.SampleSide*imaging.SampleSide*3 || v.Sample[0] != 200 {
		t.Errorf("the sample: %d bytes", len(v.Sample))
	}
}

// Only so many uploads hold a picture's results at a time; one that waits
// for a place stops with its context.
func TestResultsAreHeldAFewAtATime(t *testing.T) {
	t.Parallel()
	p := imaging.NewProcessor(1)
	var leave func()
	for range imaging.ResultsAtOnce {
		var err error
		if leave, err = p.Keep(context.Background()); err != nil {
			t.Fatal(err)
		}
	}
	ctx, cancel := context.WithTimeout(context.Background(), 50*time.Millisecond)
	defer cancel()
	if _, err := p.Keep(ctx); !errors.Is(err, imaging.ErrBusy) || !errors.Is(err, context.DeadlineExceeded) {
		t.Errorf("one more: %v, want ErrBusy", err)
	}
	leave()
	if _, err := p.Keep(context.Background()); err != nil {
		t.Errorf("after one left: %v", err)
	}
}

// Pictures wait for one another's memory, not only for a slot: two that fit
// one at a time are not decoded together, two small ones are. One that
// waits stops with its context.
func TestPicturesInWorkShareTheMemory(t *testing.T) {
	t.Parallel()
	small := jpegHeader(4096, 3072, 0xc0, 0, 0x22, 0x11, 0x11)
	for name, c := range map[string]struct {
		data     []byte
		together bool
	}{
		"40-megapixel photos held upright": {jpegHeader(8000, 5000, 0xc0, 6, 0x22, 0x11, 0x11), false},
		"the app's photos":                 {small, true},
		"cut-outs":                         {pngHeader(2048, 2048, 8, 6, 0), false},
		"PNGs that declare a colour clear": {append(pngHeader(2048, 2048, 8, 2, 0), "\x00\x00\x00\x06tRNS"...), false},
		"lossless WebPs said to be lossy":  {vp8lFile(2048, 2048, true), false},
		"and of a length past the end":     {overlong(vp8lFile(2048, 2048, true)), false},
		"opaque PNGs":                      {pngHeader(2048, 2048, 8, 2, 0), true},
	} {
		decoding, finish := make(chan struct{}, 2), make(chan struct{})
		p := imaging.NewProcessorWithDecoders(2, nil, func([]byte) (image.Image, error) {
			decoding <- struct{}{}
			<-finish
			return nil, errors.New("read far enough")
		})
		var wg sync.WaitGroup
		process := func() {
			if _, err := p.Process(context.Background(), c.data); !errors.Is(err, imaging.ErrInvalid) {
				t.Errorf("%s: %v", name, err)
			}
		}
		wg.Go(process)
		<-decoding
		if c.together {
			wg.Go(process)
			select {
			case <-decoding:
			case <-time.After(10 * time.Second):
				t.Errorf("%s: the second waits for the first", name)
			}
		} else {
			for range 2 {
				ctx, cancel := context.WithTimeout(context.Background(), 100*time.Millisecond)
				stopped := make(chan error, 1)
				go func() {
					_, err := p.Process(ctx, c.data)
					stopped <- err
				}()
				select {
				case err := <-stopped:
					if !errors.Is(err, imaging.ErrBusy) || !errors.Is(err, context.DeadlineExceeded) {
						t.Errorf("%s: the second beside the first: %v, want ErrBusy", name, err)
					}
				case <-decoding:
					t.Errorf("%s: the second is decoded beside the first", name)
				}
				cancel()
			}
		}
		close(finish)
		wg.Wait()
		// Both slots and all the memory came back: two of the app's photos are
		// decoded at once.
		finish = make(chan struct{})
		ctx, cancel := context.WithTimeout(context.Background(), 11*time.Second)
		for range 2 {
			wg.Go(func() { _, _ = p.Process(ctx, small) })
		}
		for range 2 {
			select {
			case <-decoding:
			case <-time.After(10 * time.Second):
				t.Errorf("%s: after them all: no room for two small ones", name)
			}
		}
		close(finish)
		wg.Wait()
		cancel()
	}
}
