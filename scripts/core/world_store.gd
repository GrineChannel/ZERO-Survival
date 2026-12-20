class_name SurvivalWorldStore
extends RefCounted
## Versioned, validated local JSON. The previous good save is retained as a fallback.
const SCHEMA := 1
const MAX_BYTES := 2_000_000
var path: String
var recovered := false
var broken := false

func _init(save_path: String = "user://world.json") -> void:
	path = save_path

static func number(value: Variant, low: float, high: float) -> bool:
	if not (value is int or value is float):
		return false
	var n := float(value)
	return is_finite(n) and n >= low and n <= high

static func encode_vec(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

static func decode_vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

static func valid_vec(value: Variant) -> bool:
	if not value is Array or value.size() != 3:
		return false
	for n in value:
		if not number(n, -1000000.0, 1000000.0):
			return false
	return true

static func valid_counts(value: Variant, weapon_data: Variant = {}, limit: float = SurvivalInventory.CAPACITY) -> bool:
	if not value is Dictionary or value.size() > SurvivalInventory.ITEMS.size():
		return false
	if not weapon_data is Dictionary:
		return false
	if value.has(SurvivalInventory.WEAPON_ID):
		if not SurvivalInventory.valid_weapon(weapon_data):
			return false
	elif not weapon_data.is_empty():
		return false
	var inventory := SurvivalInventory.new(limit)
	for id in value:
		if not id is String or not SurvivalInventory.ITEMS.has(id):
			return false
		if not number(value[id], 1, 10000) or float(value[id]) != floorf(float(value[id])):
			return false
		if not inventory.add(id, int(value[id]), weapon_data if id == SurvivalInventory.WEAPON_ID else {}):
			return false
	return true

static func valid_vitals(v: Variant) -> bool:
	if not v is Dictionary:
		return false
	for key in ["health", "food", "water", "stamina"]:
		if not number(v.get(key), 0.0, 100.0):
			return false
	return number(v.get("temperature"), 25.0, 45.0) and number(v.get("bleeding"), 0.0, 5.0)

static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.get("schema") != SCHEMA:
		return false
	if not number(data.get("seconds"), 0, 1.0e11):
		return false
	var p: Variant = data.get("player")
	if not p is Dictionary or not valid_vec(p.get("position")) or not valid_vitals(p.get("vitals")):
		return false
	var pack: Variant = p.get("backpack", "")
	if not pack is String or not p.get("inventory") is Dictionary:
		return false
	if pack != "" and (not SurvivalInventory.BACKPACKS.has(pack) or not p.inventory.has(pack)):
		return false
	# Validate against the actual equipped carrying capacity, not maximum capacity.
	if not valid_counts(p.inventory, p.get("weapon", {}), SurvivalInventory.CAPACITY + float(SurvivalInventory.BACKPACKS.get(pack, 0.0))):
		return false
	var storage_revision: Variant = data.get("storage_revision", 0)
	if not number(storage_revision, 0, 1) or float(storage_revision) != floorf(float(storage_revision)):
		return false
	var storage: Variant = data.get("storage", {})
	if not storage is Dictionary:
		return false
	if storage_revision == 0:
		if not storage.is_empty():
			return false
	else:
		if storage.size() != SurvivalStorage.DEFINITIONS.size():
			return false
		for key in SurvivalStorage.DEFINITIONS:
			var container: Variant = storage.get(key)
			if not container is Dictionary or not valid_counts(container.get("items"), container.get("weapon", {}), SurvivalInventory.STORAGE_CAPACITY):
				return false
	if not number(p.get("yaw"), -1.0e8, 1.0e8) or not number(p.get("pitch"), -1.35, 1.35) or not p.get("third_person") is bool:
		return false
	var worn: Variant = p.get("worn", "")
	if not worn is String or (worn != "" and (not SurvivalInventory.CLOTHING.has(worn) or SurvivalInventory.EXTRA_SLOTS.has(worn) or int(p.inventory.get(worn, 0)) < 1)):
		return false
	var extras: Variant = p.get("extra_worn", {})
	if not extras is Dictionary or extras.size() > 3:
		return false
	for slot in extras:
		var id: Variant = extras[slot]
		if not id is String or not SurvivalInventory.EXTRA_SLOTS.has(id) or SurvivalInventory.EXTRA_SLOTS[id] != slot or int(p.inventory.get(id, 0)) < 1:
			return false
	var armed: Variant = p.get("weapon_equipped", false)
	if not armed is bool or (armed and not p.inventory.has(SurvivalInventory.WEAPON_ID)):
		return false
	var revision: Variant = data.get("gear_revision", 0)
	if not number(revision, 0, 1) or float(revision) != floorf(float(revision)):
		return false
	# A persisted dead character cannot retain an inventory; it belongs to its corpse.
	if float(p.vitals.health) <= 0.0 and not p.inventory.is_empty():
		return false
	for key in ["loot", "infected", "corpses"]:
		var records: Variant = data.get(key)
		if not records is Array or records.size() > 4096:
			return false
		for record in records:
			if not record is Dictionary or not valid_vec(record.get("position")):
				return false
			match key:
				"loot":
					if not record.get("item") is String or not SurvivalInventory.ITEMS.has(record.item):
						return false
					var units: Variant = record.get("units", 1)
					if not number(units, 1, 10000) or float(units) != floorf(float(units)):
						return false
					if not valid_counts({record.item: int(units)}, record.get("weapon", {})):
						return false
				"infected":
					if not valid_vec(record.get("home")) or not number(record.get("health"), 0.00001, 45.0):
						return false
					if not number(record.get("phase"), -1.0e10, 1.0e10):
						return false
				"corpses":
					if not valid_counts(record.get("items"), record.get("weapon", {}), SurvivalInventory.MAX_PLAYER_CAPACITY) or not number(record.get("expires"), 0.0, 1.0e11 + 3600.0):
						return false
	return true

func _read(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {}
	var handle := FileAccess.open(file_path, FileAccess.READ)
	if handle == null or handle.get_length() > MAX_BYTES:
		return {}
	var parser := JSON.new()
	var result := parser.parse(handle.get_as_text())
	handle.close()
	if result != OK:
		return {}
	var data: Variant = parser.data
	return data if valid(data) else {}

func load_world() -> Dictionary:
	recovered = false
	broken = false
	var result := _read(path)
	if not result.is_empty():
		return result
	result = _read(path + ".bak")
	if not result.is_empty():
		recovered = true
		return result
	broken = FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")
	return {}

func save_world(data: Dictionary) -> bool:
	if broken or not valid(data):
		return false
	var payload := JSON.stringify(data)
	if payload.to_utf8_buffer().size() > MAX_BYTES:
		return false
	var tmp := path + ".tmp"
	var handle := FileAccess.open(tmp, FileAccess.WRITE)
	if handle == null:
		return false
	handle.store_string(payload)
	handle.flush()
	var write_error := handle.get_error()
	handle.close()
	if write_error != OK or _read(tmp).is_empty():
		DirAccess.remove_absolute(tmp)
		return false
	# Only rotate a known-good main into the backup. Never replace a good backup
	# with a damaged primary during recovery.
	if not _read(path).is_empty():
		if DirAccess.rename_absolute(path, path + ".bak") != OK:
			DirAccess.remove_absolute(tmp)
			return false
	if DirAccess.rename_absolute(tmp, path) != OK:
		return false
	recovered = false
	return true
