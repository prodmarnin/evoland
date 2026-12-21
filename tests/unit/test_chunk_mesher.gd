extends RefCounted
# Тесты ChunkMesher: face culling, вершины/нормали/цвета/индексы, границы padded.

func _colors(t) -> Dictionary:
	var registry := BlockRegistry.new()
	if not registry.load_from_dir("res://data/blocks"):
		t.fail("реестр не загружен")
		return {}
	var colors: Dictionary = {}
	for numeric_id in registry.all_numeric_ids():
		colors[numeric_id] = registry.get_color(numeric_id)
	return colors

func _empty_padded() -> PackedByteArray:
	var padded := PackedByteArray()
	padded.resize(ChunkGenerator.PADDED_SIZE * ChunkGenerator.PADDED_SIZE * 128)
	padded.fill(0)
	return padded

func _put_block(padded: PackedByteArray, lx_pad: int, y: int, lz_pad: int, block_id: int) -> void:
	padded[ChunkGenerator.padded_index(lx_pad, y, lz_pad)] = block_id & 0xFF

func test_empty_column(t) -> bool:
	var colors := _colors(t)
	var data := ChunkMesher.build_mesh_data(_empty_padded(), 128, colors)
	t.eq(data["face_count"], 0, "0 граней")
	t.eq(data["vertices"].size(), 0, "0 вершин")
	t.eq(data["indices"].size(), 0, "0 индексов")
	return true

func test_single_block_has_six_faces(t) -> bool:
	var colors := _colors(t)
	var stone := 1
	var padded := _empty_padded()
	# Центральный блок: lx=8, y=10, lz=8 -> padded (9, 10, 9).
	_put_block(padded, 9, 10, 9, stone)
	var data := ChunkMesher.build_mesh_data(padded, 128, colors)
	t.eq(data["face_count"], 6, "6 граней")
	t.eq(data["vertices"].size(), 24, "24 вершины")
	t.eq(data["normals"].size(), 24, "24 нормали")
	t.eq(data["colors"].size(), 24, "24 цвета")
	t.eq(data["indices"].size(), 36, "36 индексов")
	t.eq(data["triangle_count"], 12, "12 треугольников")
	var expected_color: Color = colors[stone]
	for i in range(24):
		t.eq(data["colors"][i], expected_color, "цвет вершины %d" % i)
	var seen_normals := {}
	for n in data["normals"]:
		seen_normals[n] = true
		t.almost_eq(Vector3(n).length(), 1.0, 0.0001, "нормаль единичной длины")
	t.eq(seen_normals.size(), 6, "шесть разных нормалей")
	for idx in data["indices"]:
		t.check(idx >= 0 and idx < data["vertices"].size(), "индекс в диапазоне")
	for v in data["vertices"]:
		t.check(v.x >= 0.0 and v.x <= 17.0 and v.y >= 0.0 and v.y <= 11.0 and v.z >= 0.0 and v.z <= 17.0, "вершина в локальных границах")
	return true

func test_adjacent_blocks_cull_shared_face(t) -> bool:
	var colors := _colors(t)
	var padded := _empty_padded()
	_put_block(padded, 9, 10, 9, 1)   # блок (8,10,8)
	_put_block(padded, 10, 10, 9, 1)  # блок (9,10,8) — сосед по +X
	var data := ChunkMesher.build_mesh_data(padded, 128, colors)
	t.eq(data["face_count"], 10, "10 граней у двух соседних блоков")
	t.eq(data["vertices"].size(), 40, "40 вершин")
	t.eq(data["indices"].size(), 60, "60 индексов")
	return true

func test_padded_neighbor_culls_boundary_face(t) -> bool:
	var colors := _colors(t)
	# Блок на левой границе чанка lx=0 -> padded lx=1; сосед слева padded lx=0.
	var padded := _empty_padded()
	_put_block(padded, 1, 10, 6, 1)
	_put_block(padded, 0, 10, 6, 1)
	var data_left := ChunkMesher.build_mesh_data(padded, 128, colors)
	t.eq(data_left["face_count"], 5, "грань -X скрыта соседом из padded")

	# Блок на правой границе lx=15 -> padded lx=16; сосед справа padded lx=17.
	var padded2 := _empty_padded()
	_put_block(padded2, 16, 10, 6, 1)
	_put_block(padded2, 17, 10, 6, 1)
	var data_right := ChunkMesher.build_mesh_data(padded2, 128, colors)
	t.eq(data_right["face_count"], 5, "грань +X скрыта соседом из padded")

	# Сосед сверху по Y скрывает верхнюю грань.
	var padded3 := _empty_padded()
	_put_block(padded3, 9, 10, 9, 1)
	_put_block(padded3, 9, 11, 9, 1)
	var data_up := ChunkMesher.build_mesh_data(padded3, 128, colors)
	t.eq(data_up["face_count"], 10, "верхняя грань нижнего блока скрыта")
	return true

func test_bottom_face_at_y_zero_is_culled(t) -> bool:
	var colors := _colors(t)
	var padded := _empty_padded()
	_put_block(padded, 9, 0, 9, 1)
	var data := ChunkMesher.build_mesh_data(padded, 128, colors)
	t.eq(data["face_count"], 5, "нижняя грань на y=0 скрыта (вне мира solid)")
	return true

func test_collision_faces(t) -> bool:
	var colors := _colors(t)
	var padded := _empty_padded()
	_put_block(padded, 9, 10, 9, 1)
	var data := ChunkMesher.build_mesh_data(padded, 128, colors)
	var faces: PackedVector3Array = ChunkMesher.collision_faces(data["vertices"], data["indices"])
	t.eq(faces.size(), 36, "6 граней × 2 треугольника × 3 вершины")
	return true

func test_collision_faces_winding_for_physics(t) -> bool:
	# Godot ConcavePolygonShape3D с backface_collision=false считает лицевой
	# стороной треугольники с часовой обмоткой: геометрическая нормаль (cross)
	# должна смотреть внутрь блока, иначе капсула падает сквозь террейн.
	var colors := _colors(t)
	var padded := _empty_padded()
	_put_block(padded, 9, 10, 9, 1)
	var data := ChunkMesher.build_mesh_data(padded, 128, colors, 0, {1: true})
	var faces: PackedVector3Array = ChunkMesher.collision_faces(
		data["collision_vertices"], data["collision_indices"])
	t.eq(faces.size() % 3, 0, "число вершин кратно трём")
	var center := Vector3(8.5, 10.5, 8.5)
	var checked := 0
	for tri in range(faces.size() / 3):
		var a: Vector3 = faces[tri * 3]
		var b: Vector3 = faces[tri * 3 + 1]
		var c: Vector3 = faces[tri * 3 + 2]
		var cross: Vector3 = (b - a).cross(c - a)
		var centroid: Vector3 = (a + b + c) / 3.0
		var outward: Vector3 = (centroid - center).normalized()
		t.check(cross.length() > 0.01, "треугольник %d не вырожден" % tri)
		t.check(cross.dot(outward) < 0.0, "треугольник %d имеет лицевую обмотку Godot" % tri)
		checked += 1
	t.eq(checked, 12, "проверены все 12 треугольников куба")
	return true

func test_textured_mesh_uvs_for_blocks(t) -> bool:
	var colors := _colors(t)
	var registry := BlockRegistry.new()
	registry.load_from_dir("res://data/blocks")
	var bt := BlockTextures.new()
	t.eq(bt.load_from_file("res://assets/textures/EVOLAND_ATLAS.json", registry), true, "текстуры блоков загружены")
	var stone_id: int = registry.get_id(&"stone")
	var grass_id: int = registry.get_id(&"grass")
	var padded := _empty_padded()
	_put_block(padded, 9, 10, 9, stone_id)
	_put_block(padded, 12, 10, 9, grass_id)
	var data := ChunkMesher.build_mesh_data(padded, 128, colors, 0, {}, bt.face_uvs)
	var uvs: PackedVector2Array = data["uvs"]
	t.eq(uvs.size(), data["vertices"].size(), "UV на каждую вершину")
	t.gt(uvs.size(), 0, "UV сгенерированы")
	for uv in uvs:
		t.check(uv.x >= 0.0 and uv.x <= 1.0 and uv.y >= 0.0 and uv.y <= 1.0, "UV в [0,1]")
	# У одиночного блока грани идут в порядке +X,-X,+Y,-Y,+Z,-Z; верхняя — вершины 8..11.
	var grass_faces: Dictionary = bt.face_uvs[grass_id]
	var top_rects: Array = grass_faces["top"]
	# Второй блок в padded-координатах (lx=11) идёт после первого: его верх — вершины 8+24..11+24 = 32..35.
	var top_uv_min := Vector2(1e9, 1e9)
	var top_uv_max := Vector2(-1e9, -1e9)
	for i in range(32, 36):
		top_uv_min.x = minf(top_uv_min.x, uvs[i].x)
		top_uv_min.y = minf(top_uv_min.y, uvs[i].y)
		top_uv_max.x = maxf(top_uv_max.x, uvs[i].x)
		top_uv_max.y = maxf(top_uv_max.y, uvs[i].y)
	var matched := false
	for raw_rect in top_rects:
		var rect: Rect2 = raw_rect
		if absf(top_uv_min.x - rect.position.x) < 0.0001 and absf(top_uv_min.y - rect.position.y) < 0.0001 \
				and absf(top_uv_max.x - rect.end.x) < 0.0001 and absf(top_uv_max.y - rect.end.y) < 0.0001:
			matched = true
	t.check(matched, "верх травы использует UV-регион grass_top из атласа")
	var plain := ChunkMesher.build_mesh_data(padded, 128, colors, 0, {})
	t.eq((plain["uvs"] as PackedVector2Array).size(), 0, "без текстур UV пусты")
	return true

func test_solid_ids_collision_excludes_non_solid(t) -> bool:
	var colors := _colors(t)
	var padded := _empty_padded()
	_put_block(padded, 9, 10, 9, 1)   # stone
	_put_block(padded, 12, 10, 9, 5)  # water (не solid)
	var data := ChunkMesher.build_mesh_data(padded, 128, colors, 0, {1: true})
	t.eq(data["face_count"], 12, "меш содержит грани обоих блоков")
	t.eq(data["collision_indices"].size(), 36, "коллизия только у stone (6 граней)")
	t.eq(data["collision_vertices"].size(), 24, "24 вершины коллизии")
	var data_no_solid := ChunkMesher.build_mesh_data(padded, 128, colors)
	t.eq(data_no_solid["collision_indices"].size(), 0, "без solid_ids коллизия не строится")
	return true

func test_integration_with_generator(t) -> bool:
	var registry := BlockRegistry.new()
	t.eq(registry.load_from_dir("res://data/blocks"), true, "реестр загружен")
	var colors: Dictionary = {}
	for numeric_id in registry.all_numeric_ids():
		colors[numeric_id] = registry.get_color(numeric_id)
	var macro := MacroWorld.new(2026)
	var gen := ChunkGenerator.new(macro, registry)
	var spawn := macro.find_spawn()
	var cx := spawn.x / 16
	var cz := spawn.z / 16
	var padded := gen.generate_padded(cx, cz)
	var data := ChunkMesher.build_mesh_data(padded, macro.height, colors)
	t.gt(data["face_count"], 0, "у сгенерированного чанка есть грани")
	t.eq(data["indices"].size(), data["face_count"] * 6, "индексов = граней × 6")
	t.eq(data["vertices"].size(), data["face_count"] * 4, "вершин = граней × 4")
	for idx in data["indices"]:
		if idx < 0 or idx >= data["vertices"].size():
			t.fail("индекс вне диапазона")
			return false
	var data2 := ChunkMesher.build_mesh_data(gen.generate_padded(cx, cz), macro.height, colors)
	t.eq(data["vertices"], data2["vertices"], "меш детерминирован")
	t.eq(data["colors"], data2["colors"], "цвета детерминированы")
	return true
