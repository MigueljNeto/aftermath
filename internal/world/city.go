// Package world descreve a geografia estática da cidade: tiles, ruas e prédios.
// Não depende de renderização nem do Ebitengine.
package world

// TileSize é o tamanho de um tile em unidades de mundo (pixels do mapa base).
const TileSize = 16

// TileKind identifica o tipo de terreno de um tile.
type TileKind uint8

const (
	Lot      TileKind = iota // terreno vazio dentro de uma quadra (pátio, estacionamento)
	Street                   // rua comum
	Avenue                   // avenida larga
	Sidewalk                 // calçada
	Building                 // ocupado por prédio
	Park                     // praça / área verde
	Rubble                   // escombros
)

var tileNames = [...]string{"Terreno", "Rua", "Avenida", "Calçada", "Prédio", "Praça", "Escombros"}

func (k TileKind) String() string {
	if int(k) < len(tileNames) {
		return tileNames[k]
	}
	return "?"
}

// IsRoad informa se o tile é transitável por veículos.
func (k TileKind) IsRoad() bool { return k == Street || k == Avenue }

// Rect é um retângulo em coordenadas de tile: [X, X+W) × [Y, Y+H).
type Rect struct{ X, Y, W, H int }

func (r Rect) Contains(x, y int) bool {
	return x >= r.X && x < r.X+r.W && y >= r.Y && y < r.Y+r.H
}

// Overlaps informa se dois retângulos compartilham pelo menos um tile.
func (r Rect) Overlaps(o Rect) bool {
	return r.X < o.X+o.W && o.X < r.X+r.W && r.Y < o.Y+o.H && o.Y < r.Y+r.H
}

// Road é um segmento reto de via. Vertical indica a orientação.
type Road struct {
	Rect
	Vertical bool
	Avenue   bool
}

// BuildingStyle sugere a aparência do telhado ao renderizador.
type BuildingStyle uint8

const (
	StyleConcrete BuildingStyle = iota
	StyleBrick
	StyleMetal
	StyleDark
	StyleRuined
	StyleHospital // marco: hospital central (telhado branco com cruz)
	StyleMilitary // marco: quartel-general (telhado verde-oliva com heliponto)
)

// Structure é um prédio ocupando um retângulo de tiles.
type Structure struct {
	Rect
	Style BuildingStyle
	Shade uint8 // variação de tom 0..255, usada só para estética
}

// City é o mapa estático da cidade.
type City struct {
	W, H      int // em tiles
	Seed      int64
	Tiles     []TileKind // índice y*W + x
	Roads     []Road
	Buildings []Structure

	Districts    []District
	TileDistrict []DistrictID // índice y*W + x
}

func newCity(w, h int, seed int64) *City {
	c := &City{W: w, H: h, Seed: seed, Tiles: make([]TileKind, w*h), TileDistrict: make([]DistrictID, w*h)}
	for i := range c.TileDistrict {
		c.TileDistrict[i] = NoDistrict
	}
	return c
}

// InBounds informa se a coordenada de tile está dentro do mapa.
func (c *City) InBounds(x, y int) bool { return x >= 0 && y >= 0 && x < c.W && y < c.H }

// At devolve o tipo do tile; fora do mapa devolve Lot.
func (c *City) At(x, y int) TileKind {
	if !c.InBounds(x, y) {
		return Lot
	}
	return c.Tiles[y*c.W+x]
}

func (c *City) set(x, y int, k TileKind) {
	if c.InBounds(x, y) {
		c.Tiles[y*c.W+x] = k
	}
}

func (c *City) fill(r Rect, k TileKind) {
	for y := r.Y; y < r.Y+r.H; y++ {
		for x := r.X; x < r.X+r.W; x++ {
			c.set(x, y, k)
		}
	}
}

// PixelSize devolve as dimensões do mapa em unidades de mundo.
func (c *City) PixelSize() (int, int) { return c.W * TileSize, c.H * TileSize }

// Point é uma coordenada de tile.
type Point struct{ X, Y int }

// Center devolve o tile central do retângulo.
func (r Rect) Center() Point { return Point{r.X + r.W/2, r.Y + r.H/2} }
