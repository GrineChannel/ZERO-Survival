extends Node3D

var terrain: SurvivalTerrain
var player: SurvivalPlayer
var hud: SurvivalHUD
var sun: DirectionalLight3D
var environment: Environment
const SPAWN := Vector3(0, 0.3, 10)
const AUTOSAVE_SECONDS := 20.0
const GEAR_REVISION := 1
const STORAGE_REVISION := 1
var storages: Dictionary = {}
var active_storage: SurvivalStorage
var clock := SurvivalWorldClock.new()
var world_minutes := 8.0 * 60.0
var persistence_enabled := true
var save_path := "user://world.json"
var store: SurvivalWorldStore
var save_timer := 0.0
var initialized := false
var death_recorded := false
var corpses: Array[SurvivalCorpse] = []
var status := "Найдите припасы в заброшенной станции."
var attack_cooldown := 0.0
var stream_timer := 0.0
var loot: Array[SurvivalLoot] = []
var infected: Array[SurvivalInfected] = []

func _ready() -> void:
	store = SurvivalWorldStore.new(save_path)
	var saved := store.load_world() if persistence_enabled else {}
	_setup_sky()
	terrain = SurvivalTerrain.new()
	add_child(terrain)
	var start := SPAWN
	if not saved.is_empty():
		clock.seconds = float(saved.seconds)
		start = SurvivalWorldStore.decode_vec(saved.player.position)
	terrain.update_center(start)
	_build_station(saved.is_empty())
	player = SurvivalPlayer.new()
	player.position = start
	add_child(player)
	if saved.is_empty():
		for p in [Vector3(-19, 0.3, -13), Vector3(21, 0.3, -16), Vector3(-15, 0.3, -25)]:
			_spawn_enemy(p)
	else:
		_restore(saved)
		if int(saved.get("gear_revision", 0)) < GEAR_REVISION:
			_spawn_weapon_loot()
		status = "Мир загружен из резервной копии." if store.recovered else "Мир загружен."
	_build_storage(saved)
	if store.broken:
		status = "Сохранение повреждено. Автосохранение отключено."
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = SurvivalHUD.new()
	layer.add_child(hud)
	hud.action_requested.connect(_action)
	hud.look_requested.connect(player.look)
	initialized = true
	_update_hud()

func _spawn_enemy(at: Vector3) -> SurvivalInfected:
	var enemy := SurvivalInfected.new()
	enemy.position = at
	enemy.target = player
	add_child(enemy)
	infected.append(enemy)
	return enemy

func _spawn_corpse(at: Vector3, items: Dictionary, expiry: float, weapon_data: Dictionary = {}) -> SurvivalCorpse:
	var corpse := SurvivalCorpse.new()
	corpse.setup(items, expiry, weapon_data)
	corpse.position = at
	add_child(corpse)
	corpses.append(corpse)
	return corpse

func _restore(data: Dictionary) -> void:
	var p: Dictionary = data.player
	player.vitals.restore(p.vitals)
	player.inventory.restore(p.inventory, p.get("weapon", {}), str(p.get("backpack", "")))
	player.inventory.weapon_equipped = bool(p.get("weapon_equipped", false))
	player.inventory.worn = str(p.get("worn", ""))
	player.inventory.extra_worn = p.get("extra_worn", {}).duplicate(true)
	player.rotation.y = float(p.yaw)
	player.pitch.rotation.x = float(p.pitch)
	if bool(p.third_person):
		player.switch_camera()
	death_recorded = not player.vitals.alive()
	for entry in data.loot:
		_spawn_loot(entry.item, SurvivalWorldStore.decode_vec(entry.position), int(entry.get("units", 1)), entry.get("weapon", {}))
	for entry in data.infected:
		var enemy := _spawn_enemy(SurvivalWorldStore.decode_vec(entry.position))
		enemy.home = SurvivalWorldStore.decode_vec(entry.home)
		enemy.health = float(entry.health)
		enemy.phase = float(entry.phase)
	for entry in data.corpses:
		if float(entry.expires) > clock.seconds:
			_spawn_corpse(SurvivalWorldStore.decode_vec(entry.position), entry.items, float(entry.expires), entry.get("weapon", {}))

func _snapshot() -> Dictionary:
	var saved_loot: Array = []
	for item in loot:
		if is_instance_valid(item) and not item.collected:
			saved_loot.append({"item": item.item_id, "position": SurvivalWorldStore.encode_vec(item.position), "units": item.units, "weapon": item.weapon_data.duplicate(true)})
	var saved_infected: Array = []
	for enemy in infected:
		if is_instance_valid(enemy) and enemy.health > 0.0:
			saved_infected.append({"position": SurvivalWorldStore.encode_vec(enemy.position), "home": SurvivalWorldStore.encode_vec(enemy.home), "health": enemy.health, "phase": enemy.phase})
	var saved_corpses: Array = []
	for corpse in corpses:
		if is_instance_valid(corpse) and not corpse.expired(clock.seconds):
			saved_corpses.append({"position": SurvivalWorldStore.encode_vec(corpse.position), "items": corpse.items.duplicate(true), "expires": corpse.expires_at, "weapon": corpse.weapon_data.duplicate(true)})
	var saved_storage := {}
	for id in storages:
		saved_storage[id] = storages[id].snapshot()
	return {
		"storage_revision": STORAGE_REVISION, "storage": saved_storage,
		"schema": SurvivalWorldStore.SCHEMA, "seconds": clock.seconds, "gear_revision": GEAR_REVISION,
		"player": {"position": SurvivalWorldStore.encode_vec(player.position), "yaw": player.rotation.y,
			"pitch": player.pitch.rotation.x, "third_person": player.third_person,
			"vitals": player.vitals.snapshot(), "inventory": player.inventory.counts.duplicate(true), "worn": player.inventory.worn, "extra_worn": player.inventory.extra_worn.duplicate(true), "weapon": player.inventory.weapon_snapshot(), "weapon_equipped": player.inventory.is_armed(), "backpack": player.inventory.backpack},
		"loot": saved_loot, "infected": saved_infected, "corpses": saved_corpses,
	}

func save_game() -> bool:
	if not initialized or not persistence_enabled:
		return false
	_record_death()
	var success := store.save_world(_snapshot())
	if success:
		save_timer = 0.0
	return success

func _record_death() -> bool:
	if player.vitals.alive() or death_recorded:
		return false
	death_recorded = true
	if is_instance_valid(hud):
		_close_inventory()
	var at := player.position
	if at.y < -15.0:
		at.y = terrain.height_at(at.x, at.z) + 0.15
	_spawn_corpse(at, player.inventory.counts, clock.seconds + SurvivalCorpse.LIFETIME_SECONDS, player.inventory.weapon_snapshot())
	player.inventory.restore({})
	status = "Персонаж погиб. Тело останется на 60 минут игры."
	return true

func _expire_corpses() -> void:
	for i in range(corpses.size() - 1, -1, -1):
		var corpse := corpses[i]
		if not is_instance_valid(corpse) or corpse.expired(clock.seconds):
			if is_instance_valid(corpse):
				corpse.queue_free()
			corpses.remove_at(i)

func _notification(what: int) -> void:
	if initialized and (what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_CLOSE_REQUEST):
		save_game()

func _setup_sky() -> void:
	var world := WorldEnvironment.new()
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color("#718c9c")
	mat.sky_horizon_color = Color("#b8c2c0")
	mat.ground_bottom_color = Color("#414842")
	mat.ground_horizon_color = Color("#a7ad9e")
	sky.sky_material = mat
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c1cbd2")
	environment.ambient_light_energy = 0.55
	environment.fog_enabled = true
	environment.fog_light_color = Color("#a5b2b1")
	environment.fog_density = 0.007
	world.environment = environment
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -40, 0)
	sun.light_color = Color("#ffefd0")
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)

func _box(at: Vector3, extent: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	add_child(body)
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = extent
	var coll := CollisionShape3D.new()
	coll.shape = shape
	body.add_child(coll)
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = extent
	visual.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	visual.material_override = mat
	body.add_child(visual)

func _build_station(with_loot: bool) -> void:
	# Original layout: two open-door maintenance buildings, a yard and barriers.
	for center in [Vector3(4, 0, -5), Vector3(15, 0, -9)]:
		var wall := Color("#777970")
		_box(center + Vector3(0, 0.08, 0), Vector3(8, 0.16, 7), Color("#55564b"))
		_box(center + Vector3(-4, 1.6, 0), Vector3(0.25, 3.2, 7), wall)
		_box(center + Vector3(4, 1.6, 0), Vector3(0.25, 3.2, 7), wall)
		_box(center + Vector3(0, 1.6, -3.5), Vector3(8, 3.2, 0.25), wall)
		_box(center + Vector3(-2.5, 1.6, 3.5), Vector3(3, 3.2, 0.25), wall)
		_box(center + Vector3(2.5, 1.6, 3.5), Vector3(3, 3.2, 0.25), wall)
		_box(center + Vector3(0, 2.8, 3.5), Vector3(2, 0.8, 0.25), wall)
		_box(center + Vector3(0, 3.35, 0), Vector3(8.5, 0.28, 7.5), Color("#4b5351"))
		_box(center + Vector3(2.7, 0.45, -1.7), Vector3(1.4, 0.9, 1.2), Color("#705e46"))
		_box(center + Vector3(-2.7, 0.35, -2.0), Vector3(1, 0.7, 1), Color("#62674e"))
		if with_loot:
			_spawn_loot("ration", center + Vector3(0.8, 0.35, -0.7))
			_spawn_loot("water", center + Vector3(-1.3, 0.35, 0.2))
			_spawn_loot("bandage", center + Vector3(-0.1, 0.35, -2.0))
			_spawn_loot("scrap", center + Vector3(2.7, 1.05, -1.7))
	if with_loot:
		_spawn_loot("jacket", Vector3(1.3, 0.35, -4.0))
		_spawn_loot("coat", Vector3(13.5, 0.35, -8.0))
		_spawn_loot("hat", Vector3(2.0, 0.35, -5.0))
		_spawn_loot("pants", Vector3(14.0, 0.35, -9.0))
		_spawn_loot("boots", Vector3(16.0, 0.35, -8.0))
		_spawn_weapon_loot()
	for i in 5:
		_box(Vector3(-3.5, 0.55, -3 - i * 2.5), Vector3(1.0, 1.1, 1.7), Color("#777e76"))

func _build_storage(saved: Dictionary) -> void:
	var previous: Dictionary = saved.get("storage", {})
	for id in SurvivalStorage.DEFINITIONS:
		var record: Dictionary = previous.get(id, {"items": SurvivalStorage.DEFINITIONS[id].initial})
		var container := SurvivalStorage.new()
		container.setup(id, record.items, record.get("weapon", {}))
		add_child(container)
		storages[id] = container

func _spawn_weapon_loot() -> void:
	# New content appears once in existing worlds, without restoring collected loot.
	_spawn_loot(SurvivalInventory.WEAPON_ID, Vector3(14.5, 0.35, -10.0))
	_spawn_loot(SurvivalInventory.AMMO_ID, Vector3(16.0, 0.35, -10.0), 8)
	_spawn_loot(SurvivalInventory.AMMO_ID, Vector3(3.0, 0.35, -6.0), 6)

func _spawn_loot(id: String, at: Vector3, units: int = 1, weapon_data: Dictionary = {}) -> void:
	var item := SurvivalLoot.new()
	item.setup(id, units, weapon_data)
	item.position = at
	add_child(item)
	loot.append(item)

func _process(delta: float) -> void:
	clock.advance(delta)
	attack_cooldown = maxf(0, attack_cooldown - delta)
	world_minutes = clock.minutes()
	# 480 real minutes per full in-game day.
	var daylight := clampf(sin((world_minutes / 1440.0 - 0.25) * TAU) * 1.2, 0.05, 1.0)
	sun.rotation_degrees.x = -sin((world_minutes / 1440.0 - 0.25) * TAU) * 75.0
	sun.light_energy = daylight
	environment.ambient_light_energy = 0.13 + daylight * 0.42
	player.ambient = float([6.0, 13.0, 1.0, -9.0][clock.season_index()]) + daylight * 10.0
	var keyboard := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	player.move_input = Vector2.ZERO if hud.panel.visible else (keyboard + hud.movement).limit_length(1.0)
	player.wants_sprint = not hud.panel.visible and (hud.sprint or Input.is_physical_key_pressed(KEY_SHIFT))
	stream_timer += delta
	if stream_timer >= 0.25:
		terrain.update_center(player.position)
		stream_timer = 0
	_expire_corpses()
	var newly_dead := _record_death()
	save_timer += delta
	if newly_dead or save_timer >= AUTOSAVE_SECONDS:
		save_timer = 0.0
		if persistence_enabled and not save_game():
			status = "Не удалось сохранить мир."
	_update_hud()

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(player):
		return
	if hud.panel.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_I, KEY_ESCAPE]:
			_close_inventory()
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_action("attack")
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE else Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.look(event.relative)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E: _action("interact")
			KEY_V: _action("camera")
			KEY_1: _action("ration")
			KEY_2: _action("water")
			KEY_3: _action("bandage")
			KEY_F5: _action("save")
			KEY_I: _action("inventory")
			KEY_R: _action("reload")
			KEY_Q: _action("equip")
			KEY_G: _action("drop")
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func nearby_loot() -> SurvivalLoot:
	var best: SurvivalLoot = null
	var distance := 2.2
	for item in loot:
		if not is_instance_valid(item) or item.collected:
			continue
		var d := player.global_position.distance_to(item.global_position)
		if d < distance:
			var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP, item.global_position)
			ray.exclude = [player.get_rid()]
			if player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				best = item
				distance = d
	return best

func nearby_corpse() -> SurvivalCorpse:
	var best: SurvivalCorpse = null
	var distance := 2.2
	for corpse in corpses:
		if not is_instance_valid(corpse) or corpse.expired(clock.seconds):
			continue
		var d := player.global_position.distance_to(corpse.global_position)
		if d < distance:
			var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP, corpse.global_position + Vector3.UP * 0.25)
			ray.exclude = [player.get_rid()]
			if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				best = corpse
				distance = d
	return best

func _storage_in_reach(container: SurvivalStorage) -> bool:
	if not is_instance_valid(container) or player.global_position.distance_to(container.global_position) >= 2.4:
		return false
	var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP, container.global_position)
	ray.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.get("collider") == container

func nearby_storage() -> SurvivalStorage:
	var best: SurvivalStorage
	var distance := 2.4
	for container in storages.values():
		var d: float = player.global_position.distance_to(container.global_position)
		if d < distance and _storage_in_reach(container):
			best = container
			distance = d
	return best

func _open_inventory(container: SurvivalStorage = null) -> void:
	active_storage = container
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.move_input = Vector2.ZERO
	player.wants_sprint = false
	hud.set_inventory_open(true, player.inventory, active_storage, status)

func _close_inventory() -> void:
	active_storage = null
	hud.set_inventory_open(false, player.inventory, null, status)

func _transfer_storage(action: String) -> void:
	if not hud.panel.visible or not _storage_in_reach(active_storage):
		active_storage = null
		status = "Ящик вне досягаемости."
		return
	var putting := action.begins_with("put_")
	var from_bag: SurvivalInventory = player.inventory if putting else active_storage.inventory
	var to_bag: SurvivalInventory = active_storage.inventory if putting else player.inventory
	var item: String = hud.selected_item if putting else hud.panel.selected_storage
	var units: int = from_bag.count(item) if action.ends_with("_all") else 1
	if from_bag.transfer_to(to_bag, item, units):
		status = "%s: %s ×%d" % ["В ящик" if putting else "Взято", SurvivalInventory.ITEMS[item].label, units]
		save_game()
	else:
		status = "Перенос невозможен: перегруз, экипировка или нет предмета."

func _action(action: String) -> void:
	if action == "save":
		status = "Мир сохранён." if save_game() else "Не удалось сохранить мир."
		return
	if action == "restart":
		if not player.vitals.alive():
			_record_death()
			terrain.update_center(SPAWN)
			player.new_life(SPAWN)
			death_recorded = false
			attack_cooldown = 0.0
			status = "Новый персонаж. Мир не сброшен."
			save_game()
		return
	if not player.vitals.alive():
		return
	if action == "close" or (action == "inventory" and hud.panel.visible):
		_close_inventory()
		return
	if action == "inventory":
		_open_inventory(nearby_storage())
		return
	if action in ["put_one", "put_all", "take_one", "take_all"]:
		_transfer_storage(action)
		_update_hud()
		return
	if action == "use_selected":
		if hud.selected_item in ["ration", "water", "bandage"]:
			_action(hud.selected_item)
			_update_hud()
		return
	if hud.panel.visible and action in ["attack", "interact", "camera", "reload"]:
		return
	if action == "equip":
		if hud.selected_item == SurvivalInventory.WEAPON_ID:
			if player.inventory.toggle_weapon():
				status = "Карабин в руках." if player.inventory.is_armed() else "Карабин убран."
				save_game()
		elif SurvivalInventory.BACKPACKS.has(hud.selected_item):
			if player.inventory.toggle_backpack(hud.selected_item):
				status = "Грузоподъёмность: %.0f кг" % player.inventory.capacity()
				save_game()
			else:
				status = "Сначала освободите место для смены рюкзака."
		elif player.inventory.toggle_clothing(hud.selected_item):
			status = "Одежда изменена."
			save_game()
		return
	if action == "drop":
		var id: String = hud.selected_item
		if player.inventory.count(id) <= 0:
			return
		if not player.inventory.can_remove(id):
			status = "Сначала освободите рюкзак."
			return
		var at := player.position + Vector3.UP * 0.35
		var forward := -player.global_transform.basis.z
		var ray := PhysicsRayQueryParameters3D.create(at, at + forward * 0.9)
		ray.exclude = [player.get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			status = "Нет места для предмета."
			return
		var weapon_data := player.inventory.weapon_snapshot() if id == SurvivalInventory.WEAPON_ID else {}
		if player.inventory.remove(id):
			_spawn_loot(id, at + forward * 0.9, 1, weapon_data)
			status = "Выброшено: " + SurvivalInventory.ITEMS[id]["label"]
			save_game()
		return
	if action == "reload":
		if attack_cooldown > 0.0:
			return
		var loaded := player.inventory.reload_weapon()
		if loaded > 0:
			attack_cooldown = 1.0
			status = "Перезаряжено: %d" % loaded
			save_game()
		else:
			status = "Нет патронов, магазин полон или оружие не готово."
		return
	match action:
		"camera":
			player.switch_camera()
		"interact":
			var item := nearby_loot()
			if item != null:
				var label: String = SurvivalInventory.ITEMS[item.item_id]["label"]
				if item.units > 1:
					label += " ×%d" % item.units
				if item.take(player.inventory):
					status = "Взято: " + label
					save_game()
				else:
					status = "Недостаточно места в рюкзаке."
			else:
				var corpse := nearby_corpse()
				if corpse == null:
					var container := nearby_storage()
					if container != null:
						_open_inventory(container)
					else:
						status = "Поблизости нет припасов."
				else:
					var taken := corpse.take_one(player.inventory)
					if taken.is_empty():
						status = "Тело пусто или рюкзак заполнен."
					else:
						status = "С тела: " + SurvivalInventory.ITEMS[taken]["label"]
						save_game()
		"ration", "water", "bandage":
			if player.inventory.use(action, player.vitals):
				status = "Предмет использован."
				save_game()
			else:
				status = "Нет предмета или сейчас он не нужен."
		"attack":
			if attack_cooldown > 0.0:
				return
			var armed := player.inventory.is_armed()
			if armed and not player.inventory.fire_weapon():
				status = "Оружие пусто или сломано."
				attack_cooldown = 0.3
				return
			attack_cooldown = 0.55 if armed else 0.8
			var start := player.pitch.global_position
			var end := start - player.pitch.global_transform.basis.z * (24.0 if armed else 2.3)
			var ray := PhysicsRayQueryParameters3D.create(start, end)
			ray.exclude = [player.get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if not hit.is_empty() and hit.get("collider") is SurvivalInfected:
				hit["collider"].hurt(28 if armed else 16)
				status = "Попадание."
				save_game()
			else:
				status = "Выстрел мимо." if armed else "Удар в воздух."
				# A miss must also persist consumption and wear.
				if armed:
					save_game()

func _update_hud() -> void:
	var hint := ""
	var item := nearby_loot()
	if item != null:
		hint = "Взять: " + SurvivalInventory.ITEMS[item.item_id]["label"]
		if item.units > 1:
			hint += " ×%d" % item.units
	else:
		var corpse := nearby_corpse()
		if corpse != null:
			hint = "Обыскать тело"
		else:
			var container := nearby_storage()
			if container != null:
				hint = "Открыть: " + container.label
	hud.refresh(player, hint, status, clock.label())

	if hud.panel.visible:
		if is_instance_valid(active_storage) and not _storage_in_reach(active_storage):
			active_storage = null
			status = "Ящик вне досягаемости."
		hud.panel.refresh(player.inventory, active_storage, hud.selected_item, status)
