# 0009. Image processing in Go without C: standard decoders, WebP encoded by transpiled libwebp

- Status: accepted
- Date: 2026-11-26
- Decided by: the engineer (within the owner-approved plan, stage B4)

## Context

Every wardrobe upload is decoded, checked (format by content, dimensions, pixel count),
turned upright (EXIF orientation), stripped of metadata and written as three variants:
the master in its own format, a display WebP (≤ 1600 px, quality 82) and a thumbnail
WebP (≤ 400 px, quality 75). The Next.js API does this with sharp (libvips, C).
`apps/web/src/lib/storage/provider.ts`.

The Go image is a static binary on distroless (ADR 0001, B0). The input is untrusted
bytes from any client. Go's standard library decodes JPEG and PNG and encodes them;
`golang.org/x/image` decodes WebP and resizes; nothing in either encodes WebP.

## Decision

- Decoding untrusted input uses memory-safe Go only: `image/jpeg`, `image/png`,
  `golang.org/x/image/webp`. Dimensions and pixel count are read from the header
  (`DecodeConfig`) before anything is decoded; HEIC, HEIF and AVIF are recognised by
  their container brand and refused (415), as now.
- EXIF orientation is read by our own small parser (JPEG APP1, WebP `EXIF` chunk, PNG
  `eXIf`) and applied to the pixels. Re-encoding drops every other kind of metadata.
- Resizing uses `golang.org/x/image/draw` (Catmull-Rom), never enlarging.
- WebP is encoded with `github.com/gen2brain/webp`: libwebp compiled to WebAssembly and
  transpiled to Go (no cgo). It only ever encodes pixels we produced. Its optional path
  through a system libwebp (`purego`) is compiled out with the build tag `nodynamic`,
  which every build and test command carries; it cannot work in the static binary
  anyway, and `lookly` refuses to start if one is ever reported loaded, so the code that
  runs is the code that was reviewed and tested.
- Masters are re-encoded in their own format: JPEG quality 92 (Go's encoder), PNG,
  WebP lossless. *(A WebP's master is a JPEG or a PNG since 2026-12-27, below.)*

## Consequences

- The image stays static and distroless; no C library reads attacker-controlled bytes.
- Output bytes differ from sharp's (other resampling and encoders); dimensions, formats,
  limits and orientation are the same, and tests compare those, not bytes. The mock
  vision's colour reading works on a 32×32 resample of its own and is compared with the
  TypeScript one on the e2e fixtures and solid images.
- WebP encoding in transpiled code is slower than native libwebp. Measured in B4: a
  12-megapixel phone photo (4032×3024) takes about 2.6 s and 300 MB of allocations on
  one core of the CI-sized machine (40 % WebP encoding, 25 % resizing, 20 % re-encoding
  the JPEG master); the apps resize photos before upload. At most two pictures are
  processed at once per server, within the upload's time limit.
- Differences from sharp to accept: animated WebP is refused (sharp took the first
  frame); CMYK JPEG is converted without its colour profile; 12-bit JPEG is refused.
- A new dependency to watch (`gen2brain/webp`, MIT; libwebp, BSD) and `x/image`.

## Amendment (2026-12-11, F1): faster variants, same formats

The upload's image work was the slowest part of adding an item (F1.2), so three changes
were made inside this decision; formats, sizes, qualities and the decoders stay as above.

- **Halving before Catmull-Rom.** While the picture is at least twice the target on both
  sides, it is first halved by exact 2×2 averaging (grey, RGBA, alpha-weighted NRGBA, and
  4:2:0 YCbCr in its own planes); Catmull-Rom then makes the last step, when one is left
  (a 4:3 photo's thumbnail is reached by halving alone). Against direct
  Catmull-Rom the result stays above 34 dB PSNR (test `TestScalingKeepsThePicture`).
  The same scaling serves the picture sent to the vision model and the colour canvas.
- **WebP effort 2 instead of 4** for the display and thumbnail variants (lossless masters
  keep the default). At the same quality setting it is 3–4× faster; the picture's PSNR
  and the file size stay within 0.5 dB and 10 % of effort 4 (test
  `TestTheWebPVariantsKeepThePicture`, measured: display 31.22 dB vs 31.20, 268 KB vs
  273 KB; thumbnail 31.53 vs 31.54 dB, 7.4 KB vs 6.8 KB).
- **The master and the two WebP variants are encoded at once** (up to three busy
  goroutines inside one processing slot). A panic in any of them is re-raised in the caller with its own
  value inside a `StepPanic` that keeps the stack where it happened (the server's
  recovery logs that stack), so a bug in this package is still never turned into a
  refused picture.

Measured on a 4-core development machine, old and new code side by side (three runs
each): a 4032×3024 phone photo's variants 2.45–2.48 s → 0.97–0.98 s per photo; its picture
for the vision model at the default `AI_VISION_MAX_SIDE` (1024), made only when a real
model analyses the upload, 1.08–1.09 s → 0.49–0.51 s. The new variants take 1.40–1.42 s on
one core and 1.00 s on two: the staging server has 2 vCPU, and two uploads at once share
them, so there each takes between about 1.0 and 1.4 s. Not measured on the server itself.
One picture now uses up to three cores for part of its time; at most two pictures are
still processed at once per server. The thumbnails are slightly larger (the test's
picture: 7.4 KB against 6.8 KB at effort 4).

## Amendment (2026-12-27, H1 P1-C): the memory a picture may take

Once the containers had memory limits (ADR 0022: 700 MB for the API, 900 MB for the
worker), a small file could stop the server: the limits above count pixels, and formats
differ by a factor of ten for the same pixels. Measured, the peak of one picture of 40
megapixels: 203 MB for a baseline JPEG photo, 583 MB for a 16-bit PNG, 599 MB for a
progressive JPEG of full colour, 1093 MB for a progressive CMYK one. A WebP was the worst:
libwebp's lossless encoder took 817 MB for a photo of 6 megapixels, and a flat WebP of 40
megapixels, a file of 34 bytes, was killed at 700 MB. The app sends none of these (JPEG up
to 4096 px, PNG cut-outs of 2048 px); any signed-in client could.

- **A WebP's master is no longer a WebP.** An opaque lossy one becomes a JPEG of quality
  92, a lossless one or one with transparency a PNG. For the 6-megapixel photo: 29 MB of
  memory and 0.2 s as a JPEG, 694 MB and 17.6 s as a lossless WebP. Masters stored before
  stay as they are, and are still read.
- **A master has at most 32 MB.** An interlaced PNG of repeated noise, 1.2 MB as uploaded,
  became a master of 160 MB. Encoding stops at the cap and the picture is refused with
  `IMAGE_DIMENSIONS`. Such a refusal comes after all the picture's work, so the attempt
  stays counted against the day, as an unreadable picture's does.
- **The memory is estimated from the header** (`memory.go`: the pixel type, a JPEG's
  sampling and progressive scans, turning, scaling, the master) before a pixel is
  decoded. A picture that needs more than 450 MB is refused with `IMAGE_DIMENSIONS`, as one
  of too many pixels is. Phone photos of 40 megapixels pass, turned or progressive ones
  too, and those a camera wrote as 4:2:2; 16-bit PNG, sideways PNG, CMYK JPEG and
  progressive 4:4:4 JPEG of that size do not, nor does a baseline 4:4:4 JPEG when it is
  nearly square.
  A header read in any doubt counts as the most a JPEG can take, and a picture whose
  pixels came out larger than its header said is refused (`INVALID_IMAGE`).
- **Pictures in work share the same 450 MB**, beside the limit on their number: a large one
  waits for another, two photos from the app do not. They are served in order, so a small
  one that comes while a large one waits, waits behind it. The worker's two kinds of analysis share one
  processor for this.
- **Scaling comes before encoding.** Each takes much memory beside a large picture; at
  the same time they took too much. The master and the two variants are still encoded at
  once, except those of a picture with transparency.
- **A picture with transparency is encoded step by step** where that is needed to fit:
  its variants after its master, once the picture itself is let go. libwebp keeps transparency losslessly: a display variant of 1600×1600
  takes about 30 MB when opaque, 210 MB for a garment cut out of its background, 340 MB
  for noise. So cut-outs, which the app sends, are processed one at a time in a process;
  an opaque picture that only might have been transparent gives its share back as soon
  as that is known. A lossy WebP with transparency gets a PNG master of 8 bits a sample
  (16 before, which the worker could then refuse).
- **At most three uploads hold a picture's results at once** (`Keep`), from its
  processing until its files are stored. The results outlive the picture's share of the
  450 MB, and sixteen uploads may be in the server at a time.
- A large picture's garbage is collected between the steps, not left to stand beside the
  next step's memory.

Measured after, in containers without swap, the image code alone, built with the Go
version that ships: 42 files, two at once in 700 MB, among them files made to be costly or
to deceive the estimate, and four of them again, four at once in 900 MB. Highest peak
593 MB (a progressive JPEG that turns itself into RGBA after its frame, refused); 586 MB
for a picture that is accepted. None was killed. The price, three runs each: a
12-megapixel photo takes 1.11–1.14 s instead of 0.93–0.96 s, a cut-out of the app
1.67–1.98 s instead of 1.53–1.79 s.

## Alternatives considered

- **libvips through cgo (govips)**: the same engine as sharp, fast; but cgo, a runtime
  image with libvips and its C decoders reading untrusted input, and no static binary.
- **cgo libwebp (chai2010/webp)**: cgo again, for the encoder only.
- **Display and thumbnail as JPEG**: no new dependency, but larger files for every
  image shown, and a visible change of the stored format for no user benefit.
