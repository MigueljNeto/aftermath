package sim

import "aftermath/internal/world"

// Balance detalha a variação diária de recursos de uma facção.
type Balance struct {
	Production  Resources // rendimento dos bairros controlados
	Upkeep      Resources // manutenção das instalações
	Consumption Resources // sobreviventes e soldados
	Combat      Resources // munição e combustível gastos em combate e movimento nas últimas 24 h
}

// Structural é o saldo previsível (produção − manutenção − consumo): é o que
// o tick aplica ao estoque. O gasto de combate já sai do estoque na hora.
func (b Balance) Structural() Resources {
	return b.Production.Sub(b.Upkeep).Sub(b.Consumption)
}

// Net é o saldo diário completo mostrado ao jogador, incluindo o combate recente.
func (b Balance) Net() Resources { return b.Structural().Sub(b.Combat) }

// DailyBalance calcula o saldo diário da facção com o estado atual.
func (s *State) DailyBalance(f Faction) Balance {
	var b Balance
	for i := range s.Districts {
		d := &s.Districts[i]
		// Produção: fração do potencial do bairro proporcional aos tiles controlados.
		b.Production = b.Production.Add(d.Yield.Scale(s.Share(f, world.DistrictID(i))))
		// Manutenção e consumo: instalações e pessoas do bairro pertencem ao controlador.
		if d.Controller != f {
			continue
		}
		for _, fac := range d.Facilities {
			if Implemented(fac.Kind) {
				b.Upkeep = b.Upkeep.Add(fac.Upkeep())
			}
		}
		ration := 1.0
		if f == s.Player {
			ration = 1 - RationingPerLevel*float64(s.playerLevel(Logistics))
		}
		b.Consumption = b.Consumption.Add(CivilianUpkeep.Scale(float64(d.Population) * ration))
		if f == s.Player {
			b.Consumption[Materials] += s.workshopDemand(world.DistrictID(i)) * MaterialsPerEquip
		}
	}
	if f == s.Player {
		b.Consumption[Medicine] += s.researchRate() * MedicinePerPoint
	}
	// Soldiers: sustento de todas as unidades da facção, onde quer que estejam,
	// e munição gasta por quem está em treinamento.
	for i := range s.Units {
		u := &s.Units[i]
		if u.Faction != f {
			continue
		}
		b.Consumption = b.Consumption.Add(SoldierUpkeep.Scale(float64(u.Soldiers)))
		if s.unitTraining(u) {
			b.Consumption[Ammo] += TrainingAmmoPerDay * float64(u.Soldiers)
		}
	}
	if f == s.Player {
		for _, r := range s.spent {
			b.Combat = b.Combat.Add(r)
		}
	}
	return b
}

// StorageCapacity é o máximo armazenável de cada recurso.
// O centro logístico do jogador amplia o armazém.
func (s *State) StorageCapacity(f Faction) float64 {
	if f != s.Player {
		return BaseStorage
	}
	return BaseStorage + StoragePerLevel*float64(s.playerLevel(Logistics))
}

// Owned lista os bairros controlados pela facção.
func (s *State) Owned(f Faction) []world.DistrictID {
	var out []world.DistrictID
	for i := range s.Districts {
		if s.Districts[i].Controller == f {
			out = append(out, world.DistrictID(i))
		}
	}
	return out
}
