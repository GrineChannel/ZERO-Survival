extends SceneTree

func _initialize() -> void:
	var a := SurvivalInventory.new()
	var b := SurvivalInventory.new()
	assert(a.add("water", 3))
	assert(a.transfer_to(b, "water", 2))
	assert(a.count("water") == 1 and b.count("water") == 2)
	assert(not a.transfer_to(b, "water", 2))
	assert(not a.transfer_to(a, "water"))
	assert(not a.remove("water", -1))
	assert(b.add("scrap", 5))
	assert(not a.transfer_to(b, "water"))
	assert(a.count("water") == 1 and b.count("water") == 2)
	assert(a.remove("water") and not a.counts.has("water"))
	print("Inventory transfer checks passed")
	quit()
