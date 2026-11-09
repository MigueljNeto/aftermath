package sim

import (
	"testing"

	"aftermath/internal/world"
)

func TestZonesStartAroundTheirCores(t *testing.T) {
	c := world.Generate(1)
	s := NewScenario(c)
	if len(s.Zones) != 2 {
		t.Fatalf("esperava 2 zonas seguras, obteve %d", len(s.Zones))
	}
	for _, z := range s.Zones {
		if s.Territory.At(z.Core.X, z.Core.Y) != z.Owner {
			t.Fatalf("o núcleo de %s não pertence a %v", z.Name, z.Owner)
		}
		tiles := s.Territory.ZoneTiles(z)
		if len(tiles) < 200 {
			t.Fatalf("%s pequena demais: %d tiles", z.Name, len(tiles))
		}
		// A zona é uma área conectada: todos os tiles do dono estão nela.
		if len(tiles) != s.Territory.Count(z.Owner) {
			t.Fatalf("%s tem %d tiles conectados, mas a facção tem %d", z.Name, len(tiles), s.Territory.Count(z.Owner))
		}
	}
	// O governo começa com a base militar; a maior parte da cidade está sem controle.
	base := s.Owned(Government)
	if len(base) == 0 || c.Districts[base[0]].Kind != world.Military {
		t.Fatalf("governo deveria controlar a base militar: %v", base)
	}
	if frac := float64(s.Territory.Count(Neutral)) / float64(c.W*c.H); frac < 0.75 {
		t.Fatalf("a cidade deveria estar quase toda sem controle: %.0f%%", frac*100)
	}
}

func TestZonesAreDeterministic(t *testing.T) {
	a := NewScenario(world.Generate(3))
	b := NewScenario(world.Generate(3))
	for i := range a.Territory.Owner {
		if a.Territory.Owner[i] != b.Territory.Owner[i] {
			t.Fatal("mesma semente gerou territórios diferentes")
		}
	}
}

// Fronteiras orgânicas: a zona não pode ser um retângulo. Mede quanto da
// caixa envolvente ela ocupa e quão recortado é o contorno.
func TestZonesAreOrganic(t *testing.T) {
	c := world.Generate(5)
	s := NewScenario(c)
	for _, z := range s.Zones {
		tiles := s.Territory.ZoneTiles(z)
		minX, minY, maxX, maxY := c.W, c.H, 0, 0
		perimeter := 0
		for _, p := range tiles {
			minX, minY = min(minX, p.X), min(minY, p.Y)
			maxX, maxY = max(maxX, p.X), max(maxY, p.Y)
			for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
				if s.Territory.At(p.X+d[0], p.Y+d[1]) != z.Owner {
					perimeter++
				}
			}
		}
		box := (maxX - minX + 1) * (maxY - minY + 1)
		fill := float64(len(tiles)) / float64(box)
		boxPerimeter := 2 * ((maxX - minX + 1) + (maxY - minY + 1))
		if fill > 0.85 {
			t.Errorf("%s ocupa %.0f%% da caixa envolvente: parece um retângulo", z.Name, fill*100)
		}
		if perimeter < boxPerimeter*11/10 {
			t.Errorf("%s tem contorno pouco recortado: %d vs caixa %d", z.Name, perimeter, boxPerimeter)
		}
	}
}

func TestGrowZoneDoesNotTakeOtherFactions(t *testing.T) {
	c := world.Generate(2)
	s := NewScenario(c)
	rebels := s.Territory.Count(Rebels)
	gov := s.Zones[0]
	s.Territory.GrowZone(c, Government, gov.Core, c.W*c.H, 1) // tenta tomar a cidade toda
	if s.Territory.Count(Rebels) != rebels {
		t.Fatal("a expansão do governo tomou território rebelde")
	}
	// O que sobrou sem dono está isolado pelos rebeldes: nada encosta no governo.
	for y := 0; y < c.H; y++ {
		for x := 0; x < c.W; x++ {
			if s.Territory.At(x, y) != Neutral {
				continue
			}
			for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
				if s.Territory.At(x+d[0], y+d[1]) == Government {
					t.Fatalf("tile sem dono (%d,%d) alcançável pelo governo", x, y)
				}
			}
		}
	}
}

func TestSharesAndControllerFollowTerritory(t *testing.T) {
	c := world.Generate(4)
	s := NewScenario(c)
	id := s.Owned(Government)[0]
	sh := s.Share(Government, id)
	if sh <= 0.2 || sh >= 0.5 {
		t.Fatalf("fração inicial do governo na base fora do esperado: %.2f", sh)
	}
	total := 0.0
	for f := Faction(0); f < NumFactions; f++ {
		total += s.Share(f, id)
	}
	if total < 0.999 || total > 1.001 {
		t.Fatalf("frações do bairro somam %v", total)
	}
	// Perder todo o território no bairro tira o controle.
	for i, d := range c.TileDistrict {
		if d == id && s.Territory.Owner[i] == Government {
			s.Territory.set(i%c.W, i/c.W, Neutral)
		}
	}
	s.refreshControl()
	if s.Districts[id].Controller != Neutral || s.Share(Government, id) != 0 {
		t.Fatal("sem tiles no bairro, o governo não deveria controlá-lo")
	}
}

func TestTerritoryVersionChangesOnlyOnChange(t *testing.T) {
	tr := NewTerritory(4, 4)
	v := tr.Version
	tr.set(1, 1, Neutral) // já era Neutral
	if tr.Version != v {
		t.Fatal("versão mudou sem alteração")
	}
	tr.set(1, 1, Rebels)
	if tr.Version == v {
		t.Fatal("versão deveria mudar")
	}
}

// Bolsões pequenos sem dono, cercados pela zona, são absorvidos.
func TestNoSmallHolesInsideZones(t *testing.T) {
	c := world.Generate(2026)
	s := NewScenario(c)
	for _, hole := range s.Territory.neutralPockets() {
		if hole.enclosedBy.Human() && len(hole.tiles) <= maxHole {
			t.Fatalf("bolsão de %d tiles dentro de %v não foi preenchido", len(hole.tiles), hole.enclosedBy)
		}
	}
}
