class_name StateHash
extends RefCounted
# Каноническое представление состояния и SHA-256.
# Порядок ключей словаря не влияет на результат; вложенные структуры сортируются.

static func canonical_json(value: Variant) -> String:
	match typeof(value):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if value else "false"
		TYPE_INT:
			return str(value)
		TYPE_FLOAT:
			return JSON.stringify(float(value))
		TYPE_STRING, TYPE_STRING_NAME:
			return JSON.stringify(str(value))
		TYPE_ARRAY:
			var parts := PackedStringArray()
			for item in value:
				parts.append(canonical_json(item))
			return "[" + ",".join(parts) + "]"
		TYPE_DICTIONARY:
			var keys: Array = value.keys()
			keys.sort_custom(func(a: Variant, b: Variant) -> bool:
				return str(a) < str(b))
			var parts := PackedStringArray()
			for key in keys:
				parts.append(JSON.stringify(str(key)) + ":" + canonical_json(value[key]))
			return "{" + ",".join(parts) + "}"
		_:
			return JSON.stringify(str(value))


static func hash_value(value: Variant) -> String:
	return canonical_json(value).sha256_text()
