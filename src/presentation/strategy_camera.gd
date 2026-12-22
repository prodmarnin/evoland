class_name StrategyCamera
extends Node3D
# Орбитальная камера обзора живого мира: WASD/стрелки — панорама (RU/EN),
# Q/E — поворот, ПКМ — вращение, колесо — зум, ЛКМ — выбор макро-клетки.

signal cell_selected(cell: Vector2i)

const MIN_DISTANCE: float = 42.0
const MAX_DISTANCE: float = 290.0
const MIN_PITCH: float = 26.0
const MAX_PITCH: float = 78.0
const PAN_FACTOR: float = 0.55
const ROTATE_SPEED: float = 75.0
const RU_KEY_W: int = 0x446
const RU_KEY_A: int = 0x444
const RU_KEY_S: int = 0x44B
const RU_KEY_D: int = 0x412

var terrain: StrategyTerrain = null
var camera: Camera3D = null
var focus: Vector2 = Vector2.ZERO
var distance: float = 190.0
var yaw_deg: float = 35.0
var pitch_deg: float = 52.0
var input_blocked: bool = false

var _orbiting: bool = false


func _init() -> void:
	_ensure_camera()


func _ensure_camera() -> void:
	if camera != null:
		return
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.current = true
	camera.fov = 48.0
	camera.near = 1.0
	camera.far = 2200.0
	add_child(camera)
	_update_transform()


func setup(p_terrain: StrategyTerrain) -> void:
	terrain = p_terrain
	if terrain != null:
		var size: Vector2 = terrain.world_size()
		focus = size * 0.5
	distance = 190.0
	yaw_deg = 35.0
	pitch_deg = 52.0
	_ensure_camera()
	_update_transform()


func set_focus_cell(cell: Vector2i) -> void:
	if terrain == null:
		return
	var world_pos: Vector3 = terrain.cell_center_world(cell)
	focus = Vector2(world_pos.x, world_pos.z)
	_clamp_focus()
	_update_transform()


func move_target(delta_xz: Vector2) -> void:
	focus += delta_xz
	_clamp_focus()
	_update_transform()


func zoom_by(factor: float) -> void:
	distance = clampf(distance * factor, MIN_DISTANCE, MAX_DISTANCE)
	_update_transform()


func rotate_by(delta_yaw: float, delta_pitch: float) -> void:
	yaw_deg = fposmod(yaw_deg + delta_yaw, 360.0)
	pitch_deg = clampf(pitch_deg + delta_pitch, MIN_PITCH, MAX_PITCH)
	_update_transform()


func get_state() -> Dictionary:
	return {
		"focus_x": focus.x, "focus_z": focus.y,
		"distance": distance, "yaw_deg": yaw_deg, "pitch_deg": pitch_deg,
	}


func apply_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	focus = Vector2(float(data.get("focus_x", focus.x)), float(data.get("focus_z", focus.y)))
	distance = clampf(float(data.get("distance", distance)), MIN_DISTANCE, MAX_DISTANCE)
	yaw_deg = fposmod(float(data.get("yaw_deg", yaw_deg)), 360.0)
	pitch_deg = clampf(float(data.get("pitch_deg", pitch_deg)), MIN_PITCH, MAX_PITCH)
	_clamp_focus()
	_update_transform()


func _clamp_focus() -> void:
	if terrain == null:
		return
	var size: Vector2 = terrain.world_size()
	var margin: float = 6.0
	focus.x = clampf(focus.x, margin, maxf(margin, size.x - margin))
	focus.y = clampf(focus.y, margin, maxf(margin, size.y - margin))


func _update_transform() -> void:
	if camera == null:
		return
	var ground_y: float = terrain.sample_height(focus.x, focus.y) if terrain != null else 0.0
	var center := Vector3(focus.x, ground_y, focus.y)
	var yaw: float = deg_to_rad(yaw_deg)
	var pitch: float = deg_to_rad(pitch_deg)
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	var pos: Vector3 = center + offset
	var dir: Vector3 = (center - pos).normalized()
	camera.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), pos)


static func _key_down(physical_key: Key, logical_key: Key, ru_keycode: int = 0) -> bool:
	if Input.is_physical_key_pressed(physical_key) or Input.is_key_pressed(logical_key):
		return true
	return ru_keycode != 0 and Input.is_key_pressed(ru_keycode)


func _process(delta: float) -> void:
	if input_blocked or terrain == null:
		return
	var forward := Vector3(-sin(deg_to_rad(yaw_deg)), 0.0, -cos(deg_to_rad(yaw_deg)))
	var right := Vector3(cos(deg_to_rad(yaw_deg)), 0.0, -sin(deg_to_rad(yaw_deg)))
	var move := Vector3.ZERO
	if _key_down(KEY_W, KEY_W, RU_KEY_W) or _key_down(KEY_UP, KEY_UP):
		move += forward
	if _key_down(KEY_S, KEY_S, RU_KEY_S) or _key_down(KEY_DOWN, KEY_DOWN):
		move -= forward
	if _key_down(KEY_D, KEY_D, RU_KEY_D) or _key_down(KEY_RIGHT, KEY_RIGHT):
		move += right
	if _key_down(KEY_A, KEY_A, RU_KEY_A) or _key_down(KEY_LEFT, KEY_LEFT):
		move -= right
	if move.length_squared() > 0.0001:
		move = move.normalized()
		var speed: float = distance * PAN_FACTOR
		if Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SHIFT):
			speed *= 1.8
		move_target(Vector2(move.x, move.z) * speed * delta)
	if _key_down(KEY_Q, KEY_Q):
		rotate_by(-ROTATE_SPEED * delta, 0.0)
	if _key_down(KEY_E, KEY_E):
		rotate_by(ROTATE_SPEED * delta, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if input_blocked:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_by(0.90)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_by(1.10)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_orbiting = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var cell: Vector2i = pick_cell(mb.position)
			if cell.x >= 0:
				cell_selected.emit(cell)
	elif event is InputEventMouseMotion and _orbiting:
		var motion: InputEventMouseMotion = event
		rotate_by(-motion.relative.x * 0.22, motion.relative.y * 0.18)


func pick_cell(screen_pos: Vector2) -> Vector2i:
	if terrain == null or camera == null or not camera.is_inside_tree():
		return Vector2i(-1, -1)
	var origin: Vector3 = camera.project_ray_origin(screen_pos)
	var dir: Vector3 = camera.project_ray_normal(screen_pos)
	var t: float = 2.0
	while t < 1400.0:
		var p: Vector3 = origin + dir * t
		var ground: float = terrain.sample_height(p.x, p.z)
		if p.y <= maxf(ground, 0.0):
			return terrain.world_to_cell(p.x, p.z)
		t += 2.0
	return Vector2i(-1, -1)
