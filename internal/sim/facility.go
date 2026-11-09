package sim

// StatFormat diz como exibir um Stat.
type StatFormat uint8

const (
	StatInt StatFormat = iota
	StatPercent
)

// Stat é um efeito de uma instalação em um nível (ex.: capacidade 40).
type Stat struct {
	Label  string
	Value  float64
	Format StatFormat
}

// FacilitySpec descreve um tipo de instalação.
type FacilitySpec struct {
	Description string
	MaxLevel    int
	BaseCost    Resources // custo de L → L+1 = BaseCost × L
	Upkeep      Resources // manutenção diária por nível
	statsFunc   func(level int) []Stat
}

// SpecOf devolve a especificação do tipo de instalação.
func SpecOf(k FacilityKind) FacilitySpec { return facilitySpecs[k] }

// Implemented informa se o tipo de instalação já tem regras no jogo.
func Implemented(k FacilityKind) bool {
	_, ok := facilitySpecs[k]
	return ok
}

// UpgradeCost é o custo para subir a instalação ao próximo nível.
func (f Facility) UpgradeCost() Resources {
	return SpecOf(f.Kind).BaseCost.Scale(float64(f.Level))
}

// Upkeep é a manutenção diária da instalação no nível atual.
func (f Facility) Upkeep() Resources {
	return SpecOf(f.Kind).Upkeep.Scale(float64(f.Level))
}

// AtMaxLevel informa se a instalação não pode mais ser melhorada.
func (f Facility) AtMaxLevel() bool { return f.Level >= SpecOf(f.Kind).MaxLevel }

// Stats devolve os efeitos da instalação em um nível.
func (f Facility) Stats(level int) []Stat {
	if s := SpecOf(f.Kind).statsFunc; s != nil {
		return s(level)
	}
	return nil
}

// Facility devolve a instalação do tipo pedido no bairro, ou nil.
func (d *DistrictState) Facility(k FacilityKind) *Facility {
	for i := range d.Facilities {
		if d.Facilities[i].Kind == k {
			return &d.Facilities[i]
		}
	}
	return nil
}

// SoldierCapacity é quantos soldados o bairro comporta (pelo quartel).
func (d *DistrictState) SoldierCapacity() int {
	if b := d.Facility(Barracks); b != nil {
		return BarracksCapacity(b.Level)
	}
	return 0
}

// HousingCapacity é quantos sobreviventes o bairro abriga (pelo abrigo).
func (d *DistrictState) HousingCapacity() int {
	if s := d.Facility(Shelter); s != nil {
		return ShelterCapacity(s.Level)
	}
	return 0
}

// BuildHours é a duração da obra para subir do nível atual ao próximo.
func (f Facility) BuildHours() int { return BuildHoursPerLevel * f.Level }
