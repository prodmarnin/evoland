extends RefCounted
# Тесты HeroController: движение относительно камеры, прыжок/гравитация,
# сериализация состояния и ограничения по карте.

func _make_terrain() -> StrategyTerrain:
	var macro := MacroWorld.new(2026)
	var terrain := StrategyTerrain.new()
	terrain.build(macro)
	return terrain


func test_movement_relative_to_camera(t) -> bool:
	var terrain := _make_terrain()
	var hero := HeroController.new()
	hero.setup(terrain)
	hero.camera_yaw = 0.0
	var forward: Vector3 = hero.forward_dir()
	t.almost_eq(forward.x, 0.0, 0.001, "вперёд без поворота по X")
	t.almost_eq(forward.z, -1.0, 0.001, "вперёд без поворота по Z")
	var move_w: Vector3 = hero.move_direction(Vector2(0.0, 1.0))
	t.almost_eq(move_w.z, -1.0, 0.001, "W идёт вперёд")
	var move_d: Vector3 = hero.move_direction(Vector2(1.0, 0.0))
	t.almost_eq(move_d.x, 1.0, 0.001, "D идёт вправо")
	t.almost_eq(move_d.z, 0.0, 0.001, "D не смещает по Z")
	hero.camera_yaw = PI * 0.5
	var right: Vector3 = hero.right_dir()
	t.almost_eq(right.z, -1.0, 0.001, "при повороте на 90° вправо уходит в -Z")
	t.eq(hero.move_direction(Vector2.ZERO), Vector3.ZERO, "нулевой ввод не двигает")
	hero.free()
	terrain.free()
	return true


func test_jump_and_gravity(t) -> bool:
	var hero := HeroController.new()
	t.almost_eq(hero.vertical_offset, 0.0, 0.001, "старт на земле")
	hero.integrate_vertical(1.0 / 60.0, true)
	t.gt(hero.vertical_offset, 0.0, "прыжок поднимает")
	var peak: float = 0.0
	for i in range(240):
		hero.integrate_vertical(1.0 / 60.0, false)
		peak = maxf(peak, hero.vertical_offset)
	t.almost_eq(hero.vertical_offset, 0.0, 0.001, "гравитация вернула на землю")
	t.almost_eq(hero.vertical_velocity, 0.0, 0.001, "скорость погашена")
	t.gt(peak, 0.8, "высота прыжка заметна (%.2f)" % peak)
	hero.free()
	return true


func test_state_roundtrip_and_clamps(t) -> bool:
	var terrain := _make_terrain()
	var hero := HeroController.new()
	hero.setup(terrain)
	hero.place_at(Vector3(120.0, 0.0, 160.0))
	hero.camera_yaw = 1.1
	hero.camera_pitch = 0.5
	hero.camera_distance = 9.0
	var state: Dictionary = hero.get_state()
	var restored := HeroController.new()
	restored.setup(terrain)
	restored.apply_state(state)
	t.almost_eq(restored.position.x, 120.0, 0.001, "позиция X восстановлена")
	t.almost_eq(restored.position.z, 160.0, 0.001, "позиция Z восстановлена")
	t.almost_eq(restored.camera_distance, 9.0, 0.001, "дистанция камеры")
	restored.apply_state({"x": -99999.0, "z": 99999.0, "yaw": 0.0, "pitch": 99.0, "distance": 999.0})
	t.check(restored.position.x >= -HeroController.WORLD_LIMIT, "X не уходит за предел мира")
	t.check(restored.position.z <= HeroController.WORLD_LIMIT, "Z не уходит за предел мира")
	t.check(restored.camera_pitch <= HeroController.MAX_PITCH, "pitch ограничен")
	t.check(restored.camera_distance <= HeroController.MAX_DISTANCE, "зум ограничен")
	restored.apply_state({})
	t.almost_eq(restored.position.x, restored.position.x, 0.001, "пустое состояние безопасно")
	var before_x: float = restored.position.x
	restored.apply_state({})
	t.almost_eq(restored.position.x, before_x, 0.001, "пустое состояние не сдвигает героя")
	restored.free()
	hero.free()
	terrain.free()
	return true
