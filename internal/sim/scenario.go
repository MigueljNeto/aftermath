package sim

import (
	"math/rand"

	"aftermath/internal/world"
)

// districtSetup é a situação inicial de cada tipo de bairro.
// yield é o potencial do bairro inteiro: cada facção recebe a fração
// correspondente aos tiles que controla nele.
type districtSetup struct {
	infection  float64
	population int
	yield      Resources // por dia: Alimentos, Materiais, Combustível, Medicamentos, Munição
	facilities []Facility
	garrison   int
	training   float64
}

var startSetup = map[world.DistrictKind]districtSetup{
	// O posto avançado do jogador: pequeno e subequipado.
	world.Military: {0.25, 180, Resources{12, 18, 24, 6, 30},
		[]Facility{{Kind: Barracks, Level: 1}, {Kind: Shelter, Level: 1}}, 24, 0.3},
	world.Outskirts:   {0.30, 640, Resources{14, 10, 4, 2, 4}, nil, 40, 0.2},
	world.Hospital:    {0.85, 60, Resources{2, 4, 2, 20, 0}, nil, 0, 0},
	world.Commercial:  {0.65, 120, Resources{12, 12, 6, 6, 2}, nil, 0, 0},
	world.Industrial:  {0.30, 260, Resources{2, 20, 14, 0, 4}, nil, 0, 0},
	world.Residential: {0.35, 900, Resources{16, 6, 2, 4, 0}, nil, 0, 0},
}

// zoneSetup descreve uma zona segura inicial.
type zoneSetup struct {
	name  string
	owner Faction
	kind  world.DistrictKind // bairro onde nasce
	share float64            // tamanho, como fração dos tiles do bairro
}

var startZones = []zoneSetup{
	{"Posto Avançado", Government, world.Military, 0.33},
	{"Reduto Rebelde", Rebels, world.Outskirts, 0.40},
}

// NewScenario cria o estado inicial da campanha sobre a cidade dada:
// duas zonas seguras orgânicas (governo e rebeldes) e o resto da cidade
// sem controle, dominado pelos infectados.
func NewScenario(c *world.City) *State {
	s := &State{City: c, Districts: make([]DistrictState, len(c.Districts)), Player: Government, Hour: StartHour,
		rng: rand.New(rand.NewSource(c.Seed + 9)), lossAcc: map[int]float64{},
		Research: ResearchState{Active: NoResearch}}
	s.Stock[Government] = StartStock
	for i, d := range c.Districts {
		setup := startSetup[d.Kind]
		s.Districts[i] = DistrictState{
			Infection:  setup.infection,
			Population: setup.population,
			Yield:      setup.yield,
			Facilities: append([]Facility(nil), setup.facilities...),
		}
	}

	s.Territory = NewTerritory(c.W, c.H)
	tiles := districtTileCounts(c)
	for i, z := range startZones {
		d := districtOfKind(c, z.kind)
		zone := SafeZone{ID: i, Name: z.name, Owner: z.owner, Core: zoneCore(c, d)}
		s.Territory.GrowZone(c, z.owner, zone.Core, int(z.share*float64(tiles[d.ID])), c.Seed+int64(i)*7919)
		s.Zones = append(s.Zones, zone)
	}
	s.refreshControl()

	// Infectados: densidade inicial pela infecção de cada bairro (fora das zonas).
	base := make([]float64, len(c.Districts))
	for i, d := range c.Districts {
		base[i] = startSetup[d.Kind].infection
	}
	s.Infestation = newInfestation(c, s.Territory, base, c.Seed+101)
	s.refreshInfection()

	// Tropas iniciais: guarnição no núcleo de cada zona; os rebeldes também
	// têm uma patrulha na borda do reduto.
	for _, z := range s.Zones {
		d := s.City.DistrictAt(z.Core.X, z.Core.Y)
		setup := startSetup[c.Districts[d].Kind]
		soldiers := setup.garrison
		if z.Owner == Rebels {
			patrol := soldiers * 3 / 8
			soldiers -= patrol
			s.addUnit(Rebels, Patrol, patrol, setup.training, patrolPost(s.Territory, z))
		}
		s.addUnit(z.Owner, Garrison, soldiers, setup.training, z.Core)
	}
	for i := range s.Units {
		s.Units[i].Equipment = StartEquipment
	}
	return s
}

// patrolPost escolhe um ponto da zona a ~60% da distância máxima do núcleo.
func patrolPost(t *Territory, z SafeZone) world.Point {
	tiles := t.ZoneTiles(z)
	far := 0
	d2 := func(p world.Point) int { return (p.X-z.Core.X)*(p.X-z.Core.X) + (p.Y-z.Core.Y)*(p.Y-z.Core.Y) }
	for _, p := range tiles {
		far = max(far, d2(p))
	}
	target := far * 36 / 100 // (0,6)² da distância máxima ao quadrado
	best, bestDiff := z.Core, far
	for _, p := range tiles {
		if diff := abs(d2(p) - target); diff < bestDiff || (diff == bestDiff && (p.Y < best.Y || p.Y == best.Y && p.X < best.X)) {
			best, bestDiff = p, diff
		}
	}
	return best
}

func abs(v int) int {
	if v < 0 {
		return -v
	}
	return v
}

func districtOfKind(c *world.City, k world.DistrictKind) *world.District {
	for i := range c.Districts {
		if c.Districts[i].Kind == k {
			return &c.Districts[i]
		}
	}
	panic("bairro inexistente: " + k.String())
}

func districtTileCounts(c *world.City) []int {
	n := make([]int, len(c.Districts))
	for _, d := range c.TileDistrict {
		if d != world.NoDistrict {
			n[d]++
		}
	}
	return n
}

// zoneCore escolhe o núcleo da zona: o quartel-general, se houver um no
// bairro; senão, o centro do bairro.
func zoneCore(c *world.City, d *world.District) world.Point {
	for _, b := range c.Buildings {
		if b.Style == world.StyleMilitary && d.Bounds.Contains(b.X, b.Y) {
			return b.Center()
		}
	}
	return d.Bounds.Center()
}
