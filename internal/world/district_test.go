package world

import (
	"slices"
	"testing"
)

func TestSixDistrictsWithExpectedKinds(t *testing.T) {
	c := Generate(1)
	if len(c.Districts) != 6 {
		t.Fatalf("esperava 6 bairros, obteve %d", len(c.Districts))
	}
	seen := map[DistrictKind]bool{}
	for i, d := range c.Districts {
		if d.ID != DistrictID(i) {
			t.Fatalf("bairro %d com ID %d", i, d.ID)
		}
		if d.Name == "" {
			t.Fatalf("bairro %d sem nome", i)
		}
		seen[d.Kind] = true
	}
	if len(seen) != 6 {
		t.Fatalf("tipos de bairro repetidos: %v", seen)
	}
}

// Avenidas não pertencem a bairros; todo o resto pertence a exatamente um.
func TestEveryNonAvenueTileHasADistrict(t *testing.T) {
	c := Generate(4)
	for y := 0; y < c.H; y++ {
		for x := 0; x < c.W; x++ {
			d := c.DistrictAt(x, y)
			if c.At(x, y) == Avenue {
				if d != NoDistrict {
					t.Fatalf("avenida (%d,%d) atribuída ao bairro %d", x, y, d)
				}
				continue
			}
			if d == NoDistrict {
				t.Fatalf("tile (%d,%d) %v sem bairro", x, y, c.At(x, y))
			}
			if !c.Districts[d].Bounds.Contains(x, y) {
				t.Fatalf("tile (%d,%d) fora dos limites do bairro %d", x, y, d)
			}
		}
	}
}

func byKind(c *City, k DistrictKind) *District {
	for i := range c.Districts {
		if c.Districts[i].Kind == k {
			return &c.Districts[i]
		}
	}
	return nil
}

// Disposição 3×2: Industrial | Comercial | Residencial / Militar | Hospitalar | Periferia.
func TestDistrictAdjacency(t *testing.T) {
	c := Generate(9)
	want := map[DistrictKind][]DistrictKind{
		Industrial:  {Commercial, Military},
		Commercial:  {Industrial, Residential, Hospital},
		Residential: {Commercial, Outskirts},
		Military:    {Industrial, Hospital},
		Hospital:    {Commercial, Military, Outskirts},
		Outskirts:   {Residential, Hospital},
	}
	for k, ns := range want {
		d := byKind(c, k)
		var got []DistrictKind
		for _, n := range d.Neighbors {
			got = append(got, c.Districts[n].Kind)
		}
		slices.Sort(got)
		slices.Sort(ns)
		if !slices.Equal(got, ns) {
			t.Errorf("%s: vizinhos %v, esperava %v", d.Name, got, ns)
		}
	}
}

func TestAdjacencyIsSymmetric(t *testing.T) {
	c := Generate(11)
	for _, d := range c.Districts {
		for _, n := range d.Neighbors {
			if !c.Districts[n].IsNeighbor(d.ID) {
				t.Fatalf("%s vê %s como vizinho, mas não o contrário", d.Name, c.Districts[n].Name)
			}
		}
	}
}

func TestLandmarksExistInTheirDistricts(t *testing.T) {
	c := Generate(13)
	found := map[BuildingStyle]DistrictKind{}
	for _, b := range c.Buildings {
		if b.Style == StyleHospital || b.Style == StyleMilitary {
			found[b.Style] = c.Districts[c.DistrictAt(b.X, b.Y)].Kind
		}
	}
	if found[StyleHospital] != Hospital {
		t.Error("hospital central ausente ou fora do bairro hospitalar")
	}
	if k, ok := found[StyleMilitary]; !ok || k != Military {
		t.Error("quartel-general ausente ou fora da base militar")
	}
}
