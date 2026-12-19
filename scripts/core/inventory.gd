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
}
const CLOTHING := {"jacket": 7.0, "coat": 12.0, "hat": 3.0, "pants": 4.0, "boots": 3.0}
const EXTRA_SLOTS := {"hat": "head", "pants": "legs", "boots": "feet"}
var extra_worn: Dictionary = {}
var worn := ""
const CAPACITY := 8.0
var counts: Dictionary = {}

func weight() -> float:
	var result := 0.0
	for id in counts:
		result += float(ITEMS[id]["kg"]) * int(counts[id])
	return result

func add(id: String, units: int = 1) -> bool:
	if not ITEMS.has(id) or units < 1:
		return false
	if weight() + float(ITEMS[id]["kg"]) * units > CAPACITY + 0.00001:
		return false
	counts[id] = count(id) + units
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

func remove(id: String, units: int = 1) -> bool:
	if units < 1 or count(id) < units:
		return false
	counts[id] = count(id) - units
	if counts[id] == 0:
		counts.erase(id)
	if count(worn) == 0:
		worn = ""
	for slot in extra_worn.keys():
		if count(extra_worn[slot]) == 0:
			extra_worn.erase(slot)
	return true

func transfer_to(target: SurvivalInventory, id: String, units: int = 1) -> bool:
	if target == null or target == self or units < 1 or count(id) < units:
		return false
	if not target.add(id, units):
		return false
	return remove(id, units)

func restore(contents: Dictionary) -> void:
	counts.clear()
	extra_worn.clear()
	worn = ""
	for id in contents:
		add(id, int(contents[id]))
