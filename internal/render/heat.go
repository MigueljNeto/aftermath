package render

import (
	"github.com/hajimehoshi/ebiten/v2"

	"aftermath/internal/sim"
	"aftermath/internal/world"
)

// HeatLayer desenha a densidade de infectados como um mapa de calor suave:
// uma textura de uma célula por pixel, ampliada com filtro linear. Só é
// refeita quando as contagens mudam (Infestation.Version).
type HeatLayer struct {
	img     *ebiten.Image
	version int
}

func NewHeatLayer() *HeatLayer { return &HeatLayer{version: -1} }

// HeatPixels gera os pixels RGBA (pré-multiplicados) do calor. Go puro.
func HeatPixels(inf *sim.Infestation) []byte {
	pix := make([]byte, len(inf.Count)*4)
	ref := float64(sim.CellTiles*sim.CellTiles) * sim.MaxInfectedPerTile
	for i, n := range inf.Count {
		v := min(1, n/ref)
		c := InfectionColor(v)
		a := 0.55 * v
		pix[i*4] = uint8(float64(c.R) * a)
		pix[i*4+1] = uint8(float64(c.G) * a)
		pix[i*4+2] = uint8(float64(c.B) * a)
		pix[i*4+3] = uint8(255 * a)
	}
	return pix
}

func (h *HeatLayer) Draw(dst *ebiten.Image, cam *Camera, inf *sim.Infestation) {
	if h.img == nil {
		h.img = ebiten.NewImage(inf.CW, inf.CH)
	}
	if h.version != inf.Version {
		h.img.WritePixels(HeatPixels(inf))
		h.version = inf.Version
	}
	op := &ebiten.DrawImageOptions{Filter: ebiten.FilterLinear}
	s := cam.Zoom * world.TileSize * sim.CellTiles
	op.GeoM.Scale(s, s) // o centro de cada pixel cai no centro da sua célula
	ox, oy := cam.Offset()
	op.GeoM.Translate(ox, oy)
	dst.DrawImage(h.img, op)
}
