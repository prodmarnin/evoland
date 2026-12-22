class_name FaunaView
extends Node3D
# Стада и хищники на стилизованной карте: низкополигональные звери с
# текстурами CREATURES, сгруппированные по клеткам максимальной популяции.

const MAX_GROUPS: int = 8
const ANIMALS_PER_GROUP: int = 2
const CHARACTER_SHADER: String = "res://assets/shaders/character.gdshader"
const ROLE_MATERIALS := {
	"grazer": ["CREATURES/deer_fur_01.png", Color(0.62, 0.46, 0.32)],
	"scavenger": ["CREATURES/bear_fur_01.png", Color(0.38, 0.30, 0.25)],
	"predator": ["CREATURES/wolf_fur_01.png", Color(0.42, 0.44, 0.46)],
}

var terrain: StrategyTerrain = null
var macro: MacroWorld = null

var _root: Node3D = null
var _groups: Array[Dictionary] = []
var _materials: Dictionary = {}
var _accent: ShaderMaterial = null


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
	for role in ROLE_MATERIALS.keys():
		var info: Array = ROLE_MATERIALS[role]
		_materials[role] = MaterialLibrary.make_shader_material(
			CHARACTER_SHADER, str(info[0]), info[1] as Color,
			{"rim_strength": 0.24, "roughness": 0.84})
	_accent = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "EQUIPMENT/gold_inlay_01.png", Color(0.9, 0.78, 0.35),
		{"rim_strength": 0.45, "roughness": 0.55})


static func _hash3(x: int, y: int, z: int, salt: int) -> int:
	var h: int = salt & 0x7FFFFFFF
	h = (h * 131 + (x & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = (h * 131 + (y & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = (h * 131 + (z & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return h ^ (h >> 16)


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
			var group := Node3D.new()
			group.name = "Group_%s_%d" % [str(sid), gi]
			_root.add_child(group)
			var animals: Array[Node3D] = []
			for ai in range(ANIMALS_PER_GROUP):
				var a_seed: int = _hash3(seed_int, ai, cell_index, 7)
				var ox: float = (float(a_seed % 100) / 100.0 - 0.5) * 3.0
				var oz: float = (float((a_seed / 100) % 100) / 100.0 - 0.5) * 3.0
				var animal := _build_animal(role, genome, bool(sp.get("sapient", false)), a_seed)
				animal.position = Vector3(ox, 0.0, oz)
				animal.rotation.y = float(a_seed % 360) / 57.3
				group.add_child(animal)
				animals.append(animal)
			var base_x: float = center.x + float((seed_int % 9) - 4) * 0.4
			var base_z: float = center.z + float(((seed_int / 9) % 9) - 4) * 0.4
			group.position = Vector3(base_x, terrain.sample_height(base_x, base_z), base_z)
			_groups.append({
				"node": group,
				"animals": animals,
				"base": Vector2(base_x, base_z),
				"phase": float(seed_int % 628) / 100.0,
				"radius": 1.6 + float((seed_int / 5) % 16) / 10.0,
				"speed": 0.22 + float(seed_int % 10) / 40.0,
			})
			group_count += 1


func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _build_animal(role: String, genome: Dictionary, sapient: bool, seed_int: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Animal"
	var size_norm: float = Genome.normalized(&"size", float(genome.get(&"size", 5.0)))
	var s: float = 0.62 + size_norm * 0.55
	root.scale = Vector3(s, s, s)
	var mat: Material = _materials.get(role, _materials["grazer"])
	var is_predator: bool = role == "predator"
	var body_len: float = 1.55 if is_predator else 1.35
	var body := MeshInstance3D.new()
	body.mesh = _box_mesh(Vector3(0.95, 0.82, body_len))
	body.position = Vector3(0.0, 0.95, 0.0)
	body.material_override = mat
	root.add_child(body)
	var legs: Array[Node3D] = []
	for lx in [-1.0, 1.0]:
		for lz in [-1.0, 1.0]:
			var leg := Node3D.new()
			leg.position = Vector3(lx * 0.28, 0.62, lz * 0.40 * body_len)
			root.add_child(leg)
			var leg_mesh := MeshInstance3D.new()
			leg_mesh.mesh = _box_mesh(Vector3(0.16, 0.62, 0.16))
			leg_mesh.position = Vector3(0.0, -0.31, 0.0)
			leg_mesh.material_override = mat
			leg.add_child(leg_mesh)
			legs.append(leg)
	root.set_meta("legs", legs)
	var head := MeshInstance3D.new()
	head.mesh = _box_mesh(Vector3(0.50, 0.45, 0.50) if not is_predator else Vector3(0.46, 0.42, 0.50))
	head.position = Vector3(0.0, 1.28 if not is_predator else 1.20, 0.88 * body_len * 0.72)
	head.material_override = _accent if sapient else mat
	root.add_child(head)
	var snout := MeshInstance3D.new()
	snout.mesh = _box_mesh(Vector3(0.24, 0.18, 0.26))
	snout.position = head.position + Vector3(0.0, -0.10, 0.30)
	snout.material_override = mat
	root.add_child(snout)
	# Уши/рога: кубические детали, разные для ролей.
	for sx in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		ear.mesh = _box_mesh(Vector3(0.12, 0.30, 0.10) if not is_predator else Vector3(0.12, 0.26, 0.10))
		ear.position = Vector3(sx * 0.20, 1.60 if not is_predator else 1.50, 0.95 * body_len * 0.70)
		ear.rotation_degrees = Vector3(0.0, 0.0, sx * -18.0)
		ear.material_override = mat
		root.add_child(ear)
	if not is_predator:
		var tail := MeshInstance3D.new()
		tail.mesh = _box_mesh(Vector3(0.12, 0.12, 0.55))
		tail.position = Vector3(0.0, 1.02, -0.78 * body_len)
		tail.rotation_degrees = Vector3(-52.0, 0.0, 0.0)
		tail.material_override = mat
		root.add_child(tail)
	if sapient:
		var crown := MeshInstance3D.new()
		crown.mesh = _box_mesh(Vector3(0.40, 0.14, 0.40))
		crown.position = Vector3(0.0, 1.64, 0.88 * body_len * 0.72)
		crown.material_override = _accent
		root.add_child(crown)
	root.rotation.y = float(seed_int % 360) / 57.3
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


func get_group_count() -> int:
	return _groups.size()
