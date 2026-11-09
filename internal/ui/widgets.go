package ui

import (
	"image"
	"image/color"

	"github.com/hajimehoshi/ebiten/v2"
	"github.com/hajimehoshi/ebiten/v2/text/v2"
	"github.com/hajimehoshi/ebiten/v2/vector"

	"aftermath/internal/sim"
)

// button desenha um botão com rótulo centralizado.
func (u *UI) button(dst *ebiten.Image, r image.Rectangle, label string, mouse image.Point, enabled, primary bool) {
	if dst == nil {
		return
	}
	c := colButton
	switch {
	case !enabled:
		c = colDisabled
	case primary && mouse.In(r):
		c = color.RGBA{96, 128, 180, 255}
	case primary:
		c = colButtonOn
	case mouse.In(r):
		c = colButtonHover
	}
	fillRect(dst, r, c)
	strokeRect(dst, r, 1, colPanelBorder)
	tc := colText
	if !enabled {
		tc = colMuted
	}
	face := u.theme.Face(14, primary)
	_, h := text.Measure(label, face, 0)
	drawText(dst, label, face, float64(r.Min.X+r.Dx()/2), float64(r.Min.Y)+(float64(r.Dy())-h)/2, tc, text.AlignCenter)
}

var resourceColors = [sim.NumResources]color.RGBA{
	sim.Food:      {120, 186, 80, 255},
	sim.Materials: {170, 130, 90, 255},
	sim.Fuel:      {230, 140, 50, 255},
	sim.Medicine:  {230, 230, 230, 255},
	sim.Ammo:      {220, 190, 70, 255},
}

// resourceIcon desenha um ícone simples de s×s pixels para o recurso.
func resourceIcon(dst *ebiten.Image, r sim.Resource, x, y, s float32) {
	if dst == nil {
		return
	}
	c := resourceColors[r]
	dark := color.RGBA{c.R / 3, c.G / 3, c.B / 3, 255}
	switch r {
	case sim.Food: // maçã: círculo com folha
		vector.FillCircle(dst, x+s/2, y+s*0.58, s*0.4, c, true)
		vector.FillRect(dst, x+s*0.5, y, s*0.12, s*0.25, dark, false)
	case sim.Materials: // tijolos
		vector.FillRect(dst, x, y+s*0.15, s, s*0.7, c, false)
		vector.StrokeLine(dst, x, y+s/2, x+s, y+s/2, 1, dark, false)
		vector.StrokeLine(dst, x+s/2, y+s*0.15, x+s/2, y+s/2, 1, dark, false)
		vector.StrokeLine(dst, x+s/4, y+s/2, x+s/4, y+s*0.85, 1, dark, false)
	case sim.Fuel: // galão
		vector.FillRect(dst, x+s*0.15, y+s*0.2, s*0.7, s*0.8, c, false)
		vector.FillRect(dst, x+s*0.55, y, s*0.2, s*0.25, c, false)
	case sim.Medicine: // cruz vermelha em caixa branca
		vector.FillRect(dst, x, y, s, s, c, false)
		red := color.RGBA{200, 40, 40, 255}
		vector.FillRect(dst, x+s*0.4, y+s*0.15, s*0.2, s*0.7, red, false)
		vector.FillRect(dst, x+s*0.15, y+s*0.4, s*0.7, s*0.2, red, false)
	case sim.Ammo: // dois cartuchos
		for _, ox := range []float32{0.15, 0.55} {
			vector.FillRect(dst, x+s*ox, y+s*0.3, s*0.3, s*0.7, c, false)
			vector.FillCircle(dst, x+s*(ox+0.15), y+s*0.3, s*0.15, color.RGBA{190, 120, 60, 255}, true)
		}
	}
}

// levelPips desenha "■■□□□" para o nível atual.
func levelPips(dst *ebiten.Image, x, y float32, level, maxLevel int) {
	if dst == nil {
		return
	}
	for i := 0; i < maxLevel; i++ {
		c := colBarBack
		if i < level {
			c = colAccent
		}
		vector.FillRect(dst, x+float32(i)*16, y, 12, 12, c, false)
	}
}

// playIcon desenha um triângulo apontando para a direita.
func playIcon(dst *ebiten.Image, x, y, s float32, c color.Color) {
	if dst == nil {
		return
	}
	var p vector.Path
	p.MoveTo(x, y)
	p.LineTo(x+s*0.85, y+s/2)
	p.LineTo(x, y+s)
	p.Close()
	op := &vector.DrawPathOptions{AntiAlias: true}
	op.ColorScale.ScaleWithColor(c)
	vector.FillPath(dst, &p, nil, op)
}

// pauseIcon desenha duas barras verticais.
func pauseIcon(dst *ebiten.Image, x, y, s float32, c color.Color) {
	if dst == nil {
		return
	}
	vector.FillRect(dst, x, y, s*0.35, s, c, false)
	vector.FillRect(dst, x+s*0.6, y, s*0.35, s, c, false)
}

// progress desenha uma barra de progresso com texto à direita.
func (u *UI) progress(dst *ebiten.Image, x0, x1, y float64, frac float64, label string) {
	bar(dst, x0, y+4, x1-x0-110, 10, frac, colAccent)
	drawText(dst, label, u.theme.Face(13, false), x1, y, colText, text.AlignEnd)
}
