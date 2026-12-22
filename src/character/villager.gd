class_name Villager
extends Node3D
# Житель поселения: гуляет по спирали вокруг дома, роли старейшины/торговца
# определяют диалог. Низкополигональный гуманоид с общей анимацией шага.

const CHARACTER_SHADER: String = "res://assets/shaders/character.gdshader"

var terrain: StrategyTerrain = null
var home: Vector3 = Vector3.ZERO
var role: StringName = &"villager"
var display_name: String = "Житель"
var settlement_name: String = ""
var state_name: String = ""
var state_index: int = 0

var _phase: float = 0.0
var _radius: float = 3.0
var _speed: float = 0.3
var _anim: float = 0.0
var _talking: float = 0.0
var _parts: Dictionary = {}


func setup(p_terrain: StrategyTerrain, p_home: Vector3, p_role: StringName,
		p_name: String, p_settlement: String, p_state: String, p_state_index: int,
		p_cloth_color: Color, seed_int: int) -> void:
	terrain = p_terrain
	home = p_home
	role = p_role
	display_name = p_name
	settlement_name = p_settlement
	state_name = p_state
	state_index = p_state_index
	_phase = float(seed_int % 628) / 100.0
	_radius = 2.4 + float((seed_int / 7) % 26) / 10.0
	_speed = 0.18 + float(seed_int % 9) / 50.0
	_build_visual(p_cloth_color)
	position = home
	_tick(0.0)


func role_title() -> String:
	match role:
		&"elder":
			return "Старейшина"
		&"merchant":
			return "Торговец"
	return "Житель"


func interaction_prompt() -> String:
	return "[E] Говорить · %s (%s)" % [display_name, role_title()]


func talk() -> void:
	_talking = 2.2


func _build_visual(cloth_color: Color) -> void:
	var skin: ShaderMaterial = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "CHARACTERS/skin_tan_01.png", Color(0.95, 0.78, 0.62),
		{"rim_strength": 0.16, "roughness": 0.82})
	var cloth: ShaderMaterial = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "CHARACTERS/fabric_wool_01.png", cloth_color,
		{"rim_strength": 0.22, "roughness": 0.80})
	var accent: ShaderMaterial = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "CHARACTERS/leather_dark_01.png", Color(0.42, 0.32, 0.22),
		{"rim_strength": 0.14, "roughness": 0.84})
	var hair: ShaderMaterial = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "CHARACTERS/hair_black_01.png", Color(0.22, 0.18, 0.15),
		{"rim_strength": 0.10, "roughness": 0.9})
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.05, 0.05)
	dark.roughness = 0.9
	_parts = HumanoidBuilder.build(self, skin, cloth, accent, hair, dark, 0.95, role == &"elder")
	if role == &"elder":
		HumanoidBuilder.add_box(_parts["arm_r"], "Staff", Vector3(0.05, 1.10, 0.05),
			Vector3(0.02, -0.62, 0.02), accent)
	elif role == &"merchant":
		HumanoidBuilder.add_box(_parts["root"], "Satchel", Vector3(0.26, 0.28, 0.16),
			Vector3(0.20, 1.02, -0.18), accent)
	var label := Label3D.new()
	label.name = "NameLabel"
	label.text = "%s\n%s" % [display_name, role_title()]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 30
	label.pixel_size = 0.008
	label.outline_size = 8
	label.modulate = Color(1.0, 0.94, 0.82)
	label.outline_modulate = Color(0.03, 0.05, 0.08, 0.95)
	label.position = Vector3(0.0, 2.35, 0.0)
	add_child(label)


func _process(delta: float) -> void:
	_tick(delta)


func _tick(delta: float) -> void:
	if terrain == null:
		return
	_phase += delta * _speed
	_anim += delta * 4.0
	_talking = maxf(0.0, _talking - delta)
	var x: float = home.x + cos(_phase) * _radius
	var z: float = home.z + sin(_phase) * _radius
	position = Vector3(x, terrain.sample_height(x, z), z)
	rotation.y = atan2(-sin(_phase), cos(_phase))
	if _parts.is_empty():
		return
	var swing: float = sin(_anim) * 0.45
	_parts["leg_l"].rotation.x = swing
	_parts["leg_r"].rotation.x = -swing
	_parts["arm_l"].rotation.x = -swing * 0.7
	_parts["arm_r"].rotation.x = swing * 0.7
	if _talking > 0.0:
		var gesture: float = sin(_anim * 5.0)
		_parts["arm_r"].rotation.x = -0.9 + gesture * 0.35
		_parts["arm_r"].rotation.z = gesture * 0.35
		_parts["head"].rotation.y = gesture * 0.25
	else:
		_parts["arm_r"].rotation.z = 0.0
		_parts["head"].rotation.y = 0.0
	_parts["root"].position.y = absf(sin(_anim * 2.0)) * 0.025
