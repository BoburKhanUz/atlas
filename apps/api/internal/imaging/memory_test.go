package imaging_test

import (
	"context"
	"encoding/binary"
	"errors"
	"hash/crc32"
	"image"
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
		"progressive CMYK":                           {jpegHeader(8000, 5000, 0xc2, 0, 0x11, 0x11, 0x11, 0x11), false},
		"8-bit PNG":                                  {pngHeader(8000, 5000, 8, 6, 0), true},
		"8-bit PNG, sideways":                        {sideways, false},
		"the app's cut-out":                          {pngHeader(2048, 2048, 8, 6, 0), true},
		"16-bit PNG":                                 {pngHeader(8000, 5000, 16, 6, 0), false},
		"16-bit PNG, interlaced":                     {pngHeader(8000, 5000, 16, 6, 1), false},
		"16-bit PNG of a phone photo's size":         {pngHeader(4032, 3024, 16, 6, 0), true},
		"16-bit interlaced PNG of that size":         {pngHeader(4032, 3024, 16, 6, 1), true},
		"a file that shows the header check one frame and the decoder another": {disguised, false},
	} {
		err := imaging.Inspect(c.data)
		if c.ok && err != nil || !c.ok && !errors.Is(err, imaging.ErrDimensions) {
			t.Errorf("%s: %v, want accepted %v", name, err, c.ok)
		}
	}
}

// Pictures wait for one another's memory, not only for a slot: two that fit
// one at a time are not decoded together, two small ones are. One that
// waits stops with its context.
func TestPicturesInWorkShareTheMemory(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		data     []byte
		together bool
	}{
		"40-megapixel photos held upright": {jpegHeader(8000, 5000, 0xc0, 6, 0x22, 0x11, 0x11), false},
		"the app's photos":                 {jpegHeader(4096, 3072, 0xc0, 0, 0x22, 0x11, 0x11), true},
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
		close(finish)
		wg.Wait()
		process() // the room came back
	}
}
