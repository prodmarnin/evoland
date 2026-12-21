class_name CreatureManager
extends Node3D
# Локальные существа около игрока, материализуемые из макро-популяций EvolutionEngine.
# Визуал — простые меши (тело + голова) по признакам генома; симуляция не мутируется.

const ROLE_COLORS := {
	"grazer": Color(0.52, 0.70, 0.34),
	"scavenger": Color(0.50, 0.42, 0.62),
	"predator": Color(0.74, 0.28, 0.20),
}
const SAPIENT_ACCENT := Color(0.95, 0.80, 0.35)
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


func _ensure_materials() -> void:
	for role in ROLE_COLORS.keys():
		if _materials.has(role):
			continue
		var mat := StandardMaterial3D.new()
		mat.albedo_color = ROLE_COLORS[role]
		mat.roughness = 0.85
		_materials[role] = mat
	if not _materials.has("sapient"):
		var accent := StandardMaterial3D.new()
		accent.albedo_color = SAPIENT_ACCENT
		accent.roughness = 0.6
		_materials["sapient"] = accent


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
		var scale_factor: float = 0.55 + size_norm * 0.85
		var body_h: float = 0.55 * scale_factor
		var y: float = _ground_y(wx, wz) + body_h
		var role: String = str(info.get("role", "grazer"))
		var mat: Material = _materials.get(role, _materials.get("grazer"))
		var root := Node3D.new()
		root.name = "Creature_%s_%d" % [str(info.get("species_id", "sp")), i]
		root.position = Vector3(wx, y, wz)
		var body := MeshInstance3D.new()
		var body_mesh := BoxMesh.new()
		body_mesh.size = Vector3(0.62 * scale_factor, body_h, 1.05 * scale_factor)
		body.mesh = body_mesh
		body.material_override = mat
		root.add_child(body)
		var head := MeshInstance3D.new()
		var head_mesh := BoxMesh.new()
		head_mesh.size = Vector3(0.44 * scale_factor, 0.42 * body_h, 0.42 * scale_factor)
		head.mesh = head_mesh
		head.position = Vector3(0.0, 0.12 * body_h, 0.62 * scale_factor)
		head.material_override = _materials["sapient"] if bool(info.get("sapient", false)) else mat
		root.add_child(head)
		_host.add_child(root)
		var mobility: float = float(derived.get("mobility", 5.0))
		_creatures.append({
			"node": root,
			"species": StringName(str(info.get("species_id", ""))),
			"phase": float(i) * 1.7 + float(engine.month_index) * 0.31,
			"radius": 1.0 + float(i % 3) * 0.55,
			"speed": 0.18 + clampf(mobility, 0.5, 12.0) * 0.035,
			"base": Vector3(wx, y, wz),
			"half_height": body_h,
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
		var y: float = _ground_y(wx, wz) + float(entry["half_height"])
		if is_instance_valid(node):
			node.position = Vector3(wx, y, wz)
			node.rotation.y = atan2(sin(phase) * radius, cos(phase) * radius) + PI * 0.5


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
