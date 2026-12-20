class_name SurvivalCorpse
extends Node3D
## A dead survivor's remaining items, available until 60 active play minutes expire.
const LIFETIME_SECONDS := 3600.0
var expires_at := 0.0
var items: Dictionary = {}
var weapon_data: Dictionary = {}

func setup(contents: Dictionary, expiry: float, state: Dictionary = {}) -> void:
	items = {}
	for id in contents:
		items[id] = int(contents[id])
	weapon_data = state.duplicate(true)
	expires_at = expiry
	var model := MeshInstance3D.new()
	var shape := CapsuleMesh.new()
	shape.height = 1.8
	shape.radius = 0.27
	model.mesh = shape
	model.rotation.z = PI / 2.0
	model.position.y = 0.28
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#59635d")
	material.roughness = 1.0
	model.material_override = material
	add_child(model)

func expired(now: float) -> bool:
	return now >= expires_at

func take_one(inventory: SurvivalInventory) -> String:
	var ids := items.keys()
	ids.sort()
	for id in ids:
		if int(items[id]) > 0 and inventory.add(id, 1, weapon_data if id == SurvivalInventory.WEAPON_ID else {}):
			items[id] = int(items[id]) - 1
			if items[id] == 0:
				items.erase(id)
			if id == SurvivalInventory.WEAPON_ID:
				weapon_data.clear()
			return id
	return ""
