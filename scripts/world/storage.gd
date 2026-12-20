class_name SurvivalStorage
extends StaticBody3D
## Station storage is independent of the survivor and never respawns its contents.
const DEFINITIONS := {
	"station_supply": {"label": "Ящик припасов", "at": Vector3(2.6, 0.45, -7.5), "initial": {"daypack": 1, "ration": 2, "water": 1}},
	"station_equipment": {"label": "Ящик снаряжения", "at": Vector3(13.6, 0.45, -11.7), "initial": {"fieldpack": 1, "bandage": 2, "ammo": 6}},
}
var id: String
var label: String
var inventory := SurvivalInventory.new(SurvivalInventory.STORAGE_CAPACITY)

func setup(key: String, contents: Dictionary, weapon_data: Dictionary = {}) -> void:
	id = key
	label = str(DEFINITIONS[key].label)
	position = DEFINITIONS[key].at
	inventory.restore(contents, weapon_data)
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 0.75, 0.65)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)
	_part(Vector3.ZERO, shape.size, Color("#555e4c"))
	_part(Vector3(0, 0.39, 0), Vector3(0.94, 0.09, 0.69), Color("#75816a"))
	for x in [-0.30, 0.30]:
		_part(Vector3(x, 0, 0.34), Vector3(0.08, 0.65, 0.035), Color("#8b8b77"))
	_part(Vector3(0, 0.14, 0.35), Vector3(0.15, 0.07, 0.035), Color("#ac9c6a"))

func _part(at: Vector3, extent: Vector3, tint: Color) -> void:
	var model := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = extent
	model.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 1.0
	model.material_override = material
	model.position = at
	add_child(model)

func snapshot() -> Dictionary:
	return {"items": inventory.counts.duplicate(true), "weapon": inventory.weapon_snapshot()}
