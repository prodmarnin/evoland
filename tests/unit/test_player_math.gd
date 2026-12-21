extends RefCounted
# Тесты вспомогательной математики PlayerController: позиция блока по попаданию луча.

func test_break_and_place_on_plus_x_face(t) -> bool:
	var hit := Vector3(1.0, 0.5, 0.5)
	var normal := Vector3(1, 0, 0)
	var ray_dir := Vector3(-1, 0, 0)
	t.eq(PlayerController.resolve_block_pos(hit, normal, ray_dir, false), Vector3i(0, 0, 0), "разрушаемый блок внутри")
	t.eq(PlayerController.resolve_block_pos(hit, normal, ray_dir, true), Vector3i(1, 0, 0), "блок для установки снаружи")
	return true

func test_set_ui_blocked(t) -> bool:
	var player := PlayerController.new()
	player.set_ui_blocked(true)
	t.eq(player.ui_blocked, true, "флаг ui_blocked установлен")
	t.eq(player.is_physics_processing(), false, "физика персонажа заблокирована")
	t.eq(player.is_processing_unhandled_input(), false, "ввод персонажа заблокирован")
	player.set_ui_blocked(false)
	t.eq(player.ui_blocked, false, "флаг ui_blocked снят")
	t.eq(player.is_physics_processing(), true, "физика персонажа включена")
	t.eq(player.is_processing_unhandled_input(), true, "ввод персонажа включён")
	player.free()
	return true

func test_top_face_and_flipped_normal(t) -> bool:
	var hit := Vector3(0.5, 11.0, 0.5)
	var ray_dir := Vector3(0, -1, 0)
	t.eq(PlayerController.resolve_block_pos(hit, Vector3(0, 1, 0), ray_dir, false), Vector3i(0, 10, 0), "пол верхней грани")
	t.eq(PlayerController.resolve_block_pos(hit, Vector3(0, 1, 0), ray_dir, true), Vector3i(0, 11, 0), "блок над верхней гранью")
	# Перевёрнутая нормаль коллизии не должна ломать логику.
	t.eq(PlayerController.resolve_block_pos(hit, Vector3(0, -1, 0), ray_dir, false), Vector3i(0, 10, 0), "перевёрнутая нормаль: пол")
	t.eq(PlayerController.resolve_block_pos(hit, Vector3(0, -1, 0), ray_dir, true), Vector3i(0, 11, 0), "перевёрнутая нормаль: установка")
	return true
