extends SceneTree

var checks := 0
var failures := 0
var path := "user://weapon_test_%d.json" % Time.get_ticks_usec()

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
	return game

func _run() -> void:
	var bag := SurvivalInventory.new()
	var other := SurvivalInventory.new()
	check(not bag.add("frontier", 1, {"capacity": 6, "loaded": 9, "condition": 1.0}), "reject invalid weapon")
	check(bag.add("frontier") and not bag.add("frontier"), "one weapon per inventory")
	check(bag.add("ammo", 8) and bag.toggle_weapon(), "reserve and equip")
	var weight := bag.weight()
	check(bag.reload_weapon() == 6 and bag.count("ammo") == 2 and is_equal_approx(weight, bag.weight()), "reload preserves total weight")
	check(bag.fire_weapon() and bag.weapon.loaded == 5 and bag.weapon.condition < 1.0, "shot consumes round and condition")
	check(other.add("scrap", 6) and not bag.transfer_to(other, "frontier") and bag.is_armed(), "overweight transfer is atomic")
	other.restore({})
	var expected := bag.weapon_snapshot()
	check(bag.transfer_to(other, "frontier") and other.weapon_snapshot() == expected and not other.is_armed() and not bag.is_armed(), "weapon metadata transfers and equipment clears")

	var game := new_game()
	await frames(8)
	var old: Dictionary = game._snapshot()
	old.erase("gear_revision")
	old.player.erase("weapon")
	old.player.erase("weapon_equipped")
	old.loot = old.loot.filter(func(entry): return entry.item not in ["frontier", "ammo"])
	for entry in old.loot:
		entry.erase("weapon")
		entry.erase("units")
	check(game.store.save_world(old), "old format save accepted")
	game.queue_free()
	await process_frame
	game = new_game()
	check(game.loot.size() == old.loot.size() + 3, "old world receives new gear once")
	check(game.save_game(), "migration saved")
	game.queue_free()
	await process_frame
	game = new_game()
	check(game.loot.size() == old.loot.size() + 3, "migration idempotent")

	var p: SurvivalPlayer = game.player
	for item in game.loot:
		if item.item_id in ["frontier", "ammo"]:
			check(item.take(p.inventory), "collect " + item.item_id)
	game.hud.selected_item = "frontier"
	game._action("equip")
	check(p.inventory.is_armed(), "equip via game action")
	var reserve := p.inventory.count("ammo")
	game._action("reload")
	check(p.inventory.weapon.loaded == 6 and p.inventory.count("ammo") == reserve - 6, "reload via game action")
	game._action("attack")
	check(p.inventory.weapon.loaded == 6, "reload cooldown blocks immediate fire")

	p.set_physics_process(false)
	p.position = Vector3(0, 0.3, 10)
	p.rotation = Vector3.ZERO
	p.pitch.rotation = Vector3.ZERO
	var enemy: SurvivalInfected = game.infected[0]
	enemy.set_physics_process(false)
	enemy.position = p.position + Vector3(0, 0, -4)
	await frames(5)
	game.attack_cooldown = 0.0
	game._action("attack")
	check(enemy.health == 17.0 and p.inventory.weapon.loaded == 5, "aimed shot damages infected")
	p.pitch.rotation.x = 1.25
	game.attack_cooldown = 0.0
	game._action("attack")
	check(p.inventory.weapon.loaded == 4 and enemy.health == 17.0, "miss also consumes ammunition")
	expected = p.inventory.weapon_snapshot()
	var saved: Dictionary = game.store.load_world()
	check(saved.player.weapon.loaded == 4 and is_equal_approx(saved.player.weapon.condition, expected.condition), "miss saved to disk")
	var invalid: Dictionary = game._snapshot()
	invalid.player.weapon.loaded = 7
	check(not game.store.save_world(invalid), "invalid magazine rejected by save validation")
	p.pitch.rotation.x = 0.0
	game._action("drop")
	check(not p.inventory.is_armed() and p.inventory.count("frontier") == 0, "dropping clears equipped gun")
	var dropped: SurvivalLoot = game.loot.back()
	check(dropped.item_id == "frontier" and dropped.weapon_data == expected, "world loot retains weapon metadata")
	game.queue_free()
	await process_frame
	game = new_game()
	p = game.player
	dropped = game.loot.back()
	check(dropped.item_id == "frontier" and dropped.weapon_data.loaded == 4 and is_equal_approx(dropped.weapon_data.condition, expected.condition), "ground weapon survives reload")
	check(dropped.take(p.inventory), "recover dropped weapon")
	game.hud.selected_item = "frontier"
	game._action("equip")
	game.queue_free()
	await process_frame
	game = new_game()
	p = game.player
	check(p.inventory.is_armed() and p.inventory.weapon.loaded == 4 and is_equal_approx(p.inventory.weapon.condition, expected.condition), "equipped weapon survives reload")
	p.vitals.hurt(1000)
	check(game.save_game(), "save death with weapon")
	check(game.corpses.size() == 1 and p.inventory.count("frontier") == 0, "no duplicate after death")
	game.queue_free()
	await process_frame
	game = new_game()
	p = game.player
	check(game.corpses.size() == 1 and game.corpses[0].weapon_data.loaded == 4, "corpse weapon restored")
	game._action("restart")
	var corpse: SurvivalCorpse = game.corpses[0]
	for i in range(40):
		if p.inventory.count("frontier") > 0 or corpse.take_one(p.inventory).is_empty():
			break
	check(p.inventory.count("frontier") == 1 and p.inventory.weapon.loaded == 4 and is_equal_approx(p.inventory.weapon.condition, expected.condition), "new survivor inherits exact gun state")
	check(not corpse.items.has("frontier") and corpse.weapon_data.is_empty(), "corpse no longer owns gun")
	check(game.save_game(), "save reclaimed weapon")
	game.queue_free()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	print("RESULT: %d/%d weapon integration checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
