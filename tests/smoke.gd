extends SceneTree

var failures := 0
var checks := 0

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)
	else:
		print("PASS: ", description)

func _initialize() -> void:
	call_deferred("_run")

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func _run() -> void:
	var v := SurvivalVitals.new()
	var inv := SurvivalInventory.new()
	check(v.alive(), "new character is alive")
	v.tick(12, true, true, 10)
	check(v.food < 75 and v.water < 70 and v.stamina < 100, "activity consumes resources")
	v.hurt(10, 2)
	var hp := v.health
	v.tick(5, false, false, 10)
	check(v.health < hp and v.bleeding > 0, "wounds cause ongoing damage")
	check(inv.add("bandage") and inv.use("bandage", v) and v.bleeding == 0, "bandage consumed and bleeding reduced")
	check(not inv.add("unknown") and not inv.add("water", -2), "invalid loot rejected")
	check(not inv.add("water", 99) and inv.weight() == 0, "overweight pickup atomic")
	check(inv.add("water") and inv.use("water", v) and v.water == 100, "water restored")
	v.hurt(1000)
	check(not v.alive() and not v.consume("ration"), "death prevents consumption")

	var game = load("res://scenes/main.tscn").instantiate()
	game.persistence_enabled = false
	root.add_child(game)
	await frames(75)
	var p: SurvivalPlayer = game.player
	check(is_instance_valid(p) and p.vitals.alive(), "scene starts")
	check(p.is_on_floor() and absf(p.position.y) < 0.35, "terrain collision holds character")
	check(game.terrain.chunks.size() == 9, "nine nearby terrain chunks")
	check(game.loot.size() == 13 and game.infected.size() == 3, "station content spawned")
	game.set_process(false)
	var old := p.position
	p.move_input = Vector2(0, -1)
	await frames(45)
	p.move_input = Vector2.ZERO
	check(p.position.z < old.z - 1.0, "character moves on terrain")
	p.switch_camera()
	check(p.third_person and p.view.get_parent() == p.arm and p.avatar.visible, "third person camera")
	p.switch_camera()
	check(not p.third_person and p.view.get_parent() == p.pitch and not p.avatar.visible, "first person camera")
	var item: SurvivalLoot = game.loot[0]
	p.position = item.position + Vector3(0, 0.05, 0.75)
	p.velocity = Vector3.ZERO
	await frames(8)
	check(game.nearby_loot() == item, "nearby loot selected")
	game._action("interact")
	check(p.inventory.count("ration") == 1 and item.collected, "pickup transfers loot")
	await frames(2)
	game._action("ration")
	check(p.inventory.count("ration") == 0 and p.vitals.food > 90, "food consumption through game action")
	var h: float = game.terrain.height_at(94.0, -55.0)
	p.position = Vector3(94, h + 0.5, -55)
	p.velocity = Vector3.ZERO
	game.terrain.update_center(p.position)
	await frames(45)
	check(game.terrain.chunks.size() == 9 and game.terrain.center == Vector2i(1,-1), "streaming loads and unloads sectors")
	check(p.is_on_floor() and p.position.y > -10, "new sector has collision")
	var enemy: SurvivalInfected = game.infected[0]
	enemy.position = p.position + Vector3(0, 0, -1.2)
	enemy.velocity = Vector3.ZERO
	enemy.cooldown = 0.0
	p.rotation = Vector3.ZERO
	p.pitch.rotation = Vector3.ZERO
	await frames(12)
	check(p.vitals.bleeding > 0, "infected can injure player")
	var enemy_hp := enemy.health
	game._action("attack")
	check(enemy.health < enemy_hp, "melee damages infected in range")
	p.vitals.hurt(1000)
	check(not p.vitals.alive(), "character death")
	check(not p.inventory.use("bandage", p.vitals), "dead character cannot use items")
	game.queue_free()
	await process_frame
	print("RESULT: %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
