extends RefCounted
# Тесты StrategyTerrain: высотная сетка, меши по биомам с текстурами, вода, декор.

func test_terrain_build_and_textures(t) -> bool:
	var macro := MacroWorld.new(2026)
	var terrain := StrategyTerrain.new()
	terrain.build(macro)
	t.eq(terrain.grid_w, 64, "сетка 64 по X")
	t.eq(terrain.grid_h, 64, "сетка 64 по Z")
	t.eq(terrain.heights.size(), 65 * 65, "вершины heightmap 65×65")
	t.check(terrain.world_size().x > 100.0, "мир в мировых координатах")
	var h_center: float = terrain.sample_height(256.0, 256.0)
	t.check(is_finite(h_center), "sample_height возвращает число")
	t.check(is_finite(terrain.sample_height(-500.0, -500.0)), "высота за ядром конечна")
	t.almost_eq(terrain.sample_height(-500.0, -500.0),
		terrain.sample_height(-500.0, -500.0), 0.0001, "высота за ядром детерминирована")
	t.eq(terrain.world_to_cell(0.1, 0.1), Vector2i(0, 0), "world_to_cell в начало")
	t.eq(terrain.world_to_cell(99999.0, 99999.0), Vector2i(-1, -1), "world_to_cell вне карты")
	var center: Vector3 = terrain.cell_center_world(Vector2i(3, 4))
	t.almost_eq(center.x, 3.5 * StrategyTerrain.CELL_WORLD, 0.001, "центр клетки X")
	t.almost_eq(center.z, 4.5 * StrategyTerrain.CELL_WORLD, 0.001, "центр клетки Z")
	var mesh_nodes: int = 0
	var textured: int = 0
	for child in terrain.get_children():
		if child is MeshInstance3D:
			mesh_nodes += 1
			var mi: MeshInstance3D = child
			if mi.material_override is StandardMaterial3D:
				if (mi.material_override as StandardMaterial3D).albedo_texture != null:
					textured += 1
			elif mi.material_override is ShaderMaterial:
				var shader_mat: ShaderMaterial = mi.material_override
				if shader_mat.get_shader_parameter("albedo_tex") != null \
						or shader_mat.get_shader_parameter("water_tex") != null:
					textured += 1
	t.gt(mesh_nodes, 3, "несколько мешей ландшафта/воды")
	t.gt(textured, 0, "материалы ландшафта используют текстуры")
	t.check(terrain.water_node != null, "водная поверхность создана")
	var cliffs: int = 0
	var cliff_mat: ShaderMaterial = null
	for child in terrain.get_children():
		if child is MeshInstance3D and str(child.name).ends_with("Cliffs"):
			cliffs += 1
			cliff_mat = child.material_override
	t.eq(cliffs, 1, "обрывы воксельных террас построены")
	t.check(cliff_mat != null, "материал обрывов найден")
	if cliff_mat != null:
		t.check(cliff_mat.get_shader_parameter("albedo_tex") != null, "у обрывов есть текстура")
		t.check(cliff_mat.get_shader_parameter("rock_tex") != null, "у обрывов есть текстура скал")
		t.check(float(cliff_mat.get_shader_parameter("slope_rock")) >= 1.0,
			"обрывы не подменяются плоским цветом")
	var stepped: float = terrain.sample_height(123.4, 321.0)
	t.almost_eq(stepped / StrategyTerrain.TERRACE_STEP,
		roundf(stepped / StrategyTerrain.TERRACE_STEP), 0.0001, "высота лежит на террасной сетке")
	t.check(terrain.tree_count > 100, "деревья расставлены (%d)" % terrain.tree_count)
	t.check(terrain.grass_count > 0, "трава/цветы расставлены (%d)" % terrain.grass_count)
	var multimeshes: int = 0
	for child in terrain.get_children():
		if child is MultiMeshInstance3D:
			multimeshes += 1
	t.gt(multimeshes, 1, "деревья/камни/трава используют MultiMesh")
	var prop_body: StaticBody3D = null
	for child in terrain.get_children():
		if child is StaticBody3D and str(child.name) == "PropCollision":
			prop_body = child
	t.check(prop_body != null, "3D-коллизия декора создана")
	if prop_body != null:
		t.gt(prop_body.get_child_count(), 0,
			"у коллизии декора есть формы (%d)" % prop_body.get_child_count())
	var terrain_body: StaticBody3D = null
	for child in terrain.get_children():
		if child is StaticBody3D and str(child.name).ends_with("_Collision"):
			terrain_body = child
	t.check(terrain_body != null, "коллизия террейна создана")
	if terrain_body != null:
		var shape_node: CollisionShape3D = terrain_body.get_child(0)
		t.check(shape_node.shape is ConcavePolygonShape3D,
			"террейн использует concave-коллизию")
	terrain.free()
	return true

func test_terrain_deterministic(t) -> bool:
	var macro_a := MacroWorld.new(2026)
	var macro_b := MacroWorld.new(2026)
	var a := StrategyTerrain.new()
	var b := StrategyTerrain.new()
	a.build(macro_a)
	b.build(macro_b)
	t.eq(a.tree_count, b.tree_count, "число деревьев детерминировано")
	t.eq(a.grass_count, b.grass_count, "число кустов/травы детерминировано")
	t.eq(a.rock_count, b.rock_count, "число камней детерминировано")
	t.almost_eq(a.sample_height(123.0, 321.0), b.sample_height(123.0, 321.0), 0.0001, "высоты совпадают")
	a.free()
	b.free()
	return true
