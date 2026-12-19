class_name SurvivalLoot
extends Node3D

var item_id: String
var collected := false

func setup(id: String) -> void:
	item_id = id
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.3, 0.22, 0.23)
	var material := StandardMaterial3D.new()
	match id:
		"water": material.albedo_color = Color("#496675")
		"ration": material.albedo_color = Color("#a68a51")
		"bandage": material.albedo_color = Color("#d5c9b3")
		_: material.albedo_color = Color("#66716d")
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = material
	add_child(model)

func take(inventory: SurvivalInventory) -> bool:
	if collected or not inventory.add(item_id):
		return false
	collected = true
	hide()
	queue_free()
	return true
