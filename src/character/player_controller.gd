class_name PlayerController
extends CharacterBody3D
# Персонаж от первого/третьего лица: движение, прыжок, мышь, добыча/установка
# блоков через raycast по коллизии чанков, слоты хотбара, крафт, сохранение.

signal craft_requested
signal save_requested
signal load_requested
signal status_message(text: String)

const WALK_SPEED: float = 4.5
const SPRINT_SPEED: float = 7.5
const JUMP_VELOCITY: float = 7.0
const GRAVITY: float = 20.0
const MOUSE_SENSITIVITY: float = 0.0022
const REACH: float = 5.5
const EYE_HEIGHT: float = 1.6
const THIRD_PERSON_DISTANCE: float = 4.5
const PITCH_LIMIT: float = 1.45
# Кириллические keycode для раскладки RU (ц/ф/ы/в) — резерв, если
# physical_keycode не пришёл или равен нулю.
const RU_KEY_W: int = 0x446
const RU_KEY_A: int = 0x444
const RU_KEY_S: int = 0x44B
const RU_KEY_D: int = 0x412

var registry: BlockRegistry = null
var voxel_world: VoxelWorld = null
var streamer: ChunkStreamer = null
var inventory: Inventory = null

var yaw: float = 0.0
var pitch: float = -0.15
var third_person: bool = false
var ui_blocked: bool = false

var head: Node3D = null
var camera: Camera3D = null

var _mouse_captured: bool = false


static func resolve_block_pos(hit_position: Vector3, normal: Vector3, ray_dir: Vector3,
		place: bool) -> Vector3i:
	var n: Vector3 = normal.normalized()
	if n.dot(ray_dir) > 0.0:
		n = -n
	var delta: Vector3 = n * 0.5 if place else -n * 0.5
	var point: Vector3 = hit_position + delta
	return Vector3i(floori(point.x), floori(point.y), floori(point.z))


func setup(p_registry: BlockRegistry, p_world: VoxelWorld, p_streamer: ChunkStreamer,
		p_inventory: Inventory) -> void:
	registry = p_registry
	voxel_world = p_world
	streamer = p_streamer
	inventory = p_inventory


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var existing_shape := get_node_or_null("CollisionShape")
	if existing_shape == null:
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.35
		capsule.height = 1.8
		var shape_node := CollisionShape3D.new()
		shape_node.name = "CollisionShape"
		shape_node.shape = capsule
		shape_node.position = Vector3(0.0, 0.9, 0.0)
		add_child(shape_node)
	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	add_child(head)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.current = true
	camera.fov = 75.0
	camera.near = 0.05
	camera.far = 350.0
	head.add_child(camera)
	apply_view_state()
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_mouse_captured = true
	else:
		_mouse_captured = false


func set_ui_blocked(blocked: bool) -> void:
	ui_blocked = blocked
	set_physics_process(not blocked)
	set_process_unhandled_input(not blocked)
	if DisplayServer.get_name() == "headless":
		_mouse_captured = false if blocked else true
		return
	if blocked:
		_mouse_captured = false
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_mouse_captured = true


func apply_view_state() -> void:
	rotation.y = yaw
	if head != null:
		head.rotation.x = pitch
	if camera != null:
		camera.position = Vector3(0.0, 0.15, THIRD_PERSON_DISTANCE) if third_person else Vector3.ZERO


func _update_camera() -> void:
	if camera != null:
		camera.position = Vector3(0.0, 0.15, THIRD_PERSON_DISTANCE) if third_person else Vector3.ZERO


func _event_key(event: InputEventKey) -> int:
	if event.physical_keycode != 0:
		return event.physical_keycode
	return event.keycode


func _unhandled_input(event: InputEvent) -> void:
	if ui_blocked:
		return
	if event is InputEventMouseMotion and _mouse_captured:
		var motion: InputEventMouseMotion = event
		yaw -= motion.relative.x * MOUSE_SENSITIVITY
		pitch = clampf(pitch - motion.relative.y * MOUSE_SENSITIVITY, -PITCH_LIMIT, PITCH_LIMIT)
		apply_view_state()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event
		_handle_key(_event_key(key_event))
	elif event is InputEventMouseButton and event.pressed and _mouse_captured:
		var mouse_event: InputEventMouseButton = event
		match mouse_event.button_index:
			MOUSE_BUTTON_LEFT:
				_break_block()
			MOUSE_BUTTON_RIGHT:
				_place_block()


func _handle_key(key: int) -> void:
	match key:
		KEY_ESCAPE:
			_toggle_mouse()
		KEY_V:
			third_person = not third_person
			_update_camera()
			status_message.emit("Вид: %s" % ("от третьего лица" if third_person else "от первого лица"))
		KEY_C:
			craft_requested.emit()
		KEY_F5:
			save_requested.emit()
		KEY_F9:
			load_requested.emit()
		_:
			if key >= KEY_1 and key <= KEY_9:
				if inventory != null and inventory.select(key - KEY_1):
					status_message.emit("Выбран слот %d" % (key - KEY_1 + 1))


func _toggle_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_mouse_captured = not _mouse_captured
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if _mouse_captured else Input.MOUSE_MODE_VISIBLE)


func _key_down(physical_key: Key, logical_key: Key, ru_keycode: int = 0) -> bool:
	if Input.is_physical_key_pressed(physical_key) or Input.is_key_pressed(logical_key):
		return true
	return ru_keycode != 0 and Input.is_key_pressed(ru_keycode)


func _physics_process(delta: float) -> void:
	if ui_blocked:
		return
	if is_on_floor():
		if velocity.y < 0.0:
			velocity.y = 0.0
		if _key_down(KEY_SPACE, KEY_SPACE):
			velocity.y = JUMP_VELOCITY
	else:
		velocity.y -= GRAVITY * delta

	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var move_dir := Vector3.ZERO
	if _key_down(KEY_W, KEY_W, RU_KEY_W):
		move_dir += forward
	if _key_down(KEY_S, KEY_S, RU_KEY_S):
		move_dir -= forward
	if _key_down(KEY_D, KEY_D, RU_KEY_D):
		move_dir += right
	if _key_down(KEY_A, KEY_A, RU_KEY_A):
		move_dir -= right
	if move_dir.length_squared() > 0.0001:
		move_dir = move_dir.normalized()
	var speed: float = SPRINT_SPEED if _key_down(KEY_SHIFT, KEY_SHIFT) else WALK_SPEED
	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed
	move_and_slide()
	if global_position.y < -10.0:
		velocity = Vector3.ZERO


func _raycast_hit() -> Dictionary:
	if not is_inside_tree() or camera == null or not camera.is_inside_tree():
		return {}
	var world_3d := get_world_3d()
	if world_3d == null:
		return {}
	var space_state := world_3d.direct_space_state
	if space_state == null:
		return {}
	var origin: Vector3 = camera.global_position
	var direction: Vector3 = -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * REACH, 1)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	return space_state.intersect_ray(query)


func _break_block() -> void:
	if inventory == null or streamer == null or registry == null or voxel_world == null:
		return
	var hit: Dictionary = _raycast_hit()
	if hit.is_empty():
		return
	var hit_position: Vector3 = hit["position"]
	var ray_dir: Vector3 = (hit_position - camera.global_position).normalized()
	var pos: Vector3i = resolve_block_pos(hit_position, hit["normal"], ray_dir, false)
	var block_id: int = voxel_world.get_block(pos)
	if block_id == registry.get_id(&"air"):
		return
	if not registry.is_breakable(block_id):
		status_message.emit("Этот блок нельзя разрушить")
		return
	var drop: StringName = registry.get_drop(block_id)
	if drop != &"" and not inventory.can_add(drop, 1):
		status_message.emit("Инвентарь заполнен")
		return
	var error: StringName = streamer.apply_edit(pos, registry.get_id(&"air"), &"player")
	if error != &"":
		status_message.emit("Не удалось сломать блок: %s" % str(error))
		return
	if drop != &"":
		inventory.add_item(drop, 1)
		status_message.emit("Получено: %s" % registry.get_display_name(registry.get_id(drop)))


func _place_block() -> void:
	if inventory == null or streamer == null or registry == null or voxel_world == null:
		return
	var selected: Dictionary = inventory.get_selected()
	if selected.is_empty() or int(selected.get("count", 0)) <= 0:
		status_message.emit("Выбранный слот пуст")
		return
	var item_id := StringName(str(selected["id"]))
	var block_id: int = registry.get_id(item_id)
	if block_id < 0 or not registry.is_solid(block_id):
		status_message.emit("Этот предмет нельзя поставить")
		return
	var hit: Dictionary = _raycast_hit()
	if hit.is_empty():
		return
	var hit_position: Vector3 = hit["position"]
	var ray_dir: Vector3 = (hit_position - camera.global_position).normalized()
	var pos: Vector3i = resolve_block_pos(hit_position, hit["normal"], ray_dir, true)
	if not voxel_world.in_bounds(pos):
		return
	if voxel_world.get_block(pos) != registry.get_id(&"air"):
		return
	var error: StringName = streamer.apply_edit(pos, block_id, &"player")
	if error != &"":
		status_message.emit("Не удалось поставить блок: %s" % str(error))
		return
	inventory.remove_item(item_id, 1)
	status_message.emit("Поставлено: %s" % registry.get_display_name(block_id))
