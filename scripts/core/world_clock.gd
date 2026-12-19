class_name SurvivalWorldClock
extends RefCounted

const DAY_SECONDS := 480.0 * 60.0
const SEASON_DAYS := 30
const YEAR_DAYS := 120
const START_SECONDS := DAY_SECONDS / 3.0
const SEASONS := ["Весна", "Лето", "Осень", "Зима"]
var seconds := 0.0

func advance(delta: float) -> void:
	if is_finite(delta) and delta > 0.0:
		seconds += delta

func minutes() -> float:
	return fposmod((seconds + START_SECONDS) / DAY_SECONDS * 1440.0, 1440.0)

func day() -> int:
	return floori((seconds + START_SECONDS) / DAY_SECONDS)

func season_index() -> int:
	return (day() % YEAR_DAYS) / SEASON_DAYS

func year() -> int:
	return day() / YEAR_DAYS + 1

func label() -> String:
	var m := int(minutes())
	return "%02d:%02d · %s %d/%d · Год %d" % [m / 60, m % 60, SEASONS[season_index()], day() % SEASON_DAYS + 1, SEASON_DAYS, year()]
