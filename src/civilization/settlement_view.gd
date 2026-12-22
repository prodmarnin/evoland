class_name SettlementView
extends Node3D
# Стилизованное низкополигональное поселение: дома с двускатными крышами,
# башня/флаг цвета государства, подпись и тёплый свет. Без воксельных блоков.

const MAX_HOUSES: int = 12
const STATE_COLORS: Array[Color] = [
	Color(0.88, 0.36, 0.30), Color(0.28, 0.58, 0.92), Color(0.36, 0.80, 0.44),
	Color(0.90, 0.74, 0.26),
]

var terrain: StrategyTerrain = null
var settlement_id: StringName = &""

var _houses: Array[Node3D] = []
var _label: Label3D = null
var _flag_mat: StandardMaterial3D = null
var _flag_node: MeshInstance3D = null
var _warm_light: OmniLight3D = null
var _wave: float = 0.0
var _wall_stone: StandardMaterial3D = null
var _wall_planks: StandardMaterial3D = null
var _wall_timber: StandardMaterial3D = null
var _roof_mat: StandardMaterial3D = null
var _last_state_index: int = -1
var _last_bucket: int = -1


static func _hash_int(value: int, salt: int) -> int:
	var h: int = (value & 0x7FFFFFFF) ^ ((salt & 0x7FFFFFFF) * 374761393)
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return h ^ (h >> 16)


func _make_box(parent: Node3D, part_name: String, part_size: Vector3, pos: Vector3,
		mat: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = part_size
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation.y = rot_y
	parent.add_child(node)
	return node


func _make_cylinder(parent: Node3D, part_name: String, top_r: float, bottom_r: float,
		height: float, pos: Vector3, mat: Material, segments: int = 8) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = part_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node


func _make_roof(parent: Node3D, part_name: String, roof_size: Vector3, pos: Vector3,
		mat: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = part_name
	var mesh := PrismMesh.new()
	mesh.size = roof_size
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation.y = rot_y
	parent.add_child(node)
	return node


func setup(p_terrain: StrategyTerrain, settlement: Dictionary, state: Dictionary, state_index: int) -> void:
	terrain = p_terrain
	settlement_id = settlement["id"]
	var cell: Vector2i = settlement["cell"]
	var center: Vector3 = terrain.cell_center_world(cell)
	position = Vector3(center.x, 0.0, center.z)
	_wall_stone = MaterialLibrary.make_material("ARCHITECTURE/primitive_stone_01.png", Color(0.66, 0.62, 0.54), 0.92)
	_wall_planks = MaterialLibrary.make_material("WOOD/oak_planks_01.png", Color(0.62, 0.46, 0.28), 0.9)
	_wall_timber = MaterialLibrary.make_material("ARCHITECTURE/medieval_timber_01.png", Color(0.52, 0.42, 0.30), 0.92)
	_roof_mat = MaterialLibrary.make_material("ARCHITECTURE/medieval_roof_tiles_01.png", Color(0.52, 0.26, 0.22), 0.85)
	_flag_mat = StandardMaterial3D.new()
	_flag_mat.albedo_color = STATE_COLORS[clampi(state_index, 0, STATE_COLORS.size() - 1)]
	_flag_mat.roughness = 0.7
	_flag_mat.metallic = 0.0
	_build_cluster(settlement)
	update(settlement, state, state_index)


func _build_cluster(settlement: Dictionary) -> void:
	var seed_int: int = int(str(settlement["id"]).hash())
	# Главный дом с башней и флагом.
	var hall := Node3D.new()
	hall.name = "Hall"
	add_child(hall)
	var center_h: float = terrain.sample_height(position.x, position.z)
	_make_box(hall, "HallWalls", Vector3(3.4, 2.2, 3.0), Vector3(0.0, center_h + 1.1, 0.0), _wall_stone)
	_make_roof(hall, "HallRoof", Vector3(4.3, 1.7, 3.9), Vector3(0.0, center_h + 2.2 + 0.85, 0.0), _roof_mat)
	_make_cylinder(hall, "Tower", 0.72, 0.86, 4.4, Vector3(-1.9, center_h + 2.2, 0.9), _wall_stone, 8)
	_make_cylinder(hall, "TowerRoof", 0.02, 1.15, 1.9, Vector3(-1.9, center_h + 4.4 + 0.95, 0.9), _roof_mat, 8)
	_make_cylinder(hall, "FlagPole", 0.055, 0.07, 4.6, Vector3(-1.9, center_h + 7.1, 0.9), _flag_mat, 6)
	_flag_node = _make_box(hall, "Flag", Vector3(1.05, 0.62, 0.07), Vector3(-1.32, center_h + 8.8, 0.9), _flag_mat)
	_houses.append(hall)
	# Остальные дома по спирали вокруг центра.
	for i in range(1, MAX_HOUSES):
		var h: int = _hash_int(seed_int, i * 17 + 3)
		var angle: float = float(i) * 2.399963 + float(h % 628) / 100.0 * 0.25
		var radius: float = 2.6 + float(i % 4) * 1.15 + float((h / 7) % 50) / 100.0
		var ox: float = cos(angle) * radius
		var oz: float = sin(angle) * radius
		var gy: float = terrain.sample_height(position.x + ox, position.z + oz)
		var house := Node3D.new()
		house.name = "House_%d" % i
		house.position = Vector3(ox, 0.0, oz)
		add_child(house)
		var rot_y: float = float(h % 360) / 57.3
		var scale_f: float = 0.82 + float((h / 13) % 35) / 100.0
		var wall_size := Vector3(2.2 * scale_f, 1.75 * scale_f, 2.0 * scale_f)
		var wall_mat: Material = _wall_planks
		if i % 3 == 1:
			wall_mat = _wall_timber
		elif i % 3 == 2:
			wall_mat = _wall_stone
		_make_box(house, "Walls", wall_size, Vector3(0.0, gy + wall_size.y * 0.5, 0.0), wall_mat, rot_y)
		var roof_size := Vector3(wall_size.x * 1.28, 1.18 * scale_f, wall_size.z * 1.24)
		_make_roof(house, "Roof", roof_size, Vector3(0.0, gy + wall_size.y + roof_size.y * 0.5, 0.0), _roof_mat, rot_y)
		_houses.append(house)
	_label = Label3D.new()
	_label.name = "Label"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 42
	_label.pixel_size = 0.011
	_label.outline_size = 10
	_label.modulate = Color(1.0, 0.96, 0.88)
	_label.outline_modulate = Color(0.03, 0.05, 0.08, 0.95)
	_label.position = Vector3(0.0, center_h + 11.0, 0.0)
	add_child(_label)
	var light := OmniLight3D.new()
	light.name = "WarmLight"
	light.light_color = Color(1.0, 0.72, 0.42)
	light.light_energy = 0.8
	light.omni_range = 16.0
	light.omni_attenuation = 1.4
	light.position = Vector3(0.0, center_h + 4.5, 0.0)
	add_child(light)
	_warm_light = light


func _process(delta: float) -> void:
	_wave += delta
	if _flag_node != null:
		_flag_node.rotation.z = sin(_wave * 2.6) * 0.12
		_flag_node.scale.x = 1.0 + sin(_wave * 5.2) * 0.08
	if _warm_light != null:
		_warm_light.light_energy = 0.80 + sin(_wave * 3.1) * 0.05


func update(settlement: Dictionary, state: Dictionary, state_index: int) -> void:
	if settlement.is_empty():
		return
	var population: int = int(settlement["population"])
	var bucket: int = clampi(3 + population / 25, 3, MAX_HOUSES)
	if bucket != _last_bucket:
		for i in range(_houses.size()):
			_houses[i].visible = i < bucket
		_last_bucket = bucket
	if state_index != _last_state_index and _flag_mat != null:
		_flag_mat.albedo_color = STATE_COLORS[clampi(state_index, 0, STATE_COLORS.size() - 1)]
		_last_state_index = state_index
	if _label != null:
		var state_name: String = str(state.get("name", ""))
		_label.text = "%s\n%s · %d" % [
			str(settlement["name"]), state_name, population]


func get_visible_house_count() -> int:
	var count: int = 0
	for house in _houses:
		if house.visible:
			count += 1
	return count
