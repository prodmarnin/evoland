class_name FaunaView
extends Node3D
# Фауна живого мира: виды животных подбираются по роли, геному и клетке,
# внешность параметризуется геномом (размер, конечности, голова, хвост,
# окрас), в небе над стадами летают птицы. Анимации процедурные (походка,
# голова, хвост, взмахи крыльев).

const MAX_GROUPS: int = 8
const ANIMALS_PER_GROUP: int = 2
const CHARACTER_SHADER: String = "res://assets/shaders/character.gdshader"

# Базовые виды: роль → порог/вид. Каталог расширяемый.
const SPECIES_CATALOG := {
	&"deer": {"role": "grazer", "size": 0.5, "legs": 1.0, "body": 1.35, "tail": 0.35, "ears": 0.35, "horns": 1},
	&"elk": {"role": "grazer", "size": 0.72, "legs": 1.05, "body": 1.5, "tail": 0.3, "ears": 0.35, "horns": 1},
	&"bison": {"role": "grazer", "size": 0.85, "legs": 0.85, "body": 1.6, "tail": 0.4, "ears": 0.3, "horns": 1},
	&"horse": {"role": "grazer", "size": 0.7, "legs": 1.2, "body": 1.55, "tail": 0.55, "ears": 0.3, "horns": 0},
	&"rabbit": {"role": "grazer", "size": 0.2, "legs": 0.55, "body": 0.85, "tail": 0.18, "ears": 0.6, "horns": 0},
	&"wolf": {"role": "predator", "size": 0.55, "legs": 1.1, "body": 1.45, "tail": 0.55, "ears": 0.38, "horns": 0},
	&"fox": {"role": "predator", "size": 0.38, "legs": 0.85, "body": 1.25, "tail": 0.85, "ears": 0.5, "horns": 0},
	&"lynx": {"role": "predator", "size": 0.48, "legs": 0.95, "body": 1.25, "tail": 0.25, "ears": 0.55, "horns": 0},
	&"bear": {"role": "scavenger", "size": 0.92, "legs": 0.7, "body": 1.45, "tail": 0.18, "ears": 0.3, "horns": 0},
	&"boar": {"role": "scavenger", "size": 0.5, "legs": 0.7, "body": 1.3, "tail": 0.25, "ears": 0.32, "horns": 0},
	&"raccoon": {"role": "scavenger", "size": 0.3, "legs": 0.65, "body": 1.1, "tail": 0.65, "ears": 0.36, "horns": 0},
}
const COATS := {
	&"deer": ["CREATURES/deer_fur_01.png", Color(0.78, 0.62, 0.44)],
	&"elk": ["CREATURES/deer_fur_02.png", Color(0.66, 0.50, 0.34)],
	&"bison": ["CREATURES/bear_fur_02.png", Color(0.42, 0.32, 0.24)],
	&"horse": ["CREATURES/rabbit_fur_01.png", Color(0.58, 0.42, 0.28)],
	&"rabbit": ["CREATURES/rabbit_fur_02.png", Color(0.82, 0.76, 0.68)],
	&"wolf": ["CREATURES/wolf_fur_01.png", Color(0.52, 0.54, 0.58)],
	&"fox": ["CREATURES/fox_fur_01.png", Color(0.95, 0.54, 0.20)],
	&"lynx": ["CREATURES/wolf_fur_02.png", Color(0.74, 0.58, 0.42)],
	&"bear": ["CREATURES/bear_fur_01.png", Color(0.48, 0.36, 0.26)],
	&"boar": ["CREATURES/boar_skin_01.png", Color(0.44, 0.36, 0.32)],
	&"raccoon": ["CREATURES/wolf_fur_03.png", Color(0.52, 0.50, 0.50)],
	&"eagle": ["CREATURES/feather_brown_01.png", Color(0.52, 0.38, 0.24)],
	&"owl": ["CREATURES/feather_brown_02.png", Color(0.72, 0.64, 0.52)],
	&"raven": ["CREATURES/feather_dark_01.png", Color(0.20, 0.20, 0.25)],
}

var terrain: StrategyTerrain = null
var macro: MacroWorld = null

var _root: Node3D = null
var _groups: Array[Dictionary] = []
var _materials: Dictionary = {}
var _bird_materials: Dictionary = {}
var _accent: ShaderMaterial = null
var _dark: StandardMaterial3D = null
var _horn_mat: StandardMaterial3D = null


func setup(p_terrain: StrategyTerrain, p_macro: MacroWorld) -> void:
	terrain = p_terrain
	macro = p_macro
	if _root == null:
		_root = Node3D.new()
		_root.name = "FaunaRoot"
		add_child(_root)
	_ensure_materials()


func _ensure_materials() -> void:
	if not _materials.is_empty():
		return
	for species in COATS.keys():
		var info: Array = COATS[species]
		_materials[species] = MaterialLibrary.make_shader_material(
			CHARACTER_SHADER, str(info[0]), info[1] as Color,
			{"rim_strength": 0.24, "roughness": 0.84})
	_accent = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "EQUIPMENT/gold_inlay_01.png", Color(0.9, 0.78, 0.35),
		{"rim_strength": 0.45, "roughness": 0.55})
	_dark = MaterialLibrary.make_material("STONE/stone_01.png", Color(0.07, 0.06, 0.06), 0.9)
	_horn_mat = MaterialLibrary.make_material("WOOD/oak_bark_02.png", Color(0.72, 0.64, 0.52), 0.7)
	for bird in [&"eagle", &"owl", &"raven"]:
		var binfo: Array = COATS[bird]
		_bird_materials[bird] = MaterialLibrary.make_shader_material(
			CHARACTER_SHADER, str(binfo[0]), binfo[1] as Color,
			{"rim_strength": 0.35, "roughness": 0.78})


static func _hash3(x: int, y: int, z: int, salt: int) -> int:
	var h: int = salt & 0x7FFFFFFF
	h = (h * 131 + (x & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = (h * 131 + (y & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = (h * 131 + (z & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return h ^ (h >> 16)


static func pick_species(role: String, genome: Dictionary, seed_int: int) -> StringName:
	var size_norm: float = Genome.normalized(&"size", float(genome.get(&"size", 5.0)))
	var speed_norm: float = Genome.normalized(&"speed", float(genome.get(&"speed", 5.0)))
	var armor_norm: float = Genome.normalized(&"armor", float(genome.get(&"armor", 3.0)))
	var roll: int = absi(seed_int) % 100
	match role:
		"predator":
			if size_norm > 0.72 and armor_norm > 0.45:
				return &"wolf"
			if speed_norm > 0.62:
				return &"fox" if roll < 60 else &"lynx"
			return &"wolf" if size_norm > 0.35 else &"fox"
		"scavenger":
			if size_norm > 0.58:
				return &"bear"
			if armor_norm > 0.5:
				return &"boar"
			return &"raccoon"
		_:
			if size_norm < 0.24:
				return &"rabbit"
			if size_norm > 0.78 or armor_norm > 0.75:
				return &"bison"
			if speed_norm > 0.68:
				return &"horse"
			if size_norm > 0.58:
				return &"elk"
			return &"deer"


func clear() -> void:
	if _root != null:
		for child in _root.get_children():
			_root.remove_child(child)
			child.free()
	_groups.clear()


func rebuild(evolution: EvolutionEngine) -> void:
	clear()
	if evolution == null or terrain == null or macro == null:
		return
	_ensure_materials()
	var species_ids: Array[StringName] = []
	for sid in evolution.order:
		var sp: Dictionary = evolution.species[sid]
		if bool(sp["extinct"]) or int(sp["total_population"]) <= 0:
			continue
		species_ids.append(sid)
	var group_count: int = 0
	for sid in species_ids:
		if group_count >= MAX_GROUPS:
			break
		var sp: Dictionary = evolution.species[sid]
		var pop: PackedInt32Array = sp["population"]
		var best_cells: Array[Vector2i] = []
		var best_values: Array[int] = []
		for idx in range(pop.size()):
			var amount: int = pop[idx]
			if amount <= 0:
				continue
			if macro.biome_id[idx] == MacroWorld.OCEAN:
				continue
			var cell := Vector2i(idx % macro.grid_width, idx / macro.grid_width)
			if best_values.size() < 2:
				best_cells.append(cell)
				best_values.append(amount)
				var last_i: int = best_values.size() - 1
				while last_i > 0 and best_values[last_i] > best_values[last_i - 1]:
					var tmp_v: int = best_values[last_i - 1]
					best_values[last_i - 1] = best_values[last_i]
					best_values[last_i] = tmp_v
					var tmp_c: Vector2i = best_cells[last_i - 1]
					best_cells[last_i - 1] = best_cells[last_i]
					best_cells[last_i] = tmp_c
					last_i -= 1
			elif amount > best_values[1]:
				best_values[1] = amount
				best_cells[1] = cell
				if best_values[1] > best_values[0]:
					var tmp_v2: int = best_values[0]
					best_values[0] = best_values[1]
					best_values[1] = tmp_v2
					var tmp_c2: Vector2i = best_cells[0]
					best_cells[0] = best_cells[1]
					best_cells[1] = tmp_c2
		var role: String = str(sp["role"])
		var genome: Dictionary = sp["genome"]
		var cell_index: int = evolution.order.find(sid)
		for gi in range(best_cells.size()):
			if group_count >= MAX_GROUPS:
				break
			var cell: Vector2i = best_cells[gi]
			var center: Vector3 = terrain.cell_center_world(cell)
			var seed_int: int = _hash3(cell.x, cell.y, cell_index + 1, evolution.world_seed)
			var species: StringName = pick_species(role, genome, seed_int)
			var group := Node3D.new()
			group.name = "Group_%s_%d" % [str(sid), gi]
			_root.add_child(group)
			var animals: Array[Node3D] = []
			for ai in range(ANIMALS_PER_GROUP):
				var a_seed: int = _hash3(seed_int, ai, cell_index, 7)
				var ox: float = (float(a_seed % 100) / 100.0 - 0.5) * 3.0
				var oz: float = (float((a_seed / 100) % 100) / 100.0 - 0.5) * 3.0
				var animal := build_animal(species, genome, bool(sp.get("sapient", false)), a_seed)
				animal.position = Vector3(ox, 0.0, oz)
				animal.rotation.y = float(a_seed % 360) / 57.3
				group.add_child(animal)
				animals.append(animal)
			var base_x: float = center.x + float((seed_int % 9) - 4) * 0.4
			var base_z: float = center.z + float(((seed_int / 9) % 9) - 4) * 0.4
			group.position = Vector3(base_x, terrain.sample_height(base_x, base_z), base_z)
			var birds: Array[Node3D] = []
			var bird_kind: StringName = _pick_bird(cell, seed_int)
			for bi in range(2):
				var bird: Node3D = build_bird(bird_kind, _hash3(seed_int, bi, 3, 11))
				_root.add_child(bird)
				birds.append(bird)
			_groups.append({
				"node": group,
				"animals": animals,
				"birds": birds,
				"bird_kind": bird_kind,
				"species": species,
				"base": Vector2(base_x, base_z),
				"phase": float(seed_int % 628) / 100.0,
				"radius": 1.6 + float((seed_int / 5) % 16) / 10.0,
				"speed": 0.22 + float(seed_int % 10) / 40.0,
			})
			group_count += 1


static func _pick_bird(cell: Vector2i, seed_int: int) -> StringName:
	var roll: int = absi(seed_int / 13) % 100
	if macro_has_forest_hint(cell) and roll < 40:
		return &"owl"
	if roll < 55:
		return &"raven"
	return &"eagle"


static func macro_has_forest_hint(cell: Vector2i) -> bool:
	return (cell.x + cell.y) % 3 == 0


# --- Параметрические модели животных ---------------------------------------
func _add_part(parent: Node3D, node_name: String, mesh: PrimitiveMesh, pos: Vector3,
		mat: Material, rot_deg: Vector3 = Vector3.ZERO, scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation_degrees = rot_deg
	node.scale = scale
	parent.add_child(node)
	return node


static func _sphere(radius: float, height: float, segments: int = 8) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 5
	return mesh


static func _cyl(top_r: float, bottom_r: float, height: float, segments: int = 6) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _species_material(species: StringName, seed_int: int) -> Material:
	var base: Material = _materials.get(species, _materials[&"deer"])
	return base


func build_animal(species: StringName, genome: Dictionary, sapient: bool, seed_int: int) -> Node3D:
	var info: Dictionary = SPECIES_CATALOG.get(species, SPECIES_CATALOG[&"deer"])
	var root := Node3D.new()
	root.name = "Animal_%s" % str(species)
	# Геном → параметры внешности.
	var size_norm: float = Genome.normalized(&"size", float(genome.get(&"size", 5.0)))
	var speed_norm: float = Genome.normalized(&"speed", float(genome.get(&"speed", 5.0)))
	var armor_norm: float = Genome.normalized(&"armor", float(genome.get(&"armor", 3.0)))
	var agility_norm: float = Genome.normalized(&"agility", float(genome.get(&"agility", 5.0)))
	var senses_norm: float = Genome.normalized(&"senses", float(genome.get(&"senses", 5.0)))
	var scale_f: float = (0.62 + size_norm * 0.55) * (0.80 + float(info["size"]) * 0.35)
	root.scale = Vector3.ONE * scale_f
	var mat: Material = _species_material(species, seed_int)
	var body_len: float = float(info["body"]) * (0.85 + armor_norm * 0.25)
	var leg_len: float = 0.62 * float(info["legs"]) * (0.82 + speed_norm * 0.36)
	var body_h: float = 0.80 * (0.85 + armor_norm * 0.32)
	var body_y: float = leg_len + 0.05
	# Туловище: эллипсоид (не куб).
	_add_part(root, "Body", _sphere(0.58, 0.95, 8), Vector3(0.0, body_y + 0.10, 0.0), mat,
		Vector3.ZERO, Vector3(0.95, body_h, body_len * 0.55))
	# Шея и голова на пивоте (анимация кивка/еды).
	var neck_len: float = 0.42 * (0.85 + senses_norm * 0.30)
	var neck := Node3D.new()
	neck.name = "Neck"
	neck.position = Vector3(0.0, body_y + 0.22, body_len * 0.42)
	root.add_child(neck)
	_add_part(neck, "NeckMesh", _cyl(0.16, 0.22, neck_len, 6),
		Vector3(0.0, neck_len * 0.45, 0.05), mat, Vector3(25.0, 0.0, 0.0))
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, neck_len * 0.95, 0.10)
	neck.add_child(head)
	var head_size: float = 0.34 * (0.82 + senses_norm * 0.35)
	_add_part(head, "HeadMesh", _sphere(head_size * 0.75, head_size * 1.25, 7),
		Vector3.ZERO, _accent if sapient and false else mat,
		Vector3.ZERO, Vector3(1.0, 0.92, 1.12))
	_add_part(head, "Snout", _box(Vector3(0.22, 0.18, 0.30)),
		Vector3(0.0, -0.08, 0.30), mat)
	_add_part(head, "Nose", _box(Vector3(0.10, 0.07, 0.06)),
		Vector3(0.0, -0.05, 0.46), _dark)
	for sx in [-1.0, 1.0]:
		_add_part(head, "Eye", _sphere(0.045, 0.09, 6),
			Vector3(sx * 0.16, 0.06, 0.24), _dark)
	# Уши от генома/вида.
	var ear_h: float = float(info["ears"]) * (0.7 + agility_norm * 0.5)
	if ear_h > 0.12:
		for sx in [-1.0, 1.0]:
			_add_part(head, "Ear", _box(Vector3(0.09, ear_h, 0.07)),
				Vector3(sx * 0.20, 0.24 + ear_h * 0.35, -0.04), mat,
				Vector3(0.0, 0.0, sx * -16.0))
	# Рога (только виды с horns=1 и часть особей/самцов по seed).
	if int(info["horns"]) == 1 and seed_int % 10 < 6:
		for sx in [-1.0, 1.0]:
			_add_part(head, "Horn", _cyl(0.025, 0.06, 0.62),
				Vector3(sx * 0.17, 0.40, 0.02), _horn_mat,
				Vector3(18.0, 0.0, sx * -30.0))
			_add_part(head, "HornTine", _cyl(0.018, 0.04, 0.32),
				Vector3(sx * 0.34, 0.56, 0.06), _horn_mat,
				Vector3(10.0, 0.0, sx * -48.0))
	# Хвост (длина от генома/вида) на пивоте.
	var tail_len: float = float(info["tail"]) * (0.7 + agility_norm * 0.7)
	var tail := Node3D.new()
	tail.name = "Tail"
	tail.position = Vector3(0.0, body_y + 0.10, -body_len * 0.44)
	root.add_child(tail)
	if tail_len > 0.12:
		_add_part(tail, "TailMesh", _box(Vector3(0.13, 0.13, tail_len)),
			Vector3(0.0, 0.0, -tail_len * 0.5), mat, Vector3(-25.0, 0.0, 0.0))
	# Четыре ноги с коленями-пивотами.
	var legs: Array[Node3D] = []
	var leg_radius: float = 0.085 if species != &"rabbit" else 0.05
	for lx in [-1.0, 1.0]:
		for lz in [-1.0, 1.0]:
			var leg := Node3D.new()
			leg.name = "Leg"
			leg.position = Vector3(lx * 0.24, body_y - 0.05, lz * body_len * 0.34)
			root.add_child(leg)
			_add_part(leg, "LegMesh", _cyl(leg_radius * 0.75, leg_radius, leg_len, 6),
				Vector3(0.0, -leg_len * 0.5, 0.0), mat)
			_add_part(leg, "Hoof", _box(Vector3(leg_radius * 2.0, 0.08, leg_radius * 2.6)),
				Vector3(0.0, -leg_len + 0.03, 0.02), _dark)
			legs.append(leg)
	# Видовые детали.
	match species:
		&"horse":
			for i in range(4):
				_add_part(neck, "Mane", _box(Vector3(0.10, 0.34, 0.16)),
					Vector3(0.0, 0.10 + float(i) * 0.08, -0.10 - float(i) * 0.05), _dark)
		&"boar":
			for sx in [-1.0, 1.0]:
				_add_part(head, "Tusk", _cyl(0.0, 0.05, 0.26),
					Vector3(sx * 0.13, -0.12, 0.34), _horn_mat, Vector3(60.0, 0.0, sx * 20.0))
			_add_part(root, "Ridge", _box(Vector3(0.16, 0.26, body_len * 0.45)),
				Vector3(0.0, body_y + body_h * 0.55, -0.10), _dark)
		&"raccoon":
			for i in range(4):
				_add_part(tail, "TailRing", _cyl(0.075, 0.085, 0.14),
					Vector3(0.0, -float(i) * 0.08, -0.12 - float(i) * 0.16), mat if i % 2 == 0 else _dark,
					Vector3(-25.0, 0.0, 0.0))
		&"fox":
			_add_part(tail, "TailTip", _sphere(0.14, 0.24, 6),
				Vector3(0.0, -0.05, -tail_len - 0.02), _accent if false else mat)
	if sapient:
		_add_part(head, "Crown", _cyl(0.20, 0.16, 0.14, 7), Vector3(0.0, 0.42, 0.0), _accent)
	root.set_meta("legs", legs)
	root.set_meta("head", head)
	root.set_meta("neck", neck)
	root.set_meta("tail", tail)
	root.set_meta("species", species)
	root.set_meta("gait", 5.5 + speed_norm * 3.0)
	root.rotation.y = float(seed_int % 360) / 57.3
	return root


func build_bird(kind: StringName, seed_int: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Bird_%s" % str(kind)
	var mat: Material = _bird_materials.get(kind, _bird_materials[&"eagle"])
	var scale_f: float = 1.0 if kind == &"eagle" else (0.85 if kind == &"owl" else 0.65)
	root.scale = Vector3.ONE * scale_f
	_add_part(root, "Body", _sphere(0.22, 0.44, 7), Vector3.ZERO, mat,
		Vector3.ZERO, Vector3(0.9, 0.85, 1.5))
	_add_part(root, "Head", _sphere(0.15, 0.26, 7), Vector3(0.0, 0.14, 0.30), mat)
	_add_part(root, "Beak", _cyl(0.0, 0.07, 0.18, 5), Vector3(0.0, 0.12, 0.47), _accent,
		Vector3(-90.0, 0.0, 0.0))
	for sx in [-1.0, 1.0]:
		_add_part(root, "Eye", _sphere(0.03, 0.05, 5),
			Vector3(sx * 0.09, 0.18, 0.36), _dark)
	_add_part(root, "Tail", _box(Vector3(0.18, 0.04, 0.42)), Vector3(0.0, 0.0, -0.48), mat)
	var wings: Array[Node3D] = []
	for sx in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.name = "Wing"
		wing.position = Vector3(sx * 0.16, 0.06, 0.0)
		root.add_child(wing)
		_add_part(wing, "WingMesh", _box(Vector3(0.85, 0.05, 0.40)),
			Vector3(sx * 0.44, 0.0, 0.0), mat)
		wings.append(wing)
	root.set_meta("wings", wings)
	root.set_meta("flap_phase", float(seed_int % 628) / 100.0)
	return root


func _process(delta: float) -> void:
	if _groups.is_empty() or terrain == null:
		return
	for entry in _groups:
		var node: Node3D = entry["node"]
		if not is_instance_valid(node):
			continue
		var phase: float = float(entry["phase"]) + delta * float(entry["speed"])
		entry["phase"] = phase
		var base: Vector2 = entry["base"]
		var radius: float = float(entry["radius"])
		var wx: float = base.x + cos(phase) * radius
		var wz: float = base.y + sin(phase) * radius
		node.position = Vector3(wx, terrain.sample_height(wx, wz), wz)
		var dx: float = -sin(phase) * radius
		var dz: float = cos(phase) * radius
		if absf(dx) + absf(dz) > 0.0001:
			node.rotation.y = atan2(dx, dz)
		var animals: Array = entry.get("animals", [])
		var gait: float = sin(phase * 6.0) * 0.5
		for ai in range(animals.size()):
			var animal: Node3D = animals[ai]
			if not is_instance_valid(animal):
				continue
			var legs: Array = animal.get_meta("legs", [])
			for li in range(legs.size()):
				var leg: Node3D = legs[li]
				leg.rotation.x = (gait if li % 2 == 0 else -gait) * (1.0 + float(ai) * 0.2)
			var neck: Variant = animal.get_meta("neck", null)
			if neck is Node3D:
				(neck as Node3D).rotation.x = sin(phase * 2.3 + float(ai)) * 0.10
			var tail: Variant = animal.get_meta("tail", null)
			if tail is Node3D:
				(tail as Node3D).rotation.y = sin(phase * 4.0 + float(ai) * 1.3) * 0.35
			var head: Variant = animal.get_meta("head", null)
			if head is Node3D:
				(head as Node3D).rotation.y = sin(phase * 1.7 + float(ai) * 0.8) * 0.18
		# Птицы кружат над стадом.
		var birds: Array = entry.get("birds", [])
		for bi in range(birds.size()):
			var bird: Node3D = birds[bi]
			if not is_instance_valid(bird):
				continue
			var bphase: float = phase * 1.6 + float(bi) * 2.4
			var br: float = 7.0 + float(bi) * 3.5
			var bx: float = base.x + cos(bphase) * br
			var bz: float = base.y + sin(bphase) * br
			var by: float = terrain.sample_height(base.x, base.y) + 7.5 + float(bi) * 2.5 \
				+ sin(phase * 3.0 + float(bi)) * 0.6
			bird.position = Vector3(bx, by, bz)
			bird.rotation.y = atan2(-sin(bphase), cos(bphase))
			var wing_phase: float = float(bird.get_meta("flap_phase", 0.0)) + phase * 9.0
			var wings: Array = bird.get_meta("wings", [])
			for wi in range(wings.size()):
				var wing: Node3D = wings[wi]
				var side: float = -1.0 if wi == 0 else 1.0
				wing.rotation.z = side * (sin(wing_phase) * 0.55 + 0.10)


func get_group_count() -> int:
	return _groups.size()
