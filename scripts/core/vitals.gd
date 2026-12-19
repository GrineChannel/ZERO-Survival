class_name SurvivalVitals
extends RefCounted

var health: float = 100.0
var food: float = 75.0
var water: float = 70.0
var stamina: float = 100.0
var temperature: float = 36.8
var bleeding: float = 0.0

func alive() -> bool:
	return health > 0.0

func tick(delta: float, moving: bool, sprinting: bool, ambient: float) -> void:
	if not alive():
		return
	var activity := 1.0 + (0.6 if moving else 0.0) + (1.2 if sprinting else 0.0)
	food = clampf(food - delta * 0.035 * activity, 0, 100)
	water = clampf(water - delta * 0.06 * activity, 0, 100)
	stamina = clampf(stamina + delta * (-15.0 if sprinting else 9.0), 0, 100)
	var target := clampf(36.8 + (ambient - 15.0) * 0.07 + (0.15 if moving else 0.0), 32.0, 39.0)
	temperature = move_toward(temperature, target, delta * 0.012)
	var damage := bleeding * 0.22
	if food <= 0.0:
		damage += 0.55
	if water <= 0.0:
		damage += 1.0
	if temperature < 35.0:
		damage += 0.5
	health = clampf(health - damage * delta, 0, 100)

func hurt(amount: float, wound: float = 0.0) -> void:
	if alive():
		health = clampf(health - maxf(amount, 0.0), 0, 100)
		bleeding = clampf(bleeding + maxf(wound, 0.0), 0, 5)

func consume(item: String) -> bool:
	if not alive():
		return false
	match item:
		"ration":
			if food >= 100:
				return false
			food = minf(food + 35.0, 100)
		"water":
			if water >= 100:
				return false
			water = minf(water + 40.0, 100)
		"bandage":
			if bleeding <= 0:
				return false
			bleeding = maxf(0.0, bleeding - 2.0)
		_:
			return false
	return true

func snapshot() -> Dictionary:
	return {"health": health, "food": food, "water": water, "stamina": stamina, "temperature": temperature, "bleeding": bleeding}

func restore(data: Dictionary) -> void:
	health = float(data.health)
	food = float(data.food)
	water = float(data.water)
	stamina = float(data.stamina)
	temperature = float(data.temperature)
	bleeding = float(data.bleeding)
