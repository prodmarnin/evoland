class_name InfiniteTerrain
extends Node3D
# Бесконечные внешние земли вокруг симулируемого ядра: чанки 8×8 макро-клеток
# вокруг фокуса (героя или камеры) из ProceduralWilds, с биомными мешами,
# декором, водой и выгрузкой дальних чанков. Ядро StrategyTerrain не дублируется.

signal chunk_generated(key: Vector2i, origin: Vector3)
signal chunk_unloaded(key: Vector2i)

const CHUNK_CELLS: int = 8
const CELL_WORLD: float = StrategyTerrain.CELL_WORLD
const VIEW_RADIUS: int = 2
const MAX_BUILDS_PER_UPDATE: int = 2
const OCEAN_SIZE: float = 4096.0
const TERRAIN_SHADER: String = "res://assets/shaders/terrain.gdshader"
const FOLIAGE_SHADER: String = "res://assets/shaders/foliage.gdshader"
const UV_TEX_SCALE: float = 10.0

var terrain: StrategyTerrain = null
var world_seed: int = 1
var chunks: Dictionary = {}
var generated_count: int = 0

var _pending: Array[Vector2i] = []
var _focus_chunk: Vector2i = Vector2i(2147483647, 2147483647)
var _ocean: MeshInstance3D = null
var _biome_materials: Dictionary = {}
var _trunk_mesh: CylinderMesh = null
var _canopy_mesh: SphereMesh = null
var _rock_mesh: SphereMesh = null
var _grass_mesh: QuadMesh = null
var _trunk_mat: StandardMaterial3D = null
var _canopy_mat: ShaderMaterial = null
var _rock_mat: StandardMaterial3D = null
var _grass_mat: ShaderMaterial = null


func setup(p_terrain: StrategyTerrain, p_seed: int) -> void:
	terrain = p_terrain
	world_seed = p_seed
	_init_shared()
	_build_ocean()


func chunk_world_size() -> float:
	return float(CHUNK_CELLS) * CELL_WORLD


func chunk_origin(key: Vector2i) -> Vector3:
	return Vector3(float(key.x * CHUNK_CELLS) * CELL_WORLD, 0.0,
		float(key.y * CHUNK_CELLS) * CELL_WORLD)


func is_core_chunk(key: Vector2i) -> bool:
	if terrain == null:
		return true
	var size: Vector2 = terrain.world_size()
	var limit_x: int = ceili(size.x / chunk_world_size())
	var limit_z: int = ceili(size.y / chunk_world_size())
	return key.x >= 0 and key.y >= 0 and key.x < limit_x and key.y < limit_z


func update_focus(wx: float, wz: float, max_builds: int = MAX_BUILDS_PER_UPDATE) -> void:
	if terrain == null:
		return
	var key := Vector2i(floori(wx / chunk_world_size()), floori(wz / chunk_world_size()))
	if key != _focus_chunk:
		_focus_chunk = key
		for dz in range(-VIEW_RADIUS, VIEW_RADIUS + 1):
			for dx in range(-VIEW_RADIUS, VIEW_RADIUS + 1):
				var candidate: Vector2i = key + Vector2i(dx, dz)
				if is_core_chunk(candidate) or chunks.has(candidate) or _pending.has(candidate):
					continue
				_pending.append(candidate)
		var unload: Array[Vector2i] = []
		for chunk_key: Vector2i in chunks.keys():
			var delta: Vector2i = chunk_key - key
			if absi(delta.x) > VIEW_RADIUS + 1 or absi(delta.y) > VIEW_RADIUS + 1:
				unload.append(chunk_key)
		for chunk_key in unload:
			var node: Node3D = chunks[chunk_key]
			chunk_unloaded.emit(chunk_key)
			node.queue_free()
			chunks.erase(chunk_key)
	if _ocean != null:
		_ocean.position = Vector3(wx, -0.02, wz)
	build_pending(max_builds)


func build_pending(max_builds: int) -> void:
	var built: int = 0
	while not _pending.is_empty() and built < max_builds:
		var key: Vector2i = _pending.pop_front()
		if chunks.has(key):
			continue
		var delta: Vector2i = key - _focus_chunk
		if absi(delta.x) > VIEW_RADIUS or absi(delta.y) > VIEW_RADIUS:
			continue
		_build_chunk(key)
		built += 1


func _init_shared() -> void:
	_trunk_mesh = CylinderMesh.new()
	_trunk_mesh.top_radius = 0.16
	_trunk_mesh.bottom_radius = 0.26
	_trunk_mesh.height = 2.0
	_trunk_mesh.radial_segments = 6
	_trunk_mesh.rings = 1
	_trunk_mat = MaterialLibrary.make_material(
		"WOOD/oak_bark_01.png", Color(0.38, 0.26, 0.16), 0.95)
	_canopy_mesh = SphereMesh.new()
	_canopy_mesh.radius = 1.55
	_canopy_mesh.height = 2.4
	_canopy_mesh.radial_segments = 7
	_canopy_mesh.rings = 3
	_canopy_mat = MaterialLibrary.make_shader_material(
		FOLIAGE_SHADER, "VEGETATION/oak_leaves_01.png", Color(0.24, 0.48, 0.22),
		{"wind_strength": 0.10, "wind_speed": 1.2, "alpha_scissor": 0.45, "use_alpha": 1.0})
	_rock_mesh = SphereMesh.new()
	_rock_mesh.radius = 0.9
	_rock_mesh.height = 1.1
	_rock_mesh.radial_segments = 5
	_rock_mesh.rings = 2
	_rock_mat = MaterialLibrary.make_material("STONE/stone_01.png", Color(0.48, 0.48, 0.48), 0.95)
	_grass_mesh = QuadMesh.new()
	_grass_mesh.size = Vector2(1.1, 0.9)
	_grass_mat = MaterialLibrary.make_shader_material(
		FOLIAGE_SHADER, "VEGETATION/grass_01.png", Color(0.35, 0.55, 0.25),
		{"wind_strength": 0.20, "wind_speed": 1.8, "alpha_scissor": 0.45, "use_alpha": 1.0})


func _build_ocean() -> void:
	if terrain == null:
		return
	var plane := PlaneMesh.new()
	plane.size = Vector2(OCEAN_SIZE, OCEAN_SIZE)
	plane.subdivide_width = 64
	plane.subdivide_depth = 64
	_ocean = MeshInstance3D.new()
	_ocean.name = "InfiniteOcean"
	_ocean.mesh = plane
	_ocean.material_override = terrain.get_water_material()
	_ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ocean.position = Vector3(0.0, -0.02, 0.0)
	add_child(_ocean)


func _biome_material(biome: int) -> ShaderMaterial:
	if _biome_materials.has(biome):
		return _biome_materials[biome]
	var idx: int = clampi(biome, 0, StrategyTerrain.BIOME_TEXTURES.size() - 1)
	var mat: ShaderMaterial = MaterialLibrary.make_shader_material(
		TERRAIN_SHADER, StrategyTerrain.BIOME_TEXTURES[idx],
		StrategyTerrain.BIOME_FALLBACK_COLORS[idx],
		{"rock_color": MaterialLibrary.PALETTE[&"stone"], "slope_rock": 0.50,
		 "cloud_shadow_strength": 0.16, "macro_variation": 0.22})
	_biome_materials[biome] = mat
	return mat


func _grid_normal(hgrid: PackedFloat32Array, stride: int, gx: int, gz: int) -> Vector3:
	var x0: int = maxi(gx - 1, 0)
	var x1: int = mini(gx + 1, stride - 1)
	var z0: int = maxi(gz - 1, 0)
	var z1: int = mini(gz + 1, stride - 1)
	var dx: float = (hgrid[gz * stride + x1] - hgrid[gz * stride + x0]) / float(maxi(x1 - x0, 1) * int(CELL_WORLD))
	var dz: float = (hgrid[z1 * stride + gx] - hgrid[z0 * stride + gx]) / float(maxi(z1 - z0, 1) * int(CELL_WORLD))
	return Vector3(-dx, 1.0, -dz).normalized()


func _build_chunk(key: Vector2i) -> void:
	var origin: Vector3 = chunk_origin(key)
	var root := Node3D.new()
	root.name = "Wilds_%d_%d" % [key.x, key.y]
	add_child(root)
	var stride: int = CHUNK_CELLS + 1
	var hgrid := PackedFloat32Array()
	hgrid.resize(stride * stride)
	for gz in range(stride):
		for gx in range(stride):
			hgrid[gz * stride + gx] = terrain.sample_height(
				origin.x + float(gx) * CELL_WORLD, origin.z + float(gz) * CELL_WORLD)
	var buckets: Dictionary = {}
	var trunk_transforms: Array[Transform3D] = []
	var canopy_transforms: Array[Transform3D] = []
	var rock_transforms: Array[Transform3D] = []
	var grass_transforms: Array[Transform3D] = []
	for dz in range(CHUNK_CELLS):
		for dx in range(CHUNK_CELLS):
			var x0: float = origin.x + float(dx) * CELL_WORLD
			var z0: float = origin.z + float(dz) * CELL_WORLD
			var center := Vector2(x0 + CELL_WORLD * 0.5, z0 + CELL_WORLD * 0.5)
			var biome: int = ProceduralWilds.biome_at(world_seed, center.x, center.y)
			var bucket: Dictionary = buckets.get(biome, {})
			if bucket.is_empty():
				bucket = {
					"vertices": PackedVector3Array(), "normals": PackedVector3Array(),
					"colors": PackedColorArray(), "uvs": PackedVector2Array(),
					"indices": PackedInt32Array(),
				}
				buckets[biome] = bucket
			var vertices: PackedVector3Array = bucket["vertices"]
			var normals: PackedVector3Array = bucket["normals"]
			var colors: PackedColorArray = bucket["colors"]
			var uvs: PackedVector2Array = bucket["uvs"]
			var indices: PackedInt32Array = bucket["indices"]
			var base: int = vertices.size()
			var brightness: float = 0.90 + ProceduralWilds.hash01(
				world_seed, int(x0), int(z0), 5) * 0.12
			var tint := Color(brightness, brightness, brightness)
			var corners: Array[Vector2i] = [
				Vector2i(dx, dz), Vector2i(dx, dz + 1),
				Vector2i(dx + 1, dz + 1), Vector2i(dx + 1, dz),
			]
			for corner in corners:
				var gx: int = corner.x
				var gz: int = corner.y
				var wx: float = origin.x + float(gx) * CELL_WORLD
				var wz: float = origin.z + float(gz) * CELL_WORLD
				vertices.append(Vector3(wx, hgrid[gz * stride + gx], wz))
				normals.append(_grid_normal(hgrid, stride, gx, gz))
				colors.append(tint)
				uvs.append(Vector2(wx, wz) / UV_TEX_SCALE)
			indices.append(base)
			indices.append(base + 1)
			indices.append(base + 2)
			indices.append(base)
			indices.append(base + 2)
			indices.append(base + 3)
			bucket["vertices"] = vertices
			bucket["normals"] = normals
			bucket["colors"] = colors
			bucket["uvs"] = uvs
			bucket["indices"] = indices
			# Декор: деревья, трава, камни.
			var cell_hash: int = ProceduralWilds.hash_int(world_seed, int(x0), int(z0), 11)
			var roll: int = cell_hash % 100
			if biome != MacroWorld.OCEAN and biome != MacroWorld.BEACH:
				var tree_chance: int = 60 if biome == MacroWorld.FOREST else (9 if biome == MacroWorld.PLAINS else 3)
				if roll < tree_chance:
					var h2: int = ProceduralWilds.hash_int(world_seed, int(x0), int(z0), 23)
					var px: float = x0 + 1.0 + float(h2 % 60) / 10.0
					var pz: float = z0 + 1.0 + float((h2 / 60) % 60) / 10.0
					var gy: float = terrain.sample_height(px, pz)
					var sf: float = 0.7 + float((h2 / 7) % 60) / 100.0
					var basis := Basis(Vector3.UP, float(h2 % 360) / 57.3).scaled(Vector3(sf, sf, sf))
					trunk_transforms.append(Transform3D(basis, Vector3(px, gy + 1.0 * sf, pz)))
					canopy_transforms.append(Transform3D(basis, Vector3(px, gy + 2.35 * sf, pz)))
				var grass_chance: int = 58 if biome == MacroWorld.PLAINS else (38 if biome == MacroWorld.FOREST else 6)
				if (roll / 3) % 100 < grass_chance:
					var g2: int = ProceduralWilds.hash_int(world_seed, int(x0), int(z0), 37)
					var gx2: float = x0 + 0.5 + float(g2 % 70) / 10.0
					var gz2: float = z0 + 0.5 + float((g2 / 70) % 70) / 10.0
					var gy2: float = terrain.sample_height(gx2, gz2)
					grass_transforms.append(Transform3D(
						Basis(Vector3.UP, float(g2 % 628) / 100.0), Vector3(gx2, gy2 + 0.4, gz2)))
			if biome == MacroWorld.MOUNTAINS or biome == MacroWorld.TUNDRA:
				if roll % 100 < 12:
					var r2: int = ProceduralWilds.hash_int(world_seed, int(x0), int(z0), 51)
					var rx: float = x0 + 1.0 + float(r2 % 60) / 10.0
					var rz: float = z0 + 1.0 + float((r2 / 60) % 60) / 10.0
					var ry: float = terrain.sample_height(rx, rz)
					var rs: float = 0.5 + float((r2 / 7) % 90) / 100.0
					rock_transforms.append(Transform3D(
						Basis(Vector3.UP, float(r2 % 360) / 57.3).scaled(Vector3(rs, rs * 0.8, rs)),
						Vector3(rx, ry + 0.3 * rs, rz)))
	for biome: int in buckets.keys():
		var bucket: Dictionary = buckets[biome]
		var indices: PackedInt32Array = bucket["indices"]
		if indices.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = bucket["vertices"]
		arrays[Mesh.ARRAY_NORMAL] = bucket["normals"]
		arrays[Mesh.ARRAY_COLOR] = bucket["colors"]
		arrays[Mesh.ARRAY_TEX_UV] = bucket["uvs"]
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := MeshInstance3D.new()
		node.name = "Surface_%d" % biome
		node.mesh = mesh
		node.material_override = _biome_material(biome)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(node)
	_add_multimesh(root, "Trunks", _trunk_mesh, _trunk_mat, trunk_transforms)
	_add_multimesh(root, "Canopies", _canopy_mesh, _canopy_mat, canopy_transforms)
	_add_multimesh(root, "Rocks", _rock_mesh, _rock_mat, rock_transforms)
	_add_multimesh(root, "Grass", _grass_mesh, _grass_mat, grass_transforms)
	chunks[key] = root
	generated_count += 1
	chunk_generated.emit(key, origin)


func _add_multimesh(parent: Node3D, node_name: String, mesh: Mesh, material: Material,
		transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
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
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(node)
