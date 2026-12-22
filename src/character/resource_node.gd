class_name ResourceNode
extends Node3D
# Добываемый ресурс рядом с поселением: дерево (дерево) или валун (камень).
# После добычи визуал уменьшается и восстанавливается через REGROW_TIME.

enum Kind { TREE, ROCK }

const REGROW_TIME: float = 8.0

var kind: Kind = Kind.TREE
var terrain: StrategyTerrain = null
var cooldown: float = 0.0

var _visual: Node3D = null


func setup(p_terrain: StrategyTerrain, p_kind: Kind, world_pos: Vector3, seed_int: int) -> void:
	terrain = p_terrain
	kind = p_kind
	position = Vector3(world_pos.x, 0.0, world_pos.z)
	if terrain != null:
		position.y = terrain.sample_height(position.x, position.z)
	_build_visual(seed_int)


func resource_id() -> StringName:
	return &"wood" if kind == Kind.TREE else &"stone"


func interaction_prompt() -> String:
	if cooldown > 0.0:
		return "Восстанавливается (%d с)" % int(ceil(cooldown))
	return "[E] Срубить дерево" if kind == Kind.TREE else "[E] Добыть камень"


func harvest() -> int:
	if cooldown > 0.0:
		return 0
	cooldown = REGROW_TIME
	if _visual != null:
		_visual.scale = Vector3(0.45, 0.45, 0.45)
	return 1


func _build_visual(seed_int: int) -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var scale_f: float = 0.85 + float(seed_int % 30) / 100.0
	if kind == Kind.TREE:
		var bark: StandardMaterial3D = MaterialLibrary.make_material(
			"WOOD/oak_bark_01.png", Color(0.38, 0.26, 0.16), 0.95)
		HumanoidBuilder.add_cylinder(_visual, "Trunk", 0.16, 0.26, 2.0,
			Vector3(0.0, 1.0, 0.0), bark, 6)
		var leaves: ShaderMaterial = MaterialLibrary.make_shader_material(
			"res://assets/shaders/foliage.gdshader", "VEGETATION/oak_leaves_01.png",
			Color(0.24, 0.48, 0.22),
			{"wind_strength": 0.10, "wind_speed": 1.3, "alpha_scissor": 0.45, "use_alpha": 1.0})
		var canopy := HumanoidBuilder.add_sphere(_visual, "Canopy", 1.0, 1.6,
			Vector3(0.0, 2.6, 0.0), leaves, 7)
		canopy.scale = Vector3(1.15, 0.95, 1.15)
	else:
		var stone: StandardMaterial3D = MaterialLibrary.make_material(
			"STONE/stone_01.png", Color(0.48, 0.48, 0.48), 0.95)
		for i in range(3):
			var rock := HumanoidBuilder.add_sphere(_visual, "Rock%d" % i, 0.45, 0.62,
				Vector3(float(i - 1) * 0.42, 0.30 + float(i % 2) * 0.18, float((i * 7) % 3 - 1) * 0.25),
				stone, 5)
			rock.scale = Vector3(1.0, 0.72 + float(i) * 0.08, 1.0)
	_visual.scale = Vector3.ONE * scale_f
	_visual.rotation.y = float(seed_int % 360) / 57.3


func _process(delta: float) -> void:
	if cooldown <= 0.0:
		return
	cooldown -= delta
	if cooldown <= 0.0 and _visual != null:
		_visual.scale = Vector3.ONE
