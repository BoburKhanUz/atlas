package imaging

import (
	"bytes"
	"context"
	"encoding/binary"
	"fmt"
	"image"
	"image/color"
	"runtime"
)

// PictureMemory is the most the pictures in work hold at once, in bytes, by
// memoryOf's estimate, and so the most one picture may need: one that needs
// more is refused by its header, however few bytes its file has. It fits the
// containers' limits (ADR 0022: 700 MB for the API, 900 MB for the worker)
// beside what else the process holds.
const PictureMemory = 450 << 20

const (
	// encodersMemory is what the encoders of opaque display and thumbnail
	// variants and the small copies take beside a picture, whatever its size
	// (measured).
	encodersMemory = 80 << 20
	// smallCopies is what the thumbnail and the small copies take beside a
	// display variant that is encoded alone.
	smallCopies = 40 << 20
	// transparentPixel is what the WebP encoder takes for a pixel of a
	// display variant with transparency, which it keeps losslessly: measured
	// 85 bytes for a garment cut out of its background, 135 for noise.
	transparentPixel = 135
	// losslessTables is what x/image's decoder takes for the code tables of
	// a lossless WebP made to have as many as it allows (measured).
	losslessTables = 80 << 20
	// MaxMasterBytes is the most a stored master may have. A picture made
	// to compress only as it was uploaded (an interlaced PNG of repeated
	// noise: 1.5 MB) would otherwise become a file of the pixels' own size.
	MaxMasterBytes = 32 << 20
	// scaledPixel is Catmull-Rom's intermediate row pixel: four float64.
	scaledPixel = 32
	// bigPicture is the estimate from which a step's memory is given back
	// before the next step asks for more.
	bigPicture = 100 << 20
)

// memoryOf estimates, from the header alone, the most memory it takes at
// once to decode a picture, turn it upright and scale it to side. Formats
// differ by a factor of ten for the same pixels: a baseline JPEG photo is 1.5 bytes a
// pixel decoded, a progressive one keeps 4 bytes a sample besides, a 16-bit
// PNG is 8 bytes a pixel.
func memoryOf(h header, data []byte, side int) int64 {
	pixels := float64(h.w) * float64(h.h)
	decoding, decoded, halves := h.pixels(data)
	decoding *= pixels
	if h.format == webpFormat && !h.lossy {
		decoding += losslessTables
	}
	turning := 0.0
	if h.orientation > 1 {
		turning = decoded + 8 // the picture in RGBA, and turned
		decoded, halves = 4, true
	}
	w, height := h.w, h.h
	dw, dh := fitSize(w, height, side)
	scaling := decoded * pixels
	if dw != w || dh != height {
		if halves {
			for w/2 >= dw && height/2 >= dh {
				w, height = w/2, height/2
			}
			decoded += decoded / 3 // the halves
		}
		scaling = decoded*pixels + scaledPixel*float64(dw)*float64(height)
	}
	return int64(max(decoding, turning*pixels, scaling+encodersMemory))
}

// memoryToStore is memoryOf for the whole of Process: its variants are
// encoded besides, as render does it. transparent: the picture may have
// transparency (the header's word, until its pixels are known). together:
// the master and the variants fit when they are encoded at once.
func memoryToStore(h header, data []byte, transparent bool) (memory int64, together bool) {
	pixels := float64(h.w) * float64(h.h)
	_, decoded, _ := h.pixels(data)
	if h.orientation > 1 {
		decoded = 4
	}
	// The master is at most the pixels' own size. While its buffer doubles
	// (cappedBuffer), the old half stands beside the new whole.
	size := decoded
	if masterFormat(h) == jpegFormat {
		size = 1.5
	}
	master := min(3*size*pixels, 1.5*MaxMasterBytes)
	encoding, together := decoded*pixels+master+encodersMemory, true
	if transparent {
		w, height := fitSize(h.w, h.h, DisplayMaxSide)
		display := (transparentPixel+4)*float64(w)*float64(height) + smallCopies
		if atOnce := decoded*pixels + master + display; atOnce <= PictureMemory {
			encoding = atOnce
		} else { // the picture itself is let go before the display variant
			encoding, together = max(encoding, min(size*pixels, MaxMasterBytes)+display), false
		}
	}
	return max(memoryOf(h, data, DisplayMaxSide), int64(encoding)), together
}

// mayBeTransparent tells whether the file may hold transparency. A PNG
// without an alpha channel can declare transparent colours in a chunk that
// image/png's header does not tell of.
func (h header) mayBeTransparent(data []byte) bool {
	switch h.format {
	case pngFormat:
		alpha := h.cfg.ColorModel == color.NRGBAModel || h.cfg.ColorModel == color.NRGBA64Model
		return alpha || bytes.Contains(data, []byte("tRNS"))
	case webpFormat:
		return !h.lossy
	}
	return false
}

// pixels tells how many bytes a pixel the picture takes while it is decoded
// and after, and whether scaleTo halves its type before it scales.
func (h header) pixels(data []byte) (decoding, decoded float64, halves bool) {
	switch h.format.Name {
	case "jpeg":
		decoding, decoded, halves = jpegBytes(data)
	case "png":
		decoded, halves = 4, true
		switch h.cfg.ColorModel {
		case color.NRGBA64Model, color.RGBA64Model, color.Gray16Model:
			decoded, halves = 8, false
		}
		if _, palette := h.cfg.ColorModel.(color.Palette); palette {
			decoded, halves = 1, false
		}
		// Interlaced, a pass of up to half the picture stands beside it: less
		// than encoding it takes.
		decoding = decoded
	default:
		decoding, decoded, halves = 4, 4, true
		switch {
		case h.lossy:
			decoding, decoded = 1.5, 1.5
		case h.cfg.ColorModel == color.NYCbCrAModel: // made NRGBA beside it (open)
			decoding = 6.5
		}
	}
	return decoding, decoded, halves
}

// jpegBytes reads the segments up to the frame header as image/jpeg does:
// how many bytes a pixel the picture takes while decoded and after, and
// whether scaleTo halves its type. Anything it does not read the same way
// for certain counts as the most a JPEG can take. The decoder also heeds
// segments after the frame, which can still turn the picture into RGBA:
// open refuses a picture that came out larger than its header said.
func jpegBytes(b []byte) (decoding, decoded float64, halves bool) {
	const mostDecoding, mostDecoded = 24, 4 // four full planes, progressive
	var jfif, adobeRGB bool
	for i := 2; i+4 <= len(b) && b[i] == 0xff; {
		marker := b[i+1]
		if marker == 0xff { // fill byte
			i++
			continue
		}
		end := i + 2 + int(binary.BigEndian.Uint16(b[i+2:]))
		if end < i+4 || end > len(b) {
			break
		}
		segment := b[i+4 : end]
		i = end
		switch {
		case marker == 0xe0:
			if len(segment) >= 5 { // the last one counts
				jfif = bytes.HasPrefix(segment, []byte("JFIF\x00"))
			}
		case marker == 0xee:
			if len(segment) >= 12 && bytes.HasPrefix(segment, []byte("Adobe")) {
				adobeRGB = segment[11] == 0
			}
		case marker > 0xe0 && marker <= 0xef, marker == 0xfe, marker == 0xc4, marker == 0xdb, marker == 0xdd: // other APPs, a comment, tables
		case marker >= 0xc0 && marker <= 0xc2:
			return frameBytes(segment, marker == 0xc2, jfif, adobeRGB)
		default:
			return mostDecoding, mostDecoded, false
		}
	}
	return mostDecoding, mostDecoded, false
}

// frameBytes is jpegBytes' answer from the frame header's segment, which
// image/jpeg has accepted.
func frameBytes(b []byte, progressive, jfif, adobeRGB bool) (decoding, decoded float64, halves bool) {
	parts := (len(b) - 6) / 3
	var h, v, samples float64
	for c := range parts {
		f := b[7+3*c]
		ch, cv := float64(f>>4), float64(f&15)
		h, v, samples = max(h, ch), max(v, cv), samples+ch*cv
	}
	samples /= h * v // a pixel
	switch {
	case parts == 1:
		decoding, decoded, halves = 1, 1, true
	case parts == 4: // the colours, the black, and the CMYK picture made of them
		decoding, decoded = 8, 4
	case b[7] == 0x22 && b[10] == 0x11 && b[13] == 0x11: // 4:2:0
		decoding, decoded, halves = 1.5, 1.5, true
	case (b[7] == 0x21 || b[7] == 0x12) && b[10] == 0x11 && b[13] == 0x11: // 4:2:2, 4:4:0
		decoding, decoded = 2, 2
	default:
		decoding, decoded = 3, 3
	}
	if parts == 3 && !jfif && (adobeRGB || b[6] == 'R' && b[9] == 'G' && b[12] == 'B') { // kept as RGBA, made beside the planes
		decoding, decoded, halves = decoding+4, 4, true
	}
	if progressive {
		decoding += 4 * samples // the coefficients, kept until the last scan
	}
	return decoding, decoded, halves
}

// pixelBytesOf is how many bytes a pixel the header says the decoded
// picture has.
func pixelBytesOf(h header, data []byte) float64 {
	_, decoded, _ := h.pixels(data)
	return decoded
}

// pixelBytes is how many bytes a pixel a decoded picture has.
func pixelBytes(img image.Image) float64 {
	switch img := img.(type) {
	case *image.Gray, *image.Paletted:
		return 1
	case *image.Gray16:
		return 2
	case *image.YCbCr:
		switch img.SubsampleRatio {
		case image.YCbCrSubsampleRatio420:
			return 1.5
		case image.YCbCrSubsampleRatio422, image.YCbCrSubsampleRatio440:
			return 2
		}
		return 3
	case *image.RGBA64, *image.NRGBA64:
		return 8
	default:
		return 4
	}
}

// cappedBuffer keeps what an encoder writes, up to MaxMasterBytes. It
// doubles, but never past the cap: a bytes.Buffer would.
type cappedBuffer struct{ b []byte }

func (c *cappedBuffer) Write(p []byte) (int, error) {
	need := len(c.b) + len(p)
	if need > MaxMasterBytes {
		return 0, ErrMasterTooLarge
	}
	if need > cap(c.b) {
		grown := make([]byte, len(c.b), min(max(need, 2*cap(c.b), 1<<20), MaxMasterBytes))
		copy(grown, c.b)
		c.b = grown
	}
	c.b = append(c.b, p...)
	return len(p), nil
}

// ErrMasterTooLarge is an ErrDimensions found only after all the picture's
// work: its master would have over MaxMasterBytes.
var ErrMasterTooLarge = fmt.Errorf("%w: its master would have over %d bytes", ErrDimensions, MaxMasterBytes)

// share is a picture's place in the work: a slot, and memory.
type share struct {
	p      *Processor
	memory int64
}

// shrink gives back what the picture turned out not to need.
func (s *share) shrink(memory int64) {
	if memory < s.memory {
		s.p.memory.Release(s.memory - memory)
		s.memory = memory
	}
}

func (s *share) done() {
	s.p.memory.Release(s.memory)
	<-s.p.slots
}

// admit waits within ctx for a slot and for the picture's share of the
// memory; done gives both back.
func (p *Processor) admit(ctx context.Context, memory int64) (*share, error) {
	select {
	case p.slots <- struct{}{}:
	case <-ctx.Done():
		return nil, fmt.Errorf("%w: %w", ErrBusy, ctx.Err())
	}
	memory = min(memory, PictureMemory)
	if err := p.memory.Acquire(ctx, memory); err != nil {
		<-p.slots
		return nil, fmt.Errorf("%w: %w", ErrBusy, err)
	}
	return &share{p: p, memory: memory}, nil
}

// ResultsAtOnce is how many pictures' results a process holds at a time
// (Keep).
const ResultsAtOnce = 3

// Keep waits within ctx for a place among the pictures whose results are
// held; the caller calls Process after it, and leaves once the results are
// stored. A result (a master of up to MaxMasterBytes) outlives its picture's
// share of PictureMemory: without a bound, every upload the server takes at
// once could hold one while it waits for its next step.
func (p *Processor) Keep(ctx context.Context) (leave func(), err error) {
	select {
	case p.results <- struct{}{}:
		return func() { <-p.results }, nil
	case <-ctx.Done():
		return nil, fmt.Errorf("%w: %w", ErrBusy, ctx.Err())
	}
}

// open decodes a picture inspect accepted and turns it upright. What each
// step leaves behind is collected before the next one allocates: the
// runtime would otherwise let a large picture's garbage and its successor
// stand side by side, past the container's limit.
func (d decoders) open(data []byte, h header, memory int64) (image.Image, error) {
	src, err := guarded(func() (image.Image, error) { return d.pixels(h.format, data) })
	if err != nil {
		return nil, unreadable(err)
	}
	if src.Bounds().Dx() != h.cfg.Width || src.Bounds().Dy() != h.cfg.Height {
		return nil, ErrInvalid // the header and the pixels disagree
	}
	if transparent, ok := src.(*image.NYCbCrA); ok {
		src = toNRGBA(transparent) // PNG would keep it with 16 bits a sample
	}
	if pixelBytes(src) > pixelBytesOf(h, data) {
		return nil, ErrInvalid // so do they here, and the memory was judged by the header
	}
	if memory >= bigPicture {
		runtime.GC()
	}
	upright := orient(src, h.orientation)
	if memory >= bigPicture && h.orientation > 1 {
		runtime.GC()
	}
	return upright, nil
}
