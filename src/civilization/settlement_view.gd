class_name SettlementView
extends Node3D
# Поселение EVOLAND: архитектура зависит от эпохи (размер государства/технологии).
# Примитив: хижины, фермы, колодец, частокол. Дерево: дома, склады, мастерские,
# башни. Камень/средневековье: каменные дома, кузницы с искрами, мельницы,
# стены. Есть флаг, подпись, тёплый свет, дым из труб и анимации.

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
var _forge_light: OmniLight3D = null
var _mill_blades: Array[Node3D] = []
var _smoke_emitters: Array[CPUParticles3D] = []
var _wave: float = 0.0
var _wall_stone: StandardMaterial3D = null
var _wall_planks: StandardMaterial3D = null
var _wall_timber: StandardMaterial3D = null
var _wall_primitive: StandardMaterial3D = null
var _roof_mat: StandardMaterial3D = null
var _straw_mat: StandardMaterial3D = null
var _roof_stone_mat: StandardMaterial3D = null
var _soil_mat: StandardMaterial3D = null
var _crop_mat: StandardMaterial3D = null
var _metal_mat: StandardMaterial3D = null
var _last_state_index: int = -1
var _last_bucket: int = -1
var _last_era: int = -1
var _settlement_ref: Dictionary = {}
var _state_ref: Dictionary = {}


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


func _make_pyramid(parent: Node3D, part_name: String, roof_size: Vector3, pos: Vector3,
		mat: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = part_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = maxf(roof_size.x, roof_size.z) * 0.72
	mesh.height = roof_size.y
	mesh.radial_segments = 4
	mesh.rings = 1
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation.y = rot_y + PI * 0.25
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


func _make_sphere(parent: Node3D, part_name: String, radius: float, height: float,
		pos: Vector3, mat: Material, segments: int = 7) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = part_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 4
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node


func _make_smoke(parent: Node3D, pos: Vector3, amount: int = 10) -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.name = "ChimneySmoke"
	smoke.amount = amount
	smoke.lifetime = 3.2
	smoke.position = pos
	smoke.emitting = true
	smoke.direction = Vector3(0.2, 1.0, 0.1)
	smoke.spread = 14.0
	smoke.gravity = Vector3(0.25, 0.22, 0.10)
	smoke.initial_velocity_min = 0.25
	smoke.initial_velocity_max = 0.55
	smoke.scale_amount_min = 0.25
	smoke.scale_amount_max = 0.55
	var mesh := SphereMesh.new()
	mesh.radius = 0.22
	mesh.height = 0.44
	mesh.radial_segments = 5
	mesh.rings = 3
	smoke.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.82, 0.80, 0.78, 0.42)
	smoke.material_override = mat
	parent.add_child(smoke)
	_smoke_emitters.append(smoke)
	return smoke


func _make_sparks(parent: Node3D, pos: Vector3) -> CPUParticles3D:
	var sparks := CPUParticles3D.new()
	sparks.name = "ForgeSparks"
	sparks.amount = 14
	sparks.lifetime = 0.9
	sparks.position = pos
	sparks.emitting = true
	sparks.direction = Vector3(0.0, 1.0, 0.2)
	sparks.spread = 35.0
	sparks.gravity = Vector3(0.0, -3.5, 0.0)
	sparks.initial_velocity_min = 1.2
	sparks.initial_velocity_max = 2.6
	sparks.scale_amount_min = 0.05
	sparks.scale_amount_max = 0.10
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	mesh.radial_segments = 4
	mesh.rings = 2
	sparks.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.72, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.55, 0.15)
	mat.emission_energy_multiplier = 4.0
	sparks.material_override = mat
	parent.add_child(sparks)
	return sparks


func setup(p_terrain: StrategyTerrain, settlement: Dictionary, state: Dictionary, state_index: int) -> void:
	terrain = p_terrain
	settlement_id = settlement["id"]
	var cell: Vector2i = settlement["cell"]
	var center: Vector3 = terrain.cell_center_world(cell)
	position = Vector3(center.x, 0.0, center.z)
	_init_materials()
	_flag_mat = StandardMaterial3D.new()
	_flag_mat.albedo_color = STATE_COLORS[clampi(state_index, 0, STATE_COLORS.size() - 1)]
	_flag_mat.roughness = 0.7
	_flag_mat.metallic = 0.0
	_build_cluster(settlement, state)
	update(settlement, state, state_index)


func _init_materials() -> void:
	_wall_stone = MaterialLibrary.make_material("ARCHITECTURE/primitive_stone_01.png", Color(0.66, 0.62, 0.54), 0.92)
	_wall_planks = MaterialLibrary.make_material("WOOD/oak_planks_01.png", Color(0.62, 0.46, 0.28), 0.9)
	_wall_timber = MaterialLibrary.make_material("ARCHITECTURE/medieval_timber_01.png", Color(0.52, 0.42, 0.30), 0.92)
	_wall_primitive = MaterialLibrary.make_material("ARCHITECTURE/primitive_raw_wood_01.png", Color(0.50, 0.38, 0.26), 0.93)
	_roof_mat = MaterialLibrary.make_material("ARCHITECTURE/medieval_roof_tiles_01.png", Color(0.52, 0.26, 0.22), 0.85)
	_straw_mat = MaterialLibrary.make_material("ARCHITECTURE/primitive_straw_01.png", Color(0.78, 0.66, 0.38), 0.9)
	_roof_stone_mat = MaterialLibrary.make_material("ARCHITECTURE/medieval_stone_01.png", Color(0.45, 0.42, 0.40), 0.9)
	_soil_mat = MaterialLibrary.make_material("TERRAIN/dirt_02.png", Color(0.42, 0.30, 0.20), 0.96)
	_crop_mat = MaterialLibrary.make_material("VEGETATION/tall_grass_01.png", Color(0.62, 0.66, 0.26), 0.9, true)
	_metal_mat = MaterialLibrary.make_material("ARCHITECTURE/industrial_iron_01.png", Color(0.42, 0.42, 0.44), 0.45, false, false, false, true)


static func era_for(state: Dictionary, population: int) -> int:
	# 0 — примитив, 1 — дерево/камень, 2 — город/средневековье.
	var techs: int = 0
	var raw: Variant = state.get("tech_unlocked", [])
	if typeof(raw) == TYPE_ARRAY:
		techs = (raw as Array).size()
	if population >= 160 or techs >= 5:
		return 2
	if population >= 70 or techs >= 2:
		return 1
	return 0


func _clear_cluster() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_houses.clear()
	_mill_blades.clear()
	_smoke_emitters.clear()
	_forge_light = null
	_warm_light = null
	_flag_node = null
	_label = null


func _build_cluster(settlement: Dictionary, state: Dictionary) -> void:
	_settlement_ref = settlement.duplicate(true)
	_state_ref = state.duplicate(true)
	_clear_cluster()
	var seed_int: int = int(str(settlement["id"]).hash())
	var population: int = int(settlement.get("population", 0))
	var era: int = era_for(state, population)
	_last_era = era
	var center_h: float = terrain.sample_height(position.x, position.z)
	# Главный дом (ратуша/зал) — растёт с эпохой.
	var hall := Node3D.new()
	hall.name = "Hall"
	add_child(hall)
	var hall_mat: Material = _wall_primitive if era == 0 else (_wall_timber if era == 1 else _wall_stone)
	var hall_roof: Material = _straw_mat if era == 0 else _roof_mat
	_make_box(hall, "HallWalls", Vector3(3.4, 2.2, 3.0) + Vector3(0.3, 0.5, 0.2) * float(era),
		Vector3(0.0, center_h + 1.1 + 0.25 * float(era), 0.0), hall_mat)
	_make_roof(hall, "HallRoof", Vector3(4.3, 1.7 + 0.3 * float(era), 3.9),
		Vector3(0.0, center_h + 2.2 + 0.85 + 0.5 * float(era), 0.0), hall_roof)
	_make_cylinder(hall, "Tower", 0.72, 0.86, 4.4 + float(era) * 1.2,
		Vector3(-1.9, center_h + 2.2 + float(era) * 0.5, 0.9),
		_wall_stone if era > 0 else _wall_primitive, 8)
	_make_cylinder(hall, "TowerRoof", 0.02, 1.15, 1.9,
		Vector3(-1.9, center_h + 4.4 + float(era) * 1.2 + 0.95, 0.9), hall_roof, 8)
	_make_cylinder(hall, "FlagPole", 0.055, 0.07, 4.6,
		Vector3(-1.9, center_h + 7.1 + float(era) * 1.2 + 0.5, 0.9), _flag_mat, 6)
	_flag_node = _make_box(hall, "Flag", Vector3(1.05, 0.62, 0.07),
		Vector3(-1.32, center_h + 8.8 + float(era) * 1.2 + 0.5, 0.9), _flag_mat)
	# Дым из трубы зала.
	if era > 0:
		_make_box(hall, "HallChimney", Vector3(0.45, 1.6, 0.45),
			Vector3(1.1, center_h + 3.3, -0.8), _wall_stone)
		_make_smoke(hall, Vector3(1.1, center_h + 4.2, -0.8))
	_houses.append(hall)
	# Дороги/тропы от центра к домам (плоские полосы).
	var road_mat: Material = _soil_mat
	for ri in range(4):
		var ang: float = float(ri) * PI * 0.5 + 0.4
		_make_box(self, "Road_%d" % ri, Vector3(0.7, 0.05, 3.6),
			Vector3(cos(ang) * 2.0, terrain.sample_height(position.x + cos(ang) * 2.0, position.z + sin(ang) * 2.0) + 0.04,
				sin(ang) * 2.0), road_mat, -ang + PI * 0.5)
	# Остальные здания по спирали с разными типами по эпохе.
	var archetypes_era: Dictionary = {
		0: ["hut", "farm", "hut", "well", "palisade", "hut", "farm", "hut", "warehouse", "well", "hut", "palisade"],
		1: ["house", "farm", "house", "well", "workshop", "house", "watchtower", "warehouse", "house", "farm", "house", "palisade"],
		2: ["stone_house", "forge", "mill", "house", "workshop", "stone_house", "watchtower", "warehouse", "stone_house", "farm", "house", "wall"],
	}
	var archetypes: Array = archetypes_era[era]
	for i in range(1, MAX_HOUSES):
		var h: int = _hash_int(seed_int, i * 17 + 3)
		var angle: float = float(i) * 2.399963 + float(h % 628) / 100.0 * 0.25
		var radius: float = 3.0 + float(i % 4) * 1.25 + float((h / 7) % 50) / 100.0
		var ox: float = cos(angle) * radius
		var oz: float = sin(angle) * radius
		var gy: float = terrain.sample_height(position.x + ox, position.z + oz)
		var house := Node3D.new()
		house.name = "House_%d_%s" % [i, str(archetypes[i % archetypes.size()])]
		house.position = Vector3(ox, gy, oz)
		add_child(house)
		var rot_y: float = float(h % 360) / 57.3
		var scale_f: float = 0.82 + float((h / 13) % 35) / 100.0
		_build_archetype(house, str(archetypes[i % archetypes.size()]), rot_y, scale_f, h, epoch_for_era(era))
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
	_label.position = Vector3(0.0, center_h + 12.5 + float(era) * 1.2, 0.0)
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


static func epoch_for_era(era: int) -> int:
	return clampi(era, 0, 2)


func _build_archetype(house: Node3D, kind: String, rot_y: float, scale_f: float,
		h: int, era: int) -> void:
	# Координаты внутри house: y=0 — это поверхность земли в этой точке.
	match kind:
		"hut":
			_make_cylinder(house, "HutWalls", 1.15 * scale_f, 1.25 * scale_f, 1.7 * scale_f,
				Vector3(0.0, 0.85 * scale_f, 0.0), _wall_primitive, 8)
			_make_pyramid(house, "HutRoof", Vector3(2.4, 1.7, 2.4) * scale_f,
				Vector3(0.0, 1.7 * scale_f + 0.85 * scale_f, 0.0), _straw_mat, rot_y)
			_make_box(house, "HutDoor", Vector3(0.5, 1.0, 0.1) * scale_f,
				Vector3(0.0, 0.5 * scale_f, 1.18 * scale_f), _soil_mat, rot_y)
		"farm":
			_build_house_shell(house, Vector3(1.5, 1.3, 1.5) * scale_f, _wall_planks, _straw_mat, rot_y)
			for fi in range(4):
				var row := _make_box(house, "FieldRow_%d" % fi, Vector3(2.4, 0.10, 0.55) * scale_f,
					Vector3(0.0, 0.05, (1.7 + float(fi) * 0.75) * scale_f), _soil_mat, rot_y)
				row.rotation.y = rot_y + 0.15 * float(fi % 2)
				var crops := _make_box(house, "Crops_%d" % fi, Vector3(2.1, 0.45, 0.2) * scale_f,
					Vector3(0.0, 0.32, (1.7 + float(fi) * 0.75) * scale_f), _crop_mat, rot_y)
				crops.rotation.y = rot_y + 0.15 * float(fi % 2)
		"warehouse":
			_make_box(house, "WarehouseWalls", Vector3(3.0, 1.5, 2.0) * scale_f,
				Vector3(0.0, 0.75 * scale_f, 0.0), _wall_planks, rot_y)
			_make_roof(house, "WarehouseRoof", Vector3(3.4, 0.9, 2.4) * scale_f,
				Vector3(0.0, 1.95 * scale_f, 0.0), _straw_mat if era == 0 else _roof_mat, rot_y)
			for ci in range(3):
				_make_box(house, "Crate_%d" % ci, Vector3(0.45, 0.45, 0.45) * scale_f,
					Vector3(-0.9 + float(ci) * 0.9, 0.42 * scale_f, 1.4 * scale_f), _wall_timber, rot_y + float(ci))
		"workshop":
			_build_house_shell(house, Vector3(1.8, 1.5, 1.7) * scale_f, _wall_timber, _roof_mat, rot_y)
			_make_box(house, "Chimney", Vector3(0.4, 1.5, 0.4) * scale_f,
				Vector3(0.75 * scale_f, 2.6 * scale_f, -0.5 * scale_f), _wall_stone)
			_make_smoke(house, Vector3(0.75 * scale_f, 3.45 * scale_f, -0.5 * scale_f))
			_make_box(house, "Anvil", Vector3(0.55, 0.35, 0.3) * scale_f,
				Vector3(-1.3 * scale_f, 0.4 * scale_f, 0.7 * scale_f), _metal_mat, rot_y)
			_make_box(house, "Workbench", Vector3(0.8, 0.15, 0.5) * scale_f,
				Vector3(1.3 * scale_f, 0.75 * scale_f, 0.8 * scale_f), _wall_planks, rot_y)
		"forge":
			_make_box(house, "ForgeWalls", Vector3(2.2, 1.8, 2.0) * scale_f,
				Vector3(0.0, 0.9 * scale_f, 0.0), _wall_stone, rot_y)
			_make_roof(house, "ForgeRoof", Vector3(2.6, 1.0, 2.4) * scale_f,
				Vector3(0.0, 2.3 * scale_f, 0.0), _roof_stone_mat, rot_y)
			_make_box(house, "ForgeChimney", Vector3(0.55, 1.8, 0.55) * scale_f,
				Vector3(0.7 * scale_f, 2.8 * scale_f, -0.6 * scale_f), _wall_stone)
			_make_box(house, "ForgeFirebox", Vector3(0.6, 0.6, 0.4) * scale_f,
				Vector3(-0.65 * scale_f, 0.55 * scale_f, 1.1 * scale_f), _soil_mat, rot_y)
			_make_smoke(house, Vector3(0.7 * scale_f, 3.8 * scale_f, -0.6 * scale_f), 14)
			_make_sparks(house, Vector3(-0.65 * scale_f, 0.9 * scale_f, 1.1 * scale_f))
			var forge_light := OmniLight3D.new()
			forge_light.name = "ForgeGlow"
			forge_light.light_color = Color(1.0, 0.48, 0.16)
			forge_light.light_energy = 1.6
			forge_light.omni_range = 6.0
			forge_light.position = Vector3(-0.65 * scale_f, 0.9 * scale_f, 1.2 * scale_f)
			house.add_child(forge_light)
			_forge_light = forge_light
		"mill":
			_make_cylinder(house, "MillTower", 0.95 * scale_f, 1.25 * scale_f, 3.8 * scale_f,
				Vector3(0.0, 1.9 * scale_f, 0.0), _wall_stone, 8)
			_make_pyramid(house, "MillRoof", Vector3(2.6, 1.5, 2.6) * scale_f,
				Vector3(0.0, 3.8 * scale_f + 0.75 * scale_f, 0.0), _roof_stone_mat, rot_y)
			var blades := Node3D.new()
			blades.name = "MillBlades"
			blades.position = Vector3(0.0, 3.1 * scale_f, 1.25 * scale_f)
			house.add_child(blades)
			for bi in range(4):
				var arm := Node3D.new()
				arm.position = Vector3.ZERO
				arm.rotation.z = float(bi) * PI * 0.5
				blades.add_child(arm)
				_make_box(arm, "SailFrame", Vector3(0.08, 1.5, 0.06) * scale_f,
					Vector3(0.0, 0.75 * scale_f, 0.0), _wall_timber)
				_make_box(arm, "Sail", Vector3(0.42, 0.95, 0.04) * scale_f,
					Vector3(0.18 * scale_f, 0.95 * scale_f, 0.02), _crop_mat)
			_mill_blades.append(blades)
		"watchtower":
			_make_box(house, "TowerBase", Vector3(1.3, 3.6, 1.3) * scale_f,
				Vector3(0.0, 1.8 * scale_f, 0.0), _wall_stone if era > 0 else _wall_planks, rot_y)
			_make_box(house, "TowerGallery", Vector3(1.8, 0.25, 1.8) * scale_f,
				Vector3(0.0, 3.65 * scale_f, 0.0), _wall_planks, rot_y)
			_make_pyramid(house, "TowerRoof", Vector3(2.0, 1.2, 2.0) * scale_f,
				Vector3(0.0, 4.35 * scale_f, 0.0), _roof_mat, rot_y)
			_make_box(house, "TowerDoor", Vector3(0.55, 1.1, 0.08) * scale_f,
				Vector3(0.0, 0.55 * scale_f, 0.67 * scale_f), _soil_mat, rot_y)
		"well":
			_make_cylinder(house, "WellRing", 0.65, 0.72, 0.75, Vector3(0.0, 0.37, 0.0), _wall_stone, 8)
			_make_cylinder(house, "WellWater", 0.52, 0.52, 0.05, Vector3(0.0, 0.62, 0.0),
				MaterialLibrary.make_material("WATER/clear_water_01.png", Color(0.2, 0.5, 0.7), 0.2), 8)
			for sx in [-1.0, 1.0]:
				_make_box(house, "WellPost", Vector3(0.12, 1.6, 0.12), Vector3(sx * 0.55, 1.15, 0.0), _wall_timber)
			_make_roof(house, "WellRoof", Vector3(1.6, 0.55, 1.1), Vector3(0.0, 2.05, 0.0), _roof_mat, rot_y)
			_make_box(house, "WellBucket", Vector3(0.22, 0.25, 0.22), Vector3(0.0, 1.35, 0.0), _wall_planks)
		"palisade":
			for pi in range(5):
				var px: float = (float(pi) - 2.0) * 0.42 * scale_f
				_make_cylinder(house, "Log_%d" % pi, 0.0, 0.16 * scale_f, 1.9 * scale_f,
					Vector3(px, 0.95 * scale_f, 0.0), _wall_primitive, 6)
		"wall":
			_make_box(house, "StoneWall", Vector3(2.8, 1.5, 0.55) * scale_f,
				Vector3(0.0, 0.75 * scale_f, 0.0), _wall_stone, rot_y)
			for ci in range(3):
				_make_box(house, "Crenel_%d" % ci, Vector3(0.45, 0.35, 0.55) * scale_f,
					Vector3((float(ci) - 1.0) * 0.95 * scale_f, 1.67 * scale_f, 0.0), _wall_stone, rot_y)
		"stone_house":
			_build_house_shell(house, Vector3(2.1, 1.8, 1.9) * scale_f, _wall_stone, _roof_mat, rot_y)
			_make_box(house, "Chimney", Vector3(0.35, 1.3, 0.35) * scale_f,
				Vector3(0.65 * scale_f, 2.75 * scale_f, -0.45 * scale_f), _wall_stone)
			_make_smoke(house, Vector3(0.65 * scale_f, 3.45 * scale_f, -0.45 * scale_f))
		_:
			_build_house_shell(house, Vector3(2.2, 1.75, 2.0) * scale_f,
				_wall_planks if h % 3 != 1 else _wall_timber, _roof_mat, rot_y)


func _build_house_shell(house: Node3D, wall_size: Vector3, wall_mat: Material, roof_mat: Material,
		rot_y: float) -> void:
	_make_box(house, "Walls", wall_size, Vector3(0.0, wall_size.y * 0.5, 0.0), wall_mat, rot_y)
	var roof_size := Vector3(wall_size.x * 1.28, 1.18 * wall_size.x / 2.4, wall_size.z * 1.24)
	_make_roof(house, "Roof", roof_size, Vector3(0.0, wall_size.y + roof_size.y * 0.5, 0.0), roof_mat, rot_y)
	_make_box(house, "Door", Vector3(0.5, 1.0, 0.08),
		Vector3(0.0, 0.5, wall_size.z * 0.5 + 0.02), _soil_mat, rot_y)
	for sx in [-1.0, 1.0]:
		_make_box(house, "Window", Vector3(0.34, 0.34, 0.06),
			Vector3(sx * wall_size.x * 0.28, wall_size.y * 0.6, wall_size.z * 0.5 + 0.03),
			_material_window(), rot_y)
	# Тёплый свет у дома.
	var lamp := OmniLight3D.new()
	lamp.name = "HomeGlow"
	lamp.light_color = Color(1.0, 0.78, 0.5)
	lamp.light_energy = 0.35
	lamp.omni_range = 3.5
	lamp.position = Vector3(0.0, wall_size.y * 0.55, wall_size.z * 0.5 + 0.4)
	house.add_child(lamp)


func _material_window() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.82, 0.46)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.66, 0.30)
	mat.emission_energy_multiplier = 1.6
	mat.roughness = 0.4
	return mat


func _process(delta: float) -> void:
	_wave += delta
	if _flag_node != null:
		_flag_node.rotation.z = sin(_wave * 2.6) * 0.12
		_flag_node.scale.x = 1.0 + sin(_wave * 5.2) * 0.08
	if _warm_light != null:
		_warm_light.light_energy = 0.80 + sin(_wave * 3.1) * 0.05
	if _forge_light != null:
		_forge_light.light_energy = 1.45 + sin(_wave * 9.0) * 0.25 + sin(_wave * 17.0) * 0.12
	for blades in _mill_blades:
		if is_instance_valid(blades):
			blades.rotation.z += delta * 0.7


func update(settlement: Dictionary, state: Dictionary, state_index: int) -> void:
	if settlement.is_empty():
		return
	var population: int = int(settlement["population"])
	var era: int = era_for(state, population)
	if era != _last_era and terrain != null:
		_build_cluster(settlement, state)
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
