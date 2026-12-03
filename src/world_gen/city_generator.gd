class_name CityGenerator
extends RefCounted
## Gera a cidade a partir da semente (ADR-049), só com dados:
##   1. linhas de ruas (1 piso) e avenidas (2 pisos) nos dois eixos: quarteirões de
##      block_min..block_max pisos e uma avenida a cada avenue_every_min..max quarteirões;
##   2. superquarteirões (entre avenidas) repartidos entre as regiões, que crescem a partir
##      de sementes (o comercial no centro, a militar numa borda e a periferia na borda
##      oposta): cada região é contígua e as fronteiras correm pelas avenidas;
##   3. os marcos de cada região num canto de quarteirão (viram sítios, com a entrada na rua);
##   4. os quarteirões preenchidos lote a lote no estilo da região, com ruínas e pátios;
##   5. objetos de rua: carros junto ao meio-fio, postes, árvores na calçada e no canteiro.
## A mesma semente gera sempre a mesma cidade.

const Cell := CityLayout.Cell
## Peças grandes que podem repetir no máximo tantas vezes por quarteirão.
const MAX_REPEAT: int = 2
## Distância (pisos) ao centro comercial até onde aparecem torres altas e torres.
const TALL_RADIUS: float = 14.0
const TOWER_RADIUS: float = 24.0
## Mistura de estilos: parte dos lotes de uma região usa prédios de outro estilo.
const STYLE_MIX: Dictionary[StringName, Array] = {
	&"hospital": [[&"residential", 0.45]], &"commercial": [[&"residential", 0.2]],
	&"industrial": [[&"residential", 0.1]], &"residential": [[&"commercial", 0.08]],
	&"outskirts": [[&"residential", 0.15]], &"military": [[&"residential", 0.35], [&"outskirts", 0.15]],
}
## Peças pequenas que podem repetir à vontade (casas); o resto respeita MAX_REPEAT.
const FREE_REPEAT: Array[String] = ["residential_house", "outskirts_farmhouse", "outskirts_shack", "outskirts_tents",
		"military_barracks", "military_bunker"]
const CAR_CHANCE: Dictionary[StringName, float] = {
	&"commercial": 0.32, &"residential": 0.24, &"industrial": 0.2, &"hospital": 0.22,
	&"military": 0.12, &"outskirts": 0.1,
}


static func generate(template: CityTemplate, kit: CityKit, seed_value: int) -> CityLayout:
	var rng := SimRng.with_seed(seed_value)
	var city := CityLayout.new(template.size)
	city.seed_value = seed_value
	city.region_kinds = template.regions.duplicate()
	_lines(template, template.size.x, rng, city.lines_x, city.avenue_x)
	_lines(template, template.size.y, rng, city.lines_y, city.avenue_y)
	_paint_roads(city)
	var center: Vector2 = _regions(city, rng)
	var blocks: Array[Rect2i] = _blocks(city)
	var occupied := PackedByteArray()
	occupied.resize(city.size.x * city.size.y)
	var placed_names := PackedStringArray()
	var placed_pos := PackedVector2Array()
	_landmarks(template, kit, city, blocks, occupied, rng, placed_names, placed_pos)
	_fill(template, kit, city, blocks, occupied, rng, center, placed_names, placed_pos)
	_street_props(kit, city, rng, placed_names, placed_pos)
	_sort(kit, city, placed_names, placed_pos)
	return city


# ------------------------------------------------------------------ 1. ruas e avenidas

static func _lines(t: CityTemplate, length: int, rng: SimRng, lines: PackedInt32Array, avenues: PackedByteArray) -> void:
	lines.append(0)
	avenues.append(0)
	var cursor: int = 1
	var since: int = 0
	var target: int = rng.randi_range(t.avenue_every_min, t.avenue_every_max)
	while true:
		var rem: int = length - 1 - cursor
		if rem <= t.block_max:
			break
		since += 1
		var is_avenue: bool = since >= target
		var width: int = 2 if is_avenue else 1
		var b: int = rng.randi_range(t.block_min, t.block_max)
		if rem - b - width < t.block_min:
			b = maxi(t.block_min, (rem - width) / 2)
			if rem - b - width < t.block_min:
				break
		lines.append(cursor + b)
		avenues.append(int(is_avenue))
		if is_avenue:
			since = 0
			target = rng.randi_range(t.avenue_every_min, t.avenue_every_max)
		cursor += b + width
	lines.append(length - 1)
	avenues.append(0)


static func _paint_roads(city: CityLayout) -> void:
	for i: int in city.cells.size():
		city.cells[i] = Cell.GRASS
	# ruas primeiro; avenidas por cima; cruzamento de avenidas por último
	for k: int in city.lines_x.size():
		if city.avenue_x[k] == 0:
			for y: int in city.size.y:
				city.set_cell(city.lines_x[k], y, Cell.ROAD)
	for k: int in city.lines_y.size():
		if city.avenue_y[k] == 0:
			for x: int in city.size.x:
				city.set_cell(x, city.lines_y[k], Cell.ROAD)
	for k: int in city.lines_x.size():
		if city.avenue_x[k] == 1:
			for y: int in city.size.y:
				for h: int in 2:
					city.set_cell(city.lines_x[k] + h, y, Cell.AVE_Y, h)
	for k: int in city.lines_y.size():
		if city.avenue_y[k] == 1:
			for x: int in city.size.x:
				for h: int in 2:
					var y: int = city.lines_y[k] + h
					if city.cell(x, y) == Cell.AVE_Y:
						var qx: int = city.half[city.index(x, y)]
						city.set_cell(x, y, Cell.AVE_CROSS, qx + 2 * h)
					else:
						city.set_cell(x, y, Cell.AVE_X, h)


# ------------------------------------------------------------------ 2. regiões

## Reparte os superquarteirões entre as regiões; devolve o centro (pisos) da comercial.
static func _regions(city: CityLayout, rng: SimRng) -> Vector2:
	var cut_x: PackedInt32Array = _cuts(city.lines_x, city.avenue_x)
	var cut_y: PackedInt32Array = _cuts(city.lines_y, city.avenue_y)
	var sw: int = cut_x.size() + 1
	var sh: int = cut_y.size() + 1
	var owner := PackedInt32Array()
	owner.resize(sw * sh)
	owner.fill(-1)
	var kinds: Array[StringName] = city.region_kinds
	var free: Array[Vector2i] = []
	for j: int in sh:
		for i: int in sw:
			free.append(Vector2i(i, j))
	var seeds: Array[Vector2i] = []
	var mid := Vector2((sw - 1) / 2.0, (sh - 1) / 2.0)
	for r: int in kinds.size():
		var pick := Vector2i(-1, -1)
		match kinds[r]:
			&"commercial":
				pick = _closest(free, mid)
			&"military":
				pick = _random_border(free.filter(func(v: Vector2i) -> bool: return not _corner(v, sw, sh)), sw, sh, rng)
			&"outskirts":
				var military: int = kinds.find(&"military")
				var away: Vector2 = mid if military < 0 or seeds.size() <= military else Vector2(seeds[military])
				pick = _farthest_border(free, sw, sh, away)
		if pick.x < 0 and not free.is_empty():
			pick = _farthest_from(free, seeds, rng)
		seeds.append(pick)
		if pick.x >= 0:
			free.erase(pick)
			owner[pick.y * sw + pick.x] = r
	# crescimento: a menor região toma um vizinho livre (a periferia prefere a borda)
	var sizes := PackedInt32Array()
	sizes.resize(kinds.size())
	sizes.fill(1)
	var stuck := PackedByteArray()
	stuck.resize(kinds.size())
	while true:
		var best: int = -1
		for r: int in kinds.size():
			if stuck[r] == 0 and (best < 0 or sizes[r] < sizes[best]):
				best = r
		if best < 0:
			break
		var options: Array[Vector2i] = []
		for j: int in sh:
			for i: int in sw:
				if owner[j * sw + i] != best:
					continue
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = Vector2i(i, j) + d
					if n.x >= 0 and n.y >= 0 and n.x < sw and n.y < sh and owner[n.y * sw + n.x] < 0 and not n in options:
						options.append(n)
		if options.is_empty():
			stuck[best] = 1
			continue
		if kinds[best] == &"outskirts":
			var border: Array[Vector2i] = options.filter(func(v: Vector2i) -> bool: return _on_border(v, sw, sh))
			if not border.is_empty():
				options = border
		var take: Vector2i = options[rng.randi_range(0, options.size() - 1)]
		owner[take.y * sw + take.x] = best
		sizes[best] += 1
	for y: int in city.size.y:
		var j: int = _band(cut_y, y)
		for x: int in city.size.x:
			city.region[city.index(x, y)] = maxi(0, owner[j * sw + _band(cut_x, x)])
	var commercial: int = kinds.find(&"commercial")
	if commercial < 0:
		return Vector2(city.size) / 2.0
	var sum := Vector2.ZERO
	var count: int = 0
	for y: int in city.size.y:
		for x: int in city.size.x:
			if city.region[city.index(x, y)] == commercial:
				sum += Vector2(x, y)
				count += 1
	return sum / maxf(1.0, count)


## Fronteiras dos superquarteirões: o meio de cada avenida.
static func _cuts(lines: PackedInt32Array, avenues: PackedByteArray) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k: int in lines.size():
		if avenues[k] == 1:
			out.append(lines[k] + 1)
	return out


static func _band(cuts: PackedInt32Array, v: int) -> int:
	var n: int = 0
	for c: int in cuts:
		if v >= c:
			n += 1
	return n


static func _corner(v: Vector2i, w: int, h: int) -> bool:
	return (v.x == 0 or v.x == w - 1) and (v.y == 0 or v.y == h - 1)


static func _on_border(v: Vector2i, w: int, h: int) -> bool:
	return v.x == 0 or v.y == 0 or v.x == w - 1 or v.y == h - 1


## O candidato mais longe das sementes já escolhidas (espalha as regiões).
static func _farthest_from(cands: Array[Vector2i], seeds: Array[Vector2i], rng: SimRng) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d: float = -1.0
	for c: Vector2i in cands:
		var d: float = INF
		for sd: Vector2i in seeds:
			if sd.x >= 0:
				d = minf(d, Vector2(c).distance_to(Vector2(sd)))
		d += rng.randf() * 0.5
		if d > best_d:
			best_d = d
			best = c
	return best


static func _closest(cands: Array[Vector2i], to: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	for c: Vector2i in cands:
		if best.x < 0 or Vector2(c).distance_to(to) < Vector2(best).distance_to(to):
			best = c
	return best


static func _random_border(cands: Array[Vector2i], w: int, h: int, rng: SimRng) -> Vector2i:
	var border: Array[Vector2i] = cands.filter(func(v: Vector2i) -> bool: return _on_border(v, w, h))
	return border[rng.randi_range(0, border.size() - 1)] if not border.is_empty() else Vector2i(-1, -1)


static func _farthest_border(cands: Array[Vector2i], w: int, h: int, from: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	for c: Vector2i in cands:
		if _on_border(c, w, h) and (best.x < 0 or Vector2(c).distance_to(from) > Vector2(best).distance_to(from)):
			best = c
	return best


# ------------------------------------------------------------------ 3. quarteirões e marcos

static func _blocks(city: CityLayout) -> Array[Rect2i]:
	var xs: Array[Vector2i] = _intervals(city.lines_x, city.avenue_x)
	var ys: Array[Vector2i] = _intervals(city.lines_y, city.avenue_y)
	var out: Array[Rect2i] = []
	for iy: Vector2i in ys:
		for ix: Vector2i in xs:
			out.append(Rect2i(ix.x, iy.x, ix.y - ix.x + 1, iy.y - iy.x + 1))
	return out


## Trechos entre linhas: (primeiro piso, último piso).
static func _intervals(lines: PackedInt32Array, avenues: PackedByteArray) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k: int in lines.size() - 1:
		var start: int = lines[k] + (2 if avenues[k] == 1 else 1)
		var end: int = lines[k + 1] - 1
		if end >= start:
			out.append(Vector2i(start, end))
	return out


static func _block_region(city: CityLayout, b: Rect2i) -> int:
	var c: Vector2i = b.position + b.size / 2
	return city.region[city.index(c.x, c.y)]


static func _landmarks(t: CityTemplate, kit: CityKit, city: CityLayout, blocks: Array[Rect2i],
		occupied: PackedByteArray, rng: SimRng, names: PackedStringArray, pos: PackedVector2Array) -> void:
	var used: Dictionary[int, bool] = {}
	for r: int in city.region_kinds.size():
		var kind: StringName = city.region_kinds[r]
		if not t.landmarks.has(kind):
			continue
		for type_text: String in t.landmarks[kind]:
			var type_id := StringName(type_text)
			if not kit.landmark_for.has(type_id):
				push_warning("CityGenerator: sem marco para %s" % type_id)
				continue
			var piece_name: String = kit.landmark_for[type_id]
			var foot: Vector2i = kit.piece(piece_name).foot
			var cands: Array[int] = []
			for i: int in blocks.size():
				var b: Rect2i = blocks[i]
				if not used.has(i) and _block_region(city, b) == r and b.size.x >= foot.x and b.size.y >= foot.y:
					cands.append(i)
			if cands.is_empty():
				push_warning("CityGenerator: nenhum quarteirão para %s na região %s" % [type_id, kind])
				continue
			# marcos seguintes da região ficam perto do primeiro (como no mundo fixo: o posto
			# de combustível junto da base, a pesquisa junto do hospital)
			var first: CityLayout.Site = null
			for s: CityLayout.Site in city.sites:
				if s.region == r:
					first = s
					break
			if first != null:
				var anchor: Vector2 = Vector2(first.rect.get_center())
				cands.sort_custom(func(a: int, c: int) -> bool:
					return Vector2(blocks[a].get_center()).distance_to(anchor) < Vector2(blocks[c].get_center()).distance_to(anchor))
				cands = cands.slice(0, 3)
			var bi: int = cands[rng.randi_range(0, cands.size() - 1)]
			used[bi] = true
			var b: Rect2i = blocks[bi]
			var corners: Array[Vector2i] = [b.position, Vector2i(b.end.x - foot.x, b.position.y),
					Vector2i(b.position.x, b.end.y - foot.y), b.end - foot]
			var at: Vector2i = corners[rng.randi_range(0, 3)]
			var rect := Rect2i(at, foot)
			var ground: Cell = Cell.DIRT if type_id in [&"military_base", &"survivor_camp", &"rebel_stronghold"] else Cell.LOT
			_occupy(city, occupied, rect, ground)
			names.append(piece_name)
			pos.append(Vector2(at))
			var site := CityLayout.Site.new()
			site.type_id = type_id
			site.region = r
			site.rect = rect
			site.entrance = _entrance(city, rect)
			city.sites.append(site)


static func _occupy(city: CityLayout, occupied: PackedByteArray, rect: Rect2i, ground: Cell) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			occupied[city.index(x, y)] = 1
			city.set_cell(x, y, ground)


## Piso de rua junto da área, do lado da frente (o de maior x + y).
static func _entrance(city: CityLayout, rect: Rect2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	for y: int in range(rect.position.y - 1, rect.end.y + 1):
		for x: int in range(rect.position.x - 1, rect.end.x + 1):
			if rect.has_point(Vector2i(x, y)) or not city.is_road(x, y):
				continue
			if (x == rect.position.x - 1 or x == rect.end.x) and (y == rect.position.y - 1 or y == rect.end.y):
				continue  # diagonal
			if best.x < 0 or x + y > best.x + best.y:
				best = Vector2i(x, y)
	return best


# ------------------------------------------------------------------ 4. preenchimento

static func _fill(t: CityTemplate, kit: CityKit, city: CityLayout, blocks: Array[Rect2i], occupied: PackedByteArray,
		rng: SimRng, center: Vector2, names: PackedStringArray, pos: PackedVector2Array) -> void:
	for b: Rect2i in blocks:
		var style: StringName = city.region_kinds[_block_region(city, b)]
		var repeats: Dictionary[String, int] = {}
		var yard: float = t.yard_chance * (0.6 if style in [&"commercial", &"industrial"] else 1.0)
		for y: int in range(b.position.y, b.end.y):
			for x: int in range(b.position.x, b.end.x):
				if occupied[city.index(x, y)] == 1:
					continue
				if style == &"outskirts" and _field_patch(city.seed_value, x, y):
					city.set_cell(x, y, Cell.FIELD)
					occupied[city.index(x, y)] = 1
					continue
				if rng.randf() < yard:
					continue
				var lot_style: StringName = _lot_style(style, rng)
				var ruins: PackedStringArray = kit.ruins_by_style.get(lot_style, PackedStringArray())
				var pool: PackedStringArray = ruins if rng.randf() < t.ruin_chance and not ruins.is_empty() \
						else kit.by_style.get(lot_style, PackedStringArray())
				var piece_name: String = _pick(kit, city, pool, Vector2i(x, y), b, occupied, repeats, rng, center)
				if piece_name == "":
					continue
				var p: CityKit.Piece = kit.piece(piece_name)
				var ground: Cell = Cell.RUBBLE if p.ruined else _lot_ground(style, rng)
				_occupy(city, occupied, Rect2i(Vector2i(x, y), p.foot), ground)
				names.append(piece_name)
				pos.append(Vector2(x, y))
				var base: String = _base_name(piece_name)
				repeats[base] = repeats.get(base, 0) + 1
		# pátios e quintais
		for y: int in range(b.position.y, b.end.y):
			for x: int in range(b.position.x, b.end.x):
				var i: int = city.index(x, y)
				if occupied[i] == 1:
					continue
				city.set_cell(x, y, _yard_ground(style, rng))
				if city.cell(x, y) in [Cell.GRASS, Cell.DIRT, Cell.RUBBLE] and rng.randf() < 0.3:
					var prop: String = _random_prop(kit, [&"tree", &"dead_tree", &"bush", &"rubble"], rng)
					if prop != "":
						names.append(prop)
						pos.append(Vector2(x, y))
	for i: int in city.variant.size():
		var kind: Cell = city.cells[i] as Cell
		if kind < Cell.ROAD:
			var n: int = kit.variants.get(CityLayout.GROUND_NAMES[kind], 1)
			city.variant[i] = rng.randi_range(0, maxi(0, n - 1))


static func _pick(kit: CityKit, city: CityLayout, pool: PackedStringArray, at: Vector2i, b: Rect2i, occupied: PackedByteArray,
		repeats: Dictionary[String, int], rng: SimRng, center: Vector2) -> String:
	var dist: float = Vector2(at).distance_to(center)
	var order: Array[String] = []
	var weights: Array[float] = []
	for piece_name: String in pool:
		var base: String = _base_name(piece_name)
		if base.ends_with("tower_tall") and dist > TALL_RADIUS:
			continue
		if base.ends_with("tower") and dist > TOWER_RADIUS:
			continue
		var p: CityKit.Piece = kit.piece(piece_name)
		if not base in FREE_REPEAT and repeats.get(base, 0) >= MAX_REPEAT:
			continue
		order.append(piece_name)
		weights.append(p.foot.x * p.foot.y * rng.randf())
	# tenta das maiores (com sorteio) para as menores
	var idx: Array = range(order.size())
	idx.sort_custom(func(a: int, c: int) -> bool: return weights[a] > weights[c])
	for k: Variant in idx:
		var i: int = k
		var p: CityKit.Piece = kit.piece(order[i])
		var rect := Rect2i(at, p.foot)
		if not b.encloses(rect):
			continue
		var ok: bool = true
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				if occupied[city.index(x, y)] == 1:
					ok = false
		if ok:
			return order[i]
	return ""


static func _lot_style(style: StringName, rng: SimRng) -> StringName:
	for mix: Array in STYLE_MIX.get(style, []):
		var other: StringName = mix[0]
		var chance: float = mix[1]
		if rng.randf() < chance:
			return other
	return style


## "residential_house_2" → "residential_house"; "..._ruin" → "..._ruin".
static func _base_name(piece_name: String) -> String:
	var last: String = piece_name.get_slice("_", piece_name.get_slice_count("_") - 1)
	return piece_name.left(piece_name.length() - last.length() - 1) if last.is_valid_int() else piece_name


static func _field_patch(seed_value: int, x: int, y: int) -> bool:
	return hash(Vector3i(x / 3, y / 3, seed_value)) % 100 < 55


static func _lot_ground(style: StringName, rng: SimRng) -> Cell:
	match style:
		&"commercial", &"hospital":
			return Cell.LOT
		&"industrial", &"military":
			return Cell.DIRT
	return Cell.GRASS if rng.randf() < 0.7 else Cell.DIRT


static func _yard_ground(style: StringName, rng: SimRng) -> Cell:
	match style:
		&"commercial":
			return Cell.LOT if rng.randf() < 0.6 else Cell.WALK
		&"industrial":
			return [Cell.DIRT, Cell.LOT, Cell.RUBBLE][rng.randi_range(0, 2)]
		&"military":
			return Cell.DIRT
		&"hospital":
			return Cell.LOT if rng.randf() < 0.5 else Cell.GRASS
	return Cell.GRASS if rng.randf() < 0.7 else Cell.DIRT


static func _random_prop(kit: CityKit, kinds: Array[StringName], rng: SimRng) -> String:
	var kind: StringName = kinds[rng.randi_range(0, kinds.size() - 1)]
	var list: PackedStringArray = kit.props.get(kind, PackedStringArray())
	return list[rng.randi_range(0, list.size() - 1)] if not list.is_empty() else ""


# ------------------------------------------------------------------ 5. objetos de rua

static func _street_props(kit: CityKit, city: CityLayout, rng: SimRng, names: PackedStringArray, pos: PackedVector2Array) -> void:
	const SW: float = 0.2   # calçada embutida na peça de rua (tools/city_art.py: SW)
	var cars_x: PackedStringArray = _cars(kit, &"x")
	var cars_y: PackedStringArray = _cars(kit, &"y")
	for y: int in city.size.y:
		for x: int in city.size.x:
			var kind: Cell = city.cell(x, y)
			var style: StringName = city.region_kinds[city.region[city.index(x, y)]]
			var side: float = -1.0 if rng.randf() < 0.5 else 1.0
			if kind == Cell.ROAD:
				var vertical: bool = city.is_road(x, y - 1) and city.is_road(x, y + 1) and not city.is_road(x - 1, y) and not city.is_road(x + 1, y)
				var horizontal: bool = city.is_road(x - 1, y) and city.is_road(x + 1, y) and not city.is_road(x, y - 1) and not city.is_road(x, y + 1)
				if not (vertical or horizontal):
					continue
				if rng.randf() < CAR_CHANCE.get(style, 0.15):
					var lane: float = 0.5 + side * 0.13
					var at: Vector2 = Vector2(x + lane, y + rng.randf_range(0.3, 0.7)) if vertical else Vector2(x + rng.randf_range(0.3, 0.7), y + lane)
					var list: PackedStringArray = cars_y if vertical else cars_x
					names.append(list[rng.randi_range(0, list.size() - 1)])
					pos.append(at - Vector2(0.5, 0.5))
				if (x + y) % 3 == 0:
					var walk: float = 0.5 + side * (0.5 - SW / 2.0)
					var at: Vector2 = Vector2(x + walk, y + 0.5) if vertical else Vector2(x + 0.5, y + walk)
					var prop: String = "lamp" if (x + y) % 6 == 0 else ""
					if prop == "" and style in [&"residential", &"outskirts", &"hospital"] and rng.randf() < 0.5:
						prop = _random_prop(kit, [&"tree"], rng)
					if prop != "":
						names.append(prop)
						pos.append(at - Vector2(0.5, 0.5))
			elif kind == Cell.AVE_X or kind == Cell.AVE_Y:
				var along_x: bool = kind == Cell.AVE_X
				var h: int = city.half[city.index(x, y)]
				var cross_street: bool = city.is_road(x, y - 1) and city.is_road(x, y + 2) if along_x and h == 0 else false
				if rng.randf() < CAR_CHANCE.get(style, 0.15) * 1.2:
					var lane: float = rng.randf_range(0.35, 0.65)
					var at: Vector2 = Vector2(x + rng.randf_range(0.3, 0.7), y + lane) if along_x else Vector2(x + lane, y + rng.randf_range(0.3, 0.7))
					var list: PackedStringArray = cars_x if along_x else cars_y
					names.append(list[rng.randi_range(0, list.size() - 1)])
					pos.append(at - Vector2(0.5, 0.5))
				# árvores no canteiro (na emenda das duas pistas), fora dos cruzamentos
				var coord: int = x if along_x else y
				if h == 0 and coord % 2 == 0 and not cross_street and not _crossing_near(city, x, y, along_x):
					var at: Vector2 = Vector2(x + 0.5, y + 1.0) if along_x else Vector2(x + 1.0, y + 0.5)
					var tree: String = _random_prop(kit, [&"tree", &"tree", &"dead_tree"], rng)
					if tree != "":
						names.append(tree)
						pos.append(at - Vector2(0.5, 0.5))


## Há rua chegando à avenida neste trecho (o canteiro abre)?
static func _crossing_near(city: CityLayout, x: int, y: int, along_x: bool) -> bool:
	if along_x:
		return city.is_road(x, y - 1) or city.is_road(x, y + 2)
	return city.is_road(x - 1, y) or city.is_road(x + 2, y)


static func _cars(kit: CityKit, along: StringName) -> PackedStringArray:
	var out := PackedStringArray()
	for piece_name: String in kit.props.get(&"car", PackedStringArray()):
		if kit.piece(piece_name).along == along:
			out.append(piece_name)
	return out


## Ordem de desenho: pelo canto sul da área (x + y), depois por x.
static func _sort(kit: CityKit, city: CityLayout, names: PackedStringArray, pos: PackedVector2Array) -> void:
	var idx: Array = range(names.size())
	var keys := PackedFloat32Array()
	for i: int in names.size():
		var f: Vector2i = kit.piece(names[i]).foot
		keys.append((pos[i].x + f.x + pos[i].y + f.y) * 1000.0 + pos[i].x + f.x)
	idx.sort_custom(func(a: int, b: int) -> bool: return keys[a] < keys[b])
	for k: Variant in idx:
		var i: int = k
		city.names.append(names[i])
		city.positions.append(pos[i])
