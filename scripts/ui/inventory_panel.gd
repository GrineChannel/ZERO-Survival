class_name SurvivalInventoryPanel
extends Control
## A touch-first two-column view. Gameplay continues behind the panel.
signal action_requested(action: String)
signal selection_changed(id: String)
var selected_player := ""
var selected_storage := ""
var player_rows: Dictionary = {}
var storage_rows: Dictionary = {}
var actions: Dictionary = {}
var title: Label
var player_heading: Label
var storage_heading: Label
var details: Label
var message: Label
var shade: ColorRect
var layout_signature := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	shade = ColorRect.new()
	shade.color = Color("#171d1a")
	shade.color.a = 0.97
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	title = _label("ИНВЕНТАРЬ", 25, Color("#f0eee0"))
	player_heading = _label("", 20, Color("#c4d0bd"))
	storage_heading = _label("", 20, Color("#c4d0bd"))
	details = _label("", 18, Color("#ded7c3"))
	message = _label("", 18, Color("#e8bf83"))
	var ids := SurvivalInventory.ITEMS.keys()
	ids.sort()
	for id in ids:
		var left := _button("")
		left.alignment = HORIZONTAL_ALIGNMENT_LEFT
		left.pressed.connect(_select.bind(id, false))
		player_rows[id] = left
		var right := _button("")
		right.alignment = HORIZONTAL_ALIGNMENT_LEFT
		right.pressed.connect(_select.bind(id, true))
		storage_rows[id] = right
	for id in ["close", "use_selected", "equip", "drop", "put_one", "put_all", "take_one", "take_all"]:
		var button := _button({"close":"ЗАКРЫТЬ", "use_selected":"ИСПОЛЬЗОВАТЬ", "equip":"ЭКИПИРОВАТЬ", "drop":"БРОСИТЬ", "put_one":"В ЯЩИК 1", "put_all":"В ЯЩИК ВСЁ", "take_one":"ЗАБРАТЬ 1", "take_all":"ЗАБРАТЬ ВСЁ"}[id])
		button.pressed.connect(action_requested.emit.bind(id))
		actions[id] = button
	resized.connect(_layout)
	hide()

func _label(content: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(label)
	return label

func _button(content: String) -> Button:
	var button := Button.new()
	button.text = content
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 18)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#26302b") if state == "normal" else Color("#37463b") if state in ["hover", "pressed"] else Color("#202723")
		style.border_color = Color("#576653")
		style.set_border_width_all(1)
		style.set_corner_radius_all(3)
		style.content_margin_left = 10
		style.content_margin_right = 10
		button.add_theme_stylebox_override(state, style)
	add_child(button)
	return button

func _select(id: String, storage: bool) -> void:
	if storage:
		selected_storage = id
	else:
		selected_player = id
		selection_changed.emit(id)

func _row_text(inv: SurvivalInventory, id: String, selected: String) -> String:
	var name_text: String = SurvivalInventory.ITEMS[id].label
	var flag := "  ·  НАДЕТО" if inv.is_equipped(id) else ""
	if id == SurvivalInventory.WEAPON_ID and inv.is_equipped(id):
		flag = "  ·  В РУКАХ"
	return ("%s %s ×%d%s" % ["▸" if selected == id else " ", name_text, inv.count(id), flag])

func show_inventory(inv: SurvivalInventory, storage: SurvivalStorage, current: String, status: String) -> void:
	selected_player = current
	selected_storage = ""
	show()
	refresh(inv, storage, current, status)

func refresh(inv: SurvivalInventory, storage: SurvivalStorage, current: String, status: String) -> void:
	if not visible:
		return
	selected_player = current if inv.count(current) > 0 else ""
	if selected_player.is_empty() and not inv.counts.is_empty():
		var ids := inv.counts.keys()
		ids.sort()
		selected_player = str(ids[0])
		selection_changed.emit(selected_player)
	var other: SurvivalInventory = storage.inventory if is_instance_valid(storage) else null
	if other == null or other.count(selected_storage) == 0:
		selected_storage = ""
		if other != null and not other.counts.is_empty():
			var ids := other.counts.keys()
			ids.sort()
			selected_storage = str(ids[0])
	player_heading.text = "При себе · %.1f / %.0f кг" % [inv.weight(), inv.capacity()]
	storage_heading.text = "%s · %.1f / %.0f кг" % [storage.label, other.weight(), other.capacity()] if other != null else "Нет доступного ящика"
	for id in player_rows:
		var left: Button = player_rows[id]
		left.visible = inv.count(id) > 0
		if left.visible:
			left.text = _row_text(inv, id, selected_player)
			left.modulate = Color("#deead3") if id == selected_player else Color.WHITE
		var right: Button = storage_rows[id]
		right.visible = other != null and other.count(id) > 0
		if right.visible:
			right.text = _row_text(other, id, selected_storage)
			right.modulate = Color("#deead3") if id == selected_storage else Color.WHITE
	actions.use_selected.disabled = selected_player not in ["ration", "water", "bandage"]
	actions.equip.disabled = not inv.can_equip(selected_player)
	actions.equip.text = "СНЯТЬ / УБРАТЬ" if inv.is_equipped(selected_player) and not selected_player.is_empty() else "ЭКИПИРОВАТЬ"
	actions.drop.disabled = selected_player.is_empty()
	actions.put_one.disabled = other == null or selected_player.is_empty()
	actions.put_all.disabled = actions.put_one.disabled
	actions.take_one.disabled = other == null or selected_storage.is_empty()
	actions.take_all.disabled = actions.take_one.disabled
	details.text = "Рюкзак: " + (str(SurvivalInventory.ITEMS[inv.backpack].label) if inv.backpack != "" else "не экипирован")
	if inv.weapon != null:
		details.text += "     ·     Рубеж: %d/%d · запас %d · сост. %d%%" % [inv.weapon.loaded, inv.weapon.capacity, inv.count("ammo"), roundi(inv.weapon.condition * 100.0)]
	message.text = status
	var signature := str(inv.counts.keys()) + "|" + str(other.counts.keys() if other != null else [])
	if signature != layout_signature:
		layout_signature = signature
		_layout()

func _layout() -> void:
	if not is_instance_valid(shade):
		return
	var margin := 32.0
	var w := size.x
	var h := size.y
	var column := (w - margin * 3.0) / 2.0
	shade.position = Vector2.ZERO
	shade.size = size
	_place(title, margin, 15, w - 260, 38)
	_place(actions.close, w - margin - 150, 15, 150, 42)
	_place(player_heading, margin, 65, column, 28)
	_place(storage_heading, margin * 2 + column, 65, column, 28)
	var row_height := minf(38.0, (h - 246.0) / float(SurvivalInventory.ITEMS.size()))
	_layout_rows(player_rows, margin, column, row_height)
	_layout_rows(storage_rows, margin * 2 + column, column, row_height)
	_place(details, margin, h - 144, w - margin * 2, 28)
	_place(message, margin, h - 114, w - margin * 2, 28)
	var ids := ["use_selected", "equip", "drop", "put_one", "put_all", "take_one", "take_all"]
	var button_width := (w - margin * 2 - 6 * (ids.size() - 1)) / float(ids.size())
	for i in ids.size():
		_place(actions[ids[i]], margin + i * (button_width + 6), h - 76, button_width, 52)

func _layout_rows(rows: Dictionary, x: float, width: float, row_height: float) -> void:
	var y := 100.0
	for id in rows:
		var button: Button = rows[id]
		if button.visible:
			_place(button, x, y, width, row_height - 2)
			y += row_height

func _place(control: Control, x: float, y: float, width: float, height: float) -> void:
	control.position = Vector2(x, y)
	control.size = Vector2(width, height)

## Touch emulation is disabled globally; route a tap explicitly to the visible button.
func handle_touch(point: Vector2) -> void:
	for group in [actions, player_rows, storage_rows]:
		for button in group.values():
			if button.visible and not button.disabled and button.get_global_rect().has_point(point):
				button.pressed.emit()
				return
