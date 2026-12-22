class_name StrategyTerrain
extends Node3D
# Стилизованный бесшовный ландшафт для обзора мира (без воксельных блоков):
# сглаженная heightmap-сетка по биомам с текстурами, вода, деревья, камни и трава.

const CELL_WORLD: float = 8.0
const HEIGHT_SCALE: float = 0.75
const UV_TEX_SCALE: float = 10.0
const CORE_BLEND: float = 48.0
# Полублок: шаг высоты 0.75 (половина прежнего блока 1.5) и подклетки 4×4
# мировых единицы, чтобы силуэт рельефа не был грубо-квадратным.
const TERRACE_STEP: float = 0.75
const SUB_CELLS: int = 4
const SUB_SIZE: float = 2.0
const CLIFF_UV_SCALE: float = 2.5
const CLIFF_TEXTURE: String = "STONE/stone_01.png"
const TERRAIN_SHADER: String = "res://assets/shaders/terrain.gdshader"
const FOLIAGE_SHADER: String = "res://assets/shaders/foliage.gdshader"
const BIOME_NAMES: Array[String] = ["океан", "берег", "равнины", "лес", "пустыня", "тундра", "горы"]
const BIOME_TEXTURES: Array[String] = [
	"WATER/underwater_ground_01.png",
	"BIOMES/coastal_surface_01.png",
	"BIOMES/grassland_surface_01.png",
	"BIOMES/temperate_forest_surface_01.png",
	"BIOMES/desert_surface_01.png",
	"BIOMES/arctic_surface_01.png",
	"BIOMES/alpine_surface_01.png",
]
const BIOME_FALLBACK_COLORS: Array[Color] = [
	Color(0.16, 0.30, 0.36), Color(0.72, 0.66, 0.48), Color(0.34, 0.56, 0.30),
	Color(0.20, 0.42, 0.23), Color(0.72, 0.62, 0.38), Color(0.62, 0.68, 0.72),
	Color(0.46, 0.44, 0.42),
]
const BIOME_RU_NAMES := {
	&"ocean": "океан", &"beach": "берег", &"plains": "равнины", &"forest": "лес",
	&"desert": "пустыня", &"tundra": "тундра", &"mountains": "горы",
}

var macro: MacroWorld = null
var grid_w: int = 64
var grid_h: int = 64
var heights: PackedFloat32Array = PackedFloat32Array()
var tree_count: int = 0
var rock_count: int = 0
var grass_count: int = 0
var water_node: MeshInstance3D = null

var _water_material: ShaderMaterial = null
var _biome_materials: Dictionary = {}
var _cliff_material: ShaderMaterial = null


static func _hash3(x: int, y: int, z: int, salt: int) -> int:
	var h: int = (salt & 0x7FFFFFFF)
	h = (h * 131 + (x & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = (h * 131 + (y & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = (h * 131 + (z & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return h ^ (h >> 16)


func build(p_macro: MacroWorld) -> void:
	macro = p_macro
	grid_w = macro.grid_width
	grid_h = macro.grid_height
	_build_heights()
	_build_terrain_meshes()
	_build_water()
	_build_props()


func world_size() -> Vector2:
	return Vector2(float(grid_w) * CELL_WORLD, float(grid_h) * CELL_WORLD)


func world_to_cell(wx: float, wz: float) -> Vector2i:
	var cx: int = int(floor(wx / CELL_WORLD))
	var cz: int = int(floor(wz / CELL_WORLD))
	if macro == null or not macro.in_bounds_cell(Vector2i(cx, cz)):
		return Vector2i(-1, -1)
	return Vector2i(cx, cz)


func cell_center_world(cell: Vector2i) -> Vector3:
	var x: float = (float(cell.x) + 0.5) * CELL_WORLD
	var z: float = (float(cell.y) + 0.5) * CELL_WORLD
	return Vector3(x, sample_height(x, z), z)


func cell_surface_height(cell: Vector2i) -> float:
	if macro == null or not macro.in_bounds_cell(cell):
		return 0.0
	var idx: int = macro.cell_index(cell)
	var h: float = float(macro.elevation[idx] - macro.sea_level) * HEIGHT_SCALE
	if macro.river[idx] != 0 and macro.elevation[idx] > macro.sea_level:
		h -= 0.35
	return h


func _build_heights() -> void:
	heights.resize((grid_w + 1) * (grid_h + 1))
	for gz in range(grid_h + 1):
		for gx in range(grid_w + 1):
			var total: float = 0.0
			var count: int = 0
			for cz in range(gz - 1, gz + 1):
				for cx in range(gx - 1, gx + 1):
					if cx < 0 or cz < 0 or cx >= grid_w or cz >= grid_h:
						continue
					total += cell_surface_height(Vector2i(cx, cz))
					count += 1
			heights[gz * (grid_w + 1) + gx] = total / float(maxi(count, 1))


func sample_height(wx: float, wz: float) -> float:
	# Полублоки: высота берётся по центру подклетки 4×4 и квантуется шагом 0.75,
	# поэтому игровая поверхность точно совпадает с видимой гранью.
	var sx: float = (floorf(wx / SUB_SIZE) + 0.5) * SUB_SIZE
	var sz: float = (floorf(wz / SUB_SIZE) + 0.5) * SUB_SIZE
	return roundf(smooth_height(sx, sz) / TERRACE_STEP) * TERRACE_STEP


func smooth_height(wx: float, wz: float) -> float:
	if heights.is_empty():
		return 0.0
	var core_w: float = float(grid_w) * CELL_WORLD
	var core_h: float = float(grid_h) * CELL_WORLD
	if wx >= 0.0 and wz >= 0.0 and wx <= core_w and wz <= core_h:
		return _sample_core_height(wx, wz)
	# За ядром мир продолжается бесконечно (ProceduralWilds); у границы
	# высоты мягко смешиваются с кромкой ядра, чтобы не было обрыва.
	var world_seed: int = macro.seed if macro != null else 1
	var procedural: float = ProceduralWilds.height_at(world_seed, wx, wz)
	var dx: float = maxf(maxf(-wx, wx - core_w), 0.0)
	var dz: float = maxf(maxf(-wz, wz - core_h), 0.0)
	var distance: float = sqrt(dx * dx + dz * dz)
	if distance >= CORE_BLEND:
		return procedural
	var edge: float = _sample_core_height(clampf(wx, 0.0, core_w), clampf(wz, 0.0, core_h))
	return lerpf(edge, procedural, smoothstep(0.0, 1.0, distance / CORE_BLEND))


func _sample_core_height(wx: float, wz: float) -> float:
	var fx: float = clampf(wx / CELL_WORLD, 0.0, float(grid_w))
	var fz: float = clampf(wz / CELL_WORLD, 0.0, float(grid_h))
	var ix: int = mini(int(floor(fx)), grid_w - 1)
	var iz: int = mini(int(floor(fz)), grid_h - 1)
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var stride: int = grid_w + 1
	var h00: float = heights[iz * stride + ix]
	var h10: float = heights[iz * stride + ix + 1]
	var h01: float = heights[(iz + 1) * stride + ix]
	var h11: float = heights[(iz + 1) * stride + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func biome_at_world(wx: float, wz: float) -> int:
	if macro == null:
		return 0
	var cell := Vector2i(floori(wx / CELL_WORLD), floori(wz / CELL_WORLD))
	if macro.in_bounds_cell(cell):
		return macro.biome_id[macro.cell_index(cell)]
	return ProceduralWilds.biome_at(macro.seed, wx, wz)


static func _voxel_ao(h1: float, h2: float, top: float) -> float:
	# Классическое воксельное AO угла: соседние колонны выше грани затемняют угол.
	var occluded: int = 0
	if h1 > top + 0.01:
		occluded += 1
	if h2 > top + 0.01:
		occluded += 1
	return [0.70, 0.85, 1.0][occluded]


func _new_bucket() -> Dictionary:
	return {
		"vertices": PackedVector3Array(), "normals": PackedVector3Array(),
		"colors": PackedColorArray(), "uvs": PackedVector2Array(), "indices": PackedInt32Array(),
	}


func _append_quad(data: Dictionary, corners: Array[Vector3], normal: Vector3,
		tint: Color, quad_uvs: Array[Vector2], corner_shade: Array[float] = []) -> void:
	var vertices: PackedVector3Array = data["vertices"]
	var normals: PackedVector3Array = data["normals"]
	var colors: PackedColorArray = data["colors"]
	var uvs: PackedVector2Array = data["uvs"]
	var indices: PackedInt32Array = data["indices"]
	var base: int = vertices.size()
	for i in range(4):
		vertices.append(corners[i])
		normals.append(normal)
		var shade: float = corner_shade[i] if corner_shade.size() == 4 else 1.0
		colors.append(Color(tint.r * shade, tint.g * shade, tint.b * shade))
		uvs.append(quad_uvs[i])
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)
	indices.append(base)
	indices.append(base + 2)
	indices.append(base + 3)
	data["vertices"] = vertices
	data["normals"] = normals
	data["colors"] = colors
	data["uvs"] = uvs
	data["indices"] = indices


func _append_collision_quad(faces: Array[Vector3], corners: Array[Vector3]) -> void:
	faces.append(corners[0])
	faces.append(corners[1])
	faces.append(corners[2])
	faces.append(corners[0])
	faces.append(corners[2])
	faces.append(corners[3])


func _biome_material(biome: int) -> ShaderMaterial:
	if _biome_materials.has(biome):
		return _biome_materials[biome]
	var idx: int = clampi(biome, 0, BIOME_TEXTURES.size() - 1)
	var mat: ShaderMaterial = MaterialLibrary.make_shader_material(
		TERRAIN_SHADER, BIOME_TEXTURES[idx], BIOME_FALLBACK_COLORS[idx],
		{"tint": BIOME_FALLBACK_COLORS[idx].lerp(Color(1.0, 0.94, 0.82), 0.60),
		 "rock_tex": MaterialLibrary.load_texture("STONE/stone_01.png"),
		 "rock_uv_scale": 0.18, "warmth": 0.40, "detail_strength": 0.45,
		 "rock_color": MaterialLibrary.PALETTE[&"stone"], "slope_rock": 0.62,
		 "cloud_shadow_strength": 0.20, "macro_variation": 0.24})
	_biome_materials[biome] = mat
	return mat


func _cliff_material_cached() -> ShaderMaterial:
	if _cliff_material == null:
		_cliff_material = MaterialLibrary.make_shader_material(
			TERRAIN_SHADER, "ARCHITECTURE/primitive_stone_01.png", Color(0.52, 0.44, 0.34),
			{"tint": Color(1.0, 0.90, 0.74), "warmth": 0.35,
			 "rock_tex": MaterialLibrary.load_texture("STONE/stone_01.png"),
			 "rock_color": MaterialLibrary.PALETTE[&"stone"], "slope_rock": 1.0,
			 "cloud_shadow_strength": 0.08, "macro_variation": 0.30})
	return _cliff_material


func _make_surface_node(node_name: String, data: Dictionary, material: Material) -> MeshInstance3D:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data["vertices"]
	arrays[Mesh.ARRAY_NORMAL] = data["normals"]
	arrays[Mesh.ARRAY_COLOR] = data["colors"]
	arrays[Mesh.ARRAY_TEX_UV] = data["uvs"]
	arrays[Mesh.ARRAY_INDEX] = data["indices"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node


func build_region_meshes(parent: Node3D, origin_cell: Vector2i, size_cells: Vector2i,
		name_prefix: String) -> int:
	if parent == null or macro == null or heights.is_empty():
		return 0
	var buckets: Dictionary = {}
	var cliffs: Dictionary = _new_bucket()
	var collision_vertices: Array[Vector3] = []
	var neighbours: Array = [
		[Vector2i(-1, 0), Vector3(-1.0, 0.0, 0.0)],
		[Vector2i(1, 0), Vector3(1.0, 0.0, 0.0)],
		[Vector2i(0, -1), Vector3(0.0, 0.0, -1.0)],
		[Vector2i(0, 1), Vector3(0.0, 0.0, 1.0)],
	]
	var sub_origin := origin_cell * SUB_CELLS
	var sub_end := (origin_cell + size_cells) * SUB_CELLS
	for cz in range(sub_origin.y, sub_end.y):
		for cx in range(sub_origin.x, sub_end.x):
			var x0: float = float(cx) * SUB_SIZE
			var z0: float = float(cz) * SUB_SIZE
			var x1: float = x0 + SUB_SIZE
			var z1: float = z0 + SUB_SIZE
			var center_x: float = x0 + SUB_SIZE * 0.5
			var center_z: float = z0 + SUB_SIZE * 0.5
			var top: float = sample_height(center_x, center_z)
			var h_w: float = sample_height(center_x - SUB_SIZE, center_z)
			var h_e: float = sample_height(center_x + SUB_SIZE, center_z)
			var h_n: float = sample_height(center_x, center_z - SUB_SIZE)
			var h_s: float = sample_height(center_x, center_z + SUB_SIZE)
			var side_heights: Dictionary = {
				Vector2i(-1, 0): h_w, Vector2i(1, 0): h_e,
				Vector2i(0, -1): h_n, Vector2i(0, 1): h_s,
			}
			var biome: int = clampi(biome_at_world(center_x, center_z), 0, BIOME_TEXTURES.size() - 1)
			if not buckets.has(biome):
				buckets[biome] = _new_bucket()
			var brightness: float = 0.88 + float(_hash3(cx, cz, biome, macro.seed) % 100) / 100.0 * 0.16
			var tint := Color(brightness, brightness, brightness)
			_append_quad(buckets[biome],
				[Vector3(x0, top, z0), Vector3(x0, top, z1),
				 Vector3(x1, top, z1), Vector3(x1, top, z0)],
				Vector3.UP, tint,
				[Vector2(x0, z0) / UV_TEX_SCALE, Vector2(x0, z1) / UV_TEX_SCALE,
				 Vector2(x1, z1) / UV_TEX_SCALE, Vector2(x1, z0) / UV_TEX_SCALE],
				[_voxel_ao(h_w, h_n, top), _voxel_ao(h_w, h_s, top),
				 _voxel_ao(h_e, h_s, top), _voxel_ao(h_e, h_n, top)])
			_append_collision_quad(collision_vertices,
				[Vector3(x0, top, z0), Vector3(x0, top, z1),
				 Vector3(x1, top, z1), Vector3(x1, top, z0)])
			for entry in neighbours:
				var dir: Vector2i = entry[0]
				var normal: Vector3 = entry[1]
				var ntop: float = float(side_heights[dir])
				if ntop >= top - 0.01:
					continue
				var shade: float = 0.58 + 0.12 * float(absi(cx + cz * 3) % 3) / 2.0
				var cliff_tint := Color(shade, shade, shade)
				var corners: Array[Vector3] = []
				var quad_uvs: Array[Vector2] = []
				if dir.x == 1:
					corners = [Vector3(x1, ntop, z0), Vector3(x1, ntop, z1),
						Vector3(x1, top, z1), Vector3(x1, top, z0)]
					quad_uvs = [Vector2(z0, ntop), Vector2(z1, ntop),
						Vector2(z1, top), Vector2(z0, top)]
				elif dir.x == -1:
					corners = [Vector3(x0, ntop, z1), Vector3(x0, ntop, z0),
						Vector3(x0, top, z0), Vector3(x0, top, z1)]
					quad_uvs = [Vector2(z1, ntop), Vector2(z0, ntop),
						Vector2(z0, top), Vector2(z1, top)]
				elif dir.y == 1:
					corners = [Vector3(x1, ntop, z1), Vector3(x0, ntop, z1),
						Vector3(x0, top, z1), Vector3(x1, top, z1)]
					quad_uvs = [Vector2(x1, ntop), Vector2(x0, ntop),
						Vector2(x0, top), Vector2(x1, top)]
				else:
					corners = [Vector3(x0, ntop, z0), Vector3(x1, ntop, z0),
						Vector3(x1, top, z0), Vector3(x0, top, z0)]
					quad_uvs = [Vector2(x0, ntop), Vector2(x1, ntop),
						Vector2(x1, top), Vector2(x0, top)]
				for ui in range(quad_uvs.size()):
					quad_uvs[ui] = quad_uvs[ui] / CLIFF_UV_SCALE
				_append_quad(cliffs, corners, normal, cliff_tint, quad_uvs,
					[0.56, 0.56, 0.94, 0.94])
				_append_collision_quad(collision_vertices, corners)
	var surfaces: int = 0
	for biome: int in buckets.keys():
		var data: Dictionary = buckets[biome]
		var indices: PackedInt32Array = data["indices"]
		if indices.is_empty():
			continue
		parent.add_child(_make_surface_node("%s_%s" % [name_prefix,
			BIOME_NAMES[biome] if biome < BIOME_NAMES.size() else str(biome)],
			data, _biome_material(biome)))
		surfaces += 1
	var cliff_indices: PackedInt32Array = cliffs["indices"]
	if not cliff_indices.is_empty():
		parent.add_child(_make_surface_node("%s_Cliffs" % name_prefix, cliffs,
			_cliff_material_cached()))
		surfaces += 1
	if not collision_vertices.is_empty():
		var body := StaticBody3D.new()
		body.name = "%s_Collision" % name_prefix
		body.collision_layer = 1
		body.collision_mask = 0
		var shape_node := CollisionShape3D.new()
		var concave := ConcavePolygonShape3D.new()
		concave.set_faces(PackedVector3Array(collision_vertices))
		concave.backface_collision = true
		shape_node.shape = concave
		body.add_child(shape_node)
		parent.add_child(body)
	return surfaces


func _build_terrain_meshes() -> void:
	build_region_meshes(self, Vector2i.ZERO, Vector2i(grid_w, grid_h), "Terrain")


func get_water_material() -> ShaderMaterial:
	return _make_water_material()


func _make_water_material() -> ShaderMaterial:
	if _water_material != null:
		return _water_material
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/water.gdshader") as Shader
	var tex: Texture2D = MaterialLibrary.load_texture("WATER/ocean_water_01.png")
	if tex != null:
		mat.set_shader_parameter("water_tex", tex)
	mat.set_shader_parameter("tint", Color(0.12, 0.48, 0.60, 0.82))
	mat.set_shader_parameter("flow", Vector2(0.010, 0.006))
	mat.set_shader_parameter("mix_amount", 0.45)
	_water_material = mat
	return mat


func _build_water() -> void:
	var water_mat: ShaderMaterial = _make_water_material()
	var size: Vector2 = world_size()
	var plane := PlaneMesh.new()
	plane.size = size
	var sea_node := MeshInstance3D.new()
	sea_node.name = "Ocean"
	sea_node.mesh = plane
	sea_node.material_override = water_mat
	sea_node.position = Vector3(size.x * 0.5, 0.0, size.y * 0.5)
	sea_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea_node)
	water_node = sea_node

	var river_vertices := PackedVector3Array()
	var river_normals := PackedVector3Array()
	var river_uvs := PackedVector2Array()
	var river_indices := PackedInt32Array()
	for cz in range(grid_h):
		for cx in range(grid_w):
			var idx: int = cz * grid_w + cx
			var elevation: int = macro.elevation[idx]
			if macro.river[idx] == 0 or elevation <= macro.sea_level:
				continue
			var x0: float = float(cx) * CELL_WORLD
			var z0: float = float(cz) * CELL_WORLD
			var y: float = sample_height(x0 + CELL_WORLD * 0.5, z0 + CELL_WORLD * 0.5) + 0.06
			var x1: float = x0 + CELL_WORLD
			var z1: float = z0 + CELL_WORLD
			var base: int = river_vertices.size()
			for p in [Vector3(x0, y, z0), Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0)]:
				river_vertices.append(p)
				river_normals.append(Vector3.UP)
				river_uvs.append(Vector2(p.x, p.z) / UV_TEX_SCALE)
			river_indices.append(base)
			river_indices.append(base + 1)
			river_indices.append(base + 2)
			river_indices.append(base)
			river_indices.append(base + 2)
			river_indices.append(base + 3)
	if not river_indices.is_empty():
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = river_vertices
		arrays[Mesh.ARRAY_NORMAL] = river_normals
		arrays[Mesh.ARRAY_TEX_UV] = river_uvs
		arrays[Mesh.ARRAY_INDEX] = river_indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var river_node := MeshInstance3D.new()
		river_node.name = "Rivers"
		river_node.mesh = mesh
		river_node.material_override = water_mat
		river_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(river_node)


func build_prop_collision(parent: Node3D, trunk_transforms: Array[Transform3D],
		rock_transforms: Array[Transform3D], bush_transforms: Array[Transform3D]) -> StaticBody3D:
	# Твёрдый декор: ствол + крона дерева, камни, кустарники. Трава и цветы
	# остаются мягкими (сквозь них можно идти).
	if parent == null:
		return null
	var body := StaticBody3D.new()
	body.name = "PropCollision"
	body.collision_layer = 2
	body.collision_mask = 0
	parent.add_child(body)
	var trunk_shape := CylinderShape3D.new()
	trunk_shape.radius = 0.30
	trunk_shape.height = 2.2
	var canopy_shape := BoxShape3D.new()
	canopy_shape.size = Vector3(3.2, 2.4, 3.2)
	var rock_shape := BoxShape3D.new()
	rock_shape.size = Vector3(1.3, 1.0, 1.3)
	var bush_shape := SphereShape3D.new()
	bush_shape.radius = 0.75
	for tr in trunk_transforms:
		_add_collision_shape(body, trunk_shape, tr.origin, tr.basis.get_euler().y)
		_add_collision_shape(body, canopy_shape, tr.origin + Vector3(0.0, 2.7, 0.0), 0.0)
	for tr in rock_transforms:
		_add_collision_shape(body, rock_shape, tr.origin, tr.basis.get_euler().y)
	for tr in bush_transforms:
		_add_collision_shape(body, bush_shape, tr.origin, 0.0)
	return body


func _add_collision_shape(body: StaticBody3D, shape: Shape3D, pos: Vector3, rot_y: float) -> void:
	var shape_node := CollisionShape3D.new()
	shape_node.shape = shape
	shape_node.position = pos
	shape_node.rotation.y = rot_y
	body.add_child(shape_node)


func _make_multimesh(node_name: String, mesh: Mesh, material: Material,
		transforms: Array[Transform3D], custom_aabb: AABB) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		multimesh.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multimesh
	node.material_override = material
	node.custom_aabb = custom_aabb
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(node)
	return node


func _build_props() -> void:
	var bounds := AABB(Vector3(-20.0, -60.0, -20.0), Vector3(world_size().x + 40.0, 180.0, world_size().y + 40.0))
	var trunk_transforms: Array[Transform3D] = []
	var oak_transforms: Array[Transform3D] = []
	var oak_top_transforms: Array[Transform3D] = []
	var pine_transforms: Array[Transform3D] = []
	var pine_top_transforms: Array[Transform3D] = []
	var rock_transforms: Array[Transform3D] = []
	var grass_transforms: Array[Transform3D] = []
	var flower_transforms: Array[Transform3D] = []
	var bush_transforms: Array[Transform3D] = []
	for cz in range(grid_h):
		for cx in range(grid_w):
			var idx: int = cz * grid_w + cx
			var biome: int = macro.biome_id[idx]
			if macro.elevation[idx] < macro.sea_level:
				continue
			var cell := Vector2i(cx, cz)
			var base_h: int = _hash3(cx, cz, 11, macro.seed)
			if biome == MacroWorld.FOREST or biome == MacroWorld.PLAINS:
				var tree_chance: int = 84 if biome == MacroWorld.FOREST else 24
				if int(base_h % 100) < tree_chance:
					var count: int = (2 + int((base_h / 100) % 3)) if biome == MacroWorld.FOREST else (1 + int((base_h / 100) % 2))
					for ti in range(count):
						var h1: int = _hash3(cx * 7 + ti, cz * 13 + ti, 23, macro.seed)
						var wx: float = (float(cx) + 0.15 + float(h1 % 70) / 100.0) * CELL_WORLD
						var wz: float = (float(cz) + 0.15 + float((h1 / 100) % 70) / 100.0) * CELL_WORLD
						var gy: float = sample_height(wx, wz)
						var scale_f: float = 0.75 + float((h1 / 10000) % 50) / 100.0
						var is_pine: bool = (h1 / 29) % 100 < 38
						var trunk_h: float = 2.2 * scale_f
						var trunk_basis := Basis(Vector3.UP, float(h1 % 314) / 100.0).scaled(Vector3(scale_f, scale_f, scale_f))
						trunk_transforms.append(Transform3D(trunk_basis, Vector3(wx, gy + trunk_h * 0.5, wz)))
						var crown_base: float = gy + trunk_h
						if is_pine:
							# Многоярусная хвоя: три сужающихся слоя + макушка.
							for layer in range(3):
								var lf: float = 1.0 - float(layer) * 0.26
								var lb := Basis(Vector3.UP, float((h1 + layer * 37) % 360) / 57.3).scaled(
									Vector3(scale_f * lf, scale_f * lf, scale_f * lf))
								var tr := Transform3D(lb,
									Vector3(wx, crown_base + (0.55 + float(layer) * 0.80) * scale_f, wz))
								if layer < 2:
									pine_transforms.append(tr)
								else:
									pine_top_transforms.append(tr)
							var tip := Basis(Vector3.UP, float(h1 % 360) / 57.3).scaled(
								Vector3(scale_f * 0.30, scale_f * 0.30, scale_f * 0.30))
							pine_top_transforms.append(Transform3D(tip,
								Vector3(wx, crown_base + 2.95 * scale_f, wz)))
						else:
							# Широкий дуб: 4 куба внизу, 3 в середине и 1 сверху.
							for k in range(4):
								var ang: float = float(k) * PI * 0.5 + float(h1 % 314) / 100.0
								var off := Vector3(cos(ang) * 0.95, 0.0, sin(ang) * 0.95) * scale_f
								var lb := Basis(Vector3.UP, ang).scaled(
									Vector3(scale_f * 0.78, scale_f * 0.62, scale_f * 0.78))
								oak_transforms.append(Transform3D(lb,
									Vector3(wx, crown_base, wz) + off + Vector3(0.0, 0.65 * scale_f, 0.0)))
							for k in range(3):
								var ang2: float = float(k) * TAU / 3.0 + 0.6
								var off2 := Vector3(cos(ang2) * 0.55, 0.0, sin(ang2) * 0.55) * scale_f
								var lb2 := Basis(Vector3.UP, ang2).scaled(
									Vector3(scale_f * 0.62, scale_f * 0.55, scale_f * 0.62))
								oak_transforms.append(Transform3D(lb2,
									Vector3(wx, crown_base, wz) + off2 + Vector3(0.0, 1.45 * scale_f, 0.0)))
							var top_basis := Basis(Vector3.UP, float(h1 % 360) / 57.3).scaled(
								Vector3(scale_f * 0.46, scale_f * 0.46, scale_f * 0.46))
							oak_top_transforms.append(Transform3D(top_basis,
								Vector3(wx, crown_base + 2.15 * scale_f, wz)))
						tree_count += 1
				# Трава и цветы на лугах/в лесу.
				if int((base_h / 7) % 100) < (82 if biome == MacroWorld.PLAINS else 58):
					var gcount: int = 1 + int((base_h / 31) % 2)
					for gi in range(gcount):
						var gh: int = _hash3(cx * 17 + gi, cz * 19 + gi, 37, macro.seed)
						var gx: float = (float(cx) + 0.08 + float(gh % 84) / 100.0) * CELL_WORLD
						var gz: float = (float(cz) + 0.08 + float((gh / 100) % 84) / 100.0) * CELL_WORLD
						var gy: float = sample_height(gx, gz)
						var gs: float = 0.7 + float((gh / 10000) % 50) / 100.0
						var gb := Basis(Vector3.UP, float(gh % 628) / 100.0).scaled(Vector3(gs, gs, gs))
						var tr := Transform3D(gb, Vector3(gx, gy + 0.55 * gs, gz))
						if (gh / 13) % 100 < 28:
							flower_transforms.append(tr)
						else:
							grass_transforms.append(tr)
						grass_count += 1
				# Кустарники заполняют подлесок.
				if int((base_h / 13) % 100) < 30:
					var bh: int = _hash3(cx * 23, cz * 29, 61, macro.seed)
					var bx: float = (float(cx) + 0.10 + float(bh % 80) / 100.0) * CELL_WORLD
					var bz: float = (float(cz) + 0.10 + float((bh / 100) % 80) / 100.0) * CELL_WORLD
					var by: float = sample_height(bx, bz)
					var bs: float = 0.5 + float((bh / 10000) % 60) / 100.0
					bush_transforms.append(Transform3D(
						Basis(Vector3.UP, float(bh % 628) / 100.0).scaled(Vector3(bs, bs * 0.8, bs)),
						Vector3(bx, by + 0.45 * bs, bz)))
			elif biome == MacroWorld.MOUNTAINS or biome == MacroWorld.TUNDRA:
				if int((base_h / 3) % 100) < (30 if biome == MacroWorld.MOUNTAINS else 14):
					var rh: int = _hash3(cx + 5, cz + 3, 51, macro.seed)
					var rx: float = (float(cx) + 0.2 + float(rh % 60) / 100.0) * CELL_WORLD
					var rz: float = (float(cz) + 0.2 + float((rh / 100) % 60) / 100.0) * CELL_WORLD
					var ry: float = sample_height(rx, rz)
					var rs: float = 0.5 + float((rh / 10000) % 110) / 100.0
					var rb := Basis(Vector3.UP, float(rh % 360) / 57.3).scaled(
						Vector3(rs, rs * (0.6 + float((rh / 7) % 50) / 100.0), rs))
					rock_transforms.append(Transform3D(rb, Vector3(rx, ry + 0.35 * rs, rz)))
					var rb2 := Basis(Vector3.UP, float((rh + 70) % 360) / 57.3).scaled(
						Vector3(rs * 0.65, rs * 0.45, rs * 0.65))
					rock_transforms.append(Transform3D(rb2,
						Vector3(rx + 0.55 * rs, ry + 0.20 * rs, rz + 0.35 * rs)))
					var rb3 := Basis(Vector3.UP, float((rh + 140) % 360) / 57.3).scaled(
						Vector3(rs * 0.50, rs * 0.35, rs * 0.50))
					rock_transforms.append(Transform3D(rb3,
						Vector3(rx - 0.45 * rs, ry + 0.15 * rs, rz - 0.30 * rs)))
					rock_count += 1

	if not trunk_transforms.is_empty():
		var trunk_mesh := BoxMesh.new()
		trunk_mesh.size = Vector3(0.50, 2.2, 0.50)
		var bark_mat: StandardMaterial3D = MaterialLibrary.make_material(
			"WOOD/oak_bark_01.png", Color(0.38, 0.26, 0.16), 0.95)
		_make_multimesh("TreeTrunks", trunk_mesh, bark_mat, trunk_transforms, bounds)
		var leaf_mat: ShaderMaterial = MaterialLibrary.make_shader_material(
			FOLIAGE_SHADER, "VEGETATION/oak_leaves_01.png", Color(0.24, 0.48, 0.22),
			{"wind_strength": 0.10, "wind_speed": 1.2, "alpha_scissor": 0.45, "use_alpha": 1.0})
		if not oak_transforms.is_empty():
			var oak_mesh := BoxMesh.new()
			oak_mesh.size = Vector3(3.4, 2.6, 3.4)
			_make_multimesh("OakCanopies", oak_mesh, leaf_mat, oak_transforms, bounds)
			if not oak_top_transforms.is_empty():
				_make_multimesh("OakCanopyTops", oak_mesh, leaf_mat, oak_top_transforms, bounds)
		if not pine_transforms.is_empty():
			var pine_mesh := BoxMesh.new()
			pine_mesh.size = Vector3(2.9, 3.4, 2.9)
			var pine_mat: ShaderMaterial = MaterialLibrary.make_shader_material(
				FOLIAGE_SHADER, "VEGETATION/pine_leaves_01.png", Color(0.18, 0.40, 0.22),
				{"wind_strength": 0.07, "wind_speed": 1.0, "alpha_scissor": 0.45, "use_alpha": 1.0})
			_make_multimesh("PineCanopies", pine_mesh, pine_mat, pine_transforms, bounds)
			if not pine_top_transforms.is_empty():
				_make_multimesh("PineCanopyTops", pine_mesh, pine_mat, pine_top_transforms, bounds)
	if not rock_transforms.is_empty():
		var rock_mesh := BoxMesh.new()
		rock_mesh.size = Vector3(1.4, 1.0, 1.4)
		var rock_mat: StandardMaterial3D = MaterialLibrary.make_material(
			"STONE/stone_01.png", Color(0.48, 0.48, 0.48), 0.95)
		_make_multimesh("Rocks", rock_mesh, rock_mat, rock_transforms, bounds)
	if not grass_transforms.is_empty():
		var grass_mesh := QuadMesh.new()
		grass_mesh.size = Vector2(1.10, 0.95)
		var grass_mat: ShaderMaterial = MaterialLibrary.make_shader_material(
			FOLIAGE_SHADER, "VEGETATION/grass_01.png", Color(0.35, 0.55, 0.25),
			{"wind_strength": 0.20, "wind_speed": 1.8, "alpha_scissor": 0.45, "use_alpha": 1.0})
		_make_multimesh("Grass", grass_mesh, grass_mat, grass_transforms, bounds)
	if not flower_transforms.is_empty():
		var flower_mesh := QuadMesh.new()
		flower_mesh.size = Vector2(0.75, 0.75)
		var flower_mat: ShaderMaterial = MaterialLibrary.make_shader_material(
			FOLIAGE_SHADER, "VEGETATION/flowers_yellow_01.png", Color(0.90, 0.80, 0.35),
			{"wind_strength": 0.14, "wind_speed": 1.6, "alpha_scissor": 0.45, "use_alpha": 1.0})
		_make_multimesh("Flowers", flower_mesh, flower_mat, flower_transforms, bounds)
	if not bush_transforms.is_empty():
		var bush_mesh := BoxMesh.new()
		bush_mesh.size = Vector3(1.5, 1.1, 1.5)
		var bush_mat: ShaderMaterial = MaterialLibrary.make_shader_material(
			FOLIAGE_SHADER, "VEGETATION/oak_leaves_01.png", Color(0.22, 0.46, 0.20),
			{"wind_strength": 0.14, "wind_speed": 1.4, "alpha_scissor": 0.45, "use_alpha": 1.0})
		_make_multimesh("Bushes", bush_mesh, bush_mat, bush_transforms, bounds)
	build_prop_collision(self, trunk_transforms, rock_transforms, bush_transforms)
