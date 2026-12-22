extends RefCounted
# Тесты NatureLibrary и сезонных материалов: меши видов не пустые, детерминизм,
# выбор вида по биому, сезонные параметры шейдеров.

func test_tree_species_meshes(t) -> bool:
	t.eq(NatureLibrary.TREE_SPECIES.size(), 10, "10 видов деревьев в каталоге")
	for species in NatureLibrary.TREE_SPECIES:
		var info: Dictionary = NatureLibrary.tree(species, 0)
		var mesh: ArrayMesh = info["mesh"]
		t.check(mesh != null and mesh.get_surface_count() >= 1,
			"меш %s имеет поверхности" % str(species))
		t.check(float(info["height"]) > 1.0, "высота %s положительна" % str(species))
		var info_b: Dictionary = NatureLibrary.tree(species, 1)
		t.check(info_b["mesh"] != mesh, "вариант 1 отличается от варианта 0 у %s" % str(species))
	return true


func test_rocks_and_props(t) -> bool:
	for kind in NatureLibrary.ROCK_KINDS:
		var info: Dictionary = NatureLibrary.rock(kind, 0)
		var mesh: ArrayMesh = info["mesh"]
		t.check(mesh != null and mesh.get_surface_count() >= 1, "камень %s собран" % str(kind))
	for kind in NatureLibrary.PROP_KINDS:
		var info: Dictionary = NatureLibrary.prop(kind, 0)
		var mesh: ArrayMesh = info["mesh"]
		t.check(mesh != null and mesh.get_surface_count() >= 1, "растение %s собрано" % str(kind))
	var cached: ArrayMesh = NatureLibrary.tree(&"oak", 0)["mesh"]
	t.check(cached == NatureLibrary.tree(&"oak", 0)["mesh"], "меши кэшируются")
	return true


func test_biome_species_choice(t) -> bool:
	var valid: Dictionary = {}
	for species in NatureLibrary.TREE_SPECIES:
		valid[species] = true
	var biomes: Array[int] = [MacroWorld.FOREST, MacroWorld.PLAINS, MacroWorld.TUNDRA,
		MacroWorld.MOUNTAINS, MacroWorld.DESERT, MacroWorld.BEACH]
	for biome in biomes:
		var seen: Dictionary = {}
		for roll in range(100):
			var species: StringName = NatureLibrary.tree_species_for_biome(biome, roll)
			t.check(valid.has(species), "биом %d даёт известный вид" % biome)
			seen[species] = true
		t.gt(seen.size(), 1, "биом %d разнообразен по видам" % biome)
	return true


func test_season_material_parameters(t) -> bool:
	var mat: ShaderMaterial = MaterialLibrary.make_shader_material(
		"res://assets/shaders/foliage.gdshader", "VEGETATION/oak_leaves_01.png", Color.WHITE)
	t.check(mat.get_shader_parameter("season") != null, "у листвы есть параметр season")
	MaterialLibrary.apply_season(3, 0.5)
	t.almost_eq(float(mat.get_shader_parameter("season")), 3.0, 0.001, "сезон применён")
	t.almost_eq(float(mat.get_shader_parameter("snowfall")), 0.5, 0.001, "снегопад применён")
	MaterialLibrary.apply_season(1, 0.0)
	return true
