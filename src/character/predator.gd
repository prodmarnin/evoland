class_name Predator
extends Node3D
# Хищник живого мира: бродит у логова, преследует активного героя, кусает в
# радиусе атаки. После смерти возрождается через RESPAWN_TIME.

signal attacked_hero(damage: float)

const MAX_HP: float = 34.0
const AGGRO_RANGE: float = 15.0
const ATTACK_RANGE: float = 2.3
const ATTACK_COOLDOWN: float = 1.3
const CHASE_SPEED: float = 4.8
const WANDER_RADIUS: float = 7.0
const WANDER_SPEED: float = 1.2
const RESPAWN_TIME: float = 30.0
const DAMAGE: float = 7.0
const CHARACTER_SHADER: String = "res://assets/shaders/character.gdshader"

var terrain: StrategyTerrain = null
var home: Vector3 = Vector3.ZERO
var hero: HeroController = null
var hp: float = MAX_HP
var alive: bool = true
var respawn_timer: float = 0.0
var attack_cooldown: float = 0.0

var _phase: float = 0.0
var _anim: float = 0.0
var _hit_timer: float = 0.0
var _lunge: float = 0.0
var _legs: Array[Node3D] = []
var _body: Node3D = null
var _head: MeshInstance3D = null
var _tail: MeshInstance3D = null


func setup(p_terrain: StrategyTerrain, p_home: Vector3, p_hero: HeroController, seed_int: int) -> void:
	terrain = p_terrain
	home = p_home
	hero = p_hero
	_phase = float(seed_int % 628) / 100.0
	_build_visual()
	position = home
	if terrain != null:
		position.y = terrain.sample_height(home.x, home.z)


func is_alive() -> bool:
	return alive


func take_hit(amount: float) -> bool:
	if not alive or amount <= 0.0:
		return false
	hp = maxf(0.0, hp - amount)
	_hit_timer = 0.22
	if hp <= 0.0:
		alive = false
		respawn_timer = RESPAWN_TIME
		visible = false
		return true
	return false


func attack_distance_to_hero() -> float:
	if hero == null:
		return INF
	var to_hero: Vector3 = hero.position - position
	to_hero.y = 0.0
	return to_hero.length()


func _respawn() -> void:
	alive = true
	hp = MAX_HP
	visible = true
	attack_cooldown = 0.0
	position = home
	if terrain != null:
		position.y = terrain.sample_height(home.x, home.z)


func _build_visual() -> void:
	var fur: ShaderMaterial = MaterialLibrary.make_shader_material(
		CHARACTER_SHADER, "CREATURES/wolf_fur_01.png", Color(0.36, 0.38, 0.42),
		{"rim_strength": 0.30, "roughness": 0.86})
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.05, 0.06)
	dark.roughness = 0.9
	_body = Node3D.new()
	_body.name = "WolfBody"
	add_child(_body)
	var torso := HumanoidBuilder.add_box(_body, "Torso", Vector3(0.90, 0.70, 1.30),
		Vector3(0.0, 0.85, 0.0), fur)
	torso.rotation_degrees = Vector3.ZERO
	_head = HumanoidBuilder.add_box(_body, "Head", Vector3(0.50, 0.44, 0.52),
		Vector3(0.0, 1.02, 0.82), fur)
	_head.rotation_degrees = Vector3.ZERO
	HumanoidBuilder.add_box(_body, "Snout", Vector3(0.20, 0.16, 0.30),
		Vector3(0.0, 0.98, 1.12), fur)
	HumanoidBuilder.add_box(_body, "EyeL", Vector3(0.05, 0.04, 0.03),
		Vector3(-0.11, 1.10, 1.02), dark)
	HumanoidBuilder.add_box(_body, "EyeR", Vector3(0.05, 0.04, 0.03),
		Vector3(0.11, 1.10, 1.02), dark)
	for sx in [-1.0, 1.0]:
		var ear := HumanoidBuilder.add_box(_body, "Ear", Vector3(0.12, 0.26, 0.10),
			Vector3(sx * 0.16, 1.28, 0.80), fur)
		ear.rotation_degrees = Vector3(0.0, 0.0, sx * -14.0)
	_tail = HumanoidBuilder.add_box(_body, "Tail", Vector3(0.12, 0.12, 0.60),
		Vector3(0.0, 0.98, -0.78), fur)
	_tail.rotation_degrees = Vector3(-58.0, 0.0, 0.0)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var leg := Node3D.new()
			leg.name = "Leg"
			leg.position = Vector3(sx * 0.26, 0.62, sz * 0.42)
			add_child(leg)
			HumanoidBuilder.add_box(leg, "LegMesh", Vector3(0.14, 0.60, 0.14),
				Vector3(0.0, -0.30, 0.0), fur)
			_legs.append(leg)


func _process(delta: float) -> void:
	if terrain == null or _body == null:
		return
	_hit_timer = maxf(0.0, _hit_timer - delta)
	_body.visible = _hit_timer <= 0.0 or fmod(_hit_timer * 24.0, 2.0) < 1.0
	if not alive:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			_respawn()
		return
	if hero == null:
		return
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	var to_hero: Vector3 = hero.position - position
	to_hero.y = 0.0
	var distance: float = to_hero.length()
	var chasing: bool = hero.active and distance < AGGRO_RANGE
	if chasing:
		if distance > ATTACK_RANGE:
			var step: Vector3 = to_hero.normalized() * CHASE_SPEED * delta
			position.x += step.x
			position.z += step.z
		elif attack_cooldown <= 0.0:
			attack_cooldown = ATTACK_COOLDOWN
			_lunge = 1.0
			attacked_hero.emit(DAMAGE)
		if distance > 0.001:
			rotation.y = lerp_angle(rotation.y, atan2(to_hero.x, to_hero.z), minf(1.0, delta * 8.0))
		_anim += delta * 11.0
	else:
		_phase += delta * 0.5
		var target := Vector3(home.x + cos(_phase) * WANDER_RADIUS, 0.0,
			home.z + sin(_phase) * WANDER_RADIUS)
		var dx: float = target.x - position.x
		var dz: float = target.z - position.z
		if absf(dx) + absf(dz) > 0.001:
			position.x = move_toward(position.x, target.x, WANDER_SPEED * delta)
			position.z = move_toward(position.z, target.z, WANDER_SPEED * delta)
			rotation.y = lerp_angle(rotation.y, atan2(dx, dz), minf(1.0, delta * 4.0))
		_anim += delta * 3.5
	position.y = terrain.sample_height(position.x, position.z)
	var swing: float = sin(_anim) * (0.65 if chasing else 0.30)
	for i in range(_legs.size()):
		_legs[i].rotation.x = swing if i % 2 == 0 else -swing
	if _tail != null:
		_tail.rotation.y = sin(_anim * 2.0) * 0.25
	if _head != null:
		_head.rotation.x = sin(_anim * 1.5) * 0.08
	if _lunge > 0.0:
		_lunge = maxf(0.0, _lunge - delta * 4.0)
		_body.position.z = sin((1.0 - _lunge) * PI) * 0.30
	else:
		_body.position.z = 0.0
