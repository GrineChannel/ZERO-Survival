extends SceneTree

const Weapon = preload("res://scripts/simulation/weapon_state.gd")

func _initialize() -> void:
	var w = Weapon.new(6, 0, 1.0)
	var ok: bool = not w.fire()
	ok = w.reload(-1) == 0 and ok
	ok = w.reload(3) == 3 and w.loaded == 3 and ok
	ok = w.reload(99) == 3 and w.loaded == 6 and ok
	ok = w.reload(1) == 0 and ok
	ok = w.fire() and w.loaded == 5 and is_equal_approx(w.condition, 0.995) and ok
	var broken = Weapon.new(6, 1, 0.0)
	ok = not broken.fire() and broken.reload(5) == 0 and broken.loaded == 1 and ok
	var worn = Weapon.new(1, 1, 0.001)
	ok = worn.fire() and worn.condition == 0.0 and not worn.fire() and ok
	var bounded = Weapon.new(0, 999, 2.0)
	ok = bounded.capacity == 1 and bounded.loaded == 1 and bounded.condition == 1.0 and ok
	ok = w.snapshot() == {"capacity": 6, "loaded": 5, "condition": w.condition} and ok
	print("Weapon state checks: ", ok)
	quit(0 if ok else 1)
