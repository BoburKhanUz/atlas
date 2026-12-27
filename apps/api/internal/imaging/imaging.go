// Package imaging turns an uploaded picture into the variants the wardrobe
// stores (ADR 0009): the master in its own format, a display WebP and a
// thumbnail WebP, upright and without metadata. The input is untrusted: its
// format is decided from its bytes, its size from its header before any
// pixel is decoded, and only memory-safe Go decoders read it.
package imaging

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"math"
	"runtime"
	"runtime/debug"
	"sync"

	"github.com/gen2brain/webp"
	xwebp "golang.org/x/image/webp"
	"golang.org/x/sync/semaphore"
)

// The refusals, each an error code of the contract.
var (
	// ErrUnsupported: a format we recognise and do not accept (HEIC, HEIF,
	// AVIF, GIF, TIFF, SVG): UNSUPPORTED_IMAGE_FORMAT.
	ErrUnsupported = errors.New("imaging: unsupported image format")
	// ErrInvalid: bytes that are not a picture we can read: INVALID_IMAGE.
	ErrInvalid = errors.New("imaging: not a readable image")
	// ErrDimensions: a side or the pixel count out of bounds: IMAGE_DIMENSIONS.
	ErrDimensions = errors.New("imaging: image dimensions out of bounds")
	// ErrBusy: every slot stayed taken until the caller's time ran out, or
	// the caller left; the picture was not touched. It wraps the context's
	// error.
	ErrBusy = errors.New("imaging: no free slot in time")
)

// The limits, the Next.js server's (apps/web/src/lib/storage/provider.ts).
const (
	// MaxBytes is the largest picture taken, as it is sent (an upload's
	// file, a demo seed photo).
	MaxBytes = 8 << 20

	MinSide   = 256
	MaxSide   = 8000
	MaxPixels = 40_000_000

	DisplayMaxSide = 1600
	ThumbMaxSide   = 400

	masterJPEGQuality  = 92
	displayWebPQuality = 82
	thumbWebPQuality   = 75
)

// Format is an accepted format, decided from the bytes.
type Format struct {
	Name string // jpeg, png, webp
	Ext  string // of the master's key
	MIME string
}

var (
	jpegFormat = Format{"jpeg", "jpg", "image/jpeg"}
	pngFormat  = Format{"png", "png", "image/png"}
	webpFormat = Format{"webp", "webp", "image/webp"}
)

// Variants is a processed picture.
type Variants struct {
	// Width and Height of the master, upright.
	Width, Height int
	Ext, MIMEType string
	Master        []byte
	Display       []byte // WebP, at most DisplayMaxSide on its longer side
	Thumbnail     []byte // WebP, at most ThumbMaxSide on its longer side
	// Sample is the picture's middle square at SampleSide×SampleSide, as
	// rows of R, G, B bytes (transparency dropped): what the development
	// mock of garment analysis reads colours from.
	Sample []byte
}

// SampleSide is the side of Variants.Sample, in pixels.
const SampleSide = 32

// Processor processes pictures, at most n at a time and never more at once
// than fit in PictureMemory: a decoded picture can take hundreds of
// megabytes.
type Processor struct {
	slots   chan struct{}
	memory  *semaphore.Weighted
	results chan struct{}
	d       decoders
}

// decoders read a picture of a format we accept: its header, its pixels.
type decoders struct {
	config func(Format, []byte) (image.Config, error)
	pixels func(Format, []byte) (image.Image, error)
}

// standard are the decoders of the standard library and x/image.
var standard = decoders{config: decodeConfig, pixels: decode}

// NewProcessor returns a Processor that works on at most n pictures at once.
// A process has one: two would each fill PictureMemory.
func NewProcessor(n int) *Processor {
	return &Processor{slots: make(chan struct{}, max(n, 1)), memory: semaphore.NewWeighted(PictureMemory), results: make(chan struct{}, ResultsAtOnce), d: standard}
}

// CheckEncoder fails when the WebP encoder would be a libwebp of the machine
// rather than the transpiled one this project ships (ADR 0009): a build
// without the `nodynamic` tag, run where libwebp is installed.
func CheckEncoder() error {
	if webp.Dynamic() == nil {
		return errors.New("imaging: a system libwebp is in use; build with -tags nodynamic")
	}
	return nil
}

// Process checks and converts one picture. The header is checked at once;
// a picture that passes waits for a free slot within ctx, so a refusal
// never waits behind other pictures. The refusals are ErrUnsupported,
// ErrInvalid and ErrDimensions; ErrBusy when no slot came free within ctx;
// any other error is the server's.
func (p *Processor) Process(ctx context.Context, data []byte) (Variants, error) {
	h, err := inspect(data, p.d)
	if err != nil {
		return Variants{}, err
	}
	memory, _ := memoryToStore(h, data, h.mayBeTransparent(data))
	share, err := p.admit(ctx, memory)
	if err != nil {
		return Variants{}, err
	}
	defer share.done()
	return render(data, h, share, p.d)
}

// Hold takes a slot until the returned function is called: for tests of
// what waits behind a busy processor.
func (p *Processor) Hold() func() {
	p.slots <- struct{}{}
	return func() { <-p.slots }
}

// header is what a picture's header says: read before any pixel is decoded.
type header struct {
	format      Format
	cfg         image.Config // as stored
	orientation int
	w, h        int  // upright
	lossy       bool // a WebP that is lossy and opaque
}

// DecoderPanic is a decoder that failed in an unforeseen way on a picture.
// The decoders are the standard library's and x/image's, but a picture is
// untrusted: the upload is refused as unreadable (errors.Is ErrInvalid) and
// the server goes on. It is its own type so that the caller can log it: a
// panic is never the expected way to refuse a file. Only the decoders are
// guarded; a panic in this package's own code is a bug and is not caught
// here.
type DecoderPanic struct {
	Value string // what was recovered
	Stack []byte
}

func (e *DecoderPanic) Error() string { return "imaging: a decoder panicked: " + e.Value }

// Is makes a DecoderPanic one of the unreadable pictures.
func (e *DecoderPanic) Is(target error) bool { return target == ErrInvalid }

// guarded runs a decoder, turning a panic into a DecoderPanic.
func guarded[T any](decoder func() (T, error)) (v T, err error) {
	defer func() {
		if r := recover(); r != nil {
			err = &DecoderPanic{Value: fmt.Sprint(r), Stack: debug.Stack()}
		}
	}()
	return decoder()
}

// unreadable is the refusal for a decoder's error: the panic as it is, any
// other error as ErrInvalid.
func unreadable(err error) error {
	var panicked *DecoderPanic
	if errors.As(err, &panicked) {
		return panicked
	}
	return ErrInvalid
}

// Inspect judges a picture by its header alone, as Process does before
// anything else: the format, the dimensions, the pixel count, the memory its
// pixels would take. It is cheap
// whatever the picture claims to be.
func Inspect(data []byte) error {
	_, err := inspect(data, standard)
	return err
}

// inspect reads the format, the dimensions and the orientation, and applies
// the limits: cheap, whatever the picture claims.
func inspect(data []byte, d decoders) (header, error) {
	format, err := sniff(data)
	if err != nil {
		return header{}, err
	}
	cfg, err := guarded(func() (image.Config, error) { return d.config(format, data) })
	if err != nil {
		return header{}, unreadable(err)
	}
	h := header{format: format, cfg: cfg, orientation: orientationOf(format, data), w: cfg.Width, h: cfg.Height}
	// A file with a VP8X chunk is said to be YCbCr even when it is lossless,
	// and the decoder reads chunks that run past the file's end: only a
	// lossy chunk that is found makes the picture lossy.
	h.lossy = format == webpFormat && cfg.ColorModel == color.YCbCrModel &&
		webpChunk(data, "VP8 ") != nil && webpChunk(data, "VP8L") == nil
	if h.orientation >= 5 {
		h.w, h.h = h.h, h.w
	}
	if min(h.w, h.h) < MinSide || max(h.w, h.h) > MaxSide || h.w*h.h > MaxPixels {
		return header{}, ErrDimensions
	}
	if memory, _ := memoryToStore(h, data, h.mayBeTransparent(data)); memory > PictureMemory {
		return header{}, ErrDimensions
	}
	return h, nil
}

// render decodes a picture inspect accepted and writes its variants.
func render(data []byte, hd header, share *share, d decoders) (Variants, error) {
	w, h := hd.w, hd.h
	upright, err := d.open(data, hd, share.memory)
	if err != nil {
		return Variants{}, err
	}
	format := masterFormat(hd)

	// Scaled before the master is encoded: each takes much memory beside a
	// large picture, and together they would take too much (memoryOf).
	display := fitInside(upright, DisplayMaxSide)
	if share.memory >= bigPicture {
		runtime.GC()
	}
	transparent := !opaque(display)
	needed, together := memoryToStore(hd, data, transparent)
	share.shrink(needed)
	// The thumbnail has the size the picture itself gives (as the Next.js
	// server sizes it), and is made from the display variant, which is
	// already small.
	thumbWidth, thumbHeight := fitSize(w, h, ThumbMaxSide)
	thumb := scaleTo(display, thumbWidth, thumbHeight)

	// The master and the two WebP variants are independent: encoded at the
	// same time, a picture is ready in about the time of the longest. Those
	// of a picture with transparency take much more memory: its variants are
	// encoded one after the other, and after its master, the picture itself
	// let go, where that is needed to fit.
	var v Variants
	master := func() (err error) {
		v.Master, err = encodeMaster(format, upright)
		upright = nil
		if err != nil {
			return fmt.Errorf("imaging: encode the master: %w", err)
		}
		return nil
	}
	displayed := func() (err error) {
		v.Sample = sample(display)
		if v.Display, err = encodeWebP(display, displayWebPQuality); err != nil {
			return fmt.Errorf("imaging: encode the display variant: %w", err)
		}
		return nil
	}
	thumbnail := func() (err error) {
		if v.Thumbnail, err = encodeWebP(thumb, thumbWebPQuality); err != nil {
			return fmt.Errorf("imaging: encode the thumbnail: %w", err)
		}
		return nil
	}
	switch {
	case !transparent:
		err = inParallel(master, displayed, thumbnail)
	case together:
		err = inParallel(master, func() error { return inTurn(displayed, thumbnail) })
	default:
		err = inTurn(master, displayed, thumbnail)
	}
	if err != nil {
		return Variants{}, err
	}
	v.Width, v.Height, v.Ext, v.MIMEType = w, h, format.Ext, format.MIME
	return v, nil
}

// inTurn runs the steps one after another, up to the first failure, and
// gives back what each leaves behind before the next.
func inTurn(steps ...func() error) error {
	for _, step := range steps {
		if err := inParallel(step); err != nil { // a panic ends as it does there
			return err
		}
		runtime.GC()
	}
	return nil
}

// opaque tells whether a scaled picture has no transparency.
func opaque(img image.Image) bool {
	o, ok := img.(interface{ Opaque() bool })
	return ok && o.Opaque()
}

// StepPanic is a panic in one of the steps a picture's work runs at once,
// raised again in the caller: Value is what the step panicked with, Stack
// where it did. The server's recovery logs that stack (Origin).
type StepPanic struct {
	Value any
	Stack []byte
}

// Origin is the panic's own value and the stack where it happened.
func (p *StepPanic) Origin() (any, []byte) { return p.Value, p.Stack }

// inParallel runs the steps at once, waits for all of them and returns the
// first failure. A panic in a step (a bug in this package's own work, or an
// encoder failing on pixels we made) is raised again here, in the caller's
// goroutine, as a StepPanic with its value and where it happened, once every
// step is done: there it reaches the server's recovery, as it would without
// the goroutines; left in a goroutine of its own it would take the server
// down.
func inParallel(steps ...func() error) error {
	errs := make([]error, len(steps))
	panics := make([]*StepPanic, len(steps))
	var wg sync.WaitGroup
	for i, step := range steps {
		wg.Go(func() {
			defer func() {
				switch r := recover().(type) {
				case nil:
				case *StepPanic: // from steps within this step: already where it happened
					panics[i] = r
				default:
					panics[i] = &StepPanic{Value: r, Stack: debug.Stack()}
				}
			}()
			errs[i] = step()
		})
	}
	wg.Wait()
	for _, p := range panics {
		if p != nil {
			panic(p)
		}
	}
	for _, err := range errs {
		if err != nil {
			return err
		}
	}
	return nil
}

func decodeConfig(f Format, data []byte) (image.Config, error) {
	r := bytes.NewReader(data)
	switch f.Name {
	case "jpeg":
		return jpeg.DecodeConfig(r)
	case "png":
		return png.DecodeConfig(r)
	default:
		return xwebp.DecodeConfig(r)
	}
}

func decode(f Format, data []byte) (image.Image, error) {
	r := bytes.NewReader(data)
	switch f.Name {
	case "jpeg":
		return jpeg.Decode(r)
	case "png":
		return png.Decode(r)
	default:
		return xwebp.Decode(r)
	}
}

// masterFormat is the format a picture's master is kept in: its own, but a
// WebP's is JPEG, or PNG when the file is lossless or has transparency.
// libwebp's lossless encoder takes over 100 bytes a pixel: one 6-megapixel
// photo took 800 MB, more than the server has (ADR 0009).
func masterFormat(h header) Format {
	switch {
	case h.format != webpFormat:
		return h.format
	case h.lossy:
		return jpegFormat
	default:
		return pngFormat
	}
}

// encodeMaster writes the upright picture in its master's format.
// Re-encoding keeps no metadata: the encoders write none.
func encodeMaster(f Format, img image.Image) ([]byte, error) {
	var buf cappedBuffer
	var err error
	if f == jpegFormat {
		err = jpeg.Encode(&buf, img, &jpeg.Options{Quality: masterJPEGQuality})
	} else {
		err = png.Encode(&buf, img)
	}
	return buf.b, err
}

// webpMethod is libwebp's effort (0 to 6; its default is 4). Measured on
// 1600-pixel photos (F1.2): method 2 encodes 3 to 4 times faster than 4,
// with the same quality and files of about the same size.
const webpMethod = 2

func encodeWebP(img image.Image, quality int) ([]byte, error) {
	var buf bytes.Buffer
	err := webp.Encode(&buf, img, webp.Options{Quality: quality, Method: webpMethod})
	return buf.Bytes(), err
}

// fitSize is the size that fits inside a square of side n without
// enlarging, rounded as libvips rounds (half up).
func fitSize(w, h, n int) (int, int) {
	if w <= n && h <= n {
		return w, h
	}
	if w >= h {
		return n, max(1, int(math.Round(float64(h)*float64(n)/float64(w))))
	}
	return max(1, int(math.Round(float64(w)*float64(n)/float64(h)))), n
}
