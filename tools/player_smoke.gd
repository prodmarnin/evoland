extends SceneTree
# Headless smoke управления: персонаж стоит на земле, WASD двигает его,
# включая русскую раскладку (физическая W + кириллический keycode / только keycode).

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
	await physics_frame
	await process_frame

func _physics_frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func _initialize() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await _physics_frames(90)
	var player = game.player
	if not player.is_on_floor():
		_fail("игрок не стоит на полу после 90 физических кадров (y=%.2f)" % player.global_position.y)
	var moved_w: float = await _test_move(player, KEY_W, KEY_W, "W")
	var moved_s: float = await _test_move(player, KEY_S, KEY_S, "S")
	var moved_a: float = await _test_move(player, KEY_A, KEY_A, "A")
	var moved_d: float = await _test_move(player, KEY_D, KEY_D, "D")
	var moved_ru: float = await _test_move(player, 0x446, 0, "RU-only W(ц)")
	var moved_ru_phys: float = await _test_move(player, 0x446, KEY_W, "RU-layout W")
	# Проверяем знаки смещений для yaw=0: W/S по Z, A/D по X.
	var w_sign: bool = moved_w < -0.5
	var s_sign: bool = moved_s > 0.5
	var a_sign: bool = moved_a < -0.5
	var d_sign: bool = moved_d > 0.5
	if not w_sign:
		_fail("W не двигает вперёд (dz=%.2f)" % moved_w)
	if not s_sign:
		_fail("S не двигает назад (dz=%.2f)" % moved_s)
	if not a_sign:
		_fail("A не двигает влево (dx=%.2f)" % moved_a)
	if not d_sign:
		_fail("D не двигает вправо (dx=%.2f)" % moved_d)
	if moved_ru > -0.5:
		_fail("русская раскладка (keycode ц без physical) не двигает вперёд (dz=%.2f)" % moved_ru)
	if moved_ru_phys > -0.5:
		_fail("русская раскладка (physical W + keycode ц) не двигает вперёд (dz=%.2f)" % moved_ru_phys)
	if not player.is_on_floor():
		_fail("игрок потерял пол после движения (y=%.2f)" % player.global_position.y)
	print("Player smoke: floor=%s w=%.2f s=%.2f a=%.2f d=%.2f ru_only=%.2f ru_layout=%.2f failures=%d" % [
		str(player.is_on_floor()), moved_w, moved_s, moved_a, moved_d, moved_ru, moved_ru_phys, failures])
	game.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func _test_move(player, keycode: int, physical: int, label: String) -> float:
	# Сценарий: нажать клавишу, подождать 30 физических кадров, отпустить.
	await _send_key(keycode, physical, true)
	var start: Vector3 = player.global_position
	await _physics_frames(30)
	await _send_key(keycode, physical, false)
	await _physics_frames(5)
	var delta: Vector3 = player.global_position - start
	if label == "W" or label.begins_with("RU"):
		return delta.z
	if label == "S":
		return delta.z
	return delta.x
