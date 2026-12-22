class_name InfiniteTerrain
extends Node3D
# Бесконечные внешние земли вокруг симулируемого ядра: чанки 8×8 макро-клеток
# вокруг фокуса (героя или камеры) из ProceduralWilds. Воксельные террасы и
# обрывы строит StrategyTerrain, здесь — потоковая загрузка, разнообразный
# декор из NatureLibrary, вода и выгрузка дальних чанков.

signal chunk_generated(key: Vector2i, origin: Vector3)
signal chunk_unloaded(key: Vector2i)

const CHUNK_CELLS: int = 8
const CELL_WORLD: float = StrategyTerrain.CELL_WORLD
const VIEW_RADIUS: int = 2
const MAX_BUILDS_PER_UPDATE: int = 2
const OCEAN_SIZE: float = 4096.0
const FOLIAGE_SHADER: String = "res://assets/shaders/foliage.gdshader"

var terrain: StrategyTerrain = null
var world_seed: int = 1
var chunks: Dictionary = {}
var generated_count: int = 0

var _pending: Array[Vector2i] = []
var _focus_chunk: Vector2i = Vector2i(2147483647, 2147483647)
var _ocean: MeshInstance3D = null
var _grass_mesh: QuadMesh = null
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


func _push(groups: Dictionary, key: String, tr: Transform3D) -> void:
	if not groups.has(key):
		groups[key] = []
	(groups[key] as Array).append(tr)


func _build_chunk(key: Vector2i) -> void:
	var origin: Vector3 = chunk_origin(key)
	var root := Node3D.new()
	root.name = "Wilds_%d_%d" % [key.x, key.y]
	add_child(root)
	terrain.build_region_meshes(root,
		Vector2i(key.x * CHUNK_CELLS, key.y * CHUNK_CELLS),
		Vector2i(CHUNK_CELLS, CHUNK_CELLS), "Wilds_%d_%d" % [key.x, key.y])
	var trunk_transforms: Array[Transform3D] = []
	var rock_transforms: Array[Transform3D] = []
	var grass_transforms: Array[Transform3D] = []
	var tree_groups: Dictionary = {}
	var rock_groups: Dictionary = {}
	var prop_groups: Dictionary = {}
	var tree_chances := {
		MacroWorld.FOREST: 70, MacroWorld.PLAINS: 16, MacroWorld.TUNDRA: 8,
		MacroWorld.MOUNTAINS: 6, MacroWorld.DESERT: 8, MacroWorld.BEACH: 5,
	}
	for dz in range(CHUNK_CELLS):
		for dx in range(CHUNK_CELLS):
			var x0: float = origin.x + float(dx) * CELL_WORLD
			var z0: float = origin.z + float(dz) * CELL_WORLD
			var center := Vector2(x0 + CELL_WORLD * 0.5, z0 + CELL_WORLD * 0.5)
			var biome: int = terrain.biome_at_world(center.x, center.y)
			var cell_hash: int = ProceduralWilds.hash_int(world_seed, int(x0), int(z0), 11)
			var roll: int = cell_hash % 100
			if tree_chances.has(biome) and roll < int(tree_chances[biome]):
				var h2: int = ProceduralWilds.hash_int(world_seed, int(x0), int(z0), 23)
				var px: float = x0 + 1.0 + float(h2 % 60) / 10.0
				var pz: float = z0 + 1.0 + float((h2 / 60) % 60) / 10.0
				var gy: float = terrain.sample_height(px, pz)
				var sf: float = 0.7 + float((h2 / 7) % 60) / 100.0
				var species: StringName = NatureLibrary.tree_species_for_biome(biome, (h2 / 17) % 100)
				var variant: int = (h2 / 5) % 2
				var basis := Basis(Vector3.UP, float(h2 % 360) / 57.3).scaled(Vector3(sf, sf, sf))
				_push(tree_groups, "%s_%d" % [str(species), variant], Transform3D(basis, Vector3(px, gy, pz)))
				trunk_transforms.append(Transform3D(basis, Vector3(px, gy + 1.1 * sf, pz)))
			if biome != MacroWorld.OCEAN and biome != MacroWorld.BEACH:
				var grass_chance: int = 58 if biome == MacroWorld.PLAINS else (38 if biome == MacroWorld.FOREST else 6)
				if (roll / 3) % 100 < grass_chance:
					var g2: int = ProceduralWilds.hash_int(world_seed, int(x0), int(z0), 37)
					var gx2: float = x0 + 0.5 + float(g2 % 70) / 10.0
					var gz2: float = z0 + 0.5 + float((g2 / 70) % 70) / 10.0
					var gy2: float = terrain.sample_height(gx2, gz2)
					grass_transforms.append(Transform3D(
						Basis(Vector3.UP, float(g2 % 628) / 100.0), Vector3(gx2, gy2 + 0.4, gz2)))
				if biome == MacroWorld.FOREST or biome == MacroWorld.PLAINS:
					if (roll / 7) % 100 < 18:
						var m2: int = ProceduralWilds.hash_int(world_seed, int(x0), int(z0), 79)
						var mx: float = x0 + 0.6 + float(m2 % 66) / 10.0
						var mz: float = z0 + 0.6 + float((m2 / 60) % 66) / 10.0
						var kinds: Array[StringName] = [&"bush", &"fern", &"mushroom"]
						var mk: StringName = kinds[(m2 / 7) % kinds.size()]
						var ms: float = 0.7 + float((m2 / 10000) % 50) / 100.0
						_push(prop_groups, "%s_%d" % [str(mk), (m2 / 5) % 2],
							Transform3D(Basis(Vector3.UP, float(m2 % 628) / 100.0).scaled(Vector3(ms, ms, ms)),
							Vector3(mx, terrain.sample_height(mx, mz), mz)))
			if biome == MacroWorld.MOUNTAINS or biome == MacroWorld.TUNDRA or biome == MacroWorld.DESERT:
				var rock_chance: int = 16 if biome == MacroWorld.MOUNTAINS else 7
				if roll % 100 < rock_chance:
					var r2: int = ProceduralWilds.hash_int(world_seed, int(x0), int(z0), 51)
					var rx: float = x0 + 1.0 + float(r2 % 60) / 10.0
					var rz: float = z0 + 1.0 + float((r2 / 60) % 60) / 10.0
					var ry: float = terrain.sample_height(rx, rz)
					var rs: float = 0.55 + float((r2 / 7) % 90) / 100.0
					var rollk: int = (r2 / 11) % 100
					var kind: StringName = &"boulder"
					if biome == MacroWorld.MOUNTAINS and rollk < 8:
						kind = &"crystal"
					elif rollk < 28:
						kind = &"cliff"
					elif rollk < 54:
						kind = &"flat"
					var variant: int = (r2 / 13) % 2
					var rb := Basis(Vector3.UP, float(r2 % 360) / 57.3).scaled(Vector3(rs, rs, rs))
					_push(rock_groups, "%s_%d" % [str(kind), variant], Transform3D(rb, Vector3(rx, ry, rz)))
					if kind != &"crystal" and kind != &"flat":
						rock_transforms.append(Transform3D(rb, Vector3(rx, ry + 0.4 * rs, rz)))
	for group_key: String in tree_groups.keys():
		var parts: PackedStringArray = group_key.split("_")
		var species := StringName(parts[0])
		var variant: int = int(parts[1]) if parts.size() > 1 else 0
		var info: Dictionary = NatureLibrary.tree(species, variant)
		_add_multimesh(root, "Trees_%s" % group_key, info["mesh"], null, tree_groups[group_key])
	for group_key: String in rock_groups.keys():
		var parts: PackedStringArray = group_key.split("_")
		var kind := StringName(parts[0])
		var variant: int = int(parts[1]) if parts.size() > 1 else 0
		var info: Dictionary = NatureLibrary.rock(kind, variant)
		_add_multimesh(root, "Rocks_%s" % group_key, info["mesh"], null, rock_groups[group_key])
	for group_key: String in prop_groups.keys():
		var parts: PackedStringArray = group_key.split("_")
		var variant: int = int(parts[parts.size() - 1])
		var kind_name: String = "_".join(parts.slice(0, parts.size() - 1))
		var info: Dictionary = NatureLibrary.prop(StringName(kind_name), variant)
		_add_multimesh(root, "Props_%s" % group_key, info["mesh"], null, prop_groups[group_key])
	_add_multimesh(root, "Grass", _grass_mesh, _grass_mat, grass_transforms)
	terrain.build_prop_collision(root, trunk_transforms, rock_transforms, [] as Array[Transform3D])
	chunks[key] = root
	generated_count += 1
	chunk_generated.emit(key, origin)


func _add_multimesh(parent: Node3D, node_name: String, mesh: Mesh, material: Material,
		transforms: Array) -> void:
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
