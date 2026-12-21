class_name CreatureManager
extends Node3D
# Локальные существа около игрока, материализуемые из макро-популяций EvolutionEngine.
# Визуал — модульные меши (тело, голова, лапы, хвост) с текстурами CREATURES/EQUIPMENT;
# симуляция не мутируется.

const ROLE_COLORS := {
	"grazer": Color(0.52, 0.70, 0.34),
	"scavenger": Color(0.50, 0.42, 0.62),
	"predator": Color(0.74, 0.28, 0.20),
}
const ROLE_TEXTURES := {
	"grazer": "res://assets/textures/EVOLAND_TEXTURES/CREATURES/deer_fur_01.png",
	"scavenger": "res://assets/textures/EVOLAND_TEXTURES/CREATURES/bear_fur_01.png",
	"predator": "res://assets/textures/EVOLAND_TEXTURES/CREATURES/wolf_fur_01.png",
}
const SAPIENT_ACCENT := Color(0.95, 0.80, 0.35)
const SAPIENT_TEXTURE := "res://assets/textures/EVOLAND_TEXTURES/EQUIPMENT/gold_inlay_01.png"
const FAR_CELL: Vector2i = Vector2i(-999999, -999999)

var engine: EvolutionEngine = null
var macro: MacroWorld = null
var max_creatures: int = 8
var refresh_interval: float = 2.0

var _host: Node = self
var _target: Vector3 = Vector3.ZERO
var _has_target: bool = false
var _creatures: Array[Dictionary] = []
var _target_cell: Vector2i = FAR_CELL
var _materialized_month: int = -999999
var _timer: float = 0.0
var _materials: Dictionary = {}


func setup(p_engine: EvolutionEngine, p_macro: MacroWorld, p_host: Node = null) -> void:
	engine = p_engine
	macro = p_macro
	_host = p_host if p_host != null else self
	_clear_creatures()
	_target_cell = FAR_CELL
	_materialized_month = -999999
	_timer = 0.0
	_ensure_materials()


func _make_material(texture_path: String, fallback_color: Color, roughness: float = 0.85) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = fallback_color
	mat.roughness = roughness
	mat.metallic = 0.0
	if ResourceLoader.exists(texture_path):
		var loaded: Resource = load(texture_path)
		if loaded is Texture2D:
			mat.albedo_texture = loaded as Texture2D
			mat.albedo_color = Color(1.0, 1.0, 1.0)
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return mat


func _ensure_materials() -> void:
	for role in ROLE_COLORS.keys():
		if _materials.has(role):
			continue
		var texture_path: String = str(ROLE_TEXTURES.get(role, ""))
		_materials[role] = _make_material(texture_path, ROLE_COLORS[role], 0.88)
	if not _materials.has("sapient"):
		_materials["sapient"] = _make_material(SAPIENT_TEXTURE, SAPIENT_ACCENT, 0.55)


func set_target_position(pos: Vector3) -> void:
	_target = pos
	_has_target = true


func _cell_for_target() -> Vector2i:
	if macro == null:
		return FAR_CELL
	return macro.cell_of(int(floor(_target.x)), int(floor(_target.z)))


func refresh_now() -> void:
	if engine == null or macro == null or not _has_target:
		_clear_creatures()
		return
	var cell: Vector2i = _cell_for_target()
	if not macro.in_bounds_cell(cell):
		_clear_creatures()
		return
	if cell == _target_cell and engine.month_index == _materialized_month and not _creatures.is_empty():
		return
	_rebuild(cell)


func _make_part(parent: Node3D, part_size: Vector3, pos: Vector3, mat: Material, part_name: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	var box := BoxMesh.new()
	box.size = part_size
	part.mesh = box
	part.material_override = mat
	part.position = pos
	parent.add_child(part)
	return part


func _rebuild(cell: Vector2i) -> void:
	_clear_creatures()
	_target_cell = cell
	_materialized_month = engine.month_index
	var spawned: Array[Dictionary] = engine.materialize_local(cell, max_creatures)
	if spawned.is_empty():
		return
	var center_x: float = float(cell.x * MacroWorld.CELL_SIZE) + float(MacroWorld.CELL_SIZE) * 0.5
	var center_z: float = float(cell.y * MacroWorld.CELL_SIZE) + float(MacroWorld.CELL_SIZE) * 0.5
	for i in range(spawned.size()):
		var info: Dictionary = spawned[i]
		var offset: Vector2i = info.get("offset", Vector2i.ZERO)
		var wx: float = center_x + float(offset.x) * 0.75
		var wz: float = center_z + float(offset.y) * 0.75
		var genome: Dictionary = info.get("genome", {})
		var derived: Dictionary = info.get("derived", {})
		var size_norm: float = Genome.normalized(&"size", float(genome.get(&"size", 5.0)))
		var s: float = 0.55 + size_norm * 0.85
		var ground_y: float = _ground_y(wx, wz)
		var role: String = str(info.get("role", "grazer"))
		var mat: Material = _materials.get(role, _materials.get("grazer"))
		var root := Node3D.new()
		root.name = "Creature_%s_%d" % [str(info.get("species_id", "sp")), i]
		root.position = Vector3(wx, ground_y, wz)
		var leg_h: float = 0.30 * s
		var body_h: float = 0.42 * s
		var body_w: float = 0.50 * s
		var body_len: float = 0.90 * s
		for lx in [-1.0, 1.0]:
			for lz in [-1.0, 1.0]:
				_make_part(root, Vector3(0.14 * s, leg_h, 0.14 * s),
					Vector3(lx * 0.16 * s, leg_h * 0.5, lz * 0.27 * s), mat, "Leg")
		_make_part(root, Vector3(body_w, body_h, body_len),
			Vector3(0.0, leg_h + body_h * 0.5, 0.0), mat, "Body")
		var head_mat: Material = _materials["sapient"] if bool(info.get("sapient", false)) else mat
		_make_part(root, Vector3(0.34 * s, 0.32 * s, 0.34 * s),
			Vector3(0.0, leg_h + body_h * 0.95, body_len * 0.5 + 0.10 * s), head_mat, "Head")
		var tail := _make_part(root, Vector3(0.10 * s, 0.10 * s, 0.36 * s),
			Vector3(0.0, leg_h + body_h * 0.9, -body_len * 0.5 - 0.14 * s), mat, "Tail")
		tail.rotation_degrees = Vector3(-25.0, 0.0, 0.0)
		if bool(info.get("sapient", false)):
			_make_part(root, Vector3(0.22 * s, 0.08 * s, 0.22 * s),
				Vector3(0.0, leg_h + body_h * 1.14, body_len * 0.5 + 0.10 * s), _materials["sapient"], "Crown")
		_host.add_child(root)
		var mobility: float = float(derived.get("mobility", 5.0))
		_creatures.append({
			"node": root,
			"species": StringName(str(info.get("species_id", ""))),
			"phase": float(i) * 1.7 + float(engine.month_index) * 0.31,
			"radius": 1.0 + float(i % 3) * 0.55,
			"speed": 0.18 + clampf(mobility, 0.5, 12.0) * 0.035,
			"base": Vector3(wx, ground_y, wz),
		})


func _ground_y(x: float, z: float) -> float:
	var ix: int = int(floor(x))
	var iz: int = int(floor(z))
	if macro == null:
		return 0.0
	return float(macro.height_at_world(ix, iz))


func tick(delta: float) -> void:
	if engine == null or macro == null:
		return
	_timer += delta
	if _timer >= refresh_interval:
		_timer = 0.0
		refresh_now()
	if _creatures.is_empty():
		return
	for entry in _creatures:
		var node: Node3D = entry["node"]
		if not is_instance_valid(node):
			continue
		var phase: float = float(entry["phase"]) + delta * float(entry["speed"])
		entry["phase"] = phase
		var base: Vector3 = entry["base"]
		var radius: float = float(entry["radius"])
		var wx: float = base.x + cos(phase) * radius
		var wz: float = base.z + sin(phase) * radius
		var y: float = _ground_y(wx, wz)
		if is_instance_valid(node):
			node.position = Vector3(wx, y, wz)
			var dx: float = -sin(phase) * radius
			var dz: float = cos(phase) * radius
			if absf(dx) + absf(dz) > 0.0001:
				node.rotation.y = atan2(dx, dz)


func get_creature_count() -> int:
	var count: int = 0
	for entry in _creatures:
		if is_instance_valid(entry["node"]):
			count += 1
	return count


func get_creature_species() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry in _creatures:
		if is_instance_valid(entry["node"]):
			out.append(entry["species"])
	return out


func _clear_creatures() -> void:
	for entry in _creatures:
		var node: Node = entry.get("node", null)
		if node != null and is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_creatures.clear()


func shutdown() -> void:
	_clear_creatures()
	_target_cell = FAR_CELL
	_materialized_month = -999999
	_timer = 0.0
