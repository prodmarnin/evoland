class_name Genome
extends RefCounted
# 10-признаковый геном существ EVOLAND и чистые функции над ним.
# Признаки нормализуются в [0,1] относительно границ; мутации детерминированы EvolRng.

const TRAIT_IDS: Array[StringName] = [
	&"size", &"speed", &"armor", &"endurance", &"agility",
	&"senses", &"camouflage", &"sociability", &"fecundity", &"intellect",
]

const DEFAULT_TEMPLATE_PATH: String = "res://data/evolution/species.json"


static func bounds(trait_id: StringName) -> Vector2:
	match trait_id:
		&"size":
			return Vector2(1.0, 10.0)
		&"speed", &"endurance", &"agility", &"senses", &"fecundity":
			return Vector2(1.0, 10.0)
		&"armor", &"camouflage", &"sociability", &"intellect":
			return Vector2(0.0, 10.0)
		_:
			return Vector2(0.0, 10.0)


static func normalized(trait_id: StringName, value: float) -> float:
	var b: Vector2 = bounds(trait_id)
	return clampf((value - b.x) / (b.y - b.x), 0.0, 1.0)


static func clamp_genome(genome: Dictionary) -> Dictionary:
	var out := {}
	for trait_id in TRAIT_IDS:
		var b: Vector2 = bounds(trait_id)
		var raw: Variant = genome.get(trait_id, (b.x + b.y) * 0.5)
		var value: float = clampf(float(raw), b.x, b.y)
		out[trait_id] = value
	return out


static func validate(genome: Dictionary) -> bool:
	if typeof(genome) != TYPE_DICTIONARY:
		return false
	for trait_id in TRAIT_IDS:
		if not genome.has(trait_id):
			return false
		var raw: Variant = genome[trait_id]
		if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
			return false
		var value: float = float(raw)
		if is_nan(value) or is_inf(value):
			return false
		var b: Vector2 = bounds(trait_id)
		if value < b.x or value > b.y:
			return false
	return true


static func derived_stats(genome: Dictionary) -> Dictionary:
	var g: Dictionary = clamp_genome(genome)
	var size: float = g[&"size"]
	var speed: float = g[&"speed"]
	var armor: float = g[&"armor"]
	var endurance: float = g[&"endurance"]
	var agility: float = g[&"agility"]
	var senses: float = g[&"senses"]
	var camouflage: float = g[&"camouflage"]
	var sociability: float = g[&"sociability"]
	var intellect: float = g[&"intellect"]
	var sapience_potential: float = (
		normalized(&"intellect", intellect) * 0.45
		+ normalized(&"senses", senses) * 0.25
		+ normalized(&"sociability", sociability) * 0.20
		+ normalized(&"agility", agility) * 0.10
	)
	return {
		"health": roundf(12.0 + size * 9.0 + armor * 5.0 + endurance * 4.0),
		"damage": roundf(2.0 + size * 1.8 + agility * 1.2),
		"mobility": roundf(maxf(0.5, (speed * 0.5 + agility * 0.5) * (1.15 - size * 0.05))),
		"perception": roundf(2.0 + senses * 1.4),
		"stealth": roundf(camouflage * 0.1),
		"upkeep": roundf(1.0 + size * 0.9 + speed * 0.5 + armor * 0.4 + senses * 0.2),
		"sapience_potential": roundf(sapience_potential * 1000.0) / 1000.0,
	}


static func mutate(genome: Dictionary, rng: EvolRng, rate: float, step: float) -> Dictionary:
	var out := {}
	for trait_id in TRAIT_IDS:
		var b: Vector2 = bounds(trait_id)
		var value: float = float(genome.get(trait_id, (b.x + b.y) * 0.5))
		if rate > 0.0 and rng.next_float() < rate:
			var delta: float = (rng.next_float() * 2.0 - 1.0) * step * (b.y - b.x)
			value += delta
		out[trait_id] = clampf(value, b.x, b.y)
	return out


static func distance(a: Dictionary, b: Dictionary) -> float:
	var total: float = 0.0
	for trait_id in TRAIT_IDS:
		var bnds: Vector2 = bounds(trait_id)
		var na: float = normalized(trait_id, float(a.get(trait_id, bnds.x)))
		var nb: float = normalized(trait_id, float(b.get(trait_id, bnds.x)))
		var diff: float = na - nb
		total += diff * diff
	return sqrt(total / float(TRAIT_IDS.size()))


static func load_species_templates(path: String = DEFAULT_TEMPLATE_PATH) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return out
	if str(parsed.get("kind", "")) != "species_template":
		return out
	var defs: Variant = parsed.get("definitions", [])
	if typeof(defs) != TYPE_ARRAY:
		return out
	var seen := {}
	for raw_def in defs:
		if typeof(raw_def) != TYPE_DICTIONARY:
			continue
		var definition: Dictionary = raw_def
		var id_text: String = str(definition.get("id", "")).strip_edges()
		if id_text == "" or seen.has(id_text):
			continue
		var raw_genome: Variant = definition.get("genome", null)
		if typeof(raw_genome) != TYPE_DICTIONARY or not validate(raw_genome):
			continue
		seen[id_text] = true
		out.append({
			"id": StringName(id_text),
			"name": str(definition.get("name", id_text)),
			"role": str(definition.get("role", "grazer")),
			"genome": clamp_genome(raw_genome),
		})
	return out
