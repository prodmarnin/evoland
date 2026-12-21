class_name ChunkStreamer
extends Node3D
# Асинхронный стриминг колонок вокруг цели:
# - WorkerThreadPool выполняет генерацию padded-колонки + меш в рабочих потоках;
# - главный поток устанавливает ArrayMesh/StaticBody3D и обновляет VoxelWorld;
# - правки блоков сразу перестраивают затронутую колонку;
# - LOD: коллизия только в радиусе collision_radius, меши — в view_radius.

const CHUNK_SIZE: int = 16
const DEFAULT_VIEW_RADIUS: int = 2
const DEFAULT_COLLISION_RADIUS: int = 1
const FAR_COORD: int = 2147483647


class BuildJob:
	extends RefCounted
	var generator: ChunkGenerator
	var height: int
	var colors: Dictionary
	var solid_ids: Dictionary
	var texture_faces: Dictionary
	var cx: int
	var cz: int
	var deltas: Dictionary
	var mutex: Mutex
	var results: Dictionary

	func run() -> void:
		var padded: PackedByteArray = generator.generate_padded(cx, cz)
		if not deltas.is_empty():
			padded = generator.apply_deltas_to_padded(padded, cx, cz, deltas)
		var center: PackedByteArray = generator.extract_center(padded)
		var mesh_data: Dictionary = ChunkMesher.build_mesh_data(padded, height, colors, 0, solid_ids, texture_faces)
		mutex.lock()
		results[Vector2i(cx, cz)] = {"blocks": center, "mesh": mesh_data}
		mutex.unlock()


var voxel_world: VoxelWorld = null
var material: Material
var block_textures: BlockTextures = null
var target: Node3D = null
var target_position: Vector3 = Vector3.ZERO
var view_radius: int = DEFAULT_VIEW_RADIUS
var collision_radius: int = DEFAULT_COLLISION_RADIUS
var max_tasks: int = 2

var _colors: Dictionary = {}
var _solid_ids: Dictionary = {}
var _texture_faces: Dictionary = {}
var _loaded: Dictionary = {}
var _pending: Dictionary = {}
var _queue: Array[Vector2i] = []
var _results: Dictionary = {}
var _mutex: Mutex = Mutex.new()
var _target_cell: Vector2i = Vector2i(FAR_COORD, FAR_COORD)
var _shutting_down: bool = false


func _init() -> void:
	material = _default_material()
	set_process(true)


static func _default_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func _textured_material(atlas_texture: Texture2D) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = atlas_texture
	mat.vertex_color_use_as_albedo = false
	mat.roughness = 0.95
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	return mat


func configure(world: VoxelWorld, p_material: Material = null, p_target: Node3D = null,
		p_view_radius: int = DEFAULT_VIEW_RADIUS, p_collision_radius: int = DEFAULT_COLLISION_RADIUS) -> void:
	if voxel_world != null:
		shutdown()
	voxel_world = world
	target = p_target
	view_radius = maxi(0, p_view_radius)
	collision_radius = maxi(0, p_collision_radius)
	_colors = {}
	_solid_ids = {}
	_texture_faces = {}
	block_textures = null
	if world != null:
		for numeric_id in world.registry.all_numeric_ids():
			var id_int: int = int(numeric_id)
			_colors[id_int] = world.registry.get_color(id_int)
			if world.registry.is_solid(id_int):
				_solid_ids[id_int] = true
		var bt := BlockTextures.new()
		if bt.load_default(world.registry):
			block_textures = bt
			_texture_faces = bt.face_uvs
		else:
			push_warning("EVOLAND: текстуры блоков не подключены (%s), используется vertex color" % bt.last_error)
	if p_material != null:
		material = p_material
	elif block_textures != null and block_textures.texture != null:
		material = _textured_material(block_textures.texture)
	else:
		material = _default_material()
	_target_cell = Vector2i(FAR_COORD, FAR_COORD)
	_shutting_down = false


func set_target_position(pos: Vector3) -> void:
	target = null
	target_position = pos


func _current_target_position() -> Vector3:
	if target != null and is_instance_valid(target):
		return target.global_position
	return target_position


func _compute_target_cell() -> Vector2i:
	var pos: Vector3 = _current_target_position()
	var wx: int = int(floor(pos.x))
	var wz: int = int(floor(pos.z))
	return Vector2i(VoxelWorld.floor_div(wx, CHUNK_SIZE), VoxelWorld.floor_div(wz, CHUNK_SIZE))


func get_target_cell() -> Vector2i:
	return _compute_target_cell()


func _process(_delta: float) -> void:
	tick_streamer()


func tick_streamer() -> void:
	if _shutting_down or voxel_world == null:
		return
	var cell: Vector2i = _compute_target_cell()
	if cell != _target_cell:
		_target_cell = cell
		_rebuild_queue()
		_unload_far_columns()
	_collect_results()
	_start_available_tasks()
	_update_collision()


func _is_within(cx: int, cz: int, center: Vector2i, radius: int) -> bool:
	return maxi(absi(cx - center.x), absi(cz - center.y)) <= radius


func _rebuild_queue() -> void:
	_queue.clear()
	if voxel_world == null:
		return
	var wanted: Array[Vector2i] = []
	var grid_w: int = voxel_world.macro.grid_width
	var grid_h: int = voxel_world.macro.grid_height
	for dz in range(-view_radius, view_radius + 1):
		for dx in range(-view_radius, view_radius + 1):
			var coord := _target_cell + Vector2i(dx, dz)
			if coord.x < 0 or coord.y < 0 or coord.x >= grid_w or coord.y >= grid_h:
				continue
			if _loaded.has(coord) or _pending.has(coord):
				continue
			wanted.append(coord)
	var center := _target_cell
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = (a.x - center.x) * (a.x - center.x) + (a.y - center.y) * (a.y - center.y)
		var db: int = (b.x - center.x) * (b.x - center.x) + (b.y - center.y) * (b.y - center.y)
		if da != db:
			return da < db
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y)
	_queue = wanted


func _unload_far_columns() -> void:
	var coords: Array = _loaded.keys().duplicate()
	for raw_coord in coords:
		var coord: Vector2i = raw_coord
		if not _is_within(coord.x, coord.y, _target_cell, view_radius + 1):
			unload_column(coord)


func _collect_results() -> void:
	var local_results: Dictionary = {}
	_mutex.lock()
	local_results = _results.duplicate(true)
	_results.clear()
	_mutex.unlock()
	for raw_coord in local_results.keys():
		var coord: Vector2i = raw_coord
		var info: Dictionary = _pending.get(coord, {})
		if info.is_empty():
			continue
		_pending.erase(coord)
		if info.has("task_id"):
			WorkerThreadPool.wait_for_task_completion(int(info["task_id"]))
		if _is_within(coord.x, coord.y, _target_cell, view_radius + 1):
			_install_result(coord, local_results[coord])


func _start_available_tasks() -> void:
	var limit: int = maxi(1, max_tasks)
	while _pending.size() < limit and not _queue.is_empty():
		var coord: Vector2i = _queue.pop_front()
		if _loaded.has(coord) or _pending.has(coord):
			continue
		var job := BuildJob.new()
		job.generator = voxel_world.generator
		job.height = voxel_world.macro.height
		job.colors = _colors
		job.solid_ids = _solid_ids
		job.texture_faces = _texture_faces
		job.cx = coord.x
		job.cz = coord.y
		job.deltas = voxel_world.get_deltas_for_column(coord.x, coord.y)
		job.mutex = _mutex
		job.results = _results
		var task_id: int = WorkerThreadPool.add_task(
			Callable(job, "run"), false, "evoland_chunk_%d_%d" % [coord.x, coord.y])
		_pending[coord] = {"task_id": task_id, "job": job}


func _install_result(coord: Vector2i, result: Dictionary) -> void:
	if not voxel_world.install_column(coord.x, coord.y, result["blocks"]):
		return
	_create_column_node(coord, result["mesh"])


func _build_mesh(mesh_data: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var vertices: PackedVector3Array = mesh_data["vertices"]
	var indices: PackedInt32Array = mesh_data["indices"]
	var uvs: PackedVector2Array = mesh_data.get("uvs", PackedVector2Array())
	if vertices.size() == 0 or indices.size() == 0:
		return mesh
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = mesh_data["normals"]
	arrays[Mesh.ARRAY_COLOR] = mesh_data["colors"]
	if uvs.size() == vertices.size():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _create_column_node(coord: Vector2i, mesh_data: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "Column_%d_%d" % [coord.x, coord.y]
	node.position = Vector3(float(coord.x * CHUNK_SIZE), 0.0, float(coord.y * CHUNK_SIZE))
	add_child(node)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = _build_mesh(mesh_data)
	mesh_instance.material_override = material
	node.add_child(mesh_instance)
	_loaded[coord] = {"node": node, "mesh_instance": mesh_instance, "mesh_data": mesh_data, "body": null}


func _free_node(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node.is_inside_tree():
		node.queue_free()
	else:
		node.free()


func unload_column(coord: Vector2i) -> void:
	if not _loaded.has(coord):
		return
	var info: Dictionary = _loaded[coord]
	var node: Node3D = info["node"]
	_free_node(node)
	_loaded.erase(coord)
	if voxel_world != null:
		voxel_world.unload_column(coord.x, coord.y)


func _attach_collision(coord: Vector2i) -> void:
	if not _loaded.has(coord):
		return
	var info: Dictionary = _loaded[coord]
	if info["body"] != null:
		return
	var mesh_data: Dictionary = info["mesh_data"]
	var collision_v: PackedVector3Array = mesh_data.get("collision_vertices", PackedVector3Array())
	var collision_i: PackedInt32Array = mesh_data.get("collision_indices", PackedInt32Array())
	if collision_i.size() == 0:
		return
	var faces: PackedVector3Array = ChunkMesher.collision_faces(collision_v, collision_i)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 1
	var collision_shape := CollisionShape3D.new()
	collision_shape.shape = shape
	body.add_child(collision_shape)
	var node: Node3D = info["node"]
	node.add_child(body)
	info["body"] = body


func _detach_collision(coord: Vector2i) -> void:
	if not _loaded.has(coord):
		return
	var info: Dictionary = _loaded[coord]
	var body: StaticBody3D = info["body"]
	if body == null:
		return
	_free_node(body)
	info["body"] = null


func _update_collision() -> void:
	for raw_coord in _loaded.keys():
		var coord: Vector2i = raw_coord
		var should_collide: bool = _is_within(coord.x, coord.y, _target_cell, collision_radius)
		var has_body: bool = _loaded[coord]["body"] != null
		if should_collide and not has_body:
			_attach_collision(coord)
		elif not should_collide and has_body:
			_detach_collision(coord)


func load_column_now(cx: int, cz: int) -> bool:
	if voxel_world == null:
		return false
	if cx < 0 or cz < 0 or cx * CHUNK_SIZE >= voxel_world.macro.size_x or cz * CHUNK_SIZE >= voxel_world.macro.size_z:
		return false
	var coord := Vector2i(cx, cz)
	if _loaded.has(coord):
		return true
	var padded: PackedByteArray = voxel_world.generator.generate_padded(cx, cz)
	var deltas: Dictionary = voxel_world.get_deltas_for_column(cx, cz)
	if not deltas.is_empty():
		padded = voxel_world.generator.apply_deltas_to_padded(padded, cx, cz, deltas)
	var center: PackedByteArray = voxel_world.generator.extract_center(padded)
	if not voxel_world.install_column(cx, cz, center):
		return false
	var mesh_data: Dictionary = ChunkMesher.build_mesh_data(padded, voxel_world.macro.height, _colors, 0, _solid_ids, _texture_faces)
	_create_column_node(coord, mesh_data)
	return true


func _rebuild_column(coord: Vector2i) -> void:
	if not _loaded.has(coord) or voxel_world == null:
		return
	var padded: PackedByteArray = voxel_world.generator.generate_padded(coord.x, coord.y)
	var deltas: Dictionary = voxel_world.get_deltas_for_column(coord.x, coord.y)
	if not deltas.is_empty():
		padded = voxel_world.generator.apply_deltas_to_padded(padded, coord.x, coord.y, deltas)
	var mesh_data: Dictionary = ChunkMesher.build_mesh_data(padded, voxel_world.macro.height, _colors, 0, _solid_ids, _texture_faces)
	var info: Dictionary = _loaded[coord]
	var mesh_instance: MeshInstance3D = info["mesh_instance"]
	mesh_instance.mesh = _build_mesh(mesh_data)
	info["mesh_data"] = mesh_data
	var body: StaticBody3D = info["body"]
	if body != null and is_instance_valid(body):
		var collision_v: PackedVector3Array = mesh_data.get("collision_vertices", PackedVector3Array())
		var collision_i: PackedInt32Array = mesh_data.get("collision_indices", PackedInt32Array())
		var faces: PackedVector3Array = ChunkMesher.collision_faces(collision_v, collision_i)
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var collision_shape: CollisionShape3D = body.get_child(0)
		collision_shape.shape = shape


func apply_edit(pos: Vector3i, block_id: int, source: StringName = &"player") -> StringName:
	if voxel_world == null:
		return &"no_world"
	var error: StringName = voxel_world.set_block(pos, block_id, source)
	if error != &"":
		return error
	var coord: Vector2i = voxel_world.column_coord_of(pos.x, pos.z)
	if _loaded.has(coord):
		_rebuild_column(coord)
	return &""


func shutdown() -> void:
	if _shutting_down and _pending.is_empty() and _loaded.is_empty():
		return
	_shutting_down = true
	_queue.clear()
	var pending_coords: Array = _pending.keys().duplicate()
	for raw_coord in pending_coords:
		var info: Dictionary = _pending[raw_coord]
		if info.has("task_id"):
			WorkerThreadPool.wait_for_task_completion(int(info["task_id"]))
	_pending.clear()
	_mutex.lock()
	_results.clear()
	_mutex.unlock()
	for raw_coord in _loaded.keys().duplicate():
		unload_column(raw_coord)
	_target_cell = Vector2i(FAR_COORD, FAR_COORD)


func _exit_tree() -> void:
	shutdown()


func get_loaded_count() -> int:
	return _loaded.size()


func get_pending_count() -> int:
	return _pending.size()


func is_coord_loaded(coord: Vector2i) -> bool:
	return _loaded.has(coord)


func get_column_node(coord: Vector2i) -> Node3D:
	if not _loaded.has(coord):
		return null
	return _loaded[coord]["node"]


func has_mesh(coord: Vector2i) -> bool:
	if not _loaded.has(coord):
		return false
	var mesh_instance: MeshInstance3D = _loaded[coord]["mesh_instance"]
	return mesh_instance != null and mesh_instance.mesh != null
