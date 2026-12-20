class_name SurvivalLoot
extends Node3D

var item_id: String
var collected := false
var units := 1
var weapon_data: Dictionary = {}

func setup(id: String, amount: int = 1, state: Dictionary = {}) -> void:
	item_id = id
	units = amount
	weapon_data = state.duplicate(true)
	if id == SurvivalInventory.WEAPON_ID and weapon_data.is_empty():
		weapon_data = SurvivalInventory.default_weapon()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.3, 0.22, 0.23)
	var material := StandardMaterial3D.new()
	match id:
		"water": material.albedo_color = Color("#496675")
		"ration": material.albedo_color = Color("#a68a51")
		"bandage": material.albedo_color = Color("#d5c9b3")
		"frontier":
			mesh.size = Vector3(0.65, 0.12, 0.15)
			material.albedo_color = Color("#454945")
		"daypack", "fieldpack":
			mesh.size = Vector3(0.31, 0.46, 0.24) if id == "daypack" else Vector3(0.40, 0.57, 0.28)
			material.albedo_color = Color("#576752") if id == "daypack" else Color("#646351")
		"ammo":
			mesh.size = Vector3(0.23, 0.12, 0.16)
			material.albedo_color = Color("#a18a55")
		_: material.albedo_color = Color("#66716d")
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = material
	add_child(model)

func take(inventory: SurvivalInventory) -> bool:
	if collected or not inventory.add(item_id, units, weapon_data):
		return false
	collected = true
	hide()
	queue_free()
	return true
