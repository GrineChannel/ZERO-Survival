extends SceneTree

func _initialize() -> void:
	var inv := SurvivalInventory.new()
	var ok := inv.add("hat") and inv.add("pants") and inv.add("boots") and inv.add("jacket")
	ok = inv.toggle_clothing("hat") and inv.toggle_clothing("pants") and inv.toggle_clothing("boots") and inv.toggle_clothing("jacket") and ok
	ok = is_equal_approx(inv.warmth(), 17.0) and ok
	ok = inv.remove("hat") and not inv.extra_worn.has("head") and is_equal_approx(inv.warmth(), 14.0) and ok
	ok = inv.toggle_clothing("boots") and not inv.extra_worn.has("feet") and ok
	inv.restore({})
	ok = inv.extra_worn.is_empty() and inv.warmth() == 0.0 and ok
	print("Extra clothing checks: ", ok)
	quit(0 if ok else 1)
