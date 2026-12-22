extends RefCounted
# Тесты StrategyCamera: панорама/зум/поворот в пределах карты, сериализация состояния.

func _make_terrain(seed: int = 2026) -> StrategyTerrain:
	var macro := MacroWorld.new(seed, 256, 256, 128, 46, 16)
	var terrain := StrategyTerrain.new()
	terrain.build(macro)
	return terrain

func test_camera_bounds_and_moves(t) -> bool:
	var terrain := _make_terrain(2026)
	var camera := StrategyCamera.new()
	camera.setup(terrain)
	var size: Vector2 = terrain.world_size()
	t.check(camera.focus.x > 0.0 and camera.focus.x < size.x, "фокус внутри карты по X")
	t.check(camera.focus.y > 0.0 and camera.focus.y < size.y, "фокус внутри карты по Y")
	t.check(camera.camera != null, "Camera3D создана")
	var before: Vector2 = camera.focus
	camera.move_target(Vector2(10.0, -5.0))
	t.almost_eq(camera.focus.x, before.x + 10.0, 0.001, "move_target сдвигает X")
	t.almost_eq(camera.focus.y, before.y - 5.0, 0.001, "move_target сдвигает Y")
	camera.move_target(Vector2(-99999.0, -99999.0))
	t.check(camera.focus.x >= 0.0 and camera.focus.y >= 0.0, "фокус не уходит левее/выше карты")
	camera.move_target(Vector2(99999.0, 99999.0))
	t.check(camera.focus.x <= size.x and camera.focus.y <= size.y, "фокус не уходит правее/ниже карты")
	camera.set_focus_cell(Vector2i(3, 4))
	var center: Vector3 = terrain.cell_center_world(Vector2i(3, 4))
	t.almost_eq(camera.focus.x, center.x, 0.001, "set_focus_cell X")
	t.almost_eq(camera.focus.y, center.z, 0.001, "set_focus_cell Z")
	var d0: float = camera.distance
	camera.zoom_by(0.5)
	t.almost_eq(camera.distance, maxf(d0 * 0.5, StrategyCamera.MIN_DISTANCE), 0.001, "зум приближает и ограничен")
	camera.zoom_by(100.0)
	t.almost_eq(camera.distance, StrategyCamera.MAX_DISTANCE, 0.001, "зум ограничен максимумом")
	camera.rotate_by(45.0, 100.0)
	t.check(camera.pitch_deg <= StrategyCamera.MAX_PITCH, "наклон ограничен")
	t.almost_eq(camera.yaw_deg, 80.0, 0.001, "поворот меняет yaw")
	camera.rotate_by(-200.0, -100.0)
	t.check(camera.pitch_deg >= StrategyCamera.MIN_PITCH, "наклон не ниже минимума")
	t.check(camera.yaw_deg >= 0.0 and camera.yaw_deg < 360.0, "yaw нормализован в [0,360)")
	camera.free()
	terrain.free()
	return true

func test_camera_state_roundtrip(t) -> bool:
	var macro := MacroWorld.new(2026, 256, 256, 128, 46, 16)
	var terrain := StrategyTerrain.new()
	terrain.build(macro)
	var camera := StrategyCamera.new()
	camera.setup(terrain)
	camera.set_focus_cell(Vector2i(5, 6))
	camera.zoom_by(0.8)
	camera.rotate_by(30.0, -5.0)
	var state: Dictionary = camera.get_state()
	var restored := StrategyCamera.new()
	restored.apply_state(state)
	for key in ["focus_x", "focus_z", "distance", "yaw_deg", "pitch_deg"]:
		t.almost_eq(float(restored.get_state()[key]), float(state[key]), 0.001, "состояние камеры %s" % key)
	restored.free()
	camera.free()
	terrain.free()
	return true
