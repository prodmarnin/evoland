class_name EvolRng
extends RefCounted
# Детерминированный SplitMix64. 64-битные значения хранятся как signed int GDScript;
# для hex-вывода используется u64_to_hex(). Не зависит от версии RandomNumberGenerator.

const GOLDEN_GAMMA: int = -7046029254386353131       # 0x9E3779B97F4A7C15
const MIX1: int = -4658895280553007687              # 0xBF58476D1CE4E5B9
const MIX2: int = -7723592293110705685              # 0x94D049BB133111EB
const SIGN_MASK: int = 9223372036854775807          # 0x7FFFFFFFFFFFFFFF
const UINT32_MASK: int = 4294967295                 # 0xFFFFFFFF
const FLOAT_DIVISOR: float = 9007199254740992.0     # 2^53
const FNV_OFFSET_32: int = 2166136261
const FNV_PRIME_32: int = 16777619

var _state: int = 0


func _init(seed: int = 0) -> void:
	_state = seed


func next_u64() -> int:
	_state = (_state + GOLDEN_GAMMA)
	var z: int = _state
	z = ((z ^ _shr(z, 30)) * MIX1)
	z = ((z ^ _shr(z, 27)) * MIX2)
	return z ^ _shr(z, 31)


func next_float() -> float:
	var top53: int = (next_u64() & SIGN_MASK) >> 10
	return float(top53) / FLOAT_DIVISOR


func range_int(from: int, to_inclusive: int) -> int:
	if to_inclusive <= from:
		return from
	var span: int = to_inclusive - from + 1
	var r: int = (next_u64() & SIGN_MASK) % span
	return from + int(r)


func fork(parts: Array) -> EvolRng:
	var seed_parts: Array = [_state]
	seed_parts.append_array(parts)
	return EvolRng.new(seed_from_parts(seed_parts))


func get_state() -> int:
	return _state


func set_state(state: int) -> void:
	_state = state


static func u64_to_hex(value: int) -> String:
	var hi: int = (value >> 32) & UINT32_MASK
	var lo: int = value & UINT32_MASK
	return "%08x%08x" % [hi, lo]


static func seed_from_parts(parts: Array) -> int:
	var text := "|".join(parts.map(func(p): return str(p)))
	var h1: int = _fnv1a_32(text, 0)
	var h2: int = _fnv1a_32(text, 1)
	return ((h1 & 0x7FFFFFFF) << 32) | (h2 & UINT32_MASK)


static func _fnv1a_32(text: String, salt: int) -> int:
	var h: int = (FNV_OFFSET_32 ^ salt) & UINT32_MASK
	for byte in text.to_utf8_buffer():
		h = h ^ int(byte)
		h = (h * FNV_PRIME_32) & UINT32_MASK
	return h


static func _shr(value: int, shift: int) -> int:
	if shift <= 0:
		return value
	if shift >= 64:
		return 0
	var mask: int = (1 << (64 - shift)) - 1
	return (value >> shift) & mask
