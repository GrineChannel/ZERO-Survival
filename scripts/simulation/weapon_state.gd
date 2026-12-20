class_name SurvivalWeaponState
extends RefCounted
## Pure offline weapon state shared by inventory and world persistence.

var capacity: int
var loaded: int
var condition: float

func _init(magazine_capacity: int = 6, rounds: int = 0, durability: float = 1.0) -> void:
	capacity = clampi(magazine_capacity, 1, 100)
	loaded = clampi(rounds, 0, capacity)
	condition = clampf(durability, 0.0, 1.0)

## Returns rounds consumed from the caller's reserve.
func reload(reserve: int) -> int:
	if condition <= 0.0:
		return 0
	var transferred := mini(maxi(reserve, 0), capacity - loaded)
	loaded += transferred
	return transferred

func fire() -> bool:
	if loaded <= 0 or condition <= 0.0:
		return false
	loaded -= 1
	condition = maxf(0.0, condition - 0.005)
	return true

func snapshot() -> Dictionary:
	return {"capacity": capacity, "loaded": loaded, "condition": condition}
