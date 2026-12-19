class_name SurvivalInfected
extends CharacterBody3D

var target: SurvivalPlayer
var home: Vector3
var health := 45.0
var cooldown := 0.0
var phase := 0.0

func _ready() -> void:
	home = position
	phase = position.x + position.z
	var coll := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.33
	shape.height = 1.75
	coll.shape = shape
	coll.position.y = 0.875
	add_child(coll)
	_part(Vector3(0, 1.14, 0), Vector3(0.52, 0.74, 0.32), Color("#655d54"))
	_part(Vector3(0, 1.66, 0), Vector3(0.27, 0.30, 0.26), Color("#9b9b84"))
	_part(Vector3(-0.15, 0.39, 0), Vector3(0.20, 0.78, 0.25), Color("#414746"))
	_part(Vector3(0.15, 0.39, 0), Vector3(0.20, 0.78, 0.25), Color("#414746"))
	_part(Vector3(-0.36, 1.06, -0.07), Vector3(0.16, 0.62, 0.18), Color("#655d54"))
	_part(Vector3(0.36, 1.06, -0.07), Vector3(0.16, 0.62, 0.18), Color("#655d54"))

func _part(at: Vector3, size: Vector3, color: Color) -> void:
	var model := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	model.mesh = mesh
	model.material_override = mat
	model.position = at
	add_child(model)

func _physics_process(delta: float) -> void:
	if health <= 0.0:
		return
	# Dormant outside the active terrain so actors never fall through unloaded sectors.
	if not is_instance_valid(target) or global_position.distance_to(target.global_position) > 55.0:
		velocity = Vector3.ZERO
		return
	cooldown = maxf(0, cooldown - delta)
	phase += delta * 0.25
	var destination := home + Vector3(cos(phase), 0, sin(phase)) * 4.0
	var speed := 0.85
	var distance := INF
	var visible := false
	if is_instance_valid(target) and target.vitals.alive():
		distance = global_position.distance_to(target.global_position)
		if distance < 18.0:
			visible = _can_see_target()
			if visible:
				destination = target.global_position
				speed = 2.0
	var direction := destination - global_position
	direction.y = 0
	if direction.length() > 0.2 and not (visible and distance < 1.15):
		direction = direction.normalized()
		rotation.y = atan2(-direction.x, -direction.z)
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = 0
		velocity.z = 0
	velocity.y = -0.5 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()
	if visible and distance < 1.5 and cooldown <= 0.0:
		target.vitals.hurt(8.0, 0.5)
		cooldown = 1.4

func _can_see_target() -> bool:
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, target.global_position + Vector3.UP)
	ray.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.get("collider") == target

func hurt(amount: float) -> void:
	health -= maxf(amount, 0.0)
	if health <= 0:
		queue_free()
