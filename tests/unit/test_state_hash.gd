extends RefCounted
# Тесты канонического JSON и state hash.

func test_dictionary_key_order_independent(t) -> bool:
	var a := {"b": 2, "a": 1}
	var b := {"a": 1, "b": 2}
	t.eq(StateHash.canonical_json(a), StateHash.canonical_json(b), "порядок ключей не важен")
	t.eq(StateHash.hash_value(a), StateHash.hash_value(b), "hash не зависит от порядка ключей")
	t.eq(StateHash.canonical_json(a), '{"a":1,"b":2}', "канонический JSON отсортирован")
	return true

func test_nested_canonicalization(t) -> bool:
	var a := {"z": [{"y": 1, "x": 2}], "a": {"b": true, "a": null}}
	var b := {"a": {"a": null, "b": true}, "z": [{"x": 2, "y": 1}]}
	t.eq(StateHash.canonical_json(a), StateHash.canonical_json(b), "вложенные словари отсортированы")
	t.eq(StateHash.canonical_json(a), '{"a":{"a":null,"b":true},"z":[{"x":2,"y":1}]}', "точный канонический вид")
	return true

func test_value_changes_hash(t) -> bool:
	var base := {"a": 1, "b": [1, 2, 3]}
	t.ne(StateHash.hash_value(base), StateHash.hash_value({"a": 1, "b": [1, 2, 4]}), "изменение массива меняет hash")
	t.ne(StateHash.hash_value(base), StateHash.hash_value({"a": 2, "b": [1, 2, 3]}), "изменение числа меняет hash")
	t.ne(StateHash.hash_value(base), StateHash.hash_value({"a": 1, "b": [1, 2, 3], "c": 0}), "новый ключ меняет hash")
	return true

func test_types_and_stability(t) -> bool:
	t.eq(StateHash.canonical_json(null), "null", "null")
	t.eq(StateHash.canonical_json(true), "true", "bool true")
	t.eq(StateHash.canonical_json(false), "false", "bool false")
	t.eq(StateHash.canonical_json(&"spring"), '"spring"', "StringName как строка")
	t.eq(StateHash.hash_value({"x": 1}), StateHash.hash_value({"x": 1}), "hash стабилен")
	t.eq(StateHash.hash_value({"x": 1}).length(), 64, "SHA-256 hex length 64")
	return true
