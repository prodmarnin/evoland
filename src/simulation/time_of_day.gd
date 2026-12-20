class_name TimeOfDay
extends RefCounted
# Время суток: 0.0 — полночь, 0.25 — восход (06:00), 0.5 — полдень, 0.75 — закат (18:00).

static func fraction_of_day(micro_ticks: int) -> float:
	var day_ticks: int = SimulationClock.MICRO_TICKS_PER_DAY
	var ticks: int = micro_ticks % day_ticks
	if ticks < 0:
		ticks += day_ticks
	return float(ticks) / float(day_ticks)


static func sun_elevation_deg(fraction: float) -> float:
	var f: float = fposmod(fraction, 1.0)
	return sin((f - 0.25) * TAU) * 70.0


static func daylight_factor(fraction: float) -> float:
	var f: float = fposmod(fraction, 1.0)
	return clampf(sin((f - 0.25) * TAU), 0.0, 1.0)


static func is_night(fraction: float) -> bool:
	return sun_elevation_deg(fraction) < 0.0


static func clock_text(fraction: float) -> String:
	var f: float = fposmod(fraction, 1.0)
	var total_minutes: int = int(floor(f * 1440.0 + 0.000001)) % 1440
	var hours: int = total_minutes / 60
	var minutes: int = total_minutes % 60
	return "%02d:%02d" % [hours, minutes]
