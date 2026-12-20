class_name GameCalendar
extends RefCounted
# Календарь EVOLAND: 12 месяцев × 30 дней, 360 дней в году, 4 сезона по 90 дней.
# День 0 = 1 год, 1 месяц, 1 день, весна.

const DAYS_PER_MONTH: int = 30
const MONTHS_PER_YEAR: int = 12
const DAYS_PER_YEAR: int = 360
const DAYS_PER_SEASON: int = 90
const SEASONS: Array[StringName] = [&"spring", &"summer", &"autumn", &"winter"]


static func parts_from_day(total_days: int) -> Dictionary:
	if total_days < 0:
		return {}
	var year: int = total_days / DAYS_PER_YEAR + 1
	var day_of_year0: int = total_days % DAYS_PER_YEAR
	var season_index: int = day_of_year0 / DAYS_PER_SEASON
	return {
		"year": year,
		"month": day_of_year0 / DAYS_PER_MONTH + 1,
		"day": day_of_year0 % DAYS_PER_MONTH + 1,
		"day_of_year": day_of_year0 + 1,
		"season": season_index,
		"season_name": SEASONS[season_index],
	}


static func day_from_parts(year: int, month: int, day: int) -> int:
	if year < 1 or month < 1 or month > MONTHS_PER_YEAR or day < 1 or day > DAYS_PER_MONTH:
		return -1
	return (year - 1) * DAYS_PER_YEAR + (month - 1) * DAYS_PER_MONTH + (day - 1)


static func season_for_day(total_days: int) -> StringName:
	if total_days < 0:
		return &""
	return SEASONS[(total_days % DAYS_PER_YEAR) / DAYS_PER_SEASON]
