extends SceneTree
# Headless smoke управления: обзорная камера двигается WASD (EN/RU),
# поворачивается Q/E; проверка физического и кириллического keycode.

var failures: int = 0

func _fail(message: String) -> void:
	failures += 1
	print("FAIL %s" % message)

func _send_key(keycode: int, physical: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = physical
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await process_frame
	await process_frame

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

func _move_test(camera: StrategyCamera, keycode: int, physical: int, frames: int = 24) -> Vector2:
	var start: Vector2 = camera.focus
	var yaw: float = camera.yaw_deg
	await _send_key(keycode, physical, true)
	for i in range(frames):
		await process_frame
	await _send_key(keycode, physical, false)
	await _frames(2)
	var delta: Vector2 = camera.focus - start
	camera.rotate_by(yaw - camera.yaw_deg, 0.0)
	return delta

func _initialize() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	await _frames(4)
	if game.camera_rig == null:
		_fail("камера StrategyCamera не создана")
		quit(1)
		return
	var camera: StrategyCamera = game.camera_rig
	var yaw_rad: float = deg_to_rad(camera.yaw_deg)
	var forward := Vector2(-sin(yaw_rad), -cos(yaw_rad))
	var right := Vector2(cos(yaw_rad), -sin(yaw_rad))

	var dw: Vector2 = await _move_test(camera, KEY_W, KEY_W)
	var ds: Vector2 = await _move_test(camera, KEY_S, KEY_S)
	var dd: Vector2 = await _move_test(camera, KEY_D, KEY_D)
	var da: Vector2 = await _move_test(camera, KEY_A, KEY_A)
	var dru: Vector2 = await _move_test(camera, 0x446, 0)
	var dru_phys: Vector2 = await _move_test(camera, 0x446, KEY_W)

	var w_dot: float = dw.dot(forward)
	var s_dot: float = ds.dot(forward)
	var d_dot: float = dd.dot(right)
	var a_dot: float = da.dot(right)
	var ru_dot: float = dru.dot(forward)
	var ru_phys_dot: float = dru_phys.dot(forward)
	if w_dot <= 0.5:
		_fail("W не двигает камеру вперёд (%.2f)" % w_dot)
	if s_dot >= -0.5:
		_fail("S не двигает камеру назад (%.2f)" % s_dot)
	if d_dot <= 0.5:
		_fail("D не двигает камеру вправо (%.2f)" % d_dot)
	if a_dot >= -0.5:
		_fail("A не двигает камеру влево (%.2f)" % a_dot)
	if ru_dot <= 0.5:
		_fail("русская раскладка (keycode ц) не двигает камеру (%.2f)" % ru_dot)
	if ru_phys_dot <= 0.5:
		_fail("русская раскладка (physical W + keycode ц) не двигает камеру (%.2f)" % ru_phys_dot)

	var yaw_before: float = camera.yaw_deg
	await _send_key(KEY_Q, KEY_Q, true)
	await _frames(12)
	await _send_key(KEY_Q, KEY_Q, false)
	await _frames(2)
	var yaw_delta: float = camera.yaw_deg - yaw_before
	if absf(yaw_delta) < 1.0:
		_fail("Q не поворачивает камеру (delta=%.2f)" % yaw_delta)
	var dist_before: float = camera.distance
	camera.zoom_by(0.8)
	if absf(camera.distance - dist_before * 0.8) > 0.01:
		_fail("zoom_by не изменил дистанцию")
	camera.zoom_by(1.0 / 0.8)

	var hero_moved: float = 0.0
	var wilds_chunks: int = 0
	var wilds_props: int = 0
	await _send_key(KEY_F, KEY_F, true)
	await _send_key(KEY_F, KEY_F, false)
	await _frames(2)
	if not game.hero_mode:
		_fail("F не включает режим героя")
	elif game.hero == null or game.hero_state == null:
		_fail("герой не создан")
	else:
		var hero: HeroController = game.hero
		var start: Vector3 = hero.position
		await _send_key(KEY_W, KEY_W, true)
		await _frames(24)
		await _send_key(KEY_W, KEY_W, false)
		hero_moved = Vector2(hero.position.x - start.x, hero.position.z - start.z).length()
		if hero_moved < 0.5:
			_fail("W не двигает героя (%.2f)" % hero_moved)
		await _send_key(KEY_SPACE, KEY_SPACE, true)
		await _frames(4)
		await _send_key(KEY_SPACE, KEY_SPACE, false)
		if hero.vertical_offset <= 0.0:
			_fail("Space не поднимает героя в прыжке")
		if game.resource_nodes.is_empty():
			_fail("нет добываемых ресурсов")
		else:
			var node: ResourceNode = game.resource_nodes[0]
			hero.place_at(node.position)
			var total_before: int = game.hero_state.resource_count(&"wood") \
				+ game.hero_state.resource_count(&"stone")
			await _send_key(KEY_E, KEY_E, true)
			await _send_key(KEY_E, KEY_E, false)
			await _frames(2)
			var total_after: int = game.hero_state.resource_count(&"wood") \
				+ game.hero_state.resource_count(&"stone")
			if total_after <= total_before:
				_fail("E не добывает ресурс")
		if game.predators.is_empty():
			_fail("нет хищников")
		else:
			var predator: Predator = game.predators[0]
			hero.place_at(predator.position + Vector3(2.0, 0.0, 0.0))
			var to_pred: Vector3 = predator.position - hero.position
			hero.camera_yaw = atan2(-to_pred.x, -to_pred.z)
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			click.position = Vector2(640.0, 360.0)
			Input.parse_input_event(click)
			Input.flush_buffered_events()
			await _frames(3)
			if predator.hp >= Predator.MAX_HP:
				_fail("ЛКМ не наносит урон хищнику")
		if game.infinite_terrain != null:
			hero.place_at(Vector3(-1200.0, 0.0, -1200.0))
			await _frames(20)
			wilds_chunks = game.infinite_terrain.chunks.size()
			if wilds_chunks <= 0:
				_fail("бесконечные внешние чанки не созданы")
			for props in game._wilds_props.values():
				var prop_list: Array = props
				wilds_props += prop_list.size()
			if wilds_props <= 0:
				_fail("во внешних землях нет ресурсов/хищников")
			if not is_finite(hero.position.y):
				_fail("высота героя во внешних землях не конечна")
		await _send_key(KEY_F, KEY_F, true)
		await _send_key(KEY_F, KEY_F, false)
		await _frames(2)
		if game.hero_mode:
			_fail("F не выключает режим героя")

	if game.audio == null:
		_fail("аудиослой не создан")
	if game.civilization == null or game.civilization.state_order.is_empty():
		_fail("в стартовом мире нет государств после 180 месяцев")
	if game.terrain == null or game.terrain.tree_count <= 0:
		_fail("ландшафт/деревья не построены")
	if game.fauna == null or game.fauna.get_group_count() <= 0:
		_fail("фауна не создана")
	var villagers: int = game.villagers.size()
	var resources: int = game.resource_nodes.size()
	var beasts: int = game.predators.size()
	if villagers <= 0:
		_fail("жители поселений не созданы")
	if resources <= 0:
		_fail("ресурсные узлы не созданы")
	if beasts <= 0:
		_fail("хищники не созданы")
	print("Input smoke: w=%.2f s=%.2f d=%.2f a=%.2f ru=%.2f ru_phys=%.2f yaw_delta=%.2f trees=%d fauna=%d hero_moved=%.2f villagers=%d resources=%d predators=%d wilds_chunks=%d wilds_props=%d failures=%d" % [
		w_dot, s_dot, d_dot, a_dot, ru_dot, ru_phys_dot, yaw_delta,
		game.terrain.tree_count, game.fauna.get_group_count(), hero_moved,
		villagers, resources, beasts, wilds_chunks, wilds_props, failures,
	])
	game.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
