extends SceneTree

func _initialize() -> void:
	var inv := SurvivalInventory.new()
	var ok := not inv.toggle_clothing("jacket")
	ok = inv.add("jacket") and ok
	ok = inv.toggle_clothing("jacket") and inv.warmth() == 7.0 and ok
	ok = inv.add("coat") and inv.toggle_clothing("coat") and inv.warmth() == 12.0 and ok
	ok = inv.remove("coat") and inv.worn == "" and inv.warmth() == 0.0 and ok
	ok = inv.toggle_clothing("jacket") and inv.toggle_clothing("jacket") and inv.worn == "" and ok
	print("Clothing checks: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
