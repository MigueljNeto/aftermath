package world

import "math/rand"

// Dimensões padrão da primeira cidade, em tiles.
const (
	DefaultWidth  = 128
	DefaultHeight = 96

	avenueWidth = 3
	streetWidth = 2
	minBlock    = 9  // espaçamento mínimo entre ruas (largura de quadra)
	maxBlock    = 13 // espaçamento máximo entre ruas
)

// span é um intervalo [Start, Start+Len) em um eixo.
type span struct{ Start, Len int }

func (s span) end() int { return s.Start + s.Len }

// Generate cria uma cidade de forma determinística a partir da semente.
//
// Estrutura:
//   - um anel de ruas na borda do mapa;
//   - duas avenidas verticais e uma horizontal, dividindo a cidade em 3×2
//     bairros (as avenidas são as fronteiras);
//   - ruas menores dentro de cada bairro, terminando nas avenidas;
//   - quadras com calçada, preenchidas conforme o tipo do bairro;
//   - marcos: o hospital central e o quartel-general.
func Generate(seed int64) *City {
	return GenerateSize(DefaultWidth, DefaultHeight, seed)
}

// GenerateSize é como Generate, mas com dimensões arbitrárias (mínimo 64×48).
func GenerateSize(w, h int, seed int64) *City {
	if w < 64 {
		w = 64
	}
	if h < 48 {
		h = 48
	}
	rng := rand.New(rand.NewSource(seed))
	c := newCity(w, h, seed)

	// Barreiras em cada eixo: anel externo + avenidas.
	xBarriers := []span{
		{0, streetWidth},
		{w/3 - 1 + rng.Intn(5) - 2, avenueWidth},
		{2*w/3 - 1 + rng.Intn(5) - 2, avenueWidth},
		{w - streetWidth, streetWidth},
	}
	yBarriers := []span{
		{0, streetWidth},
		{h/2 - 1 + rng.Intn(5) - 2, avenueWidth},
		{h - streetWidth, streetWidth},
	}

	// Anel externo (ruas) e avenidas, atravessando o mapa inteiro.
	for i, b := range xBarriers {
		isAvenue := i != 0 && i != len(xBarriers)-1
		c.Roads = append(c.Roads, Road{Rect: Rect{b.Start, 0, b.Len, h}, Vertical: true, Avenue: isAvenue})
	}
	for i, b := range yBarriers {
		isAvenue := i != 0 && i != len(yBarriers)-1
		c.Roads = append(c.Roads, Road{Rect: Rect{0, b.Start, w, b.Len}, Avenue: isAvenue})
	}

	// Um bairro por região entre barreiras. O anel externo pertence ao
	// bairro vizinho; as avenidas não pertencem a nenhum.
	for yi := 0; yi+1 < len(yBarriers); yi++ {
		ry := span{yBarriers[yi].end(), yBarriers[yi+1].Start - yBarriers[yi].end()}
		y0, y1 := ry.Start, ry.end()
		if yi == 0 {
			y0 = 0
		}
		if yi+2 == len(yBarriers) {
			y1 = h
		}
		for xi := 0; xi+1 < len(xBarriers); xi++ {
			rx := span{xBarriers[xi].end(), xBarriers[xi+1].Start - xBarriers[xi].end()}
			x0, x1 := rx.Start, rx.end()
			if xi == 0 {
				x0 = 0
			}
			if xi+2 == len(xBarriers) {
				x1 = w
			}
			layout := districtLayout[yi][xi]
			d := District{
				ID:     DistrictID(len(c.Districts)),
				Name:   layout.Name,
				Kind:   layout.Kind,
				Bounds: Rect{x0, y0, x1 - x0, y1 - y0},
			}
			c.Districts = append(c.Districts, d)
			for y := y0; y < y1; y++ {
				for x := x0; x < x1; x++ {
					c.TileDistrict[y*w+x] = d.ID
				}
			}
			c.generateRegion(rng, rx, ry, d.Kind)
		}
	}
	c.computeNeighbors(avenueWidth)

	// Pinta as vias: ruas primeiro, avenidas por cima.
	for _, r := range c.Roads {
		if !r.Avenue {
			c.fill(r.Rect, Street)
		}
	}
	for _, r := range c.Roads {
		if r.Avenue {
			c.fill(r.Rect, Avenue)
		}
	}
	return c
}

// cuts escolhe posições de ruas ao longo de um intervalo e devolve
// as ruas e os trechos livres (quadras) entre elas.
func cuts(rng *rand.Rand, s span) (streets, blocks []span) {
	pos := s.Start
	for {
		next := pos + minBlock + rng.Intn(maxBlock-minBlock+1)
		if next+streetWidth > s.end()-(minBlock-1) {
			break
		}
		blocks = append(blocks, span{pos, next - pos})
		streets = append(streets, span{next, streetWidth})
		pos = next + streetWidth
	}
	blocks = append(blocks, span{pos, s.end() - pos})
	return streets, blocks
}

func (c *City) generateRegion(rng *rand.Rand, rx, ry span, kind DistrictKind) {
	vStreets, xBlocks := cuts(rng, rx)
	hStreets, yBlocks := cuts(rng, ry)
	for _, s := range vStreets {
		c.Roads = append(c.Roads, Road{Rect: Rect{s.Start, ry.Start, s.Len, ry.Len}, Vertical: true})
	}
	for _, s := range hStreets {
		c.Roads = append(c.Roads, Road{Rect: Rect{rx.Start, s.Start, rx.Len, s.Len}})
	}

	// O marco do bairro (se houver) ocupa a quadra mais próxima do centro.
	landmark := -1
	if kind == Hospital || kind == Military {
		cx, cy := rx.Start+rx.Len/2, ry.Start+ry.Len/2
		best := 1 << 30
		for j, by := range yBlocks {
			for i, bx := range xBlocks {
				dx, dy := bx.Start+bx.Len/2-cx, by.Start+by.Len/2-cy
				if d := dx*dx + dy*dy; d < best {
					best, landmark = d, j*len(xBlocks)+i
				}
			}
		}
	}

	p := profileFor(kind)
	for j, by := range yBlocks {
		for i, bx := range xBlocks {
			b := Rect{bx.Start, by.Start, bx.Len, by.Len}
			if j*len(xBlocks)+i == landmark {
				c.generateLandmark(rng, b, kind)
			} else {
				c.generateBlock(rng, b, p)
			}
		}
	}
}

func (c *City) generateLandmark(rng *rand.Rand, b Rect, kind DistrictKind) {
	c.fill(b, Sidewalk)
	inner := Rect{b.X + 1, b.Y + 1, b.W - 2, b.H - 2}
	c.fill(inner, Lot)
	// Prédio central com pátio de 1 tile ao redor.
	r := Rect{inner.X + 1, inner.Y + 1, inner.W - 2, inner.H - 2}
	style := StyleHospital
	if kind == Military {
		style = StyleMilitary
	}
	c.Buildings = append(c.Buildings, Structure{Rect: r, Style: style, Shade: uint8(rng.Intn(256))})
	c.fill(r, Building)
}

func (c *City) generateBlock(rng *rand.Rand, b Rect, p profile) {
	c.fill(b, Sidewalk)
	inner := Rect{b.X + 1, b.Y + 1, b.W - 2, b.H - 2}
	if inner.W <= 0 || inner.H <= 0 {
		return
	}
	switch r := rng.Float64(); {
	case r < p.park:
		c.fill(inner, Park)
		return
	case r < p.park+p.rubble:
		c.fill(inner, Rubble)
		c.splitLots(rng, inner, p, 0.6)
		return
	}
	c.fill(inner, Lot)
	c.splitLots(rng, inner, p, p.ruin)
}

// splitLots divide um retângulo em lotes por partição binária e
// coloca um prédio na maioria deles. ruinChance é a probabilidade
// de um prédio estar em ruínas.
func (c *City) splitLots(rng *rand.Rand, r Rect, p profile, ruinChance float64) {
	maxSide := max(3, p.lotMin+rng.Intn(p.lotVar+1))
	if r.W > maxSide && (r.W >= r.H || r.H <= maxSide) {
		cut := 2 + rng.Intn(r.W-3)
		c.splitLots(rng, Rect{r.X, r.Y, cut, r.H}, p, ruinChance)
		c.splitLots(rng, Rect{r.X + cut, r.Y, r.W - cut, r.H}, p, ruinChance)
		return
	}
	if r.H > maxSide {
		cut := 2 + rng.Intn(r.H-3)
		c.splitLots(rng, Rect{r.X, r.Y, r.W, cut}, p, ruinChance)
		c.splitLots(rng, Rect{r.X, r.Y + cut, r.W, r.H - cut}, p, ruinChance)
		return
	}
	if rng.Float64() < 0.12 {
		return // lote vazio (pátio)
	}
	// Às vezes o prédio não ocupa o lote inteiro, deixando um recuo.
	if r.W > 2 && rng.Float64() < 0.3 {
		r.W--
	}
	if r.H > 2 && rng.Float64() < 0.3 {
		r.H--
	}
	s := Structure{Rect: r, Shade: uint8(rng.Intn(256))}
	if rng.Float64() < ruinChance {
		s.Style = StyleRuined
	} else {
		s.Style = pickStyle(rng, p.styles)
	}
	c.Buildings = append(c.Buildings, s)
	c.fill(r, Building)
}

func pickStyle(rng *rand.Rand, weights [StyleRuined]int) BuildingStyle {
	total := 0
	for _, w := range weights {
		total += w
	}
	n := rng.Intn(total)
	for i, w := range weights {
		if n < w {
			return BuildingStyle(i)
		}
		n -= w
	}
	return StyleConcrete
}
