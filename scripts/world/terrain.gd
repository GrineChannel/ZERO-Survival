class_name SurvivalTerrain
extends Node3D
## Deterministic generated landscape, no external map data.
const CHUNK := 64
const GRID := 16
const RADIUS := 1
const SEED := 270219
var chunks: Dictionary = {}
var center := Vector2i(99999, 99999)
var noise := FastNoiseLite.new()
var ground_material := StandardMaterial3D.new()
var wood_material := StandardMaterial3D.new()
var pine_material := StandardMaterial3D.new()

func _init() -> void:
	noise.seed = SEED
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	ground_material.vertex_color_use_as_albedo = true
	ground_material.roughness = 1.0
	wood_material.albedo_color = Color("#59483a")
	pine_material.albedo_color = Color("#344b36")

func height_at(x: float, z: float) -> float:
	var blend := smoothstep(25.0, 60.0, Vector2(x, z).length())
	return noise.get_noise_2d(x, z) * 9.0 * blend

func update_center(at: Vector3) -> void:
	var next := Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))
	if next == center:
		return
	center = next
	# Add required chunks before removing obsolete ones.
	for z in range(center.y - RADIUS, center.y + RADIUS + 1):
		for x in range(center.x - RADIUS, center.x + RADIUS + 1):
			var key := Vector2i(x, z)
			if not chunks.has(key):
				chunks[key] = _make_chunk(key)
	for key in chunks.keys():
		if absi(key.x - center.x) > RADIUS or absi(key.y - center.y) > RADIUS:
			chunks[key].queue_free()
			chunks.erase(key)

func _make_chunk(key: Vector2i) -> Node3D:
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [key.x, key.y]
	add_child(root)
	var origin := Vector3(key.x * CHUNK, 0, key.y * CHUNK)
	root.position = origin
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in GRID:
		for x in GRID:
			var a := Vector2(x, z) * (float(CHUNK) / GRID)
			var b := a + Vector2(float(CHUNK) / GRID, 0)
			var c := a + Vector2(0, float(CHUNK) / GRID)
			var d := a + Vector2.ONE * (float(CHUNK) / GRID)
			for p in [a, b, c, b, d, c]:
				var world: Vector2 = Vector2(origin.x, origin.z) + p
				var tint := noise.get_noise_2d(world.x + 165, world.y - 90) * 0.5 + 0.5
				var color := Color("#4b5138").lerp(Color("#747451"), tint)
				if absf(world.x + 8.0) < 3.2 and absf(world.y) < 90.0:
					color = Color("#77736a")
				surface.set_color(color)
				surface.add_vertex(Vector3(p.x, height_at(world.x, world.y), p.y))
	surface.generate_normals()
	var terrain_mesh := surface.commit()
	var visual := MeshInstance3D.new()
	visual.mesh = terrain_mesh
	visual.material_override = ground_material
	root.add_child(visual)
	var body := StaticBody3D.new()
	root.add_child(body)
	var collision := CollisionShape3D.new()
	collision.shape = terrain_mesh.create_trimesh_shape()
	body.add_child(collision)
	_plant_trees(root, key, origin)
	return root

func _plant_trees(root: Node3D, key: Vector2i, origin: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, SEED, key.y))
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16
	trunk.bottom_radius = 0.24
	trunk.height = 3.0
	trunk.radial_segments = 6
	var crown := CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = 1.7
	crown.height = 4.5
	crown.radial_segments = 7
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	for i in 28:
		var x := rng.randf_range(3, CHUNK - 3)
		var z := rng.randf_range(3, CHUNK - 3)
		var wx := x + origin.x
		var wz := z + origin.z
		if Vector2(wx, wz).length() < 30 or absf(wx + 8) < 5:
			continue
		var y := height_at(wx, wz)
		var scale_factor := rng.randf_range(0.75, 1.3)
		var basis := Basis.IDENTITY.scaled(Vector3.ONE * scale_factor)
		trunks.append(Transform3D(basis, Vector3(x, y + 1.5 * scale_factor, z)))
		crowns.append(Transform3D(basis, Vector3(x, y + 3.8 * scale_factor, z)))
		var tree_body := StaticBody3D.new()
		root.add_child(tree_body)
		tree_body.position = Vector3(x, y + 1.5 * scale_factor, z)
		var shape := CylinderShape3D.new()
		shape.radius = 0.23 * scale_factor
		shape.height = 3.0 * scale_factor
		var coll := CollisionShape3D.new()
		coll.shape = shape
		tree_body.add_child(coll)
	_instances(root, trunk, wood_material, trunks)
	_instances(root, crown, pine_material, crowns)

func _instances(root: Node3D, mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = material
	root.add_child(instance)
