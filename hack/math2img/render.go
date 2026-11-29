package main

import (
	_ "embed"
	"fmt"
	"image"
	"image/color"
	"image/png"
	"math"
	"os"

	"golang.org/x/image/font"
	"golang.org/x/image/font/opentype"
	"golang.org/x/image/font/sfnt"
	"golang.org/x/image/math/fixed"
)

//go:embed assets/STIXTwoMath-Regular.otf
var fontData []byte

// ---------------------------------------------------------------- theming --

type Theme int

const (
	Dark Theme = iota
	Light
)

func (t Theme) bg() color.RGBA {
	if t == Light {
		return color.RGBA{255, 255, 255, 255}
	}
	return color.RGBA{43, 48, 59, 255}
}

func (t Theme) fg() color.RGBA {
	if t == Light {
		return color.RGBA{51, 51, 51, 255}
	}
	return color.RGBA{192, 197, 206, 255}
}

// ------------------------------------------------------------------ fonts --

// Renderer owns the parsed font and a cache of faces, one per pixel size. The
// layout walks the tree at many sizes (scripts, fractions), so building a face
// per call would dominate the runtime.
type Renderer struct {
	font  *sfnt.Font
	faces map[int]font.Face
	buf   sfnt.Buffer
}

func NewRenderer() (*Renderer, error) {
	f, err := opentype.Parse(fontData)
	if err != nil {
		return nil, fmt.Errorf("parse font: %w", err)
	}
	return &Renderer{font: f, faces: map[int]font.Face{}}, nil
}

// faceAt returns a face for the given pixel size, quantised to 1/16 px so the
// cache stays small without visibly changing metrics.
func (r *Renderer) faceAt(size float64) font.Face {
	key := int(math.Round(size * 16))
	if key < 1 {
		key = 1
	}
	if f, ok := r.faces[key]; ok {
		return f
	}
	f, err := opentype.NewFace(r.font, &opentype.FaceOptions{
		Size: float64(key) / 16, DPI: 72, Hinting: font.HintingNone,
	})
	if err != nil {
		// A face at a sane size cannot fail; fall back to the nearest cached.
		for _, cached := range r.faces {
			return cached
		}
		panic(err)
	}
	r.faces[key] = f
	return f
}

// hasGlyph reports whether the font actually carries this rune.
func (r *Renderer) hasGlyph(ch rune) bool {
	gid, err := r.font.GlyphIndex(&r.buf, ch)
	return err == nil && gid != 0
}

func (r *Renderer) advance(face font.Face, ch rune) float64 {
	adv, ok := face.GlyphAdvance(ch)
	if !ok {
		return 0
	}
	return f26(adv)
}

func f26(v fixed.Int26_6) float64 { return float64(v) / 64 }

// --------------------------------------------------------------- geometry --

// Dims is the bounding box of a laid-out node, in pixels, relative to its
// baseline.
type Dims struct {
	Width, Ascent, Descent float64
}

func (d Dims) Height() float64 { return d.Ascent + d.Descent }

// isBinOrRel reports whether a symbol is a binary operator or relation, which
// take wider spacing on both sides.
func isBinOrRel(ch rune) bool {
	switch ch {
	case '=', '<', '>', '+', '-',
		'≤', '≥', '≠', '≈', '≡',
		'∼', '≃', '≅', '∝',
		'⊂', '⊃', '⊆', '⊇',
		'∈', '∉', '∋',
		'∪', '∩', '∨', '∧',
		'×', '÷', '±', '∓',
		'→', '←', '↔', '⇒', '⇐', '⇔', '↦',
		'≪', '≫':
		return true
	}
	return false
}

func isSpacedNode(n Node) bool {
	s, ok := n.(Symbol)
	return ok && isBinOrRel(s.Ch)
}

// ------------------------------------------------------------- measurement --

func (r *Renderer) measure(n Node, size float64) Dims {
	face := r.faceAt(size)

	switch v := n.(type) {
	case Symbol:
		return r.measureChar(face, v.Ch, size)

	case Text:
		return r.measureText(face, v.S)

	case Space:
		return Dims{Width: v.Em * size}

	case Row:
		gap := size * 0.12
		var d Dims
		for i, child := range v.Children {
			cd := r.measure(child, size)
			if i > 0 {
				if isSpacedNode(child) || isSpacedNode(v.Children[i-1]) {
					d.Width += size * 0.2
				} else {
					d.Width += gap
				}
			}
			d.Width += cd.Width
			d.Ascent = math.Max(d.Ascent, cd.Ascent)
			d.Descent = math.Max(d.Descent, cd.Descent)
		}
		return d

	case Frac:
		ns := size * 0.8
		num := r.measure(v.Num, ns)
		den := r.measure(v.Den, ns)
		rule, gap, axis := size*0.05, size*0.25, size*0.22
		return Dims{
			Width:   math.Max(num.Width, den.Width) + size*0.3,
			Ascent:  num.Height() + gap + rule/2 + axis,
			Descent: math.Max(den.Height()+gap+rule/2-axis, den.Height()*0.5),
		}

	case Sup:
		b := r.measure(v.Base, size)
		e := r.measure(v.Exp, size*0.65)
		return Dims{
			Width:   b.Width + e.Width + size*0.03,
			Ascent:  math.Max(b.Ascent, b.Ascent*0.5+e.Ascent),
			Descent: b.Descent,
		}

	case Sub:
		b := r.measure(v.Base, size)
		i := r.measure(v.Idx, size*0.65)
		return Dims{
			Width:   b.Width + i.Width + size*0.03,
			Ascent:  b.Ascent,
			Descent: math.Max(b.Descent, b.Descent+b.Ascent*0.2+i.Descent),
		}

	case SubSup:
		b := r.measure(v.Base, size)
		sc := size * 0.65
		up := r.measure(v.Upper, sc)
		lo := r.measure(v.Lower, sc)
		return Dims{
			Width:   b.Width + math.Max(up.Width, lo.Width) + size*0.03,
			Ascent:  math.Max(b.Ascent, b.Ascent*0.5+up.Ascent),
			Descent: math.Max(b.Descent, b.Descent+b.Ascent*0.2+lo.Descent),
		}

	case Sqrt:
		c := r.measure(v.Content, size)
		radW := size*0.15 + size*0.35 // hook + diagonal
		return Dims{
			Width:   radW + c.Width + size*0.15,
			Ascent:  c.Ascent + size*0.3,
			Descent: c.Descent + size*0.15,
		}

	case Overline:
		c := r.measure(v.Content, size)
		return Dims{Width: c.Width, Ascent: c.Ascent + size*0.15, Descent: c.Descent}

	case Accent:
		c := r.measure(v.Content, size)
		return Dims{Width: c.Width, Ascent: c.Ascent + size*0.15, Descent: c.Descent}

	case Matrix:
		return r.measureGrid(v.Rows, v.Left, v.Right, size)

	case Cases:
		return r.measureGrid(v.Rows, '{', 0, size)

	case Delimited:
		c := r.measure(v.Content, size)
		ds := math.Min(c.Height()+size*0.2, size*2.5)
		dw := ds * 0.3
		pad := size * 0.12
		return Dims{
			Width:   c.Width + dw*2 + pad*2,
			Ascent:  c.Ascent + size*0.1,
			Descent: c.Descent + size*0.1,
		}
	}

	return Dims{}
}

// gridMetrics is the shared sizing pass for matrices and cases.
func (r *Renderer) gridMetrics(rows [][]Node, size float64) (colW []float64, rowM [][2]float64, total float64) {
	ncols := 0
	for _, row := range rows {
		if len(row) > ncols {
			ncols = len(row)
		}
	}
	colW = make([]float64, ncols)

	for _, row := range rows {
		ra, rd := size*0.4, size*0.2
		for j, cell := range row {
			d := r.measure(cell, size)
			if j < ncols {
				colW[j] = math.Max(colW[j], d.Width)
			}
			ra = math.Max(ra, d.Ascent)
			rd = math.Max(rd, d.Descent)
		}
		rowM = append(rowM, [2]float64{ra, rd})
		total += ra + rd
	}
	if len(rows) > 1 {
		total += size * 0.3 * float64(len(rows)-1)
	}
	return colW, rowM, total
}

// delimSize is the height a grid delimiter is scaled to, and delimWidth is
// how much horizontal room it then needs.
func (r *Renderer) delimSize(total, size float64) float64 {
	return math.Min(total, size*3)
}

func (r *Renderer) delimWidth(ch rune, total, size float64) float64 {
	if ch == 0 {
		return 0
	}
	ds := r.delimSize(total, size)
	if w := r.advance(r.faceAt(ds), ch); w > 0 {
		return w
	}
	return size * 0.3
}

func (r *Renderer) measureGrid(rows [][]Node, left, right rune, size float64) Dims {
	if len(rows) == 0 {
		return Dims{}
	}
	colW, _, total := r.gridMetrics(rows, size)

	width := size * 0.2
	for _, w := range colW {
		width += w
	}
	if len(colW) > 1 {
		width += size * 0.6 * float64(len(colW)-1)
	}
	width += r.delimWidth(left, total, size) + r.delimWidth(right, total, size)

	return Dims{Width: width, Ascent: total/2 + size*0.15, Descent: total/2 - size*0.15}
}

func (r *Renderer) measureChar(face font.Face, ch rune, size float64) Dims {
	if !r.hasGlyph(ch) && ch != ' ' {
		return Dims{Width: size * 0.6, Ascent: size * 0.7, Descent: size * 0.2}
	}
	mt := face.Metrics()
	return Dims{Width: r.advance(face, ch), Ascent: f26(mt.Ascent), Descent: f26(mt.Descent)}
}

func (r *Renderer) measureText(face font.Face, text string) Dims {
	var w float64
	for _, ch := range text {
		w += r.advance(face, ch)
	}
	mt := face.Metrics()
	return Dims{Width: w, Ascent: f26(mt.Ascent), Descent: f26(mt.Descent)}
}

// ------------------------------------------------------------------ layout --

// drawCmd is a positioned primitive produced by the layout pass.
type drawCmd struct {
	kind                   int // 0 glyph, 1 hline, 2 line, 3 text
	x, y, x2, y2           float64
	width, thickness, size float64
	ch                     rune
	text                   string
}

const (
	cmdGlyph = iota
	cmdHLine
	cmdLine
	cmdText
)

func (r *Renderer) layout(n Node, size, x, by float64, out *[]drawCmd) {
	switch v := n.(type) {
	case Symbol:
		*out = append(*out, drawCmd{kind: cmdGlyph, x: x, y: by, ch: v.Ch, size: size})

	case Text:
		*out = append(*out, drawCmd{kind: cmdText, x: x, y: by, text: v.S, size: size})

	case Space:
		// occupies width only

	case Row:
		gap := size * 0.12
		cx := x
		for i, child := range v.Children {
			if i > 0 {
				if isSpacedNode(child) || isSpacedNode(v.Children[i-1]) {
					cx += size * 0.2
				} else {
					cx += gap
				}
			}
			r.layout(child, size, cx, by, out)
			cx += r.measure(child, size).Width
		}

	case Frac:
		ns := size * 0.8
		nd := r.measure(v.Num, ns)
		dd := r.measure(v.Den, ns)
		ruleT, gap := size*0.05, size*0.25
		tw := math.Max(nd.Width, dd.Width) + size*0.3
		axis := by - size*0.22 // the math axis sits near half x-height

		*out = append(*out, drawCmd{kind: cmdHLine, x: x, y: axis, width: tw, thickness: ruleT})
		r.layout(v.Num, ns, x+(tw-nd.Width)/2, axis-gap-ruleT/2-nd.Descent, out)
		r.layout(v.Den, ns, x+(tw-dd.Width)/2, axis+gap+ruleT/2+dd.Ascent, out)

	case Sup:
		b := r.measure(v.Base, size)
		r.layout(v.Base, size, x, by, out)
		r.layout(v.Exp, size*0.65, x+b.Width+size*0.03, by-b.Ascent*0.5, out)

	case Sub:
		b := r.measure(v.Base, size)
		r.layout(v.Base, size, x, by, out)
		r.layout(v.Idx, size*0.65, x+b.Width+size*0.03, by+b.Descent+b.Ascent*0.2, out)

	case SubSup:
		b := r.measure(v.Base, size)
		sc := size * 0.65
		sx := x + b.Width + size*0.03
		r.layout(v.Base, size, x, by, out)
		r.layout(v.Upper, sc, sx, by-b.Ascent*0.5, out)
		r.layout(v.Lower, sc, sx, by+b.Descent+b.Ascent*0.2, out)

	case Sqrt:
		c := r.measure(v.Content, size)
		hookW, diagW := size*0.15, size*0.35
		rw := hookW + diagW
		ruleT, stroke := size*0.05, size*0.06

		barY := by - c.Ascent - size*0.3
		valleyY := by + c.Descent + size*0.1
		hookY := valleyY - (valleyY-barY)*0.25

		*out = append(*out,
			drawCmd{kind: cmdLine, x: x, y: hookY, x2: x + hookW, y2: valleyY, thickness: stroke * 0.7},
			drawCmd{kind: cmdLine, x: x + hookW, y: valleyY, x2: x + rw, y2: barY, thickness: stroke},
			drawCmd{kind: cmdHLine, x: x + rw, y: barY, width: c.Width + size*0.15, thickness: ruleT},
		)
		r.layout(v.Content, size, x+rw, by, out)

	case Overline:
		c := r.measure(v.Content, size)
		*out = append(*out, drawCmd{
			kind: cmdHLine, x: x, y: by - c.Ascent - size*0.1, width: c.Width, thickness: size * 0.05,
		})
		r.layout(v.Content, size, x, by, out)

	case Accent:
		c := r.measure(v.Content, size)
		r.layout(v.Content, size, x, by, out)
		as := size * 0.5
		aw := r.advance(r.faceAt(as), v.Ch)
		*out = append(*out, drawCmd{
			kind: cmdGlyph, x: x + (c.Width-aw)/2, y: by - c.Ascent - size*0.05,
			ch: v.Ch, size: as,
		})

	case Matrix:
		r.layoutGrid(v.Rows, v.Left, v.Right, size, x, by, out)

	case Cases:
		r.layoutGrid(v.Rows, '{', 0, size, x, by, out)

	case Delimited:
		c := r.measure(v.Content, size)
		ds := math.Min(c.Height()+size*0.2, size*2.5)
		dw := ds * 0.3
		pad := size * 0.12
		if v.Left != 0 {
			*out = append(*out, drawCmd{kind: cmdGlyph, x: x, y: by, ch: v.Left, size: ds})
		}
		r.layout(v.Content, size, x+dw+pad, by, out)
		if v.Right != 0 {
			*out = append(*out, drawCmd{
				kind: cmdGlyph, x: x + dw + pad + c.Width + pad, y: by, ch: v.Right, size: ds,
			})
		}
	}
}

func (r *Renderer) layoutGrid(rows [][]Node, left, right rune, size, x, by float64, out *[]drawCmd) {
	if len(rows) == 0 {
		return
	}
	colW, rowM, total := r.gridMetrics(rows, size)
	gapX, gapY := size*0.6, size*0.3

	cx := x
	if left != 0 {
		*out = append(*out, drawCmd{
			kind: cmdGlyph, x: cx, y: by, ch: left, size: r.delimSize(total, size),
		})
		cx += r.delimWidth(left, total, size)
	}
	cx += size * 0.1

	cy := by - total/2
	for i, row := range rows {
		ra, rd := rowM[i][0], rowM[i][1]
		cellX := cx
		for j, cell := range row {
			d := r.measure(cell, size)
			r.layout(cell, size, cellX+(colW[j]-d.Width)/2, cy+ra, out)
			cellX += colW[j] + gapX
		}
		cy += ra + rd + gapY
	}

	if right != 0 {
		contentW := 0.0
		for _, w := range colW {
			contentW += w
		}
		if len(colW) > 1 {
			contentW += gapX * float64(len(colW)-1)
		}
		*out = append(*out, drawCmd{
			kind: cmdGlyph, x: cx + contentW + size*0.1, y: by, ch: right,
			size: r.delimSize(total, size),
		})
	}
}

// ----------------------------------------------------------------- drawing --

// blend composites a colour onto the image at the given coverage.
func blend(img *image.RGBA, x, y int, c color.RGBA, alpha uint8) {
	b := img.Bounds()
	if x < b.Min.X || y < b.Min.Y || x >= b.Max.X || y >= b.Max.Y {
		return
	}
	a := float64(alpha) / 255
	inv := 1 - a
	i := img.PixOffset(x, y)
	img.Pix[i] = uint8(float64(c.R)*a + float64(img.Pix[i])*inv)
	img.Pix[i+1] = uint8(float64(c.G)*a + float64(img.Pix[i+1])*inv)
	img.Pix[i+2] = uint8(float64(c.B)*a + float64(img.Pix[i+2])*inv)
	img.Pix[i+3] = 255
}

func (r *Renderer) drawChar(img *image.RGBA, ch rune, x, y, size float64, c color.RGBA) {
	if !r.hasGlyph(ch) && ch != ' ' {
		drawPlaceholder(img, x, y, size, c)
		return
	}
	d := &font.Drawer{
		Dst: img, Src: image.NewUniform(c), Face: r.faceAt(size),
		Dot: fixed.Point26_6{
			X: fixed.Int26_6(math.Round(x * 64)),
			Y: fixed.Int26_6(math.Round(y * 64)),
		},
	}
	d.DrawString(string(ch))
}

func (r *Renderer) drawText(img *image.RGBA, text string, x, y, size float64, c color.RGBA) {
	d := &font.Drawer{
		Dst: img, Src: image.NewUniform(c), Face: r.faceAt(size),
		Dot: fixed.Point26_6{
			X: fixed.Int26_6(math.Round(x * 64)),
			Y: fixed.Int26_6(math.Round(y * 64)),
		},
	}
	d.DrawString(text)
}

func drawHLine(img *image.RGBA, x, y, width, thickness float64, c color.RGBA) {
	ys := int(math.Round(y - thickness/2))
	ye := int(math.Ceil(y + thickness/2))
	xs := int(math.Round(x))
	xe := int(math.Round(x + width))
	for py := ys; py <= ye; py++ {
		for px := xs; px < xe; px++ {
			blend(img, px, py, c, 255)
		}
	}
}

// drawLine fills a thick segment, anti-aliased on the perpendicular distance.
func drawLine(img *image.RGBA, x1, y1, x2, y2, thickness float64, c color.RGBA) {
	dx, dy := x2-x1, y2-y1
	length := math.Hypot(dx, dy)
	if length < 0.5 {
		return
	}
	nx := -dy / length * thickness / 2
	ny := dx / length * thickness / 2

	minX := int(math.Floor(math.Min(math.Min(x1+nx, x1-nx), math.Min(x2+nx, x2-nx))))
	maxX := int(math.Ceil(math.Max(math.Max(x1+nx, x1-nx), math.Max(x2+nx, x2-nx))))
	minY := int(math.Floor(math.Min(math.Min(y1+ny, y1-ny), math.Min(y2+ny, y2-ny))))
	maxY := int(math.Ceil(math.Max(math.Max(y1+ny, y1-ny), math.Max(y2+ny, y2-ny))))

	for py := minY; py <= maxY; py++ {
		for px := minX; px <= maxX; px++ {
			fx, fy := float64(px)+0.5, float64(py)+0.5
			along := (fx-x1)*dx/length + (fy-y1)*dy/length
			perp := math.Abs((fx-x1)*(-dy)/length + (fy-y1)*dx/length)
			if along < -0.5 || along > length+0.5 || perp > thickness/2+0.5 {
				continue
			}
			edge := math.Max(0, math.Min(1, thickness/2+0.5-perp))
			blend(img, px, py, c, uint8(edge*255))
		}
	}
}

// drawPlaceholder outlines a box where the font has no glyph.
func drawPlaceholder(img *image.RGBA, x, y, size float64, c color.RGBA) {
	w, h := int(size*0.5), int(size*0.6)
	x0, y0 := int(x), int(y-size*0.5)
	for py := y0; py < y0+h; py++ {
		for px := x0; px < x0+w; px++ {
			if py == y0 || py == y0+h-1 || px == x0 || px == x0+w-1 {
				blend(img, px, py, c, 128)
			}
		}
	}
}

// RenderEquation lays out one equation and writes it as a PNG.
func (r *Renderer) RenderEquation(n Node, theme Theme, fontSize, scale float64, out string) error {
	px := fontSize * scale
	padding := 16 * scale

	dims := r.measure(n, px)
	w := max(int(dims.Width+padding*2), 1)
	h := max(int(dims.Height()+padding*2), 1)

	img := image.NewRGBA(image.Rect(0, 0, w, h))
	bg := theme.bg()
	for i := 0; i < len(img.Pix); i += 4 {
		img.Pix[i], img.Pix[i+1], img.Pix[i+2], img.Pix[i+3] = bg.R, bg.G, bg.B, bg.A
	}

	var cmds []drawCmd
	r.layout(n, px, padding, padding+dims.Ascent, &cmds)

	fg := theme.fg()
	for _, c := range cmds {
		switch c.kind {
		case cmdGlyph:
			r.drawChar(img, c.ch, c.x, c.y, c.size, fg)
		case cmdText:
			r.drawText(img, c.text, c.x, c.y, c.size, fg)
		case cmdHLine:
			drawHLine(img, c.x, c.y, c.width, c.thickness, fg)
		case cmdLine:
			drawLine(img, c.x, c.y, c.x2, c.y2, c.thickness, fg)
		}
	}

	f, err := os.Create(out)
	if err != nil {
		return err
	}
	defer f.Close()
	return png.Encode(f, img)
}
