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

	if game.civilization == null or game.civilization.state_order.is_empty():
		_fail("в стартовом мире нет государств после 180 месяцев")
	if game.terrain == null or game.terrain.tree_count <= 0:
		_fail("ландшафт/деревья не построены")
	if game.fauna == null or game.fauna.get_group_count() <= 0:
		_fail("фауна не создана")
	print("Input smoke: w=%.2f s=%.2f d=%.2f a=%.2f ru=%.2f ru_phys=%.2f yaw_delta=%.2f trees=%d fauna=%d failures=%d" % [
		w_dot, s_dot, d_dot, a_dot, ru_dot, ru_phys_dot, yaw_delta,
		game.terrain.tree_count, game.fauna.get_group_count(), failures,
	])
	game.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
