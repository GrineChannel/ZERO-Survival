class_name SurvivalPlayer
extends CharacterBody3D

var vitals := SurvivalVitals.new()
var inventory := SurvivalInventory.new()
var move_input := Vector2.ZERO
var wants_sprint := false
var third_person := false
var pitch: Node3D
var arm: SpringArm3D
var view: Camera3D
var avatar: Node3D
var held_weapon: Node3D
var pack_model: MeshInstance3D
var ambient := 13.0
var sprint_exhausted := false

func _ready() -> void:
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.33
	shape.height = 1.8
	collision.position.y = 0.9
	collision.shape = shape
	add_child(collision)
	avatar = Node3D.new()
	add_child(avatar)
	var model := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	model.mesh = capsule
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#68736b")
	model.material_override = material
	model.position.y = 0.9
	avatar.add_child(model)
	pack_model = MeshInstance3D.new()
	var pack_mesh := BoxMesh.new()
	pack_mesh.size = Vector3(0.38, 0.53, 0.22)
	pack_model.mesh = pack_mesh
	var pack_material := StandardMaterial3D.new()
	pack_material.albedo_color = Color("#576752")
	pack_material.roughness = 1.0
	pack_model.material_override = pack_material
	pack_model.position = Vector3(0, 1.15, 0.34)
	avatar.add_child(pack_model)
	pack_model.hide()
	pitch = Node3D.new()
	pitch.position.y = 1.58
	add_child(pitch)
	arm = SpringArm3D.new()
	arm.spring_length = 3.4
	arm.margin = 0.15
	arm.add_excluded_object(get_rid())
	pitch.add_child(arm)
	view = Camera3D.new()
	view.fov = 77.0
	view.far = 150.0
	pitch.add_child(view)
	view.current = true
	avatar.hide()
	held_weapon = Node3D.new()
	held_weapon.position = Vector3(0.30, -0.29, -0.43)
	pitch.add_child(held_weapon)
	_weapon_part(Vector3(0, 0, -0.19), Vector3(0.10, 0.12, 0.42), Color("#494e49"))
	_weapon_part(Vector3(0, -0.02, 0.08), Vector3(0.09, 0.14, 0.17), Color("#75604b"))
	_weapon_part(Vector3(0, 0.015, -0.48), Vector3(0.045, 0.045, 0.23), Color("#353a36"))
	_weapon_part(Vector3(0, -0.095, -0.15), Vector3(0.065, 0.12, 0.09), Color("#383d39"))
	held_weapon.hide()
	inventory.add("bandage")

func _weapon_part(at: Vector3, size: Vector3, color: Color) -> void:
	var model := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	model.mesh = mesh
	model.material_override = material
	model.position = at
	held_weapon.add_child(model)

func look(delta: Vector2) -> void:
	if not vitals.alive():
		return
	rotate_y(-delta.x * 0.0032)
	pitch.rotation.x = clampf(pitch.rotation.x - delta.y * 0.0032, -1.35, 1.35)

func switch_camera() -> void:
	third_person = not third_person
	view.reparent(arm if third_person else pitch, false)
	view.position = Vector3.ZERO
	view.rotation = Vector3.ZERO
	avatar.visible = third_person

func _physics_process(delta: float) -> void:
	held_weapon.visible = vitals.alive() and inventory.is_armed()
	pack_model.visible = vitals.alive() and inventory.backpack != ""
	pack_model.scale = Vector3(1.2, 1.3, 1.1) if inventory.backpack == "fieldpack" else Vector3.ONE
	var input := move_input.limit_length(1.0)
	if vitals.stamina <= 1.0:
		sprint_exhausted = true
	elif not wants_sprint or vitals.stamina >= 25.0:
		sprint_exhausted = false
	var moving := input.length() > 0.08 and vitals.alive()
	var sprinting := moving and wants_sprint and not sprint_exhausted
	var speed := 5.2 if sprinting else 2.65
	var direction := transform.basis * Vector3(input.x, 0, input.y) if moving else Vector3.ZERO
	velocity.x = move_toward(velocity.x, direction.x * speed, delta * 18.0)
	velocity.z = move_toward(velocity.z, direction.z * speed, delta * 18.0)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = -0.5
	move_and_slide()
	vitals.tick(delta, moving, sprinting, ambient + minf(inventory.warmth(), maxf(0.0, 15.0 - ambient)))
	if position.y < -15.0:
		vitals.hurt(100.0)

func new_life(at: Vector3) -> void:
	vitals = SurvivalVitals.new()
	inventory = SurvivalInventory.new()
	inventory.add("bandage")
	position = at
	rotation = Vector3.ZERO
	pitch.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	move_input = Vector2.ZERO
	wants_sprint = false
	sprint_exhausted = false
	if third_person:
		switch_camera()
