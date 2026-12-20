extends SceneTree

var checks := 0
var failures := 0
var path := "user://storage_test_%d.json" % Time.get_ticks_usec()

func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		printerr("FAIL: ", label)

func _initialize() -> void:
	call_deferred("_run")

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func new_game() -> Node:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.save_path = path
	root.add_child(game)
	game.set_process(false)
	game.player.set_physics_process(false)
	for enemy in game.infected:
		enemy.set_physics_process(false)
	return game

func tap(hud: SurvivalHUD, button: Button) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 3
	event.pressed = true
	event.position = button.get_global_rect().get_center()
	hud._input(event)

func layout_fits(panel: SurvivalInventoryPanel) -> bool:
	var bounds := Rect2(Vector2.ZERO, panel.size)
	var rects: Array[Rect2] = []
	for group in [panel.player_rows, panel.storage_rows, panel.actions]:
		for button in group.values():
			if not button.visible:
				continue
			var rect := Rect2(button.position, button.size)
			if not bounds.encloses(rect):
				return false
			for other in rects:
				if rect.intersects(other):
					return false
			rects.append(rect)
	return true

func _run() -> void:
	var bag := SurvivalInventory.new()
	var box := SurvivalInventory.new(SurvivalInventory.STORAGE_CAPACITY)
	check(bag.capacity() == 8.0 and not bag.toggle_backpack("daypack"), "base capacity and missing pack")
	check(bag.add("daypack") and bag.toggle_backpack("daypack") and bag.capacity() == 16.0, "daypack adds capacity")
	check(bag.add("scrap", 10) and not bag.toggle_backpack("daypack"), "cannot unequip overloaded pack")
	check(not bag.remove("daypack") and not bag.transfer_to(box, "daypack") and box.count("daypack") == 0, "blocked removal and transfer are atomic")
	check(bag.add("fieldpack") and bag.toggle_backpack("fieldpack") and bag.capacity() == 24.0, "fieldpack replaces daypack")
	check(bag.add("scrap", 5) and not bag.toggle_backpack("daypack"), "cannot switch to smaller pack under load")
	check(bag.transfer_to(box, "scrap", 15) and bag.transfer_to(box, "fieldpack") and bag.capacity() == 8.0, "unload then transfer equipped pack")
	check(box.count("scrap") == 15 and box.count("fieldpack") == 1 and not box.toggle_backpack("fieldpack") and box.capacity() == 32.0, "container capacity stays fixed")
	check(not box.add("scrap", 20), "container rejects overload")
	check(SurvivalWorldStore.valid_counts({"scrap": 15}, {}, 24.0) and not SurvivalWorldStore.valid_counts({"scrap": 15}), "distinct capacity validation")
	bag.restore({"scrap": 15, "fieldpack": 1}, {}, "fieldpack")
	check(bag.count("scrap") == 15 and bag.capacity() == 24.0, "restore loaded pack regardless of item order")

	var game := new_game()
	await frames(5)
	var old: Dictionary = game._snapshot()
	old.erase("storage")
	old.erase("storage_revision")
	old.player.erase("backpack")
	check(game.store.save_world(old), "0.3.0 save accepted without storage fields")
	game.queue_free()
	await process_frame
	game = new_game()
	check(game.storages.size() == 2 and game.storages.station_supply.inventory.count("daypack") == 1, "old world receives two new containers")
	var p: SurvivalPlayer = game.player
	var crate: SurvivalStorage = game.storages.station_supply
	p.position = crate.position + Vector3(0, -0.1, 1.3)
	await frames(5)
	check(game.nearby_storage() == crate, "container reachable inside station")
	game._action("inventory")
	check(game.hud.panel.visible and game.active_storage == crate, "inventory opens nearby storage")
	check(game.hud.movement == Vector2.ZERO and not game.hud.sprint, "movement input resets on opening")
	var panel: SurvivalInventoryPanel = game.hud.panel
	check(panel.storage_rows.daypack.visible and panel.player_rows.bandage.visible, "panel shows both inventories")
	tap(game.hud, panel.storage_rows.daypack)
	check(panel.selected_storage == "daypack", "touch selects storage item")
	tap(game.hud, panel.actions.take_one)
	check(p.inventory.count("daypack") == 1 and crate.inventory.count("daypack") == 0, "touch takes exactly one item")
	game._update_hud()
	tap(game.hud, panel.player_rows.daypack)
	check(game.hud.selected_item == "daypack", "touch selects player item")
	game._update_hud()
	tap(game.hud, panel.actions.equip)
	game._update_hud()
	check(p.inventory.backpack == "daypack" and p.inventory.capacity() == 16.0, "touch equips backpack")
	check(p.inventory.add("frontier", 1, {"capacity": 6, "loaded": 4, "condition": 0.8}) and p.inventory.toggle_weapon(), "armed gun prepared")
	game._update_hud()
	tap(game.hud, panel.player_rows.frontier)
	game._update_hud()
	tap(game.hud, panel.actions.put_one)
	check(p.inventory.count("frontier") == 0 and not p.inventory.is_armed() and crate.inventory.weapon.loaded == 4, "touch deposits exact gun state")
	game.hud.panel.selected_storage = "ration"
	game._action("take_all")
	check(p.inventory.count("ration") == 2 and crate.inventory.count("ration") == 0, "whole-stack transfer")
	# Walking away and wall obstructions must not grant remote access.
	p.position = crate.position + Vector3(0, -0.1, -1.5)
	await frames(5)
	check(not game._storage_in_reach(crate), "wall blocks access")
	game.hud.panel.selected_storage = "water"
	game._action("take_all")
	check(p.inventory.count("water") == 0 and crate.inventory.count("water") == 1, "remote transfer blocked")
	p.position = crate.position + Vector3(0, -0.1, 1.3)
	await frames(5)
	game._action("close")
	game._action("inventory")
	game.hud.panel.selected_storage = "water"
	game._action("take_all")
	check(crate.inventory.count("water") == 0 and p.inventory.count("water") == 1, "return to crate and take water")
	game.hud.panel.selected_storage = "frontier"
	game._action("take_one")
	check(crate.inventory.counts.is_empty() and p.inventory.weapon.loaded == 4 and is_equal_approx(p.inventory.weapon.condition, 0.8), "recover gun and empty crate exactly")
	check(p.inventory.add("scrap", 6) and p.inventory.weight() > 8.0, "loaded bag exceeds base weight")
	check(game.save_game(), "save enlarged inventory and empty crate")
	var snapshot: Dictionary = game._snapshot()
	var invalid := snapshot.duplicate(true)
	invalid.player.backpack = "fieldpack"
	check(not game.store.save_world(invalid), "save rejects phantom backpack")
	invalid = snapshot.duplicate(true)
	invalid.player.backpack = ""
	check(not game.store.save_world(invalid), "save rejects overweight player without pack")
	invalid = snapshot.duplicate(true)
	invalid.storage.erase("station_supply")
	check(not game.store.save_world(invalid), "save rejects missing container")
	game.queue_free()
	await process_frame
	game = new_game()
	p = game.player
	crate = game.storages.station_supply
	check(crate.inventory.counts.is_empty(), "empty container stays empty after reload")
	check(p.inventory.backpack == "daypack" and p.inventory.capacity() == 16.0 and p.inventory.count("scrap") == 6 and p.inventory.weapon.loaded == 4, "equipped and loaded backpack restored")
	var before := p.inventory.counts.duplicate(true)
	p.vitals.hurt(1000)
	check(game.save_game() and game.corpses.size() == 1 and game.corpses[0].items == before, "death preserves expanded inventory correctly")
	check(p.inventory.capacity() == 8.0 and p.inventory.counts.is_empty(), "death clears backpack")
	game.queue_free()
	await process_frame
	game = new_game()
	p = game.player
	check(game.corpses.size() == 1 and game.corpses[0].items == before and not p.vitals.alive(), "large corpse contents reload")
	game._action("restart")
	check(p.inventory.capacity() == 8.0 and p.inventory.count("daypack") == 0 and game.storages.station_supply.inventory.counts.is_empty(), "new life does not refill containers or retain pack")
	# Exercise the densest screen at the reference Android logical resolution.
	var full := SurvivalInventory.new()
	full.add("fieldpack")
	full.toggle_backpack("fieldpack")
	for item in SurvivalInventory.ITEMS:
		if item != "fieldpack":
			full.add(item)
	var other: SurvivalStorage = game.storages.station_equipment
	other.inventory.restore(full.counts, full.weapon_snapshot())
	panel = game.hud.panel
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.size = Vector2(1280, 720)
	panel.show_inventory(full, other, "fieldpack", "")
	check(full.counts.size() == SurvivalInventory.ITEMS.size() and layout_fits(panel), "all item rows and controls fit 1280x720 without overlap")
	panel.size = Vector2(1600, 720)
	panel.refresh(full, other, "fieldpack", "")
	check(layout_fits(panel), "inventory adapts to wider landscape screen")
	game.queue_free()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	print("RESULT: %d/%d storage integration checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
