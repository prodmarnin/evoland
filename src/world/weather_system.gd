class_name WeatherSystem
extends RefCounted
# Сезоны и детерминированная погода EVOLAND.
# Сезон — 90 игровых дней; погода зависит от seed, дня, клетки и климата MacroWorld.

const SEASON_NAMES: Array[StringName] = [&"spring", &"summer", &"autumn", &"winter"]
const SEASON_OFFSETS: Array[float] = [0.0, 0.12, -0.02, -0.15]
const WEATHER_NAMES := {
	&"clear": "ясно",
	&"rain": "дождь",
	&"storm": "гроза",
	&"snow": "снег",
}


static func season_index_for_day(day: int) -> int:
	var wrapped: int = day % 360
	if wrapped < 0:
		wrapped += 360
	return wrapped / 90


static func season_name_for_day(day: int) -> StringName:
	return SEASON_NAMES[season_index_for_day(day)]


static func season_temperature_offset(season: int) -> float:
	if season < 0 or season >= SEASON_OFFSETS.size():
		return 0.0
	return SEASON_OFFSETS[season]


static func weather_name(kind: StringName) -> String:
	return str(WEATHER_NAMES.get(kind, str(kind)))


static func weather_at(world_seed: int, day: int, cell: Vector2i, macro: MacroWorld) -> Dictionary:
	var season: int = season_index_for_day(day)
	var temp_offset: float = season_temperature_offset(season)
	var base_temp: float = macro.temperature_at_cell(cell) if macro != null else 0.5
	var moisture: float = macro.moisture_at_cell(cell) if macro != null else 0.5
	var rng := EvolRng.new(EvolRng.seed_from_parts([world_seed, "weather", day, cell.x, cell.y]))
	var noise_roll: float = rng.next_float()
	var temperature: float = clampf(base_temp + temp_offset + (noise_roll - 0.5) * 0.08, 0.0, 1.0)
	var roll: float = rng.next_float()
	var intensity_roll: float = rng.next_float()
	var wind_roll: float = rng.next_float()
	var seasonal_precip: float = 0.0
	match season:
		0:
			seasonal_precip = 0.05
		2:
			seasonal_precip = 0.03
		1:
			seasonal_precip = -0.03
	var rain_chance: float = clampf(0.12 + (moisture - 0.35) * 0.45 + seasonal_precip, 0.04, 0.60)
	var kind: StringName = &"clear"
	var precipitation: float = 0.0
	var wind: float = 0.05 + wind_roll * 0.15
	if roll < rain_chance:
		if temperature < 0.28:
			kind = &"snow"
			precipitation = 0.30 + intensity_roll * 0.30
			wind = 0.20 + wind_roll * 0.30
		elif intensity_roll < 0.16:
			kind = &"storm"
			precipitation = 0.70 + intensity_roll * 0.30
			wind = 0.60 + wind_roll * 0.40
		else:
			kind = &"rain"
			precipitation = 0.35 + intensity_roll * 0.30
			wind = 0.20 + wind_roll * 0.35
	return {
		"kind": kind,
		"temperature": temperature,
		"precipitation": clampf(precipitation, 0.0, 1.0),
		"wind": clampf(wind, 0.0, 1.0),
	}
