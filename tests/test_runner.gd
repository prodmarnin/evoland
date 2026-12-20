extends SceneTree
# Headless-раннер тестов EVOLAND.
# Запуск: godot --headless --path . --script res://tests/test_runner.gd
# Ищет tests/**/test_*.gd, вызывает методы test_*(t) -> bool, считает проверки.
# Возвращает exit code 1 при любом провале, ошибке загрузки или отсутствии тестов.

const TEST_ROOT := "res://tests"
const RUNNER_PATH := "res://tests/test_runner.gd"

var _passed: int = 0
var _failed: int = 0
var _tests_run: int = 0
var _files_run: int = 0


func _initialize() -> void:
	var scripts: Array[String] = []
	_collect_tests(TEST_ROOT, scripts)
	scripts.sort()
	if scripts.is_empty():
		print("FAIL: не найдено ни одного тестового файла в %s" % TEST_ROOT)
		_failed += 1
	for path in scripts:
		_run_file(path)
	print("Results: %d passed, %d failed" % [_passed, _failed])
	print("Files: %d, tests: %d" % [_files_run, _tests_run])
	if _tests_run == 0:
		print("FAIL: выполнено 0 тестов")
		_failed += 1
	quit(1 if _failed > 0 else 0)


func _collect_tests(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var subdirs: Array[String] = []
	var files: Array[String] = []
	var entry := dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			if dir.current_is_dir():
				subdirs.append(entry)
			elif entry.begins_with("test_") and entry.ends_with(".gd"):
				files.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	subdirs.sort()
	files.sort()
	for file_name in files:
		out.append(dir_path.path_join(file_name))
	for sub in subdirs:
		_collect_tests(dir_path.path_join(sub), out)


func _run_file(path: String) -> void:
	if path == RUNNER_PATH:
		return
	var script: Variant = load(path)
	if script == null or not (script is Script) or not script.can_instantiate():
		print("FAIL %s: не удалось загрузить/скомпилировать скрипт" % path)
		_failed += 1
		return
	var instance: Variant = script.new()
	if instance == null:
		print("FAIL %s: не удалось создать экземпляр" % path)
		_failed += 1
		return
	var methods: Array[Dictionary] = []
	for info in instance.get_method_list():
		var method_name: String = str(info.get("name", ""))
		if method_name.begins_with("test_"):
			methods.append({"name": method_name, "args": info.get("args", [])})
	methods.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["name"]) < str(b["name"]))
	if methods.is_empty():
		print("FAIL %s: не найдено методов test_*" % path)
		_failed += 1
		return
	_files_run += 1
	for method in methods:
		_tests_run += 1
		var ctx := TestContext.new()
		var result: Variant
		if method["args"].size() > 0:
			result = instance.call(method["name"], ctx)
		else:
			result = instance.call(method["name"])
		if result != true:
			ctx.failed += 1
			ctx.failures.append("тест не завершился успешно (runtime error?)")
		_passed += ctx.passed
		_failed += ctx.failed
		if ctx.failed == 0:
			print("PASS %s::%s (%d)" % [path, method["name"], ctx.passed])
		else:
			print("FAIL %s::%s" % [path, method["name"]])
			for message in ctx.failures:
				print("     - %s" % message)
