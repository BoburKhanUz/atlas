package imaging

import (
	"image"
	"image/draw"

	xdraw "golang.org/x/image/draw"
)

// orient turns a picture upright for its EXIF orientation. Orientation 1 is
// the picture as decoded (its own pixel type kept: grey stays grey,
// 16 bits stay 16 bits in a PNG master).
func orient(src image.Image, orientation int) image.Image {
	if orientation <= 1 || orientation > 8 {
		return src
	}
	b := src.Bounds()
	w, h := b.Dx(), b.Dy()
	in := toNRGBA(src)
	dw, dh := w, h
	if orientation >= 5 {
		dw, dh = h, w
	}
	out := image.NewNRGBA(image.Rect(0, 0, dw, dh))
	for y := 0; y < h; y++ {
		row := in.Pix[y*in.Stride : y*in.Stride+4*w]
		for x := 0; x < w; x++ {
			var dx, dy int
			switch orientation {
			case 2: // mirrored
				dx, dy = w-1-x, y
			case 3: // upside down
				dx, dy = w-1-x, h-1-y
			case 4: // mirrored upside down
				dx, dy = x, h-1-y
			case 5: // transposed
				dx, dy = y, x
			case 6: // turned clockwise
				dx, dy = h-1-y, x
			case 7: // transversed
				dx, dy = h-1-y, w-1-x
			case 8: // turned anticlockwise
				dx, dy = y, w-1-x
			}
			copy(out.Pix[dy*out.Stride+4*dx:dy*out.Stride+4*dx+4], row[4*x:4*x+4])
		}
	}
	return out
}

func toNRGBA(src image.Image) *image.NRGBA {
	if n, ok := src.(*image.NRGBA); ok && n.Rect.Min == (image.Point{}) {
		return n
	}
	b := src.Bounds()
	out := image.NewNRGBA(image.Rect(0, 0, b.Dx(), b.Dy()))
	draw.Draw(out, out.Bounds(), src, b.Min, draw.Src)
	return out
}

// fitInside scales the picture down to fit a square of side n (never up).
func fitInside(src image.Image, n int) image.Image {
	w, h := fitSize(src.Bounds().Dx(), src.Bounds().Dy(), n)
	return scaleTo(src, w, h)
}

// scaleTo returns the picture at the given size (itself when it has it).
//
// Catmull-Rom's cost grows with the pixels it reads: a 12-megapixel photo
// scaled straight to 1600 pixels took most of a second. So the picture is
// first halved (each 2×2 block averaged, which is exact) while it stays at
// least twice the size asked for, and Catmull-Rom does the rest from a
// quarter of the pixels or fewer; the result is within what the eye can
// tell of scaling the whole picture at once.
func scaleTo(src image.Image, w, h int) image.Image {
	b := src.Bounds()
	if w == b.Dx() && h == b.Dy() {
		return src
	}
	for src.Bounds().Dx()/2 >= w && src.Bounds().Dy()/2 >= h {
		half := halve(src)
		if half == nil {
			break // a pixel type the scaler takes as it is
		}
		src = half
	}
	b = src.Bounds()
	if w == b.Dx() && h == b.Dy() {
		return src
	}
	out := image.NewNRGBA(image.Rect(0, 0, w, h))
	xdraw.CatmullRom.Scale(out, out.Bounds(), src, b, xdraw.Src, nil)
	return out
}

// halve is the picture at half its size, each 2×2 block averaged (rounded
// half up; an odd last row or column left out), in its own pixel type: grey,
// NRGBA (colours weighted by their opacity, so an invisible colour does not
// bleed in), RGBA, and YCbCr 4:2:0 (what JPEG photos decode to). Nil for any
// other type.
func halve(src image.Image) image.Image {
	b := src.Bounds()
	w, h := b.Dx()/2, b.Dy()/2
	if w == 0 || h == 0 {
		return nil
	}
	switch s := src.(type) {
	case *image.Gray:
		out := image.NewGray(image.Rect(0, 0, w, h))
		for y := 0; y < h; y++ {
			r0 := s.Pix[s.PixOffset(b.Min.X, b.Min.Y+2*y):]
			r1 := s.Pix[s.PixOffset(b.Min.X, b.Min.Y+2*y+1):]
			o := out.Pix[y*out.Stride:]
			for x := 0; x < w; x++ {
				o[x] = avg4(r0[2*x], r0[2*x+1], r1[2*x], r1[2*x+1])
			}
		}
		return out
	case *image.RGBA:
		out := image.NewRGBA(image.Rect(0, 0, w, h))
		for y := 0; y < h; y++ {
			r0 := s.Pix[s.PixOffset(b.Min.X, b.Min.Y+2*y):]
			r1 := s.Pix[s.PixOffset(b.Min.X, b.Min.Y+2*y+1):]
			o := out.Pix[y*out.Stride:]
			for x := 0; x < 4*w; x++ {
				i := x/4*8 + x%4
				o[x] = avg4(r0[i], r0[i+4], r1[i], r1[i+4])
			}
		}
		return out
	case *image.NRGBA:
		out := image.NewNRGBA(image.Rect(0, 0, w, h))
		for y := 0; y < h; y++ {
			r0 := s.Pix[s.PixOffset(b.Min.X, b.Min.Y+2*y):]
			r1 := s.Pix[s.PixOffset(b.Min.X, b.Min.Y+2*y+1):]
			o := out.Pix[y*out.Stride:]
			for x := 0; x < w; x++ {
				px := [4][]uint8{r0[8*x:], r0[8*x+4:], r1[8*x:], r1[8*x+4:]}
				var alpha uint
				for _, p := range px {
					alpha += uint(p[3])
				}
				d := o[4*x : 4*x+4]
				d[3] = uint8((alpha + 2) / 4)
				if alpha == 0 {
					d[0], d[1], d[2] = 0, 0, 0
					continue
				}
				for c := 0; c < 3; c++ {
					var sum uint
					for _, p := range px {
						sum += uint(p[c]) * uint(p[3])
					}
					d[c] = uint8((sum + alpha/2) / alpha)
				}
			}
		}
		return out
	case *image.YCbCr:
		if s.SubsampleRatio != image.YCbCrSubsampleRatio420 || b.Min.X%2 != 0 || b.Min.Y%2 != 0 {
			return nil
		}
		out := image.NewYCbCr(image.Rect(0, 0, w, h), image.YCbCrSubsampleRatio420)
		for y := 0; y < h; y++ {
			r0 := s.Y[s.YOffset(b.Min.X, b.Min.Y+2*y):]
			r1 := s.Y[s.YOffset(b.Min.X, b.Min.Y+2*y+1):]
			o := out.Y[y*out.YStride:]
			for x := 0; x < w; x++ {
				o[x] = avg4(r0[2*x], r0[2*x+1], r1[2*x], r1[2*x+1])
			}
		}
		// The source's chroma: one sample per 2×2 pixels. Only the samples
		// of the rows and columns the luma keeps count: the last kept ones
		// are those of pixel 2w-1 and row 2h-1, so the blocks clamp there.
		lastX, lastY := (2*w-1)/2, (2*h-1)/2
		ow, oh := (w+1)/2, (h+1)/2
		for _, plane := range [2][2][]uint8{{s.Cb, out.Cb}, {s.Cr, out.Cr}} {
			in, o := plane[0], plane[1]
			for y := 0; y < oh; y++ {
				y0, y1 := 2*y, min(2*y+1, lastY)
				for x := 0; x < ow; x++ {
					x0, x1 := 2*x, min(2*x+1, lastX)
					at := func(cx, cy int) uint8 { return in[s.COffset(b.Min.X+2*cx, b.Min.Y+2*cy)] }
					o[y*out.CStride+x] = avg4(at(x0, y0), at(x1, y0), at(x0, y1), at(x1, y1))
				}
			}
		}
		return out
	}
	return nil
}

func avg4(a, b, c, d uint8) uint8 { return uint8((uint(a) + uint(b) + uint(c) + uint(d) + 2) / 4) }

// sample scales the picture's middle square to SampleSide×SampleSide and
// returns its pixels as R, G, B bytes, row by row. Transparency is dropped,
// not blended: a pixel counts as the colour stored for it.
func sample(src image.Image) []byte {
	b := src.Bounds()
	side := min(b.Dx(), b.Dy())
	x0, y0 := b.Min.X+(b.Dx()-side)/2, b.Min.Y+(b.Dy()-side)/2
	square := image.Rect(x0, y0, x0+side, y0+side)
	out := image.NewNRGBA(image.Rect(0, 0, SampleSide, SampleSide))
	xdraw.CatmullRom.Scale(out, out.Bounds(), src, square, xdraw.Src, nil)
	rgb := make([]byte, 0, SampleSide*SampleSide*3)
	for i := 0; i < len(out.Pix); i += 4 {
		rgb = append(rgb, out.Pix[i], out.Pix[i+1], out.Pix[i+2])
	}
	return rgb
}
