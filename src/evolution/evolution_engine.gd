class_name EvolutionEngine
extends RefCounted
# Детерминированная макро-эволюция EVOLAND:
# - 3 стартовых вида (grazer/scavenger/predator) с 10-признаковыми геномами;
# - популяции по клеткам MacroWorld (64×64), ёмкости биомов, сезоны, хищничество;
# - месячный отбор к оптимуму среды + мутации, миграция, видообразование, вымирание;
# - порог разумности, события, сериализация и материализация локальных существ.

const STATE_VERSION: int = 1
const ROLE_NAMES: Array[String] = ["grazer", "scavenger", "predator"]
const ROLE_RANK := {"grazer": 0, "scavenger": 1, "predator": 2}
const ROLE_SALT := {"grazer": 101, "scavenger": 202, "predator": 303}
const ROLE_GROWTH := {"grazer": 0.16, "scavenger": 0.10, "predator": 0.07}
# Ёмкости по биомам [ocean, beach, plains, forest, desert, tundra, mountains].
const BASE_CAPS := {
	"grazer": [0, 5, 70, 55, 18, 32, 6],
	"scavenger": [0, 8, 30, 35, 18, 20, 14],
	"predator": [0, 0, 14, 18, 4, 8, 3],
}
const SEASON_CAP_FACTOR: Array[float] = [1.0, 1.05, 0.95, 0.80]
const SEASON_GROWTH_FACTOR := {
	"grazer": [1.10, 1.08, 0.98, 0.82],
	"scavenger": [1.05, 1.0, 0.95, 0.88],
	"predator": [0.95, 1.0, 0.95, 0.85],
}
const SELECTION_RATE: float = 0.02
const MUTATION_AMPLITUDE: float = 0.008
const SPECIATION_DIVERGENCE: float = 0.11
const SPECIATION_MIN_POP: int = 80
const MAX_SPECIES: int = 4
# Порог подобран по модели оптимума M2 (максимум sapience_potential ~0.68):
# 0.62 позволяет разумности возникнуть естественно за 3–6 игровых лет.
const SAPIENCE_THRESHOLD: float = 0.62
const SAPIENCE_MIN_POP: int = 100
const SAPIENCE_MIN_AGE_MONTHS: int = 24
const MAX_EVENTS: int = 128

var world_seed: int = 1
var macro: MacroWorld = null
var grid_width: int = 64
var grid_height: int = 64
var cell_count: int = 4096
var month_index: int = 0
var next_species_num: int = 1
var speciation_count: int = 0
var extinction_count: int = 0
var sapience_count: int = 0

var species: Dictionary = {}          # StringName -> запись вида
var order: Array[StringName] = []     # порядок создания видов
var events: Array[Dictionary] = []    # ограниченный журнал событий


func _init(p_world_seed: int = 1, p_macro: MacroWorld = null, custom_templates: Array = [], initialize: bool = true) -> void:
	world_seed = p_world_seed
	macro = p_macro if p_macro != null else MacroWorld.new(p_world_seed)
	grid_width = macro.grid_width
	grid_height = macro.grid_height
	cell_count = grid_width * grid_height
	if not initialize:
		return
	var templates: Array = custom_templates
	if templates.is_empty():
		templates = Genome.load_species_templates()
	for raw_template in templates:
		if typeof(raw_template) != TYPE_DICTIONARY:
			continue
		_initialize_species_from_template(raw_template)
	next_species_num = order.size() + 1


func _initialize_species_from_template(template: Dictionary) -> void:
	var sid := StringName(str(template.get("id", "")))
	if sid == &"" or species.has(sid):
		return
	var role: String = str(template.get("role", "grazer"))
	if not ROLE_RANK.has(role):
		role = "grazer"
	var genome: Dictionary = Genome.clamp_genome(template.get("genome", {}))
	var pop := PackedInt32Array()
	pop.resize(cell_count)
	pop.fill(0)
	var total: int = 0
	var salt: int = int(ROLE_SALT[role])
	var biome_ids: PackedInt32Array = macro.biome_id
	var caps: Array = BASE_CAPS[role]
	var chance: int = 65 if role == "grazer" else (45 if role == "scavenger" else 30)
	for idx in range(cell_count):
		var biome: int = biome_ids[idx]
		var cap: int = int(caps[biome])
		if cap <= 0:
			continue
		var hv: int = _hash_idx(idx, salt)
		if hv % 100 >= chance:
			continue
		var base_amount: int = maxi(2, int(cap * 0.5))
		var spread: int = maxi(1, int(cap / 3))
		var amount: int = base_amount + ((hv / 100) % spread)
		pop[idx] = amount
		total += amount
	# Если шаблон кастомный и редко встречается — гарантируем стартовую популяцию на суше.
	if total <= 0:
		for idx in range(cell_count):
			if biome_ids[idx] != MacroWorld.OCEAN:
				pop[idx] = 24
				total += 24
				break
	species[sid] = {
		"id": sid,
		"name": str(template.get("name", str(sid))),
		"role": role,
		"parent": &"",
		"origin_month": 0,
		"genome": genome,
		"ancestor_genome": genome.duplicate(true),
		"derived": Genome.derived_stats(genome),
		"population": pop,
		"total_population": total,
		"sapient": false,
		"extinct": false,
		"extinct_month": -1,
	}
	order.append(sid)


func _hash_idx(idx: int, salt: int) -> int:
	var h: int = (world_seed & 0x7FFFFFFF)
	h = (h * 131 + (idx & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = (h * 131 + (salt & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return h ^ (h >> 16)


func _ordered_active_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for sid in order:
		if not species[sid]["extinct"]:
			ids.append(sid)
	var order_pos := {}
	for i in range(order.size()):
		order_pos[order[i]] = i
	ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		var ra: int = int(ROLE_RANK.get(species[a]["role"], 9))
		var rb: int = int(ROLE_RANK.get(species[b]["role"], 9))
		if ra != rb:
			return ra < rb
		return int(order_pos[a]) < int(order_pos[b]))
	return ids


func _caps_for_role(role: String, cap_factor: float) -> PackedInt32Array:
	var base: Array = BASE_CAPS.get(role, BASE_CAPS["grazer"])
	var out := PackedInt32Array()
	out.resize(7)
	for biome in range(7):
		out[biome] = int(round(float(base[biome]) * cap_factor))
	return out


func _sum_grazer_populations(active_ids: Array[StringName]) -> PackedInt32Array:
	var total := PackedInt32Array()
	total.resize(cell_count)
	total.fill(0)
	for sid in active_ids:
		var sp: Dictionary = species[sid]
		if sp["role"] != "grazer" or sp["extinct"]:
			continue
		var pop: PackedInt32Array = sp["population"]
		for idx in range(cell_count):
			total[idx] += pop[idx]
	return total


func _compute_optimum(biome_pop: PackedInt32Array, avg_temp: float, season: int) -> Dictionary:
	var total: float = 0.0
	for biome in range(7):
		total += float(biome_pop[biome])
	if total <= 0.0:
		return {}
	var f_beach: float = float(biome_pop[MacroWorld.BEACH]) / total
	var f_plains: float = float(biome_pop[MacroWorld.PLAINS]) / total
	var f_forest: float = float(biome_pop[MacroWorld.FOREST]) / total
	var f_desert: float = float(biome_pop[MacroWorld.DESERT]) / total
	var f_tundra: float = float(biome_pop[MacroWorld.TUNDRA]) / total
	var f_mountain: float = float(biome_pop[MacroWorld.MOUNTAINS]) / total
	var temp_eff: float = clampf(avg_temp + WeatherSystem.season_temperature_offset(season), 0.0, 1.0)
	var cold: float = clampf((0.35 - temp_eff) * 2.0, 0.0, 1.0)
	var warm: float = temp_eff
	var sociability_opt: float = clampf(4.5 + f_plains * 1.5 + f_forest * 0.8, 0.0, 10.0)
	return {
		&"size": clampf(5.0 + f_forest * 1.0 + f_plains * 0.8 - f_desert * 0.6, 1.0, 10.0),
		&"speed": clampf(5.0 + f_plains * 2.0 + f_desert * 1.0 - f_forest * 1.2, 1.0, 10.0),
		&"armor": clampf(3.0 + cold * 2.5 + f_mountain * 2.0 + f_desert * 1.0 + f_beach * 0.5, 0.0, 10.0),
		&"endurance": clampf(5.0 + cold * 1.8 + f_mountain * 1.5 + f_desert * 1.0 + f_tundra * 0.8, 1.0, 10.0),
		&"agility": clampf(5.0 + f_forest * 1.8 + f_mountain * 0.8 - f_desert * 0.5, 1.0, 10.0),
		&"senses": clampf(5.5 + f_forest * 2.0 + f_plains * 1.0 + cold * 0.5, 1.0, 10.0),
		&"camouflage": clampf(3.0 + f_forest * 3.5 + f_tundra * 1.0, 0.0, 10.0),
		&"sociability": sociability_opt,
		&"fecundity": clampf(5.5 + warm * 1.2, 1.0, 10.0),
		&"intellect": clampf(4.5 + f_forest * 2.5 + f_plains * 2.5 + sociability_opt * 0.12, 0.0, 10.0),
	}


func _add_event(event: Dictionary) -> void:
	events.append(event)
	while events.size() > MAX_EVENTS:
		events.pop_front()


func tick_month() -> void:
	if macro == null:
		return
	month_index += 1
	var day_approx: int = maxi(0, (month_index - 1) * 30)
	var season: int = WeatherSystem.season_index_for_day(day_approx)
	var cap_factor: float = SEASON_CAP_FACTOR[clampi(season, 0, 3)]
	var active_ids: Array[StringName] = _ordered_active_ids()
	var grazer_total: PackedInt32Array = _sum_grazer_populations(active_ids)
	var caps_by_role: Dictionary = {}
	for role in ROLE_NAMES:
		caps_by_role[role] = _caps_for_role(role, cap_factor)
	for sid in active_ids:
		var sp: Dictionary = species[sid]
		if sp["extinct"]:
			continue
		_tick_species(sid, sp, season, caps_by_role[sp["role"]], grazer_total)


func _tick_species(sid: StringName, sp: Dictionary, season: int, caps: PackedInt32Array,
		grazer_total: PackedInt32Array) -> void:
	var role: String = sp["role"]
	var pop: PackedInt32Array = sp["population"]
	var growth_series: Array = SEASON_GROWTH_FACTOR.get(role, SEASON_GROWTH_FACTOR["grazer"])
	var growth_rate: float = float(ROLE_GROWTH.get(role, 0.1)) * float(growth_series[clampi(season, 0, 3)])
	var biome_ids: PackedInt32Array = macro.biome_id
	var temps: PackedFloat32Array = macro.temperature
	var moists: PackedFloat32Array = macro.moisture
	var gw: int = grid_width
	var gh: int = grid_height
	var seed_masked: int = world_seed & 0x7FFFFFFF
	var salt: int = int(ROLE_SALT.get(role, 101))
	var month: int = month_index
	var total: int = 0
	var biome_pop := PackedInt32Array()
	biome_pop.resize(7)
	biome_pop.fill(0)
	var temp_sum: float = 0.0
	var moist_sum: float = 0.0
	var mig_to: Array[int] = []
	var mig_amt: Array[int] = []
	var is_predator: bool = role == "predator"
	var is_grazer: bool = role == "grazer"

	for idx in range(cell_count):
		var p: int = pop[idx]
		if p <= 0:
			continue
		var biome: int = biome_ids[idx]
		var cap: int = caps[biome]
		if cap <= 0:
			pop[idx] = 0
			continue
		var factor: float = 1.0
		if is_predator:
			factor = clampf(float(grazer_total[idx]) / 18.0, 0.15, 1.0)
		var logistic: float = 1.0 - float(p) / float(maxi(cap, 1))
		var change: int = int(round(float(p) * growth_rate * factor * logistic))
		if change == 0 and p >= cap:
			change = -1
		var new_p: int = clampi(p + change, 0, maxi(cap, 1))
		if new_p > 5:
			var h: int = (seed_masked * 31 + (idx & 0x7FFFFFFF) * 131 + month * 17 + salt) & 0x7FFFFFFF
			h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
			if h % 100 < 4:
				var dir: int = (h / 100) % 4
				var nx: int = idx % gw
				var nz: int = idx / gw
				if dir == 0:
					nx += 1
				elif dir == 1:
					nx -= 1
				elif dir == 2:
					nz += 1
				else:
					nz -= 1
				if nx >= 0 and nx < gw and nz >= 0 and nz < gh:
					var nidx: int = nz * gw + nx
					if caps[biome_ids[nidx]] > 0 and pop[nidx] < caps[biome_ids[nidx]]:
						var migrate: int = maxi(1, new_p / 16)
						mig_to.append(nidx)
						mig_amt.append(migrate)
						new_p -= migrate
		pop[idx] = new_p
		if new_p > 0:
			total += new_p
			biome_pop[biome] += new_p
			temp_sum += float(new_p) * temps[idx]
			moist_sum += float(new_p) * moists[idx]

	for mi in range(mig_to.size()):
		var target: int = mig_to[mi]
		var amount: int = mig_amt[mi]
		pop[target] += amount
		var tbiome: int = biome_ids[target]
		total += amount
		biome_pop[tbiome] += amount
		temp_sum += float(amount) * temps[target]
		moist_sum += float(amount) * moists[target]

	sp["population"] = pop
	if total <= 0:
		sp["total_population"] = 0
		sp["extinct"] = true
		sp["extinct_month"] = month_index
		extinction_count += 1
		_add_event({"month": month_index, "type": "extinction", "species": sid})
		return

	sp["total_population"] = total
	var avg_temp: float = temp_sum / float(total)
	var optimum: Dictionary = _compute_optimum(biome_pop, avg_temp, season)
	var genome: Dictionary = sp["genome"]
	if not optimum.is_empty():
		var rng := EvolRng.new(EvolRng.seed_from_parts([world_seed, "evolution", month_index, str(sid)]))
		var new_genome := {}
		for trait_id in Genome.TRAIT_IDS:
			var b: Vector2 = Genome.bounds(trait_id)
			var current: float = float(genome.get(trait_id, (b.x + b.y) * 0.5))
			var target: float = float(optimum.get(trait_id, current))
			var delta: float = (target - current) * SELECTION_RATE
			delta += (rng.next_float() * 2.0 - 1.0) * MUTATION_AMPLITUDE * (b.y - b.x)
			new_genome[trait_id] = clampf(current + delta, b.x, b.y)
		genome = new_genome
		sp["genome"] = genome
		sp["derived"] = Genome.derived_stats(genome)

	var derived: Dictionary = sp["derived"]
	if not sp["sapient"]:
		var potential: float = float(derived.get("sapience_potential", 0.0))
		var age_months: int = month_index - int(sp["origin_month"])
		if potential >= SAPIENCE_THRESHOLD and total >= SAPIENCE_MIN_POP and age_months >= SAPIENCE_MIN_AGE_MONTHS:
			sp["sapient"] = true
			sapience_count += 1
			_add_event({"month": month_index, "type": "sapience", "species": sid})

	var divergence: float = Genome.distance(genome, sp["ancestor_genome"])
	if divergence >= SPECIATION_DIVERGENCE and total >= SPECIATION_MIN_POP and species.size() < MAX_SPECIES:
		_speciate(sid, sp, pop, total)


func _speciate(sid: StringName, sp: Dictionary, pop: PackedInt32Array, old_total: int) -> void:
	var new_id := StringName("sp_%03d" % next_species_num)
	# Географическое (аллопатрическое) деление: часть клеток целиком уходит
	# дочернему виду, остальные остаются родительскому. Сумма популяций
	# сохраняется, а число занятых клеток не удваивается.
	var split_total: int = 0
	var child_mask := PackedByteArray()
	child_mask.resize(cell_count)
	child_mask.fill(0)
	var salt: int = month_index * 1009 + next_species_num * 7919
	for idx in range(cell_count):
		var p: int = pop[idx]
		if p < 2:
			continue
		if (_hash_idx(idx, salt) % 2) == 0:
			child_mask[idx] = 1
			split_total += p
	if split_total < 20 or old_total - split_total < 20:
		return
	next_species_num += 1
	var new_pop := PackedInt32Array()
	new_pop.resize(cell_count)
	new_pop.fill(0)
	for idx in range(cell_count):
		if child_mask[idx] == 1:
			new_pop[idx] = pop[idx]
			pop[idx] = 0
	sp["population"] = pop
	sp["total_population"] = old_total - split_total
	sp["ancestor_genome"] = sp["genome"].duplicate(true)

	var rng := EvolRng.new(EvolRng.seed_from_parts([world_seed, "speciation", month_index, str(sid), str(new_id)]))
	var child_genome: Dictionary = Genome.mutate(sp["genome"], rng, 0.6, 0.035)
	var parent_name: String = str(sp["name"])
	var suffix: String = _roman(species.size() + 1)
	var child_name: String = "%s %s" % [parent_name.split(" ")[0], suffix] if parent_name.contains(" ") else "%s %s" % [parent_name, suffix]
	species[new_id] = {
		"id": new_id,
		"name": child_name,
		"role": sp["role"],
		"parent": sid,
		"origin_month": month_index,
		"genome": child_genome,
		"ancestor_genome": child_genome.duplicate(true),
		"derived": Genome.derived_stats(child_genome),
		"population": new_pop,
		"total_population": split_total,
		"sapient": false,
		"extinct": false,
		"extinct_month": -1,
	}
	order.append(new_id)
	speciation_count += 1
	_add_event({"month": month_index, "type": "speciation", "parent": sid, "species": new_id})


static func _roman(number: int) -> String:
	var values: Array = [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]
	var remaining: int = maxi(number, 1)
	var out: String = ""
	for pair in values:
		var value: int = int(pair[0])
		var symbol: String = str(pair[1])
		while remaining >= value:
			out += symbol
			remaining -= value
	return out


func total_population() -> int:
	var total: int = 0
	for sid in order:
		total += int(species[sid]["total_population"])
	return total


func sapient_species() -> Array[StringName]:
	var out: Array[StringName] = []
	for sid in order:
		if species[sid]["sapient"] and not species[sid]["extinct"]:
			out.append(sid)
	return out


func sapient_populations() -> Array[Dictionary]:
	# Срез для цивилизации: живые разумные виды с плотной популяцией по макроклеткам.
	var out: Array[Dictionary] = []
	for sid in sapient_species():
		var sp: Dictionary = species[sid]
		var pop: PackedInt32Array = sp["population"]
		out.append({
			"id": sid,
			"name": sp["name"],
			"role": sp["role"],
			"genome": sp["genome"].duplicate(true),
			"derived": sp["derived"].duplicate(true),
			"total_population": int(sp["total_population"]),
			"population": pop.duplicate(),
		})
	return out


func species_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid in order:
		var sp: Dictionary = species[sid]
		out.append({
			"id": sid,
			"name": sp["name"],
			"role": sp["role"],
			"parent": sp["parent"],
			"origin_month": sp["origin_month"],
			"genome": sp["genome"].duplicate(true),
			"derived": sp["derived"].duplicate(true),
			"total_population": sp["total_population"],
			"sapient": sp["sapient"],
			"extinct": sp["extinct"],
			"extinct_month": sp["extinct_month"],
		})
	return out


func get_population(species_id: StringName, cell: Vector2i) -> int:
	if not species.has(species_id) or not macro.in_bounds_cell(cell):
		return 0
	var pop: PackedInt32Array = species[species_id]["population"]
	return pop[macro.cell_index(cell)]


func materialize_local(cell: Vector2i, budget: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if budget <= 0 or macro == null or not macro.in_bounds_cell(cell):
		return result
	var idx: int = macro.cell_index(cell)
	var present: Array[StringName] = []
	for sid in _ordered_active_ids():
		if species[sid]["population"][idx] > 0:
			present.append(sid)
	if present.is_empty():
		return result
	var rng := EvolRng.new(EvolRng.seed_from_parts([world_seed, "materialize", month_index, cell.x, cell.y]))
	var cursor: int = 0
	while result.size() < budget:
		var sid: StringName = present[cursor % present.size()]
		var sp: Dictionary = species[sid]
		var dx: int = int(floor(rng.next_float() * 16.0)) - 8
		var dz: int = int(floor(rng.next_float() * 16.0)) - 8
		result.append({
			"species_id": sid,
			"name": sp["name"],
			"role": sp["role"],
			"genome": sp["genome"].duplicate(true),
			"derived": sp["derived"].duplicate(true),
			"offset": Vector2i(dx, dz),
			"sapient": sp["sapient"],
		})
		cursor += 1
	return result


func serialize_state() -> Dictionary:
	var species_out: Array = []
	for sid in order:
		var sp: Dictionary = species[sid]
		var pop: PackedInt32Array = sp["population"]
		var sparse: Array = []
		for idx in range(cell_count):
			if pop[idx] > 0:
				sparse.append([idx, pop[idx]])
		species_out.append({
			"id": str(sid),
			"name": sp["name"],
			"role": sp["role"],
			"parent": str(sp["parent"]),
			"origin_month": sp["origin_month"],
			"genome": sp["genome"].duplicate(true),
			"ancestor_genome": sp["ancestor_genome"].duplicate(true),
			"total_population": sp["total_population"],
			"sapient": sp["sapient"],
			"extinct": sp["extinct"],
			"extinct_month": sp["extinct_month"],
			"population": sparse,
		})
	var order_out: Array = []
	for sid in order:
		order_out.append(str(sid))
	var events_out: Array = []
	for raw_event in events:
		events_out.append(_normalize_event(raw_event))
	return {
		"version": STATE_VERSION,
		"seed": world_seed,
		"grid_width": grid_width,
		"grid_height": grid_height,
		"month_index": month_index,
		"next_species_num": next_species_num,
		"speciation_count": speciation_count,
		"extinction_count": extinction_count,
		"sapience_count": sapience_count,
		"order": order_out,
		"species": species_out,
		"events": events_out,
	}


static func _normalize_event(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var out: Dictionary = (raw as Dictionary).duplicate(true)
	for int_key in ["month", "cell_x", "cell_z"]:
		if out.has(int_key) and _is_int_like(out[int_key]):
			out[int_key] = int(out[int_key])
	return out


static func _is_int_like(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f: float = value
		return is_finite(f) and f == floorf(f)
	return false


static func validate_state(data: Dictionary) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	if not data.has("version") or not _is_int_like(data.get("version")) or int(data["version"]) != STATE_VERSION:
		return false
	for key in ["seed", "grid_width", "grid_height", "month_index", "next_species_num", "speciation_count", "extinction_count", "sapience_count"]:
		if not data.has(key) or not _is_int_like(data[key]):
			return false
	var gw: int = int(data["grid_width"])
	var gh: int = int(data["grid_height"])
	if gw <= 0 or gh <= 0:
		return false
	var expected_cells: int = gw * gh
	if int(data["month_index"]) < 0 or int(data["next_species_num"]) < 1:
		return false
	if not data.has("order") or typeof(data["order"]) != TYPE_ARRAY:
		return false
	if not data.has("species") or typeof(data["species"]) != TYPE_ARRAY:
		return false
	var order_ids: Array[String] = []
	var seen_ids := {}
	for raw_id in data["order"]:
		if typeof(raw_id) != TYPE_STRING and typeof(raw_id) != TYPE_STRING_NAME:
			return false
		var id_text: String = str(raw_id)
		if id_text == "" or seen_ids.has(id_text):
			return false
		seen_ids[id_text] = true
		order_ids.append(id_text)
	if data["species"].size() != order_ids.size():
		return false
	var species_ids := {}
	for raw_rec in data["species"]:
		if typeof(raw_rec) != TYPE_DICTIONARY:
			return false
		var rec: Dictionary = raw_rec
		for key in ["id", "name", "role", "parent", "origin_month", "genome", "ancestor_genome", "total_population", "sapient", "extinct", "extinct_month", "population"]:
			if not rec.has(key):
				return false
		var sid: String = str(rec["id"])
		if not seen_ids.has(sid) or species_ids.has(sid):
			return false
		species_ids[sid] = true
		if not Genome.validate(rec["genome"]) or not Genome.validate(rec["ancestor_genome"]):
			return false
		if not ROLE_RANK.has(str(rec["role"])):
			return false
		if typeof(rec["sapient"]) != TYPE_BOOL or typeof(rec["extinct"]) != TYPE_BOOL:
			return false
		if not _is_int_like(rec["origin_month"]) or not _is_int_like(rec["extinct_month"]):
			return false
		if not _is_int_like(rec["total_population"]) or int(rec["total_population"]) < 0:
			return false
		if typeof(rec["population"]) != TYPE_ARRAY:
			return false
		var prev_idx: int = -1
		var pop_sum: int = 0
		for raw_pair in rec["population"]:
			if typeof(raw_pair) != TYPE_ARRAY or raw_pair.size() != 2:
				return false
			if not _is_int_like(raw_pair[0]) or not _is_int_like(raw_pair[1]):
				return false
			var cell_idx: int = int(raw_pair[0])
			var amount: int = int(raw_pair[1])
			if cell_idx < 0 or cell_idx >= expected_cells or cell_idx <= prev_idx or amount <= 0:
				return false
			prev_idx = cell_idx
			pop_sum += amount
		if pop_sum != int(rec["total_population"]):
			return false
	for raw_id in order_ids:
		var rec_id: String = raw_id
		var parent_text: String = ""
		for raw_rec in data["species"]:
			if str(raw_rec["id"]) == rec_id:
				parent_text = str(raw_rec["parent"])
				break
		if parent_text != "" and not species_ids.has(parent_text):
			return false
	if not data.has("events") or typeof(data["events"]) != TYPE_ARRAY:
		return false
	return true


func deserialize_state(data: Dictionary) -> bool:
	if not validate_state(data):
		return false
	if int(data["grid_width"]) != grid_width or int(data["grid_height"]) != grid_height:
		return false
	if int(data["seed"]) != world_seed:
		return false
	var temp_species: Dictionary = {}
	var temp_order: Array[StringName] = []
	for raw_rec in data["species"]:
		var rec: Dictionary = raw_rec
		var sid := StringName(str(rec["id"]))
		var pop := PackedInt32Array()
		pop.resize(cell_count)
		pop.fill(0)
		var total: int = 0
		for raw_pair in rec["population"]:
			var idx: int = int(raw_pair[0])
			var amount: int = int(raw_pair[1])
			pop[idx] = amount
			total += amount
		var genome: Dictionary = Genome.clamp_genome(rec["genome"])
		temp_species[sid] = {
			"id": sid,
			"name": str(rec["name"]),
			"role": str(rec["role"]),
			"parent": StringName(str(rec["parent"])),
			"origin_month": int(rec["origin_month"]),
			"genome": genome,
			"ancestor_genome": Genome.clamp_genome(rec["ancestor_genome"]),
			"derived": Genome.derived_stats(genome),
			"population": pop,
			"total_population": total,
			"sapient": bool(rec["sapient"]),
			"extinct": bool(rec["extinct"]),
			"extinct_month": int(rec["extinct_month"]),
		}
	for raw_id in data["order"]:
		temp_order.append(StringName(str(raw_id)))
	var temp_events: Array[Dictionary] = []
	for raw_event in data["events"]:
		if typeof(raw_event) != TYPE_DICTIONARY:
			return false
		temp_events.append(_normalize_event(raw_event))
	species = temp_species
	order = temp_order
	events = temp_events
	month_index = int(data["month_index"])
	next_species_num = int(data["next_species_num"])
	speciation_count = int(data["speciation_count"])
	extinction_count = int(data["extinction_count"])
	sapience_count = int(data["sapience_count"])
	return true


func state_hash() -> String:
	return StateHash.hash_value(serialize_state())
