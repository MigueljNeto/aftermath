class_name CityWorld
extends RefCounted
## Transforma a cidade gerada (CityLayout) no mundo jogável (WorldDefinition), usando o
## mundo fixo (data/world/world.tres) como molde (ADR-051):
##   - regiões: mesmos IDs e nomes; área = pisos da região; vizinhas = regiões que se
##     tocam; infectados e sobreviventes escalam pela área (mesma densidade do molde);
##     nível de infecção, controle e soldados da facção vêm do molde;
##   - locais: um por sítio da cidade, com o ID, o nome e o estoque do local do molde
##     de mesmo tipo e região; a posição é o centro do marco;
##   - rotas: árvore mínima entre os locais e as ligações curtas extras até ter
##     tantas rotas quanto o molde; cada rota guarda o caminho pelas ruas (entradas
##     dos marcos). A duração continua pela distância em linha reta (WorldQueries).

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## Dados do jogo com o mundo trocado pela cidade da semente (e a cidade, para desenhar).
static func data_for(city_seed: int, template: CityTemplate = null) -> Array:
	var data: GameData = GameData.load_default()
	var kit: CityKit = CityKit.load_default()
	var city: CityLayout = CityGenerator.generate(template if template != null else CityTemplate.new(), kit, city_seed)
	data.world = build(city, data.world)
	data.city = city
	return [data, city]


static func build(city: CityLayout, mold: WorldDefinition) -> WorldDefinition:
	var w := WorldDefinition.new()
	w.size = city.size
	w.location_types = mold.location_types
	w.safe_regions_needed = mold.safe_regions_needed
	w.safe_hold_days = mold.safe_hold_days
	var regions: Array[RegionDefinition] = []
	for r: int in city.region_kinds.size():
		regions.append(_region(city, r, mold))
	w.regions = regions
	var locations: Array[LocationDefinition] = []
	var entrances: Dictionary[StringName, Vector2i] = {}
	var used: Dictionary[StringName, int] = {}
	for site: CityLayout.Site in city.sites:
		var region_id: StringName = city.region_kinds[site.region]
		var loc: LocationDefinition = _location(site, region_id, mold, used)
		locations.append(loc)
		entrances[loc.id] = site.entrance
		if site.type_id == &"military_base" and w.home_location == &"":
			w.home_location = loc.id
	w.locations = locations
	if w.home_location == &"" and not locations.is_empty():
		w.home_location = locations[0].id
	w.routes = _routes(city, locations, entrances, mold.routes.size())
	return w


static func _region(city: CityLayout, r: int, mold: WorldDefinition) -> RegionDefinition:
	var kind: StringName = city.region_kinds[r]
	var src: RegionDefinition = mold.region(kind)
	var def := RegionDefinition.new()
	def.id = kind
	var lo := Vector2i(city.size)
	var hi := Vector2i(-1, -1)
	var area: int = 0
	var neighbors: Dictionary[int, bool] = {}
	for y: int in city.size.y:
		for x: int in city.size.x:
			if city.region[city.index(x, y)] != r:
				continue
			area += 1
			lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
			hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
			for d: Vector2i in DIRS:
				var n: Vector2i = Vector2i(x, y) + d
				if city.inside(n.x, n.y) and city.region[city.index(n.x, n.y)] != r:
					neighbors[city.region[city.index(n.x, n.y)]] = true
	def.bounds = Rect2i(lo, hi - lo + Vector2i.ONE)
	def.area_tiles = area
	var nb: Array[StringName] = []
	for other: int in neighbors:
		nb.append(city.region_kinds[other])
	nb.sort()
	def.neighbors = nb
	if src != null:
		var scale: float = float(area) / maxf(1.0, src.area())
		def.display_name = src.display_name
		def.infection = src.infection
		def.infected = roundi(src.infected * scale)
		def.survivors = roundi(src.survivors * scale)
		def.controller = src.controller
		def.faction_soldiers = src.faction_soldiers
	else:
		def.display_name = String(kind).capitalize()
	return def


static func _location(site: CityLayout.Site, region_id: StringName, mold: WorldDefinition,
		used: Dictionary[StringName, int]) -> LocationDefinition:
	var src: LocationDefinition = null
	for l: LocationDefinition in mold.locations:
		if l.region_id == region_id and l.type_id == site.type_id:
			src = l
			break
	if src == null:
		for l: LocationDefinition in mold.locations:
			if l.type_id == site.type_id:
				src = l
				break
	var loc := LocationDefinition.new()
	var base_id: StringName = src.id if src != null else StringName("%s_%s" % [site.type_id, region_id])
	var n: int = used.get(base_id, 0)
	used[base_id] = n + 1
	loc.id = base_id if n == 0 else StringName("%s_%d" % [base_id, n + 1])
	loc.display_name = src.display_name if src != null else String(site.type_id).capitalize()
	loc.region_id = region_id
	loc.type_id = site.type_id
	var c: Vector2 = Vector2(site.rect.position) + Vector2(site.rect.size) / 2.0
	loc.position = Vector2i(roundi(c.x), roundi(c.y))
	loc.stock = src.stock.duplicate(true) if src != null and src.stock != null else ResourceAmounts.new()
	return loc


# ------------------------------------------------------------------ rotas

static func _routes(city: CityLayout, locs: Array[LocationDefinition], entrances: Dictionary[StringName, Vector2i],
		target: int) -> Array[RouteDefinition]:
	var n: int = locs.size()
	var pairs: Array[Vector3] = []   # (distância, i, j)
	for i: int in n:
		for j: int in range(i + 1, n):
			pairs.append(Vector3(Vector2(locs[i].position).distance_to(Vector2(locs[j].position)), i, j))
	pairs.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
	var group := PackedInt32Array()
	for i: int in n:
		group.append(i)
	var chosen: Array[Vector2i] = []
	for p: Vector3 in pairs:   # árvore mínima (Kruskal)
		var a: int = _root(group, int(p.y))
		var b: int = _root(group, int(p.z))
		if a != b:
			group[a] = b
			chosen.append(Vector2i(int(p.y), int(p.z)))
	for p: Vector3 in pairs:   # ligações curtas extras
		if chosen.size() >= maxi(target, n - 1):
			break
		var e := Vector2i(int(p.y), int(p.z))
		if not e in chosen and not _redundant(locs, chosen, e):
			chosen.append(e)
	var out: Array[RouteDefinition] = []
	for e: Vector2i in chosen:
		var r := RouteDefinition.new()
		r.from_id = locs[e.x].id
		r.to_id = locs[e.y].id
		r.street_path = street_path(city, entrances[r.from_id], entrances[r.to_id])
		out.append(r)
	return out


static func _root(group: PackedInt32Array, i: int) -> int:
	while group[i] != i:
		i = group[i]
	return i


## A ligação quase repete um caminho de dois trechos já escolhido (triângulo achatado)?
static func _redundant(locs: Array[LocationDefinition], chosen: Array[Vector2i], e: Vector2i) -> bool:
	var a := Vector2(locs[e.x].position)
	var b := Vector2(locs[e.y].position)
	var direct: float = a.distance_to(b)
	for k: int in locs.size():
		if k == e.x or k == e.y:
			continue
		var ak: bool = Vector2i(mini(e.x, k), maxi(e.x, k)) in chosen
		var kb: bool = Vector2i(mini(e.y, k), maxi(e.y, k)) in chosen
		if ak and kb:
			var via: float = a.distance_to(Vector2(locs[k].position)) + Vector2(locs[k].position).distance_to(b)
			if via < direct * 1.15:
				return true
	return false


## Caminho mais curto pelas ruas entre dois pisos de rua (busca em largura).
static func street_path(city: CityLayout, from: Vector2i, to: Vector2i) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not city.is_road(from.x, from.y) or not city.is_road(to.x, to.y):
		return out
	var prev: Dictionary[Vector2i, Vector2i] = {from: from}
	var queue: Array[Vector2i] = [from]
	var head: int = 0
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		if p == to:
			break
		for d: Vector2i in DIRS:
			var q: Vector2i = p + d
			if city.is_road(q.x, q.y) and not prev.has(q):
				prev[q] = p
				queue.append(q)
	if not prev.has(to):
		return out
	var cur: Vector2i = to
	while cur != from:
		out.append(Vector2(cur))
		cur = prev[cur]
	out.append(Vector2(from))
	out.reverse()
	return out
