// Package ui desenha a interface: barra superior, painéis e rótulos do mapa.
// É uma UI de modo imediato mínima, sem framework.
package ui

import (
	"bytes"
	"fmt"
	"image"
	"image/color"
	"math"
	"strings"

	"github.com/hajimehoshi/ebiten/v2"
	"github.com/hajimehoshi/ebiten/v2/text/v2"
	"github.com/hajimehoshi/ebiten/v2/vector"
	"golang.org/x/image/font/gofont/gobold"
	"golang.org/x/image/font/gofont/goregular"
)

// Cores da interface (pré-multiplicadas quando translúcidas).
var (
	colPanel       = color.RGBA{14, 16, 18, 228}
	colPanelBorder = color.RGBA{72, 78, 82, 255}
	colText        = color.RGBA{232, 230, 222, 255}
	colMuted       = color.RGBA{150, 150, 140, 255}
	colAccent      = color.RGBA{240, 150, 40, 255}
	colButton      = color.RGBA{34, 38, 42, 255}
	colButtonHover = color.RGBA{52, 58, 64, 255}
	colButtonOn    = color.RGBA{70, 96, 140, 255}
	colBarBack     = color.RGBA{40, 42, 44, 255}
)

// Cores de estado.
var (
	colGood     = color.RGBA{110, 200, 110, 255}
	colBad      = color.RGBA{230, 90, 80, 255}
	colDisabled = color.RGBA{60, 62, 64, 255}
)

// Theme guarda as fontes já carregadas.
type Theme struct {
	regular, bold *text.GoTextFaceSource
	faces         map[faceKey]*text.GoTextFace
}

type faceKey struct {
	size float64
	bold bool
}

func NewTheme() *Theme {
	load := func(ttf []byte) *text.GoTextFaceSource {
		s, err := text.NewGoTextFaceSource(bytes.NewReader(ttf))
		if err != nil {
			panic(err) // fonte embutida; só falha se o binário estiver corrompido
		}
		return s
	}
	return &Theme{regular: load(goregular.TTF), bold: load(gobold.TTF), faces: map[faceKey]*text.GoTextFace{}}
}

// Face devolve uma fonte no tamanho pedido (em pixels).
func (t *Theme) Face(size float64, bold bool) *text.GoTextFace {
	k := faceKey{size, bold}
	if f, ok := t.faces[k]; ok {
		return f
	}
	src := t.regular
	if bold {
		src = t.bold
	}
	f := &text.GoTextFace{Source: src, Size: size}
	t.faces[k] = f
	return f
}

// drawText escreve s com o canto superior em (x, y), alinhado conforme align.
func drawText(dst *ebiten.Image, s string, face text.Face, x, y float64, c color.Color, align text.Align) {
	if dst == nil { // modo de medição: só calcula o layout
		return
	}
	op := &text.DrawOptions{}
	op.GeoM.Translate(x, y)
	op.ColorScale.ScaleWithColor(c)
	op.PrimaryAlign = align
	text.Draw(dst, s, face, op)
}

// drawTextShadow escreve com uma sombra escura, para legibilidade sobre o mapa.
func drawTextShadow(dst *ebiten.Image, s string, face text.Face, x, y float64, c color.Color, align text.Align) {
	drawText(dst, s, face, x+1.5, y+1.5, color.RGBA{0, 0, 0, 200}, align)
	drawText(dst, s, face, x, y, c, align)
}

func textWidth(s string, face text.Face) float64 {
	w, _ := text.Measure(s, face, 0)
	return w
}

func fillRect(dst *ebiten.Image, r image.Rectangle, c color.Color) {
	if dst == nil { // modo de medição: só calcula o layout
		return
	}
	vector.FillRect(dst, float32(r.Min.X), float32(r.Min.Y), float32(r.Dx()), float32(r.Dy()), c, false)
}

func strokeRect(dst *ebiten.Image, r image.Rectangle, w float32, c color.Color) {
	if dst == nil { // modo de medição: só calcula o layout
		return
	}
	vector.StrokeRect(dst, float32(r.Min.X)+w/2, float32(r.Min.Y)+w/2, float32(r.Dx())-w, float32(r.Dy())-w, w, c, false)
}

func panel(dst *ebiten.Image, r image.Rectangle) {
	fillRect(dst, r, colPanel)
	strokeRect(dst, r, 1, colPanelBorder)
}

// bar desenha uma barra de progresso preenchida na fração frac (0..1).
func bar(dst *ebiten.Image, x, y, w, h float64, frac float64, c color.Color) {
	if dst == nil { // modo de medição: só calcula o layout
		return
	}
	frac = max(0, min(1, frac))
	vector.FillRect(dst, float32(x), float32(y), float32(w), float32(h), colBarBack, false)
	vector.FillRect(dst, float32(x), float32(y), float32(w*frac), float32(h), c, false)
}

// wrap quebra s em linhas que cabem em width pixels.
func wrap(s string, face text.Face, width float64) []string {
	var lines []string
	line := ""
	for _, w := range strings.Fields(s) {
		try := w
		if line != "" {
			try = line + " " + w
		}
		if line != "" && textWidth(try, face) > width {
			lines = append(lines, line)
			line = w
			continue
		}
		line = try
	}
	if line != "" {
		lines = append(lines, line)
	}
	return lines
}

// fmtSigned formata um saldo com sinal e vírgula decimal (ex.: "+4,5").
func fmtSigned(v float64) string {
	if math.Abs(v) < 0.05 {
		return "0"
	}
	return strings.Replace(fmt.Sprintf("%+.1f", v), ".", ",", 1)
}

// fmtAmount formata uma quantidade inteira.
func fmtAmount(v float64) string { return fmt.Sprintf("%.0f", math.Floor(v+1e-9)) }

// signColor devolve verde para positivo, vermelho para negativo.
func signColor(v float64) color.Color {
	switch {
	case v > 0.05:
		return colGood
	case v < -0.05:
		return colBad
	}
	return colMuted
}

// roundTo arredonda para o múltiplo de step mais próximo (estimativas).
func roundTo(v float64, step int) int { return int(math.Round(v/float64(step))) * step }
