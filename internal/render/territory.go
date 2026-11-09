package render

import (
	_ "embed"
	"image/color"

	"github.com/hajimehoshi/ebiten/v2"

	"aftermath/internal/sim"
	"aftermath/internal/world"
)

//go:embed territory.kage
var territoryShaderSrc []byte

// fieldScale é a resolução do campo de controle, em texels por tile.
const fieldScale = 2

// TerritoryLayer desenha as zonas seguras com fronteiras orgânicas.
//
// O território (sim.Territory, um dono por tile) vira um campo de controle
// suavizado: uma textura pequena com um canal por facção humana. Ela só é
// refeita quando o território muda (Territory.Version). A cada quadro, um
// shader amplia o campo e desenha preenchimento e fronteira.
type TerritoryLayer struct {
	shader  *ebiten.Shader
	field   *ebiten.Image
	version int
}

func NewTerritoryLayer() *TerritoryLayer {
	sh, err := ebiten.NewShader(territoryShaderSrc)
	if err != nil {
		panic(err) // shader embutido: erro aqui é bug de programação
	}
	return &TerritoryLayer{shader: sh, version: -1}
}

// Draw desenha as zonas. highlight realça a fronteira de uma facção
// (Neutral = nenhuma).
func (l *TerritoryLayer) Draw(dst *ebiten.Image, cam *Camera, t *sim.Territory, highlight sim.Faction) {
	if l.field == nil || l.version != t.Version {
		pix := BuildControlField(t)
		if l.field == nil {
			l.field = ebiten.NewImage(t.W*fieldScale, t.H*fieldScale)
		}
		l.field.WritePixels(pix)
		l.version = t.Version
	}
	w, h := l.field.Bounds().Dx(), l.field.Bounds().Dy()
	op := &ebiten.DrawRectShaderOptions{}
	op.Images[0] = l.field
	scale := cam.Zoom * world.TileSize / fieldScale
	op.GeoM.Scale(scale, scale)
	ox, oy := cam.Offset()
	op.GeoM.Translate(ox, oy)
	hl := [2]float32{}
	switch highlight {
	case sim.Government:
		hl[0] = 1
	case sim.Rebels:
		hl[1] = 1
	}
	op.Uniforms = map[string]any{
		"GovColor":       colorVec(FactionColor(sim.Government)),
		"RebColor":       colorVec(FactionColor(sim.Rebels)),
		"TexelsPerPixel": float32(1 / scale),
		"LineWidth":      float32(2),
		"FillAlpha":      float32(0.16),
		"Highlight":      hl[:],
	}
	dst.DrawRectShader(w, h, l.shader, op)
}

func colorVec(c color.RGBA) []float32 {
	return []float32{float32(c.R) / 255, float32(c.G) / 255, float32(c.B) / 255, 1}
}

// BuildControlField gera os pixels RGBA do campo de controle: R = governo,
// G = rebeldes, em fieldScale texels por tile, suavizados por dois passes de
// desfoque de caixa. O desfoque arredonda os cantos dos tiles; a curva de
// nível 0,5 vira a fronteira orgânica. Go puro, testável sem janela.
func BuildControlField(t *sim.Territory) []byte {
	fw, fh := t.W*fieldScale, t.H*fieldScale
	gov := make([]float32, fw*fh)
	reb := make([]float32, fw*fh)
	for y := 0; y < fh; y++ {
		for x := 0; x < fw; x++ {
			switch t.At(x/fieldScale, y/fieldScale) {
			case sim.Government:
				gov[y*fw+x] = 1
			case sim.Rebels:
				reb[y*fw+x] = 1
			}
		}
	}
	tmp := make([]float32, fw*fh)
	for pass := 0; pass < 2; pass++ {
		boxBlur(gov, tmp, fw, fh, 2)
		boxBlur(reb, tmp, fw, fh, 2)
	}
	pix := make([]byte, fw*fh*4)
	for i := range gov {
		pix[i*4] = uint8(gov[i]*255 + 0.5)
		pix[i*4+1] = uint8(reb[i]*255 + 0.5)
		pix[i*4+3] = 255
	}
	return pix
}

// boxBlur aplica um desfoque de caixa separável de raio r (bordas estendidas).
func boxBlur(v, tmp []float32, w, h, r int) {
	n := float32(2*r + 1)
	at := func(i, lo, hi int) int { return max(lo, min(hi, i)) }
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			var s float32
			for k := -r; k <= r; k++ {
				s += v[y*w+at(x+k, 0, w-1)]
			}
			tmp[y*w+x] = s / n
		}
	}
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			var s float32
			for k := -r; k <= r; k++ {
				s += tmp[at(y+k, 0, h-1)*w+x]
			}
			v[y*w+x] = s / n
		}
	}
}
