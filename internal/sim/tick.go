package sim

import (
	"fmt"
	"math"

	"aftermath/internal/world"
)

// Tick avança a simulação em 1 hora de jogo.
//
// Ordem: economia (saldo/24 aplicado ao estoque) → obras → recrutamento →
// treinamento → chegada de sobreviventes → fome → movimento das unidades →
// infectados (espalhamento e atração) → hordas → defesa das zonas → combate
// em campo → guerra entre facções → rebeldes (expansão e incursões).
// Só o jogador tem estoque; os rebeldes têm
// comportamento próprio (rebels.go).
func (s *State) Tick() {
	s.Hour++
	s.spent[s.Hour%24] = Resources{} // a janela de gastos anda uma hora
	f := s.Player
	foodOut, ammoOut := s.applyEconomy(f)
	for i := range s.Districts {
		d := &s.Districts[i]
		if d.Controller != f {
			continue
		}
		id := world.DistrictID(i)
		name := s.City.Districts[i].Name
		s.tickConstruction(d, name)
		s.tickRecruitment(id, d, name)
		s.tickTraining(id, d, name, ammoOut)
		s.tickRefugees(d, foodOut)
		s.tickFamine(id, d, name, foodOut)
		s.tickWorkshop(id)
	}
	s.tickResearch()
	// Fase 5: mundo vivo.
	s.tickMovement()
	s.tickInfection()
	s.tickHordes()
	s.tickZoneDefense()
	s.tickFieldCombat()
	s.tickWarfare()
	s.tickRebels()
	s.tickRaids()
	s.removeEmptyUnits()
	s.refreshInfection()
}

// applyEconomy aplica 1/24 do saldo diário ao estoque, respeitando 0 e a
// capacidade de armazenamento. Informa se faltou comida e munição.
func (s *State) applyEconomy(f Faction) (foodOut, ammoOut bool) {
	hourly := s.DailyBalance(f).Structural().Scale(1.0 / 24)
	limit := s.StorageCapacity(f)
	stock := &s.Stock[f]
	for r := Resource(0); r < NumResources; r++ {
		v := stock[r] + hourly[r]
		if v <= 0 {
			v = 0
			switch r {
			case Food:
				foodOut = hourly[r] < 0
			case Ammo:
				ammoOut = hourly[r] < 0
			}
		}
		stock[r] = math.Min(v, limit)
	}
	return foodOut, ammoOut
}

func (s *State) tickConstruction(d *DistrictState, name string) {
	for i := range d.Facilities {
		fac := &d.Facilities[i]
		if !fac.UnderConstruction() {
			continue
		}
		fac.BuildLeft--
		if fac.BuildLeft == 0 {
			fac.Level++
			fac.BuildTotal = 0
			s.event(false, fmt.Sprintf("%s (%s) concluiu a melhoria para o nível %d.", fac.Kind, name, fac.Level))
		}
	}
}

func (s *State) tickRecruitment(id world.DistrictID, d *DistrictState, name string) {
	if len(d.RecruitQueue) == 0 {
		return
	}
	o := &d.RecruitQueue[0]
	o.HoursLeft--
	if o.HoursLeft > 0 {
		return
	}
	// Recrutas se juntam à guarnição, chegam sem treino e diluem a média.
	g := s.ensureGarrison(id)
	total := g.Soldiers + o.Soldiers
	g.Training = g.Training * float64(g.Soldiers) / float64(total)
	g.Equipment = g.Equipment * float64(g.Soldiers) / float64(total) // recrutas chegam sem equipamento
	g.Soldiers = total
	s.event(false, fmt.Sprintf("%d recrutas prontos em %s.", o.Soldiers, name))
	d.RecruitQueue = d.RecruitQueue[1:]
}

// tickTraining treina as unidades do controlador que estão no bairro com quartel.
func (s *State) tickTraining(id world.DistrictID, d *DistrictState, name string, ammoOut bool) {
	b := d.Facility(Barracks)
	if b == nil {
		return
	}
	training := false
	for i := range s.Units {
		if u := &s.Units[i]; u.District == id && s.unitTraining(u) {
			training = true
			if !ammoOut {
				u.Training = math.Min(1, u.Training+TrainingRate(b.Level)/24)
			}
		}
	}
	switch {
	case training && ammoOut && !d.trainingStop:
		d.trainingStop = true
		s.event(true, fmt.Sprintf("Sem munição: treinamento suspenso em %s.", name))
	case !ammoOut:
		d.trainingStop = false
	}
}

func (s *State) tickRefugees(d *DistrictState, foodOut bool) {
	if foodOut || d.Population >= d.HousingCapacity() {
		d.refugeeHours = 0
		return
	}
	d.refugeeHours++
	if d.refugeeHours >= RefugeeIntervalHours {
		d.refugeeHours = 0
		d.Population++
	}
}

func (s *State) tickFamine(id world.DistrictID, d *DistrictState, name string, foodOut bool) {
	if !foodOut {
		d.famineHours = 0
		return
	}
	d.famineHours++
	if d.famineHours%FamineIntervalHours != 0 {
		return
	}
	civ := lossOf(d.Population)
	d.Population -= civ
	sol := 0
	for i := range s.Units {
		if u := &s.Units[i]; u.Faction == d.Controller && u.District == id {
			loss := lossOf(u.Soldiers)
			u.Soldiers -= loss
			sol += loss
		}
	}
	s.event(true, fmt.Sprintf("Fome em %s: %d sobreviventes e %d soldados morreram.", name, civ, sol))
}

// lossOf é a perda por fome: FamineLoss da quantidade, no mínimo 1 (se houver alguém).
func lossOf(n int) int {
	if n == 0 {
		return 0
	}
	return max(1, int(math.Round(float64(n)*FamineLoss)))
}
