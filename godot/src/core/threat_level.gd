class_name ThreatLevel
extends RefCounted
## Nível de infecção em palavras, com os limiares do Go
## (DistrictState.InfectionLevel, internal/sim/state.go).

enum Level { LOW, MODERATE, HIGH, CRITICAL }

const _NAMES: Array[String] = ["Baixa", "Moderada", "Alta", "Crítica"]


static func from_infection(infection: float) -> Level:
	if infection < 0.15:
		return Level.LOW
	if infection < 0.4:
		return Level.MODERATE
	if infection < 0.7:
		return Level.HIGH
	return Level.CRITICAL


static func display_name(level: Level) -> String:
	return _NAMES[level]
