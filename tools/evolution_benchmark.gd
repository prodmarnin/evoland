extends SceneTree
# Бенчмарк эволюции EVOLAND: 200 игровых лет макро-симуляции headless.
# Запуск: godot --headless --path . --script res://tools/evolution_benchmark.gd -- --years=200 --seed=2026
# Проверяет: время ≤ 30 с, измеримое изменение признаков, события видообразования и
# валидность состояния. Код возврата 1 при провале.

const DEFAULT_YEARS: int = 200
const DEFAULT_SEED: int = 2026
const MAX_ELAPSED_MS: int = 30000


func _parse_int_arg(args: PackedStringArray, prefix: String, default_value: int) -> int:
	for arg in args:
		if arg.begins_with(prefix):
			var parsed: int = int(arg.substr(prefix.length()))
			if parsed > 0:
				return parsed
	return default_value


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var years: int = _parse_int_arg(args, "--years=", DEFAULT_YEARS)
	var world_seed: int = _parse_int_arg(args, "--seed=", DEFAULT_SEED)
	var months: int = years * 12
	var failures: PackedStringArray = PackedStringArray()

	var started_ms: int = Time.get_ticks_msec()
	var engine := EvolutionEngine.new(world_seed, MacroWorld.new(world_seed))
	var initial_genomes: Dictionary = {}
	for sid in engine.order:
		initial_genomes[sid] = engine.species[sid]["genome"].duplicate(true)
	for i in range(months):
		engine.tick_month()
	var elapsed_ms: int = Time.get_ticks_msec() - started_ms

	if elapsed_ms > MAX_ELAPSED_MS:
		failures.append("время %d мс > %d мс" % [elapsed_ms, MAX_ELAPSED_MS])
	if engine.speciation_count <= 0:
		failures.append("нет ни одного видообразования")
	if engine.events.is_empty():
		failures.append("история событий пуста")
	if engine.total_population() <= 0:
		failures.append("жизнь вымерла полностью")
	var max_distance: float = 0.0
	for sid in initial_genomes.keys():
		if not engine.species.has(sid):
			continue
		var dist: float = Genome.distance(initial_genomes[sid], engine.species[sid]["genome"])
		if dist > max_distance:
			max_distance = dist
	if max_distance <= 0.01:
		failures.append("признаки не изменились измеримо (max distance %.4f)" % max_distance)
	if not EvolutionEngine.validate_state(engine.serialize_state()):
		failures.append("итоговое состояние не проходит валидацию")

	var alive: int = 0
	for sid in engine.order:
		if not engine.species[sid]["extinct"]:
			alive += 1
	var report := "Evolution benchmark: years=%d months=%d elapsed_ms=%d failures=%d species=%d alive=%d speciation=%d extinction=%d sapience=%d population=%d max_trait_distance=%.4f" % [
		years, months, elapsed_ms, failures.size(), engine.order.size(), alive,
		engine.speciation_count, engine.extinction_count, engine.sapience_count,
		engine.total_population(), max_distance,
	]
	print(report)
	for failure in failures:
		print("FAIL %s" % failure)
	quit(1 if not failures.is_empty() else 0)
