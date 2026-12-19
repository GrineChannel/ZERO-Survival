extends Node3D

var terrain: SurvivalTerrain
var player: SurvivalPlayer
var hud: SurvivalHUD
var sun: DirectionalLight3D
var environment: Environment
var elapsed := 0.0
var world_minutes := 8.0 * 60.0
var status := "Найдите припасы в заброшенной станции."
var attack_cooldown := 0.0
var stream_timer := 0.0
var loot: Array[SurvivalLoot] = []
var infected: Array[SurvivalInfected] = []

func _ready() -> void:
	_setup_sky()
	terrain = SurvivalTerrain.new()
	add_child(terrain)
	terrain.update_center(Vector3.ZERO)
	_build_station()
	player = SurvivalPlayer.new()
	player.position = Vector3(0, 0.3, 10)
	add_child(player)
	for p in [Vector3(-19, 0.3, -13), Vector3(21, 0.3, -16), Vector3(-15, 0.3, -25)]:
		var enemy := SurvivalInfected.new()
		enemy.position = p
		enemy.target = player
		add_child(enemy)
		infected.append(enemy)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = SurvivalHUD.new()
	layer.add_child(hud)
	hud.action_requested.connect(_action)
	hud.look_requested.connect(player.look)
	_update_hud()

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

func _build_station() -> void:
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
		_spawn_loot("ration", center + Vector3(0.8, 0.35, -0.7))
		_spawn_loot("water", center + Vector3(-1.3, 0.35, 0.2))
		_spawn_loot("bandage", center + Vector3(-0.1, 0.35, -2.0))
		_spawn_loot("scrap", center + Vector3(2.7, 1.05, -1.7))
	for i in 5:
		_box(Vector3(-3.5, 0.55, -3 - i * 2.5), Vector3(1.0, 1.1, 1.7), Color("#777e76"))

func _spawn_loot(id: String, at: Vector3) -> void:
	var item := SurvivalLoot.new()
	item.setup(id)
	item.position = at
	add_child(item)
	loot.append(item)

func _process(delta: float) -> void:
	elapsed += delta
	attack_cooldown = maxf(0, attack_cooldown - delta)
	world_minutes = fposmod(world_minutes + delta * 3.0, 1440)
	# 480 real minutes per full in-game day.
	var daylight := clampf(sin((world_minutes / 1440.0 - 0.25) * TAU) * 1.2, 0.05, 1.0)
	sun.rotation_degrees.x = -sin((world_minutes / 1440.0 - 0.25) * TAU) * 75.0
	sun.light_energy = daylight
	environment.ambient_light_energy = 0.13 + daylight * 0.42
	player.ambient = 6.0 + daylight * 10
	var keyboard := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	player.move_input = (keyboard + hud.movement).limit_length(1.0)
	player.wants_sprint = hud.sprint or Input.is_physical_key_pressed(KEY_SHIFT)
	stream_timer += delta
	if stream_timer >= 0.25:
		terrain.update_center(player.position)
		stream_timer = 0
	_update_hud()

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(player):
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

func _action(action: String) -> void:
	if action == "restart":
		if not player.vitals.alive():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_tree().reload_current_scene()
		return
	if not player.vitals.alive():
		return
	match action:
		"camera":
			player.switch_camera()
		"interact":
			var item := nearby_loot()
			if item != null:
				var label: String = SurvivalInventory.ITEMS[item.item_id]["label"]
				status = "Взято: " + label if item.take(player.inventory) else "Недостаточно места в рюкзаке."
			else:
				status = "Поблизости нет припасов."
		"ration", "water", "bandage":
			status = "Предмет использован." if player.inventory.use(action, player.vitals) else "Нет предмета или сейчас он не нужен."
		"attack":
			if attack_cooldown > 0.0:
				return
			attack_cooldown = 0.8
			var start := player.pitch.global_position
			var end := start - player.pitch.global_transform.basis.z * 2.3
			var ray := PhysicsRayQueryParameters3D.create(start, end)
			ray.exclude = [player.get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if not hit.is_empty() and hit.get("collider") is SurvivalInfected:
				hit["collider"].hurt(16)
				status = "Попадание."
			else:
				status = "Удар в воздух."

func _update_hud() -> void:
	var hint := ""
	var item := nearby_loot()
	if item != null:
		hint = "Взять: " + SurvivalInventory.ITEMS[item.item_id]["label"]
	hud.refresh(player, hint, status, "%02d:%02d" % [int(world_minutes) / 60, int(world_minutes) % 60])
