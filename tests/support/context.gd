class_name TestContext
extends RefCounted
# Минимальный контекст проверок для headless-раннера.
# Не использует assert(): провалы считаются, чтобы runner мог вернуть exit code 1.

var passed: int = 0
var failed: int = 0
var failures: PackedStringArray = PackedStringArray()


func check(condition: bool, label: String) -> bool:
	if condition:
		passed += 1
		return true
	failed += 1
	failures.append("%s: условие ложно" % label)
	return false


func eq(actual: Variant, expected: Variant, label: String) -> bool:
	return check(actual == expected, "%s: ожидалось %s, получено %s" % [label, str(expected), str(actual)])


func ne(actual: Variant, expected: Variant, label: String) -> bool:
	return check(actual != expected, "%s: не ожидалось %s" % [label, str(expected)])


func almost_eq(actual: float, expected: float, tolerance: float, label: String) -> bool:
	var diff: float = absf(float(actual) - float(expected))
	return check(diff <= tolerance, "%s: ожидалось ~%s (допуск %s), получено %s" % [label, str(expected), str(tolerance), str(actual)])


func gt(actual: Variant, expected: Variant, label: String) -> bool:
	return check(actual > expected, "%s: ожидалось > %s, получено %s" % [label, str(expected), str(actual)])


func fail(label: String) -> bool:
	failed += 1
	failures.append("%s: принудительный провал" % label)
	return false
