extends RefCounted
# Интеграционный тест ChunkStreamer: синхронная/асинхронная загрузка, правки, выгрузка, shutdown.

func _make_streamer(t) -> Array:
	var registry := BlockRegistry.new()
	if not registry.load_from_dir("res://data/blocks"):
		t.fail("реестр блоков не загружен")
		return []
	var macro := MacroWorld.new(2026)
	var world := VoxelWorld.new(macro, registry)
	var streamer := ChunkStreamer.new()
	streamer.configure(world, null, null, 1, 1)
	return [macro, registry, world, streamer]

func test_sync_load_and_edit(t) -> bool:
	var setup = _make_streamer(t)
	if setup.is_empty():
		return false
	var macro: MacroWorld = setup[0]
	var registry: BlockRegistry = setup[1]
	var world: VoxelWorld = setup[2]
	var streamer: ChunkStreamer = setup[3]
	var spawn := macro.find_spawn()
	var coord := Vector2i(spawn.x / 16, spawn.z / 16)
	t.eq(streamer.load_column_now(coord.x, coord.y), true, "sync-загрузка колонки")
	t.eq(streamer.get_loaded_count(), 1, "одна загруженная колонка")
	t.eq(streamer.is_coord_loaded(coord), true, "is_coord_loaded")
	t.eq(world.has_column(coord.x, coord.y), true, "колонка есть в VoxelWorld")
	var node := streamer.get_column_node(coord)
	t.check(node != null, "нода колонки создана")
	t.gt(node.get_child_count(), 0, "у ноды есть MeshInstance3D/StaticBody3D")
	t.check(streamer.has_mesh(coord), "меш создан")
	# Правка блока обновляет мир и меш без падения.
	var pos := Vector3i(spawn.x, macro.height - 1, spawn.z)
	t.eq(streamer.apply_edit(pos, registry.get_id(&"stone")), &"", "правка через streamer")
	t.eq(world.get_block(pos), registry.get_id(&"stone"), "блок изменён в мире")
	t.eq(streamer.apply_edit(pos, registry.get_id(&"bedrock")), &"bedrock", "запрет bedrock")
	# Выгрузка
	streamer.unload_column(coord)
	t.eq(streamer.get_loaded_count(), 0, "колонка выгружена")
	t.eq(world.has_column(coord.x, coord.y), false, "колонка выгружена из VoxelWorld")
	streamer.shutdown()
	streamer.free()
	return true

func test_async_loading_radius_one_and_shutdown(t) -> bool:
	var setup = _make_streamer(t)
	if setup.is_empty():
		return false
	var macro: MacroWorld = setup[0]
	var world: VoxelWorld = setup[2]
	var streamer: ChunkStreamer = setup[3]
	var spawn := macro.find_spawn()
	streamer.set_target_position(Vector3(float(spawn.x), float(spawn.y), float(spawn.z)))
	streamer.view_radius = 1
	streamer.collision_radius = 1
	var started := Time.get_ticks_msec()
	while streamer.get_loaded_count() < 9 and Time.get_ticks_msec() - started < 15000:
		streamer.tick_streamer()
		OS.delay_msec(2)
	var elapsed := Time.get_ticks_msec() - started
	t.gt(streamer.get_loaded_count(), 0, "асинхронно загружены колонки за %d мс" % elapsed)
	t.eq(streamer.get_loaded_count(), 9, "радиус 1 загружает 9 колонок (за %d мс)" % elapsed)
	t.eq(streamer.get_pending_count(), 0, "все задачи завершены")
	var target_coord := streamer.get_target_cell()
	t.eq(streamer.is_coord_loaded(target_coord), true, "центральная колонка загружена")
	# Смена цели выгружает дальние колонки.
	streamer.set_target_position(Vector3(float(spawn.x + 16 * 5), float(spawn.y), float(spawn.z)))
	streamer.tick_streamer()
	var far_old := target_coord
	t.eq(streamer.is_coord_loaded(far_old), false, "дальняя колонка выгружена при уходе игрока")
	streamer.shutdown()
	t.eq(streamer.get_pending_count(), 0, "shutdown ждёт задачи")
	t.eq(streamer.get_loaded_count(), 0, "shutdown освобождает загруженные")
	streamer.free()
	return true
