class_name WeatherFX
extends Node3D
# Визуальные эффекты погоды и сезонов: дождь, гроза (вспышки + гром),
# снегопад, осенние листья, светлячки ночью, дневная пыльца. Частицы
# масштабируются профилем графики и следуют за фокусом камеры/героя.

signal thunder_struck

var rain: CPUParticles3D = null
var snow: CPUParticles3D = null
var leaves: CPUParticles3D = null
var fireflies: CPUParticles3D = null
var pollen: CPUParticles3D = null

var _profile_scale: float = 1.0
var _flash: float = 0.0
var _storm_timer: float = 6.0
var _storm_counter: int = 0
var _state_key: String = ""
var _focus: Vector3 = Vector3.ZERO
var _storm_active: bool = false


func setup(profile_scale: float = 1.0) -> void:
	_profile_scale = clampf(profile_scale, 0.2, 2.0)
	rain = _make_emitter("Rain", 1300, 1.1, _streak_mesh(Vector2(0.06, 0.85)),
		_rain_material(), Vector3(22.0, 1.0, 22.0), Vector3(0.0, -1.0, 0.0), 6.0,
		Vector3(0.0, -8.0, 0.0), 15.0, 19.0, Vector3(0.0, 15.0, 0.0))
	snow = _make_emitter("Snow", 750, 6.0, _streak_mesh(Vector2(0.15, 0.15)),
		_snow_material(), Vector3(22.0, 2.0, 22.0), Vector3(0.0, -1.0, 0.0), 25.0,
		Vector3(0.5, -0.9, 0.25), 1.1, 2.0, Vector3(0.0, 13.0, 0.0))
	leaves = _make_emitter("Leaves", 120, 5.5, _streak_mesh(Vector2(0.22, 0.22)),
		_leaf_material(), Vector3(18.0, 1.0, 18.0), Vector3(0.0, -1.0, 0.0), 60.0,
		Vector3(0.45, -1.1, 0.25), 0.5, 1.2, Vector3(0.0, 9.0, 0.0))
	fireflies = _make_emitter("Fireflies", 64, 4.5, _firefly_mesh(),
		_firefly_material(), Vector3(14.0, 1.2, 14.0), Vector3(0.0, 1.0, 0.0), 180.0,
		Vector3(0.0, 0.08, 0.0), 0.15, 0.45, Vector3(0.0, 1.4, 0.0))
	pollen = _make_emitter("Pollen", 160, 8.0, _streak_mesh(Vector2(0.05, 0.05)),
		_pollen_material(), Vector3(16.0, 1.6, 16.0), Vector3(0.0, 1.0, 0.0), 180.0,
		Vector3(0.15, 0.02, 0.1), 0.08, 0.28, Vector3(0.0, 1.6, 0.0))
	for emitter in [rain, snow, leaves, fireflies, pollen]:
		if emitter != null:
			emitter.visible = false


func _streak_mesh(size: Vector2) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = size
	return mesh


func _firefly_mesh() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 0.07
	mesh.height = 0.14
	mesh.radial_segments = 5
	mesh.rings = 2
	return mesh


func _billboard_material(tex_path: String, color: Color, emission: Color = Color(0, 0, 0)) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = MaterialLibrary.load_texture(tex_path)
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = false
	if emission != Color(0, 0, 0):
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = 2.0
	return mat


func _rain_material() -> StandardMaterial3D:
	return _billboard_material("WATER/rain_01.png", Color(0.78, 0.86, 0.96, 0.62))


func _snow_material() -> StandardMaterial3D:
	return _billboard_material("WATER/snow_fall_01.png", Color(0.96, 0.98, 1.0, 0.9))


func _leaf_material() -> StandardMaterial3D:
	var mat := _billboard_material("VEGETATION/oak_leaves_04.png", Color(0.95, 0.62, 0.25, 0.95))
	return mat


func _firefly_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.92, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.30)
	mat.emission_energy_multiplier = 5.0
	return mat


func _pollen_material() -> StandardMaterial3D:
	return _billboard_material("WATER/dust_01.png", Color(1.0, 0.95, 0.75, 0.55))


func _make_emitter(node_name: String, base_amount: int, lifetime: float, mesh: Mesh,
		mat: Material, extents: Vector3, direction: Vector3, spread: float,
		gravity: Vector3, vel_min: float, vel_max: float, pos_y: Vector3) -> CPUParticles3D:
	var emitter := CPUParticles3D.new()
	emitter.name = node_name
	emitter.amount = maxi(8, int(float(base_amount) * _profile_scale))
	emitter.lifetime = lifetime
	emitter.preprocess = lifetime * 0.5
	emitter.local_coords = false
	emitter.emitting = false
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emitter.emission_box_extents = extents
	emitter.direction = direction
	emitter.spread = spread
	emitter.gravity = gravity
	emitter.initial_velocity_min = vel_min
	emitter.initial_velocity_max = vel_max
	emitter.scale_amount_min = 0.8
	emitter.scale_amount_max = 1.3
	emitter.angle_min = 0.0
	emitter.angle_max = 180.0
	emitter.mesh = mesh
	emitter.material_override = mat
	emitter.position = pos_y
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(emitter)
	return emitter


func update_focus(pos: Vector3) -> void:
	_focus = pos
	global_position = Vector3(pos.x, pos.y, pos.z)


func flash_level() -> float:
	return _flash


func update_atmosphere(weather_kind: StringName, precipitation: float, wind: float,
		season: int, night: float, delta: float) -> void:
	var is_rain: bool = weather_kind == &"rain" or weather_kind == &"storm"
	var is_storm: bool = weather_kind == &"storm"
	var is_snow: bool = weather_kind == &"snow"
	_storm_active = is_storm
	var key: String = "%s|%d|%d" % [str(weather_kind), season, int(night > 0.45)]
	if key != _state_key:
		_state_key = key
		if rain != null:
			rain.emitting = is_rain
			rain.amount = maxi(8, int(float(1300) * _profile_scale * (0.45 + precipitation * 0.7)))
			rain.visible = is_rain
		if snow != null:
			snow.emitting = is_snow
			snow.amount = maxi(8, int(float(750) * _profile_scale * (0.45 + precipitation * 0.8)))
			snow.visible = is_snow
		if leaves != null:
			leaves.emitting = season == 2 and not is_rain and not is_snow
			leaves.visible = leaves.emitting
		if fireflies != null:
			fireflies.emitting = night > 0.45 and not is_rain and not is_snow and (season == 0 or season == 1)
			fireflies.visible = fireflies.emitting
		if pollen != null:
			pollen.emitting = night < 0.35 and not is_rain and not is_snow and (season == 0 or season == 1)
			pollen.visible = pollen.emitting
	if _storm_active:
		_storm_timer -= delta
		if _storm_timer <= 0.0:
			_storm_timer = 4.0 + float((_storm_counter * 37) % 50) / 10.0
			_storm_counter += 1
			_flash = 1.0
			thunder_struck.emit()
	else:
		_storm_timer = 3.0
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 3.8)
