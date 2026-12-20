class_name SurvivalInventory
extends RefCounted

const ITEMS: Dictionary = {
	"ration": {"label": "Консервы", "kg": 0.45},
	"water": {"label": "Фляга", "kg": 0.85},
	"bandage": {"label": "Бинт", "kg": 0.12},
	"jacket": {"label": "Куртка", "kg": 0.9},
	"coat": {"label": "Пальто", "kg": 1.8},
	"hat": {"label": "Шапка", "kg": 0.2},
	"pants": {"label": "Штаны", "kg": 0.6},
	"boots": {"label": "Ботинки", "kg": 1.0},
	"scrap": {"label": "Металлолом", "kg": 1.2},
	"frontier": {"label": "Карабин Рубеж", "kg": 2.4},
	"ammo": {"label": "Патроны", "kg": 0.025},
	"daypack": {"label": "Рюкзак походный", "kg": 0.7},
	"fieldpack": {"label": "Рюкзак рейдовый", "kg": 1.4},
}
const CLOTHING := {"jacket": 7.0, "coat": 12.0, "hat": 3.0, "pants": 4.0, "boots": 3.0}
const EXTRA_SLOTS := {"hat": "head", "pants": "legs", "boots": "feet"}
var extra_worn: Dictionary = {}
var worn := ""
const CAPACITY := 8.0
const BACKPACKS := {"daypack": 8.0, "fieldpack": 16.0}
const MAX_PLAYER_CAPACITY := 24.0
const STORAGE_CAPACITY := 32.0
var base_capacity := CAPACITY
var backpack := ""
var counts: Dictionary = {}
const WEAPON_ID := "frontier"
const AMMO_ID := "ammo"
const MAGAZINE := 6
var weapon: SurvivalWeaponState
var weapon_equipped := false

func _init(limit: float = CAPACITY) -> void:
	base_capacity = limit

func capacity() -> float:
	return base_capacity + float(BACKPACKS.get(backpack, 0.0))

func toggle_backpack(id: String) -> bool:
	if base_capacity != CAPACITY or not BACKPACKS.has(id) or count(id) < 1:
		return false
	var next := "" if backpack == id else id
	if weight() > base_capacity + float(BACKPACKS.get(next, 0.0)) + 0.00001:
		return false
	backpack = next
	return true

func is_equipped(id: String) -> bool:
	if id.is_empty():
		return false
	return id == worn or id == backpack or id in extra_worn.values() or (id == WEAPON_ID and is_armed())

func can_equip(id: String) -> bool:
	return count(id) > 0 and (CLOTHING.has(id) or BACKPACKS.has(id) or id == WEAPON_ID)

static func default_weapon() -> Dictionary:
	return {"capacity": MAGAZINE, "loaded": 0, "condition": 1.0}

static func valid_weapon(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var cap: Variant = data.get("capacity")
	var loaded: Variant = data.get("loaded")
	var condition: Variant = data.get("condition")
	if not (cap is int or cap is float) or cap != MAGAZINE:
		return false
	if not (loaded is int or loaded is float) or not is_finite(float(loaded)) or loaded < 0 or loaded > MAGAZINE or float(loaded) != floorf(float(loaded)):
		return false
	return (condition is float or condition is int) and is_finite(float(condition)) and condition >= 0.0 and condition <= 1.0

func weapon_snapshot() -> Dictionary:
	return weapon.snapshot() if weapon != null and count(WEAPON_ID) == 1 else {}

func toggle_weapon() -> bool:
	if weapon == null or count(WEAPON_ID) != 1:
		return false
	weapon_equipped = not weapon_equipped
	return true

func is_armed() -> bool:
	return weapon_equipped and weapon != null and count(WEAPON_ID) == 1

func reload_weapon() -> int:
	if not is_armed():
		return 0
	var used := weapon.reload(count(AMMO_ID))
	if used > 0:
		remove(AMMO_ID, used)
	return used

func fire_weapon() -> bool:
	return is_armed() and weapon.fire()


func weight() -> float:
	var result := 0.0
	for id in counts:
		result += float(ITEMS[id]["kg"]) * int(counts[id])
	if weapon != null:
		result += float(ITEMS[AMMO_ID]["kg"]) * weapon.loaded
	return result

func add(id: String, units: int = 1, weapon_data: Dictionary = {}) -> bool:
	if not ITEMS.has(id) or units < 1:
		return false
	var added_weight := float(ITEMS[id]["kg"]) * units
	if id == WEAPON_ID:
		if units != 1 or count(WEAPON_ID) != 0:
			return false
		if weapon_data.is_empty():
			weapon_data = default_weapon()
		if not valid_weapon(weapon_data):
			return false
		added_weight += float(ITEMS[AMMO_ID]["kg"]) * int(weapon_data.loaded)
	elif not weapon_data.is_empty():
		return false
	if weight() + added_weight > capacity() + 0.00001:
		return false
	counts[id] = count(id) + units
	if id == WEAPON_ID:
		weapon = SurvivalWeaponState.new(MAGAZINE, int(weapon_data.loaded), float(weapon_data.condition))
	return true

func count(id: String) -> int:
	return int(counts.get(id, 0))

func use(id: String, vitals: SurvivalVitals) -> bool:
	if count(id) <= 0 or not vitals.consume(id):
		return false
	counts[id] = count(id) - 1
	if counts[id] == 0:
		counts.erase(id)
	return true

func toggle_clothing(id: String) -> bool:
	if not CLOTHING.has(id) or count(id) < 1:
		return false
	if EXTRA_SLOTS.has(id):
		var slot: String = EXTRA_SLOTS[id]
		if extra_worn.get(slot, "") == id:
			extra_worn.erase(slot)
		else:
			extra_worn[slot] = id
	else:
		worn = "" if worn == id else id
	return true

func warmth() -> float:
	var total := float(CLOTHING.get(worn, 0.0)) if count(worn) > 0 else 0.0
	for id in extra_worn.values():
		if count(id) > 0:
			total += float(CLOTHING[id])
	return total

func can_remove(id: String, units: int = 1) -> bool:
	if units < 1 or count(id) < units:
		return false
	if id == backpack and count(id) == units:
		return weight() - float(ITEMS[id].kg) * units <= base_capacity + 0.00001
	return true

func remove(id: String, units: int = 1) -> bool:
	if not can_remove(id, units):
		return false
	counts[id] = count(id) - units
	if counts[id] == 0:
		counts.erase(id)
	if count(WEAPON_ID) == 0:
		weapon = null
		weapon_equipped = false
	if count(backpack) == 0:
		backpack = ""
	if count(worn) == 0:
		worn = ""
	for slot in extra_worn.keys():
		if count(extra_worn[slot]) == 0:
			extra_worn.erase(slot)
	return true

func transfer_to(target: SurvivalInventory, id: String, units: int = 1) -> bool:
	if target == null or target == self or not can_remove(id, units):
		return false
	if not target.add(id, units, weapon_snapshot() if id == WEAPON_ID else {}):
		return false
	return remove(id, units)

func restore(contents: Dictionary, weapon_data: Dictionary = {}, equipped_pack: String = "") -> void:
	counts.clear()
	extra_worn.clear()
	worn = ""
	weapon = null
	weapon_equipped = false
	backpack = equipped_pack if base_capacity == CAPACITY and BACKPACKS.has(equipped_pack) and int(contents.get(equipped_pack, 0)) > 0 else ""
	for id in contents:
		add(id, int(contents[id]), weapon_data if id == WEAPON_ID else {})
