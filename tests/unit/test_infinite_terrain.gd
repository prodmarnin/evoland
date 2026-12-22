extends RefCounted
# Тесты InfiniteTerrain: потоковая генерация вне ядра, выгрузка, шов высот и вода.

func _make_world(seed: int = 2026) -> Array:
	var macro := MacroWorld.new(seed, 256, 256, 128, 46, 16)
	var terrain := StrategyTerrain.new()
	terrain.build(macro)
	var infinite := InfiniteTerrain.new()
	infinite.setup(terrain, seed)
	return [macro, terrain, infinite]


func test_streams_outside_core(t) -> bool:
	var pair := _make_world()
	var terrain: StrategyTerrain = pair[1]
	var infinite: InfiniteTerrain = pair[2]
	var center: Vector2 = terrain.world_size() * 0.5
	infinite.update_focus(center.x, center.y, 1000)
	t.gt(infinite.chunks.size(), 0, "вокруг ядра есть внешние чанки")
	t.eq(infinite.generated_count, infinite.chunks.size(), "счётчик чанков совпадает")
	for key: Vector2i in infinite.chunks.keys():
		t.eq(infinite.is_core_chunk(key), false, "чанк не дублирует ядро")
	t.eq(infinite.is_core_chunk(Vector2i(0, 0)), true, "чанк ядра распознан")
	t.eq(infinite.is_core_chunk(Vector2i(-1, 0)), false, "чанк за ядром распознан")
	var first: Node3D = infinite.chunks.values()[0]
	var surfaces: int = 0
	for child in first.get_children():
		if child is MeshInstance3D:
			surfaces += 1
	t.gt(surfaces, 0, "в чанке есть поверхности ландшафта")
	infinite.free()
	terrain.free()
	return true


func test_far_stream_and_unload(t) -> bool:
	var pair := _make_world()
	var terrain: StrategyTerrain = pair[1]
	var infinite: InfiniteTerrain = pair[2]
	infinite.update_focus(2000.0, -1500.0, 1000)
	t.gt(infinite.chunks.size(), 0, "дальние чанки созданы")
	var focus := Vector2i(floori(2000.0 / infinite.chunk_world_size()),
		floori(-1500.0 / infinite.chunk_world_size()))
	var first_keys: Array = infinite.chunks.keys()
	for key: Vector2i in first_keys:
		var d: Vector2i = key - focus
		t.check(absi(d.x) <= InfiniteTerrain.VIEW_RADIUS
			and absi(d.y) <= InfiniteTerrain.VIEW_RADIUS, "чанк в радиусе обзора")
	infinite.update_focus(9000.0, 9000.0, 1000)
	for key: Vector2i in first_keys:
		t.eq(infinite.chunks.has(key), false, "старый чанк выгружен")
	t.gt(infinite.chunks.size(), 0, "новые чанки созданы")
	infinite.free()
	terrain.free()
	return true


func test_height_seam_and_ocean(t) -> bool:
	var pair := _make_world()
	var terrain: StrategyTerrain = pair[1]
	var infinite: InfiniteTerrain = pair[2]
	var size: Vector2 = terrain.world_size()
	var edge_h: float = terrain.sample_height(size.x, size.y * 0.5)
	var outside_h: float = terrain.sample_height(size.x + 8.0, size.y * 0.5)
	var wild_h: float = terrain.sample_height(size.x + 400.0, size.y * 0.5)
	t.check(is_finite(outside_h), "высота за ядром конечна")
	t.check(absf(outside_h - edge_h) < 3.0,
		"шов у границы мягкий (%.2f vs %.2f)" % [edge_h, outside_h])
	var expected_wild: float = roundf(ProceduralWilds.height_at(
		2026, size.x + 400.0, size.y * 0.5) / StrategyTerrain.TERRACE_STEP) * StrategyTerrain.TERRACE_STEP
	t.almost_eq(wild_h, expected_wild, 0.0001, "далеко от ядра — чистый процедурный рельеф")
	t.almost_eq(terrain.sample_height(-200.0, -200.0),
		terrain.sample_height(-200.0, -200.0), 0.0001, "высота детерминирована")
	infinite.update_focus(1234.0, 5678.0, 0)
	var ocean: MeshInstance3D = infinite._ocean
	t.almost_eq(ocean.position.x, 1234.0, 0.001, "океан следует за фокусом X")
	t.almost_eq(ocean.position.z, 5678.0, 0.001, "океан следует за фокусом Z")
	t.check(ocean.material_override is ShaderMaterial, "океан использует водный шейдер")
	infinite.free()
	terrain.free()
	return true


func test_chunk_signals(t) -> bool:
	var pair := _make_world()
	var terrain: StrategyTerrain = pair[1]
	var infinite: InfiniteTerrain = pair[2]
	var generated: Array[Vector2i] = []
	var unloaded: Array[Vector2i] = []
	infinite.chunk_generated.connect(func(key: Vector2i, _origin: Vector3) -> void:
		generated.append(key))
	infinite.chunk_unloaded.connect(func(key: Vector2i) -> void:
		unloaded.append(key))
	infinite.update_focus(2000.0, 2000.0, 1000)
	t.eq(generated.size(), infinite.chunks.size(), "сигнал на каждый созданный чанк")
	t.eq(unloaded.size(), 0, "пока ничего не выгружено")
	infinite.update_focus(9000.0, 9000.0, 1000)
	t.gt(unloaded.size(), 0, "выгрузка сообщает о себе сигналом")
	infinite.free()
	terrain.free()
	return true
