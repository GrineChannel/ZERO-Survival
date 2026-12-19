extends SceneTree

var checks := 0
var failures := 0
var path := "user://world_test_%d.json" % Time.get_ticks_usec()

func check(condition: bool, description: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", description)
	else:
		failures += 1
		printerr("FAIL: ", description)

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

func live_loot(game: Node) -> int:
	var count := 0
	for item in game.loot:
		if is_instance_valid(item) and not item.collected:
			count += 1
	return count

func _run() -> void:
	var clock := SurvivalWorldClock.new()
	check(clock.minutes() == 480.0 and clock.season_index() == 0, "world starts at 08:00 in spring")
	clock.advance(30 * 60)
	check(is_equal_approx(clock.minutes(), 570.0), "30 real minutes equal 90 game minutes")
	clock.seconds = SurvivalWorldClock.DAY_SECONDS * 30
	check(clock.day() == 30 and clock.season_index() == 1, "season changes every 30 game days")
	clock.seconds = SurvivalWorldClock.DAY_SECONDS * 120
	check(clock.day() == 120 and clock.year() == 2 and clock.season_index() == 0, "year changes after 120 game days")
	check(not SurvivalWorldStore.valid_counts({"water": -1}) and not SurvivalWorldStore.valid_counts({"invalid": 1}), "invalid item records rejected")
	check(not SurvivalWorldStore.valid_counts({"water": 100}) and not SurvivalWorldStore.valid_counts({"bandage": 1.5}), "overweight and fractional records rejected")
	check(not SurvivalWorldStore.valid_vec([INF, 0, 0]), "non-finite coordinate rejected")

	var game := new_game()
	await frames(20)
	var p: SurvivalPlayer = game.player
	check(live_loot(game) == 13 and game.infected.size() == 3, "new world contains initial content")
	var item: SurvivalLoot = game.loot[0]
	check(item.take(p.inventory), "take one initial item")
	p.vitals.food = 34.0
	p.vitals.bleeding = 1.5
	p.switch_camera()
	p.rotation.y = 0.6
	p.pitch.rotation.x = 0.25
	game.clock.seconds = 12345.0
	var enemy: SurvivalInfected = game.infected[0]
	enemy.hurt(10.0)
	game.infected[1].hurt(100.0)
	await frames(2)
	check(game.save_game(), "snapshot written to disk")
	var stored := SurvivalWorldStore.new(path).load_world()
	check(not stored.is_empty() and stored.loot.size() == 12 and stored.infected.size() == 2, "snapshot retains only uncollected loot and living infected")
	var expected: Vector3 = p.position
	game.queue_free()
	await process_frame
	game = new_game()
	p = game.player
	check(p.position.distance_to(expected) < 0.01 and p.third_person and is_equal_approx(p.rotation.y, 0.6), "position and camera restored")
	check(p.inventory.count("ration") == 1 and p.vitals.food < 35.0 and p.vitals.bleeding == 1.5, "inventory and physiology restored")
	check(live_loot(game) == 12 and game.infected.size() == 2 and game.infected[0].health == 35.0, "loot and infected persist across reload")
	check(game.clock.seconds == 12345.0, "calendar persists across reload")
	var before_death: Dictionary = p.inventory.counts.duplicate()
	p.vitals.hurt(1000)
	check(game.save_game(), "death immediately persisted")
	check(p.inventory.counts.is_empty() and game.corpses.size() == 1 and game.corpses[0].items == before_death, "death transfers items exactly once")
	var corpse: SurvivalCorpse = game.corpses[0]
	check(corpse.expires_at == game.clock.seconds + 3600.0, "corpse expires after one active hour")
	check(game.save_game() and game.corpses.size() == 1, "repeated save does not duplicate corpse")
	game.queue_free()
	await process_frame
	game = new_game()
	p = game.player
	check(not p.vitals.alive() and p.inventory.counts.is_empty() and game.corpses.size() == 1, "dead character cannot resurrect by reopening game")
	game._action("restart")
	check(p.vitals.alive() and p.inventory.count("ration") == 0 and p.inventory.count("bandage") == 1, "new life has starter items only")
	check(live_loot(game) == 12 and game.infected.size() == 2 and game.corpses.size() == 1, "respawn preserves world and corpse")
	corpse = game.corpses[0]
	p.position = corpse.position + Vector3(0, 0.1, 0.8)
	await frames(5)
	check(game.nearby_corpse() == corpse, "corpse is interactable nearby")
	var total_before := corpse.items.size()
	game._action("interact")
	check(corpse.items.size() < total_before, "one corpse stack transferred through interaction")
	check(game.save_game(), "corpse transfer persisted")
	game.clock.seconds = corpse.expires_at - 0.1
	game._expire_corpses()
	check(game.corpses.size() == 1, "corpse persists until expiry")
	game.clock.advance(0.2)
	game._expire_corpses()
	check(game.corpses.is_empty(), "corpse and unclaimed items removed after expiry")
	check(game.save_game(), "post-expiry save succeeds")

	var store := SurvivalWorldStore.new(path)
	var good := store.load_world()
	check(not good.is_empty() and good.corpses.is_empty(), "expired body not persisted")
	var bad := good.duplicate(true)
	bad.player.inventory = {"water": 999}
	check(not store.save_world(bad), "invalid snapshot cannot overwrite the good save")
	var handle := FileAccess.open(path, FileAccess.WRITE)
	handle.store_string("{ broken")
	handle.close()
	var backup := store.load_world()
	check(store.recovered and not backup.is_empty(), "corrupted primary recovers previous valid save")
	check(store.save_world(backup) and not store.load_world().is_empty(), "recovered save repairs primary")
	for file in [path, path + ".bak"]:
		handle = FileAccess.open(file, FileAccess.WRITE)
		handle.store_string("INVALID")
		handle.close()
	check(store.load_world().is_empty() and store.broken, "both corrupt files are detected")
	check(not store.save_world(good), "corrupted saves preserved for recovery")
	game.queue_free()
	await process_frame
	for file in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	print("RESULT: %d/%d persistence checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
