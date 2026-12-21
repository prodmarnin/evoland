extends RefCounted
# Тесты BlockTextures: загрузка атласа блоков, UV-привязки всех блоков, ошибки.

func _registry() -> BlockRegistry:
	var registry := BlockRegistry.new()
	registry.load_from_dir("res://data/blocks")
	return registry

func test_load_real_atlas(t) -> bool:
	var registry := _registry()
	var bt := BlockTextures.new()
	t.eq(bt.load_from_file("res://assets/textures/EVOLAND_ATLAS.json", registry), true, "атлас блоков загружен: %s" % bt.last_error)
	t.check(bt.texture != null, "текстура атласа загружена")
	t.eq(bt.atlas_size, Vector2i(512, 384), "размер атласа")
	t.eq(bt.tile_size, 64, "размер тайла")
	t.check(bt.tiles.size() >= 14, "в атласе есть тайлы")
	var air_id: int = registry.get_id(&"air")
	for numeric_id in registry.all_numeric_ids():
		if numeric_id == air_id:
			continue
		t.check(bt.face_uvs.has(numeric_id), "есть UV для блока %s" % registry.get_display_name(numeric_id))
		if not bt.face_uvs.has(numeric_id):
			continue
		var faces: Dictionary = bt.face_uvs[numeric_id]
		for face in ["top", "side", "bottom"]:
			var rects: Array = faces.get(face, [])
			t.check(rects.size() > 0, "есть варианты %s для блока %d" % [face, numeric_id])
			for raw_rect in rects:
				var rect: Rect2 = raw_rect
				t.check(rect.size.x > 0.0 and rect.size.y > 0.0, "UV-прямоугольник не пуст")
				t.check(rect.position.x >= 0.0 and rect.position.y >= 0.0, "UV внутри атласа (начало)")
				t.check(rect.end.x <= 1.0 and rect.end.y <= 1.0, "UV внутри атласа (конец)")
	var grass_id: int = registry.get_id(&"grass")
	var grass_faces: Dictionary = bt.face_uvs[grass_id]
	t.ne(grass_faces["top"][0], grass_faces["side"][0], "у травы разные текстуры верха и бока")
	t.ne(grass_faces["side"][0], grass_faces["bottom"][0], "у травы бок отличается от низа")
	var water_id: int = registry.get_id(&"water")
	t.check(bt.face_uvs.has(water_id), "вода использует текстуру")
	var leaves_id: int = registry.get_id(&"leaves")
	t.check(bt.face_uvs.has(leaves_id), "листва использует текстуру")
	return true

func test_rejects_broken_atlas(t) -> bool:
	var registry := _registry()
	var bt := BlockTextures.new()
	t.eq(bt.load_from_file("res://missing_atlas.json", registry), false, "отсутствующий файл отклонён")
	t.check(bt.last_error != "", "ошибка отсутствующего файла записана")
	var bad_path := "user://evoland_bad_atlas.json"
	var f := FileAccess.open(bad_path, FileAccess.WRITE)
	f.store_string('{"version": 1, "atlas_size": [64, 64], "tile_size": 64, "tiles": {}, "blocks": {}}')
	f.close()
	var bt2 := BlockTextures.new()
	t.eq(bt2.load_from_file(bad_path, registry), false, "атлас без блоков/тайлов отклонён")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bad_path))
	return true
