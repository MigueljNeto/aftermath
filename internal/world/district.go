package world

// DistrictID identifica um bairro. NoDistrict marca tiles que não pertencem
// a nenhum bairro (as avenidas, que servem de fronteira).
type DistrictID int8

const NoDistrict DistrictID = -1

// DistrictKind é a vocação do bairro: define sua aparência e seus recursos.
type DistrictKind uint8

const (
	Commercial DistrictKind = iota
	Residential
	Industrial
	Hospital
	Military
	Outskirts
)

var kindNames = [...]string{"Comercial", "Residencial", "Industrial", "Hospitalar", "Militar", "Periferia"}

func (k DistrictKind) String() string { return kindNames[k] }

// District é a parte estática de um bairro. O estado dinâmico
// (controle, infecção, população…) fica no pacote sim.
type District struct {
	ID        DistrictID
	Name      string
	Kind      DistrictKind
	Bounds    Rect // em tiles
	Neighbors []DistrictID
}

// Center devolve o centro do bairro em unidades de mundo.
func (d *District) Center() (float64, float64) {
	return float64(d.Bounds.X*TileSize) + float64(d.Bounds.W*TileSize)/2,
		float64(d.Bounds.Y*TileSize) + float64(d.Bounds.H*TileSize)/2
}

// IsNeighbor informa se o bairro faz fronteira com outro.
func (d *District) IsNeighbor(o DistrictID) bool {
	for _, n := range d.Neighbors {
		if n == o {
			return true
		}
	}
	return false
}

// districtLayout define os bairros da primeira cidade, linha a linha (3×2).
var districtLayout = [2][3]struct {
	Name string
	Kind DistrictKind
}{
	{{"Distrito Industrial", Industrial}, {"Centro Comercial", Commercial}, {"Jardim Residencial", Residential}},
	{{"Base Militar", Military}, {"Complexo Hospitalar", Hospital}, {"Periferia Sul", Outskirts}},
}

// DistrictAt devolve o bairro do tile (NoDistrict fora do mapa ou em avenidas).
func (c *City) DistrictAt(x, y int) DistrictID {
	if !c.InBounds(x, y) {
		return NoDistrict
	}
	return c.TileDistrict[y*c.W+x]
}

// District devolve o bairro pelo ID, ou nil.
func (c *City) District(id DistrictID) *District {
	if id < 0 || int(id) >= len(c.Districts) {
		return nil
	}
	return &c.Districts[id]
}

// computeNeighbors liga bairros separados apenas por tiles sem bairro
// (avenidas). Olha, a partir de cada tile, através de até maxGap tiles.
func (c *City) computeNeighbors(maxGap int) {
	adj := make([][]bool, len(c.Districts))
	for i := range adj {
		adj[i] = make([]bool, len(c.Districts))
	}
	for y := 0; y < c.H; y++ {
		for x := 0; x < c.W; x++ {
			a := c.DistrictAt(x, y)
			if a == NoDistrict {
				continue
			}
			for _, d := range [2][2]int{{1, 0}, {0, 1}} {
				for step := 1; step <= maxGap+1; step++ {
					b := c.DistrictAt(x+d[0]*step, y+d[1]*step)
					if b == a {
						break
					}
					if b != NoDistrict {
						adj[a][b], adj[b][a] = true, true
						break
					}
				}
			}
		}
	}
	for i := range c.Districts {
		c.Districts[i].Neighbors = nil
		for j := range c.Districts {
			if adj[i][j] {
				c.Districts[i].Neighbors = append(c.Districts[i].Neighbors, DistrictID(j))
			}
		}
	}
}

// profile ajusta a geração das quadras de acordo com o tipo do bairro.
type profile struct {
	park, rubble float64 // chance de a quadra ser praça / escombros
	ruin         float64 // chance de um prédio estar em ruínas
	lotMin       int     // tamanho mínimo do lado máximo de um lote
	lotVar       int     // variação desse tamanho
	styles       [StyleRuined]int
}

func profileFor(k DistrictKind) profile {
	//                     concreto, tijolo, metal, escuro
	switch k {
	case Industrial:
		return profile{park: 0.02, rubble: 0.06, ruin: 0.06, lotMin: 5, lotVar: 4, styles: [4]int{2, 1, 6, 2}}
	case Commercial:
		return profile{park: 0.06, rubble: 0.08, ruin: 0.10, lotMin: 4, lotVar: 4, styles: [4]int{5, 1, 1, 4}}
	case Residential:
		return profile{park: 0.10, rubble: 0.03, ruin: 0.04, lotMin: 2, lotVar: 3, styles: [4]int{2, 6, 1, 1}}
	case Hospital:
		return profile{park: 0.12, rubble: 0.08, ruin: 0.12, lotMin: 3, lotVar: 4, styles: [4]int{6, 2, 1, 1}}
	case Military:
		return profile{park: 0.04, rubble: 0.02, ruin: 0.02, lotMin: 4, lotVar: 3, styles: [4]int{3, 0, 3, 4}}
	default: // Periferia
		return profile{park: 0.05, rubble: 0.14, ruin: 0.15, lotMin: 2, lotVar: 2, styles: [4]int{1, 5, 3, 1}}
	}
}
