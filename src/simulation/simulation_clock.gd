class_name SimulationClock
extends RefCounted
# Детерминированные игровые часы.
# 1 микро-тик = 3 игровые секунды; 28 800 микро-тиков = 1 игровой день.
# Частота 20 Гц при 1× даёт сутки ~24 минуты реального времени.

const GAME_SECONDS_PER_MICRO_TICK: int = 3
const MICRO_HZ: int = 20
const MICRO_TICKS_PER_DAY: int = 28800
const ALLOWED_TIME_SCALES: Array[int] = [1, 10, 100, 1000]

var micro_ticks: int = 0
var paused: bool = false
var time_scale: int = 1


func set_time_scale(scale: int) -> bool:
	if scale not in ALLOWED_TIME_SCALES:
		return false
	time_scale = scale
	return true


func advance_micro(count: int = 1) -> void:
	if paused or count <= 0:
		return
	micro_ticks += count


func advance_days(days: int) -> void:
	if paused or days <= 0:
		return
	micro_ticks += days * MICRO_TICKS_PER_DAY


func micro_tick() -> int:
	return micro_ticks


func day() -> int:
	return micro_ticks / MICRO_TICKS_PER_DAY


func calendar_parts() -> Dictionary:
	return GameCalendar.parts_from_day(day())


func real_seconds_to_micro_ticks(delta_seconds: float) -> int:
	if paused or delta_seconds <= 0.0:
		return 0
	return int(floor(delta_seconds * float(MICRO_HZ) * float(time_scale)))


func serialize() -> Dictionary:
	return {
		"micro_ticks": micro_ticks,
		"paused": paused,
		"time_scale": time_scale,
	}


func deserialize(data: Dictionary) -> bool:
	if not data.has("micro_ticks") or not data.has("paused") or not data.has("time_scale"):
		return false
	var ticks_value: Variant = _parse_int(data["micro_ticks"])
	var paused_value: Variant = data["paused"]
	var scale_value: Variant = _parse_int(data["time_scale"])
	if ticks_value == null or int(ticks_value) < 0:
		return false
	if typeof(paused_value) != TYPE_BOOL:
		return false
	if scale_value == null or int(scale_value) not in ALLOWED_TIME_SCALES:
		return false
	micro_ticks = int(ticks_value)
	paused = paused_value
	time_scale = int(scale_value)
	return true


static func _parse_int(value: Variant) -> Variant:
	if typeof(value) == TYPE_INT:
		return value
	if typeof(value) == TYPE_FLOAT:
		var f: float = value
		if is_finite(f) and f == floorf(f) and absf(f) <= 2147483647.0:
			return int(f)
	return null
