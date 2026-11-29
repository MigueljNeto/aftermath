class_name RankRules
extends RefCounted
## Patentes dos soldados (ADR-054): sobem pelas expedições concluídas com o soldado
## vivo, e cada posto acima de Recruta multiplica a eficácia em combate.

const TITLES: Array[String] = ["Recruta", "Soldado", "Cabo", "Sargento", "Tenente"]


static func rank(s: SoldierState, b: BalanceConfig) -> int:
	var r: int = 0
	for needed: int in b.rank_missions:
		if s.missions >= needed:
			r += 1
	return mini(r, TITLES.size() - 1)


static func title(s: SoldierState, b: BalanceConfig) -> String:
	return TITLES[rank(s, b)]


## "Cabo João Silva".
static func label(s: SoldierState, b: BalanceConfig) -> String:
	return "%s %s" % [title(s, b), s.full_name()]


static func multiplier(s: SoldierState, b: BalanceConfig) -> float:
	return 1.0 + b.rank_bonus * rank(s, b)


## Expedições até o próximo posto (-1 no último).
static func missions_to_next(s: SoldierState, b: BalanceConfig) -> int:
	var r: int = rank(s, b)
	if r >= b.rank_missions.size() or r >= TITLES.size() - 1:
		return -1
	return b.rank_missions[r] - s.missions


## Expedição concluída: conta a missão, anota na ficha e promove se for a hora.
## Devolve o texto da promoção ("" se não houve).
static func complete_mission(s: SoldierState, hour: int, expedition_title: String, b: BalanceConfig) -> String:
	var before: int = rank(s, b)
	var old_label: String = label(s, b)
	s.missions += 1
	s.add_history(hour, "%s: voltou à base." % expedition_title)
	if rank(s, b) == before:
		return ""
	s.add_history(hour, "Promovido a %s." % title(s, b))
	return "%s promovido a %s." % [old_label, title(s, b)]
