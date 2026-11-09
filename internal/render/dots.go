package render

import (
	"image"
	"image/color"
	"math"
	"math/rand"

	"github.com/hajimehoshi/ebiten/v2"

	"aftermath/internal/sim"
	"aftermath/internal/world"
)

// InfectedPerDot é quantos infectados cada ponto verde representa.
const InfectedPerDot = 1.0

// Dots desenha infectados e soldados como milhares de pontos.
//
// Modelo híbrido: a simulação é coletiva (contagem por célula, hordas e
// unidades com posição), e esta camada mantém partículas puramente visuais
// ligadas a cada grupo da simulação. A quantidade de partículas segue os
// dados (1 ponto = InfectedPerDot infectados; 1 ponto = 1 soldado); as
// posições exatas são só apresentação.
//
// Dois tipos de grupo:
//   - fixos (células de infestação): partículas em coordenadas do mundo,
//     vagando dentro da área da célula;
//   - móveis (unidades e hordas): partículas em coordenadas relativas ao
//     centro do grupo, que desliza suavemente até a posição da simulação.
//     Assim o grupo inteiro se desloca junto, em qualquer velocidade de jogo.
type Dots struct {
	city   *world.City
	rng    *rand.Rand
	cells  []dotGroup        // um grupo por célula de infestação
	units  map[int]*dotGroup // um grupo por unidade militar (chave: Unit.ID)
	hordes map[int]*dotGroup // um grupo por horda (chave: Horde.ID)
	areas  [][]world.Point   // tiles onde os infectados de cada célula podem estar
	terrV  int               // versão do território usada para calcular as áreas
	terr   *sim.Territory    // território atual

	tex      *ebiten.Image // disco branco suave, compartilhado por todos os pontos
	vertices []ebiten.Vertex
	indices  []uint32
}

type dotKind uint8

const (
	dotInfected dotKind = iota
	dotGov
	dotRebel
)

type particle struct {
	x, y   float32 // posição (no mundo, ou relativa ao centro nos grupos móveis), em pixels
	tx, ty float32 // destino atual, no mesmo sistema
	speed  float32 // pixels por segundo
	wait   float32 // segundos parado antes do próximo destino
}

type dotGroup struct {
	kind  dotKind
	parts []particle
	// Grupos móveis: centro alvo (tiles), centro desenhado (pixels), raio (tiles).
	moving         bool
	cx, cy, radius float64
	px, py         float32
	faction        sim.Faction
	seen           bool
}

func NewDots(c *world.City, seed int64) *Dots {
	return &Dots{city: c, rng: rand.New(rand.NewSource(seed)),
		units: map[int]*dotGroup{}, hordes: map[int]*dotGroup{}, terrV: -1}
}

// Count devolve quantos pontos existem (para depuração e testes).
func (d *Dots) Count() (infected, soldiers int) {
	for i := range d.cells {
		infected += len(d.cells[i].parts)
	}
	for _, g := range d.hordes {
		infected += len(g.parts)
	}
	for _, g := range d.units {
		soldiers += len(g.parts)
	}
	return
}

// Sync ajusta a quantidade de partículas aos dados da simulação: cria ou
// remove pontos onde a contagem mudou.
func (d *Dots) Sync(s *sim.State) {
	inf := s.Infestation
	d.terr = s.Territory
	if d.cells == nil {
		d.cells = make([]dotGroup, len(inf.Count))
	}
	if d.terrV != s.Territory.Version {
		d.buildAreas(s)
	}
	for i := range d.cells {
		g := &d.cells[i]
		want := int(math.Round(inf.Count[i] / InfectedPerDot))
		if len(d.areas[i]) == 0 {
			want = 0
		}
		d.resize(g, want, func() (float32, float32) { return d.cellTarget(i) }, 4, 9)
	}

	for _, g := range d.units {
		g.seen = false
	}
	for i := range s.Units {
		u := &s.Units[i]
		kind := dotGov
		if u.Faction == sim.Rebels {
			kind = dotRebel
		}
		g := d.movingGroup(d.units, u.ID, kind, u.X, u.Y)
		g.faction, g.radius = u.Faction, sim.UnitRadius(u.Soldiers)
		d.resize(g, u.Soldiers, func() (float32, float32) { return d.discTarget(g) }, 6, 12)
	}
	prune(d.units)

	for _, g := range d.hordes {
		g.seen = false
	}
	for i := range s.Hordes {
		h := &s.Hordes[i]
		g := d.movingGroup(d.hordes, h.ID, dotInfected, h.X, h.Y)
		g.faction, g.radius = sim.Infected, sim.HordeRadius(h.Count)
		d.resize(g, int(math.Round(h.Count/InfectedPerDot)), func() (float32, float32) { return d.discTarget(g) }, 5, 10)
	}
	prune(d.hordes)
}

// movingGroup devolve (criando se preciso) o grupo móvel e atualiza seu centro alvo.
func (d *Dots) movingGroup(m map[int]*dotGroup, id int, kind dotKind, x, y float64) *dotGroup {
	g := m[id]
	if g == nil {
		g = &dotGroup{kind: kind, moving: true, px: float32(x * world.TileSize), py: float32(y * world.TileSize)}
		m[id] = g
	}
	g.seen = true
	g.cx, g.cy = x, y
	return g
}

func prune(m map[int]*dotGroup) {
	for id, g := range m {
		if !g.seen {
			delete(m, id)
		}
	}
}

// resize cria ou remove partículas do grupo até chegar a want.
func (d *Dots) resize(g *dotGroup, want int, target func() (float32, float32), minSpeed, maxSpeed float32) {
	if len(g.parts) > want {
		g.parts = g.parts[:want]
	}
	for len(g.parts) < want {
		x, y := target()
		tx, ty := target()
		g.parts = append(g.parts, particle{
			x: x, y: y, tx: tx, ty: ty,
			speed: minSpeed + d.rng.Float32()*(maxSpeed-minSpeed),
			wait:  d.rng.Float32() * 2,
		})
	}
}

// buildAreas lista, para cada célula, os tiles onde seus infectados podem
// circular: a célula expandida em 2 tiles (para as manchas não parecerem
// quadriculadas), fora das zonas seguras. Ruas, pátios e praças entram
// sempre; prédios entram em parte (os infectados também ocupam construções).
func (d *Dots) buildAreas(s *sim.State) {
	inf := s.Infestation
	d.areas = make([][]world.Point, len(inf.Count))
	for i := range d.areas {
		r := inf.CellRect(i)
		for y := r.Y - 2; y < r.Y+r.H+2; y++ {
			for x := r.X - 2; x < r.X+r.W+2; x++ {
				if !d.city.InBounds(x, y) || s.Territory.At(x, y).Human() {
					continue
				}
				if d.city.At(x, y) == world.Building && (x+y)%3 != 0 {
					continue
				}
				d.areas[i] = append(d.areas[i], world.Point{X: x, Y: y})
			}
		}
	}
	d.terrV = s.Territory.Version
	// Partículas que ficaram dentro de território humano escolhem novo destino.
	for i := range d.cells {
		for k := range d.cells[i].parts {
			p := &d.cells[i].parts[k]
			if len(d.areas[i]) > 0 && d.owner(p.tx, p.ty).Human() {
				p.tx, p.ty = d.cellTarget(i)
			}
		}
	}
}

func (d *Dots) owner(x, y float32) sim.Faction {
	return d.terr.At(int(math.Floor(float64(x)/world.TileSize)), int(math.Floor(float64(y)/world.TileSize)))
}

func (d *Dots) cellTarget(i int) (float32, float32) {
	a := d.areas[i]
	p := a[d.rng.Intn(len(a))]
	return float32(p.X*world.TileSize) + d.rng.Float32()*world.TileSize,
		float32(p.Y*world.TileSize) + d.rng.Float32()*world.TileSize
}

// discTarget sorteia uma posição relativa dentro do raio do grupo móvel.
// Soldados preferem pontos dentro do território da própria facção.
func (d *Dots) discTarget(g *dotGroup) (float32, float32) {
	var ox, oy float64
	for try := 0; try < 8; try++ {
		ang := d.rng.Float64() * 2 * math.Pi
		r := math.Sqrt(d.rng.Float64()) * g.radius // uniforme no disco
		ox, oy = math.Cos(ang)*r, math.Sin(ang)*r
		if g.faction == sim.Infected || d.terr == nil ||
			d.terr.At(int(math.Floor(g.cx+ox)), int(math.Floor(g.cy+oy))) == g.faction {
			break
		}
	}
	return float32(ox * world.TileSize), float32(oy * world.TileSize)
}

// Update move as partículas e os centros dos grupos móveis. dt é o tempo real
// do quadro; pace multiplica a velocidade (0 com o jogo pausado: tudo congela).
func (d *Dots) Update(s *sim.State, dt, pace float64) {
	d.terr = s.Territory
	step := float32(dt * pace)
	if step == 0 {
		return
	}
	for i := range d.cells {
		g := &d.cells[i]
		for k := range g.parts {
			d.move(&g.parts[k], step, func() (float32, float32) { return d.cellTarget(i) })
		}
	}
	follow := float32(1 - math.Exp(-float64(step)*5)) // centro alcança o alvo suavemente
	for _, m := range []map[int]*dotGroup{d.units, d.hordes} {
		for _, g := range m {
			g.px += (float32(g.cx*world.TileSize) - g.px) * follow
			g.py += (float32(g.cy*world.TileSize) - g.py) * follow
			for k := range g.parts {
				d.move(&g.parts[k], step, func() (float32, float32) { return d.discTarget(g) })
			}
		}
	}
}

func (d *Dots) move(p *particle, step float32, next func() (float32, float32)) {
	if p.wait > 0 {
		p.wait -= step
		return
	}
	dx, dy := p.tx-p.x, p.ty-p.y
	dist := float32(math.Sqrt(float64(dx*dx + dy*dy)))
	adv := p.speed * step
	if dist <= adv {
		p.x, p.y = p.tx, p.ty
		p.tx, p.ty = next()
		p.wait = d.rng.Float32() * 2.5
		return
	}
	p.x += dx / dist * adv
	p.y += dy / dist * adv
}

// Aparência por tipo de ponto.
var (
	colInfectedDot = color.RGBA{140, 235, 70, 255}
	colGovDot      = color.RGBA{90, 160, 255, 255}
	colRebelDot    = color.RGBA{255, 90, 75, 255}
	colHalo        = color.RGBA{10, 12, 16, 255}
)

// dotStyle calcula tamanho (px de tela), opacidade e amostragem para o zoom.
// Afastado: pontos mínimos de ~2,2 px e semitransparentes, que se sobrepõem
// em manchas; muito afastado, só uma fração dos infectados, um pouco maiores.
// Aproximado: pontos maiores e nítidos, um a um.
func dotStyle(zoom float64) (infSize, solSize, infAlpha float32, every int) {
	infSize = float32(math.Max(2.2, math.Min(6, 2.8*zoom)))
	solSize = float32(math.Max(3, math.Min(8, 4*zoom)))
	infAlpha = 0.9
	if zoom < 0.6 {
		infAlpha = 0.75 // sobrepostos, formam manchas sem virar um borrão sólido
	}
	every = 1
	if zoom < 0.35 {
		every, infSize = 2, infSize*1.3
	}
	return
}

// BuildVertices monta os vértices de todos os pontos visíveis (sem desenhar).
// Infectados primeiro (células e hordas); soldados por cima, com um halo
// escuro para se destacarem. Os buffers são reaproveitados entre quadros.
func (d *Dots) BuildVertices(cam *Camera) ([]ebiten.Vertex, []uint32) {
	d.vertices, d.indices = d.vertices[:0], d.indices[:0]
	infSize, solSize, infAlpha, every := dotStyle(cam.Zoom)
	ox, oy := cam.Offset()
	z := float32(cam.Zoom)
	ofx, ofy := float32(ox), float32(oy)
	vw, vh := float32(cam.ViewW), float32(cam.ViewH)
	quad := func(x, y, size float32, c color.RGBA, a float32) {
		sx, sy := x*z+ofx, y*z+ofy
		h := size / 2
		if sx < -h || sy < -h || sx > vw+h || sy > vh+h {
			return // fora da tela
		}
		d.addQuad(sx-h, sy-h, size, c, a)
	}
	n := 0
	for i := range d.cells {
		for k := range d.cells[i].parts {
			n++
			if n%every == 0 {
				p := &d.cells[i].parts[k]
				quad(p.x, p.y, infSize, colInfectedDot, infAlpha)
			}
		}
	}
	for _, g := range d.hordes {
		for k := range g.parts {
			n++
			if n%every == 0 {
				p := &g.parts[k]
				quad(g.px+p.x, g.py+p.y, infSize, colInfectedDot, infAlpha)
			}
		}
	}
	for _, g := range d.units {
		c := colGovDot
		if g.kind == dotRebel {
			c = colRebelDot
		}
		for k := range g.parts {
			quad(g.px+g.parts[k].x, g.py+g.parts[k].y, solSize+2, colHalo, 0.7)
		}
		for k := range g.parts {
			quad(g.px+g.parts[k].x, g.py+g.parts[k].y, solSize, c, 1)
		}
	}
	return d.vertices, d.indices
}

const dotTexSize = 16

func (d *Dots) addQuad(x, y, size float32, c color.RGBA, a float32) {
	base := uint32(len(d.vertices))
	r, g, b := float32(c.R)/255*a, float32(c.G)/255*a, float32(c.B)/255*a // pré-multiplicado
	for _, v := range [4][4]float32{{0, 0, 0, 0}, {1, 0, dotTexSize, 0}, {0, 1, 0, dotTexSize}, {1, 1, dotTexSize, dotTexSize}} {
		d.vertices = append(d.vertices, ebiten.Vertex{
			DstX: x + v[0]*size, DstY: y + v[1]*size, SrcX: v[2], SrcY: v[3],
			ColorR: r, ColorG: g, ColorB: b, ColorA: a,
		})
	}
	d.indices = append(d.indices, base, base+1, base+2, base+1, base+3, base+2)
}

// Draw desenha todos os pontos numa única chamada.
func (d *Dots) Draw(dst *ebiten.Image, cam *Camera) {
	if d.tex == nil {
		d.tex = ebiten.NewImageFromImage(discImage(dotTexSize))
	}
	v, idx := d.BuildVertices(cam)
	if len(idx) == 0 {
		return
	}
	op := &ebiten.DrawTrianglesOptions{Filter: ebiten.FilterLinear}
	dst.DrawTriangles32(v, idx, d.tex, op)
}

// discImage gera um disco branco com borda suave (alfa pré-multiplicado).
func discImage(n int) *image.RGBA {
	img := image.NewRGBA(image.Rect(0, 0, n, n))
	c := float64(n) / 2
	for y := 0; y < n; y++ {
		for x := 0; x < n; x++ {
			dist := math.Hypot(float64(x)+0.5-c, float64(y)+0.5-c)
			a := math.Max(0, math.Min(1, c-dist)) // 1 dentro, cai a 0 na borda
			v := uint8(a * 255)
			img.SetRGBA(x, y, color.RGBA{v, v, v, v})
		}
	}
	return img
}
