extends SceneTree
# Seed-sweep генерации мира EVOLAND.
# Запуск: godot --headless --path . --script res://tools/seed_sweep.gd -- --seeds=200 --chunks=20
# Проверяет: детерминизм fingerprint, допустимые высоты/биомы, безопасный spawn,
# наличие суши/океана, реки/ресурсы, а для выборки seed — генерацию колонки.

const DEFAULT_SEEDS: int = 200
const DEFAULT_CHUNK_SAMPLE: int = 20


func _parse_int_arg(args: PackedStringArray, prefix: String, default_value: int) -> int:
	for arg in args:
		if arg.begins_with(prefix):
			var parsed: int = int(arg.substr(prefix.length()))
			if parsed > 0:
				return parsed
	return default_value


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var seed_count: int = _parse_int_arg(args, "--seeds=", DEFAULT_SEEDS)
	var chunk_sample: int = mini(_parse_int_arg(args, "--chunks=", DEFAULT_CHUNK_SAMPLE), seed_count)

	var registry := BlockRegistry.new()
	if not registry.load_from_dir("res://data/blocks"):
		print("Seed sweep FAIL: блоки не загружены: %s" % registry.last_error)
		quit(1)
		return
	var bedrock_id: int = registry.get_id(&"bedrock")

	var failures: PackedStringArray = PackedStringArray()
	var fingerprints: Dictionary = {}
	var total_land: int = 0
	var total_ocean: int = 0
	var total_river: int = 0
	var total_resources: int = 0
	var total_cells: int = 0
	var chunks_checked: int = 0
	var started_ms: int = Time.get_ticks_msec()

	for world_seed in range(1, seed_count + 1):
		var macro := MacroWorld.new(world_seed)
		var fp: String = macro.fingerprint()
		if fingerprints.has(fp):
			failures.append("seed %d: дубликат fingerprint с seed %d" % [world_seed, int(fingerprints[fp])])
		fingerprints[fp] = world_seed

		var land: int = 0
		var ocean: int = 0
		var river_count: int = 0
		var resource_count: int = 0
		var cell_count: int = macro.cell_count()
		for idx in range(cell_count):
			var h: int = macro.elevation[idx]
			if h < 4 or h > macro.height - 4:
				failures.append("seed %d: высота %d вне диапазона" % [world_seed, h])
				break
			var biome_index: int = macro.biome_id[idx]
			if biome_index < 0 or biome_index >= MacroWorld.BIOMES.size():
				failures.append("seed %d: недопустимый biome_id %d" % [world_seed, biome_index])
				break
			if h < macro.sea_level:
				ocean += 1
				if biome_index != MacroWorld.OCEAN:
					failures.append("seed %d: ниже моря не ocean" % world_seed)
					break
			else:
				land += 1
			if macro.river[idx] != 0:
				river_count += 1
			if macro.resource_mask[idx] != 0:
				resource_count += 1
		if land == 0:
			failures.append("seed %d: нет суши" % world_seed)
		if ocean == 0:
			failures.append("seed %d: нет океана" % world_seed)
		if river_count == 0:
			failures.append("seed %d: нет рек" % world_seed)
		if resource_count == 0:
			failures.append("seed %d: нет ресурсных клеток" % world_seed)

		var spawn: Vector3i = macro.find_spawn()
		var spawn_cell: Vector2i = macro.cell_of(spawn.x, spawn.z)
		if spawn_cell.x < 0 or not macro.in_bounds_cell(spawn_cell):
			failures.append("seed %d: spawn вне мира" % world_seed)
		else:
			var h: int = macro.height_at_cell(spawn_cell)
			if spawn.y != h + 1:
				failures.append("seed %d: spawn.y=%d != h+1=%d" % [world_seed, spawn.y, h + 1])
			if h < macro.sea_level or macro.is_river_at_cell(spawn_cell) or macro.biome_at_cell(spawn_cell) == &"ocean":
				failures.append("seed %d: spawn небезопасен" % world_seed)

		total_land += land
		total_ocean += ocean
		total_river += river_count
		total_resources += resource_count
		total_cells += cell_count

		if world_seed <= chunk_sample:
			var gen := ChunkGenerator.new(macro, registry)
			var cx: int = spawn.x / 16
			var cz: int = spawn.z / 16
			var col: PackedByteArray = gen.generate_column(cx, cz)
			if col.size() != 16 * macro.height * 16:
				failures.append("seed %d: неверный размер колонки %d" % [world_seed, col.size()])
			else:
				for lz in range(16):
					for lx in range(16):
						if col[ChunkColumn.index(lx, 0, lz)] != bedrock_id:
							failures.append("seed %d: нет bedrock на y=0" % world_seed)
							break
				if world_seed <= 5:
					var col2: PackedByteArray = gen.generate_column(cx, cz)
					if col != col2:
						failures.append("seed %d: колонка недетерминирована" % world_seed)
			chunks_checked += 1
		if failures.size() >= 20:
			break

	var elapsed_ms: int = Time.get_ticks_msec() - started_ms
	var land_ratio: float = float(total_land) / float(maxi(total_cells, 1))
	var report := "Seed sweep: seeds=%d failures=%d distinct=%d land=%.2f rivers_avg=%.1f resources_avg=%.1f chunks=%d elapsed_ms=%d" % [
		seed_count, failures.size(), fingerprints.size(), land_ratio,
		float(total_river) / float(maxi(seed_count, 1)),
		float(total_resources) / float(maxi(seed_count, 1)),
		chunks_checked, elapsed_ms,
	]
	print(report)
	for failure in failures:
		print("FAIL %s" % failure)
	quit(1 if not failures.is_empty() else 0)
