package render

import (
	"image/color"
	"math"

	"github.com/hajimehoshi/ebiten/v2"
	"github.com/hajimehoshi/ebiten/v2/vector"

	"aftermath/internal/sim"
	"aftermath/internal/world"
)

// MapMode escolhe a informação sobreposta ao mapa.
type MapMode uint8

const (
	ModeTerritory MapMode = iota // zonas seguras das facções
	ModeInfection                // calor da infecção
	ModeSatellite                // só o mapa
	NumMapModes
)

var modeNames = [...]string{"Território", "Infecção", "Satélite"}

func (m MapMode) String() string { return modeNames[m] }

// FactionColor é a cor de identificação de cada facção.
func FactionColor(f sim.Faction) color.RGBA {
	switch f {
	case sim.Government:
		return color.RGBA{64, 120, 230, 255}
	case sim.Rebels:
		return color.RGBA{214, 58, 48, 255}
	case sim.Infected:
		return color.RGBA{132, 178, 40, 255}
	default:
		return color.RGBA{170, 170, 160, 255}
	}
}

// InfectionColor vai de amarelo-esverdeado (baixa) a vermelho-escuro (crítica).
func InfectionColor(v float64) color.RGBA {
	v = math.Max(0, math.Min(1, v))
	lerp := func(a, b float64) uint8 { return uint8(a + (b-a)*v) }
	return color.RGBA{lerp(200, 150), lerp(200, 20), lerp(60, 30), 255}
}

func withAlpha(c color.RGBA, a float64) color.RGBA {
	// cores pré-multiplicadas, como o Ebitengine espera
	return color.RGBA{uint8(float64(c.R) * a), uint8(float64(c.G) * a), uint8(float64(c.B) * a), uint8(255 * a)}
}

// OverlayView reúne o que a sobreposição precisa saber.
type OverlayView struct {
	City      *world.City
	State     *sim.State
	Cam       *Camera
	Territory *TerritoryLayer
	Heat      *HeatLayer
	Mode      MapMode
	Sel       Highlight // destaque da seleção
	Hover     Highlight // destaque discreto do que está sob o cursor
	Time      float64   // segundos, para animações
}

// Highlight descreve o destaque de uma seleção sobre o mapa, sem saber o
// que foi selecionado: um bairro (contorno pontilhado), a fronteira de uma
// facção (realçada no shader) ou um círculo (unidade, grupo de infectados).
type Highlight struct {
	District  world.DistrictID
	ZoneOwner sim.Faction
	Circle    bool
	CX, CY, R float64 // em tiles
	HasArea   bool
	Area      world.Rect // em tiles; desenhada como o círculo que a envolve
	Color     color.RGBA
	Route     bool    // desenha uma linha tracejada até o destino
	TX, TY    float64 // destino, em tiles
}

// screenRect converte um retângulo de tiles em tela.
func screenRect(cam *Camera, r world.Rect) (x, y, w, h float32) {
	x0, y0 := cam.WorldToScreen(float64(r.X*world.TileSize), float64(r.Y*world.TileSize))
	x1, y1 := cam.WorldToScreen(float64((r.X+r.W)*world.TileSize), float64((r.Y+r.H)*world.TileSize))
	return float32(x0), float32(y0), float32(x1 - x0), float32(y1 - y0)
}

// DrawOverlay pinta a camada do modo de mapa e o destaque da seleção.
func DrawOverlay(dst *ebiten.Image, v OverlayView) {
	switch v.Mode {
	case ModeTerritory:
		hl := v.Sel.ZoneOwner
		if hl == sim.Neutral {
			hl = v.Hover.ZoneOwner
		}
		v.Territory.Draw(dst, v.Cam, v.State.Territory, hl)
	case ModeInfection:
		v.Heat.Draw(dst, v.Cam, v.State.Infestation)
	}
	drawCombat(dst, v)
	drawHighlight(dst, v.Cam, v.City, v.Hover, 0.45, 1.5)
	drawHighlight(dst, v.Cam, v.City, v.Sel, 0.75+0.25*math.Sin(v.Time*4), 2.5)
}

// drawCombat marca onde há luta: unidades engajadas com humanos e hordas
// atacando ganham um anel laranja pulsante (visível em qualquer modo).
func drawCombat(dst *ebiten.Image, v OverlayView) {
	a := 0.5 + 0.4*math.Sin(v.Time*6)
	c := withAlpha(color.RGBA{240, 150, 40, 255}, a)
	ring := func(x, y, r float64) {
		sx, sy := v.Cam.WorldToScreen(x*world.TileSize, y*world.TileSize)
		vector.StrokeCircle(dst, float32(sx), float32(sy), float32(r*world.TileSize*v.Cam.Zoom)+3, 2, c, true)
	}
	for _, u := range v.State.Units {
		if u.Engaged != sim.Neutral && u.Soldiers > 0 {
			ring(u.X, u.Y, sim.UnitRadius(u.Soldiers))
		}
	}
	for _, h := range v.State.Hordes {
		if h.State == sim.HordeAttacking {
			ring(h.X, h.Y, sim.HordeRadius(h.Count))
		}
	}
}

func drawHighlight(dst *ebiten.Image, cam *Camera, c *world.City, h Highlight, alpha float64, width float32) {
	// Bairros são divisões administrativas: só um contorno pontilhado discreto.
	if d := c.District(h.District); d != nil {
		x, y, w, hh := screenRect(cam, d.Bounds)
		drawDashedRect(dst, x+1, y+1, w-2, hh-2, withAlpha(color.RGBA{255, 255, 255, 255}, alpha*0.8))
	}
	cx, cy, r := h.CX, h.CY, h.R
	if h.HasArea {
		cx = float64(h.Area.X) + float64(h.Area.W)/2
		cy = float64(h.Area.Y) + float64(h.Area.H)/2
		r = math.Hypot(float64(h.Area.W), float64(h.Area.H)) / 2 * 0.8
	}
	if h.Route {
		sx, sy := cam.WorldToScreen(h.CX*world.TileSize, h.CY*world.TileSize)
		ex, ey := cam.WorldToScreen(h.TX*world.TileSize, h.TY*world.TileSize)
		drawDashed(dst, sx, sy, ex, ey, withAlpha(h.Color, alpha))
		vector.StrokeCircle(dst, float32(ex), float32(ey), 5, 2, withAlpha(h.Color, alpha), true)
	}
	if h.Circle || h.HasArea {
		sx, sy := cam.WorldToScreen(cx*world.TileSize, cy*world.TileSize)
		sr := float32(r * world.TileSize * cam.Zoom)
		vector.StrokeCircle(dst, float32(sx), float32(sy), sr+2, width+2, withAlpha(color.RGBA{0, 0, 0, 255}, alpha*0.5), true)
		vector.StrokeCircle(dst, float32(sx), float32(sy), sr+2, width, withAlpha(h.Color, alpha), true)
	}
}

func drawDashedRect(dst *ebiten.Image, x, y, w, h float32, c color.RGBA) {
	x0, y0, x1, y1 := float64(x), float64(y), float64(x+w), float64(y+h)
	drawDashed(dst, x0, y0, x1, y0, c)
	drawDashed(dst, x1, y0, x1, y1, c)
	drawDashed(dst, x1, y1, x0, y1, c)
	drawDashed(dst, x0, y1, x0, y0, c)
}

func drawDashed(dst *ebiten.Image, x0, y0, x1, y1 float64, c color.RGBA) {
	length := math.Hypot(x1-x0, y1-y0)
	if length == 0 {
		return
	}
	const dash, gap = 6.0, 6.0
	dx, dy := (x1-x0)/length, (y1-y0)/length
	for s := 0.0; s < length; s += dash + gap {
		e := math.Min(s+dash, length)
		vector.StrokeLine(dst, float32(x0+dx*s), float32(y0+dy*s), float32(x0+dx*e), float32(y0+dy*e), 1.5, c, true)
	}
}
