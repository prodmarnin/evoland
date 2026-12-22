class_name HeroController
extends CharacterBody3D
# Управляемый герой от третьего лица для «Живого мира»: ходьба/бег по высотной
# карте, прыжок, орбитальная камера, удар и взаимодействие (E).
# Коллизии не нужны: поверхность задаётся высотной сеткой StrategyTerrain.

signal attack_performed
signal interact_requested
signal jumped
signal landed
signal footstep

const WALK_SPEED: float = 4.6
const RUN_SPEED: float = 7.8
const JUMP_SPEED: float = 6.4
const GRAVITY: float = 18.0
const MOUSE_SENS: float = 0.0028
const MIN_PITCH: float = 0.12
const MAX_PITCH: float = 1.15
const MIN_DISTANCE: float = 3.6
const MAX_DISTANCE: float = 14.0
const ATTACK_COOLDOWN: float = 0.45
const GATHER_TIME: float = 0.35
const STEP_HEIGHT: float = 0.85
const CAMERA_HEIGHT: float = 1.55
const WORLD_LIMIT: float = 8192.0
const CHARACTER_SHADER: String = "res://assets/shaders/character.gdshader"
const RU_KEY_W: int = 0x446
const RU_KEY_A: int = 0x444
const RU_KEY_S: int = 0x44B
const RU_KEY_D: int = 0x412

var terrain: StrategyTerrain = null
var camera: Camera3D = null
var active: bool = false
var camera_yaw: float = 0.0
var camera_pitch: float = 0.40
var camera_distance: float = 7.4
var facing: float = 0.0
var vertical_offset: float = 0.0
var vertical_velocity: float = 0.0
var attack_timer: float = 0.0
var gather_timer: float = 0.0
var walk_phase: float = 0.0
var is_moving: bool = false
var is_running: bool = false

var _pivot: Node3D = null
var _parts: Dictionary = {}
var _anim_time: float = 0.0
var _hit_timer: float = 0.0
var _last_step: int = 0
var _collision_query: PhysicsShapeQueryParameters3D = null


static func key_down(physical_key: Key, logical_key: Key, ru_keycode: int = 0) -> bool:
	if Input.is_physical_key_pressed(physical_key) or Input.is_key_pressed(logical_key):
		return true
	return ru_keycode != 0 and Input.is_key_pressed(ru_keycode)


func setup(p_terrain: StrategyTerrain) -> void:
	terrain = p_terrain
	_build_body()
	_build_visuals()
	_build_camera()


func place_at(world_pos: Vector3) -> void:
	position = world_pos
	if terrain != null:
		position.y = terrain.sample_height(position.x, position.z) + 1.5
	velocity = Vector3.ZERO
	_clamp_to_world()


func set_active(value: bool) -> void:
	active = value
	set_process(value)
	set_physics_process(value)
	set_process_unhandled_input(value)
	if camera != null:
		camera.current = value
	if not value:
		is_moving = false
		is_running = false


func flash_hit() -> void:
	_hit_timer = 0.30


func forward_dir() -> Vector3:
	return Vector3(-sin(camera_yaw), 0.0, -cos(camera_yaw))


func right_dir() -> Vector3:
	return Vector3(cos(camera_yaw), 0.0, -sin(camera_yaw))


func move_direction(input: Vector2) -> Vector3:
	var move: Vector3 = forward_dir() * input.y + right_dir() * input.x
	if move.length_squared() > 0.0001:
		move = move.normalized()
	return move


func integrate_vertical(delta: float, jump_pressed: bool) -> void:
	if vertical_offset > 0.0001 or vertical_velocity > 0.0:
		vertical_velocity -= GRAVITY * delta
		vertical_offset += vertical_velocity * delta
		if vertical_offset <= 0.0:
			vertical_offset = 0.0
			vertical_velocity = 0.0
	elif jump_pressed:
		vertical_velocity = JUMP_SPEED
		vertical_offset = 0.02


func try_attack() -> bool:
	if attack_timer > 0.0:
		return false
	attack_timer = ATTACK_COOLDOWN
	attack_performed.emit()
	return true


func get_state() -> Dictionary:
	return {
		"x": position.x, "z": position.z, "yaw": camera_yaw,
		"pitch": camera_pitch, "distance": camera_distance,
	}


func apply_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	position.x = float(data.get("x", position.x))
	position.z = float(data.get("z", position.z))
	camera_yaw = fposmod(float(data.get("yaw", camera_yaw)), TAU)
	camera_pitch = clampf(float(data.get("pitch", camera_pitch)), MIN_PITCH, MAX_PITCH)
	camera_distance = clampf(float(data.get("distance", camera_distance)), MIN_DISTANCE, MAX_DISTANCE)
	_clamp_to_world()
	if terrain != null:
		position.y = terrain.sample_height(position.x, position.z) + 0.5
	_update_camera()


func find_clear_position(origin: Vector3, radius: float = 3.0, attempts: int = 16) -> Vector3:
	if not _blocked_at(origin):
		return origin
	for i in range(attempts):
		var angle: float = float(i) * TAU / float(attempts)
		var candidate: Vector3 = origin + Vector3(cos(angle), 0.0, sin(angle)) * radius
		if terrain != null:
			candidate.y = terrain.sample_height(candidate.x, candidate.z)
		if not _blocked_at(candidate):
			return candidate
	return origin


func _blocked_at(target: Vector3) -> bool:
	if not is_inside_tree() or terrain == null:
		return false
	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false
	if _collision_query == null:
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.35
		capsule.height = 1.5
		_collision_query = PhysicsShapeQueryParameters3D.new()
		_collision_query.shape = capsule
		_collision_query.collision_mask = 2
		_collision_query.collide_with_bodies = true
		_collision_query.collide_with_areas = false
	_collision_query.transform = Transform3D(Basis(), target + Vector3(0.0, 0.9, 0.0))
	return not space.intersect_shape(_collision_query, 1).is_empty()


func _clamp_to_world() -> void:
	if terrain == null:
		return
	# Внешние земли бесконечны (InfiniteTerrain), предел нужен только
	# против численной деградации координат.
	position.x = clampf(position.x, -WORLD_LIMIT, WORLD_LIMIT)
	position.z = clampf(position.z, -WORLD_LIMIT, WORLD_LIMIT)


func _build_body() -> void:
	collision_layer = 4
	collision_mask = 3
	up_direction = Vector3.UP
	floor_snap_length = 0.9
	floor_max_angle = deg_to_rad(50.0)
	var shape_node := CollisionShape3D.new()
	shape_node.name = "BodyShape"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.6
	shape_node.shape = capsule
	shape_node.position = Vector3(0.0, 0.8, 0.0)
	add_child(shape_node)


func _build_visuals() -> void:
	var skin: ShaderMaterial = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "CHARACTERS/skin_light_01.png", Color(1.0, 0.84, 0.70),
		{"rim_strength": 0.18, "roughness": 0.80})
	var cloth: ShaderMaterial = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "CHARACTERS/armor_cloth_01.png", Color(0.28, 0.52, 0.86),
		{"rim_strength": 0.30, "roughness": 0.72})
	var accent: ShaderMaterial = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "CHARACTERS/leather_brown_01.png", Color(0.62, 0.42, 0.24),
		{"rim_strength": 0.20, "roughness": 0.78})
	var hair: ShaderMaterial = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "CHARACTERS/hair_brown_01.png", Color(0.36, 0.24, 0.16),
		{"rim_strength": 0.12, "roughness": 0.85})
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.05, 0.05)
	dark.roughness = 0.9
	_parts = HumanoidBuilder.build(self, skin, cloth, accent, hair, dark, 1.12)
	var humanoid: Node3D = _parts["root"]
	HumanoidBuilder.add_box(humanoid, "Backpack", Vector3(0.34, 0.40, 0.18),
		Vector3(0.0, 1.14, -0.20), accent)
	var blade: ShaderMaterial = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "EQUIPMENT/blade_edge_01.png", Color(0.80, 0.84, 0.88),
		{"rim_strength": 0.45, "roughness": 0.35})
	var sword := HumanoidBuilder.add_box(_parts["arm_r"], "Sword", Vector3(0.06, 0.66, 0.06),
		Vector3(0.06, -0.62, 0.06), blade)
	sword.rotation_degrees = Vector3(18.0, 0.0, -14.0)
	HumanoidBuilder.add_box(_parts["arm_r"], "SwordGrip", Vector3(0.10, 0.12, 0.10),
		Vector3(0.03, -0.32, 0.03), accent)


func _build_camera() -> void:
	_pivot = Node3D.new()
	_pivot.name = "CameraPivot"
	add_child(_pivot)
	camera = Camera3D.new()
	camera.name = "HeroCamera"
	camera.fov = 68.0
	camera.near = 0.10
	camera.far = 1400.0
	_pivot.add_child(camera)
	_update_camera()


func _update_camera() -> void:
	if _pivot == null or camera == null:
		return
	_pivot.position = Vector3(0.0, CAMERA_HEIGHT, 0.0)
	var offset := Vector3(
		sin(camera_yaw) * cos(camera_pitch),
		sin(camera_pitch),
		cos(camera_yaw) * cos(camera_pitch)) * camera_distance
	camera.position = offset
	var look_dir: Vector3 = (-offset).normalized()
	camera.transform = Transform3D(Basis.looking_at(look_dir, Vector3.UP), offset)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		camera_yaw = fposmod(camera_yaw - motion.relative.x * MOUSE_SENS, TAU)
		camera_pitch = clampf(camera_pitch + motion.relative.y * MOUSE_SENS, MIN_PITCH, MAX_PITCH)
		_update_camera()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			camera_distance = clampf(camera_distance * 0.90, MIN_DISTANCE, MAX_DISTANCE)
			_update_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			camera_distance = clampf(camera_distance * 1.10, MIN_DISTANCE, MAX_DISTANCE)
			_update_camera()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			try_attack()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event
		var key: int = key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
		if key == KEY_E:
			gather_timer = GATHER_TIME
			interact_requested.emit()


func _process(delta: float) -> void:
	if not active or terrain == null:
		return
	_anim_time += delta
	attack_timer = maxf(0.0, attack_timer - delta)
	gather_timer = maxf(0.0, gather_timer - delta)
	_hit_timer = maxf(0.0, _hit_timer - delta)
	_update_animation(delta)
	_update_camera()


func _physics_process(delta: float) -> void:
	if not active or terrain == null:
		return
	var was_on_floor: bool = is_on_floor()
	var input := Vector2.ZERO
	if key_down(KEY_W, KEY_W, RU_KEY_W):
		input.y += 1.0
	if key_down(KEY_S, KEY_S, RU_KEY_S):
		input.y -= 1.0
	if key_down(KEY_D, KEY_D, RU_KEY_D):
		input.x += 1.0
	if key_down(KEY_A, KEY_A, RU_KEY_A):
		input.x -= 1.0
	if input.length_squared() > 0.0:
		input = input.normalized()
	is_running = key_down(KEY_SHIFT, KEY_SHIFT)
	var move: Vector3 = move_direction(input)
	is_moving = move.length_squared() > 0.0001
	var speed: float = RUN_SPEED if is_running else WALK_SPEED
	velocity.x = move.x * speed
	velocity.z = move.z * speed
	if is_on_floor():
		if velocity.y < 0.0:
			velocity.y = 0.0
		if key_down(KEY_SPACE, KEY_SPACE):
			velocity.y = JUMP_SPEED
			jumped.emit()
	else:
		velocity.y -= GRAVITY * delta
	var before: Vector3 = global_position
	move_and_slide()
	if is_on_floor() and not was_on_floor:
		landed.emit()
	# Полублок/ступень: если впереди стена, но выше неё путь свободен — поднимаемся.
	if is_on_wall() and is_on_floor() and Vector2(velocity.x, velocity.z).length() > 0.01:
		var raised := Transform3D(global_transform.basis,
			before + Vector3(0.0, STEP_HEIGHT, 0.0))
		var horizontal := Vector3(velocity.x, 0.0, velocity.z) * delta
		if not test_move(raised, horizontal):
			global_position = before + Vector3(0.0, STEP_HEIGHT, 0.0)
	if is_moving:
		facing = lerp_angle(facing, atan2(move.x, move.z), minf(1.0, delta * 12.0))
	_clamp_to_world()
	vertical_velocity = velocity.y
	vertical_offset = maxf(0.0, global_position.y - terrain.sample_height(
		global_position.x, global_position.z))


func _update_animation(delta: float) -> void:
	if _parts.is_empty():
		return
	var speed_factor: float = 1.7 if is_running else 1.0
	if is_moving:
		walk_phase += delta * 9.0 * speed_factor
		var step_index: int = int(walk_phase / PI)
		if step_index != _last_step:
			_last_step = step_index
			footstep.emit()
	var swing: float = 0.0
	if is_moving:
		swing = sin(walk_phase) * (0.72 if is_running else 0.50)
	var airborne: float = clampf(vertical_offset / 0.6, 0.0, 1.0)
	# Ноги: шаг на земле, поджаты в прыжке.
	_parts["leg_l"].rotation.x = lerpf(swing, 0.55, airborne)
	_parts["leg_r"].rotation.x = lerpf(-swing, -0.35, airborne)
	# Руки: шаг, замах атаки, взмах добычи.
	var arm_l: float = -swing * 0.8
	var arm_r: float = swing * 0.8
	if attack_timer > 0.0:
		var p: float = 1.0 - attack_timer / ATTACK_COOLDOWN
		if p < 0.30:
			arm_r = lerpf(arm_r, 1.4, p / 0.30)
		elif p < 0.62:
			arm_r = lerpf(1.4, -1.8, (p - 0.30) / 0.32)
		else:
			arm_r = lerpf(-1.8, arm_r, (p - 0.62) / 0.38)
	if gather_timer > 0.0:
		arm_r = -sin((1.0 - gather_timer / GATHER_TIME) * PI) * 1.5
	_parts["arm_l"].rotation.x = lerpf(arm_l, -0.6, airborne)
	_parts["arm_r"].rotation.x = lerpf(arm_r, -0.6, airborne)
	# Корпус: наклон на бегу и от удара, дыхание в покое.
	var torso: MeshInstance3D = _parts["torso"]
	var lean: float = 0.10 if (is_running and is_moving) else 0.0
	if _hit_timer > 0.0:
		lean -= 0.35 * (_hit_timer / 0.30)
	torso.rotation.x = lerpf(torso.rotation.x, lean, minf(1.0, delta * 10.0))
	var breath: float = sin(_anim_time * 2.0) * 0.02
	torso.scale = Vector3(1.0, 1.0 + breath, 1.0)
	# Голова: кивок на шаге, лёгкое дыхание в покое.
	_parts["head"].rotation.x = sin(walk_phase * 2.0) * 0.05 if is_moving \
		else sin(_anim_time * 1.6) * 0.03
	var bob: float = absf(sin(walk_phase * 2.0)) * 0.035 if is_moving else sin(_anim_time * 1.8) * 0.008
	_parts["root"].position.y = bob
	_parts["root"].rotation.y = facing
	_parts["root"].visible = _hit_timer <= 0.0 or fmod(_hit_timer * 24.0, 2.0) < 1.0
