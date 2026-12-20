class_name SurvivalHUD
extends Control

signal action_requested(action: String)
signal look_requested(delta: Vector2)
var selected_item := "bandage"
var panel: SurvivalInventoryPanel
var movement := Vector2.ZERO
var sprint := false
var buttons: Dictionary = {}
var title_label: Label
var stats: Label
var prompt: Label
var message: Label
var inventory_label: Label
var stick_index := -1
var look_index := -1
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var sprint_index := -1

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label = _label("ZERO / SURVIVAL     ·     0.3.1", Vector2(30, 23), 19)
	stats = _label("", Vector2(30, 63), 19)
	message = _label("", Vector2(30, 165), 19)
	inventory_label = _label("", Vector2(30, 215), 18)
	prompt = _label("", Vector2(0, 0), 23)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for id in ["attack", "interact", "camera", "ration", "water", "bandage", "restart", "sprint", "save", "inventory", "drop", "equip", "reload"]:
		var button := Button.new()
		button.text = {"attack":"УДАР", "interact":"ВЗЯТЬ", "camera":"КАМЕРА", "ration":"ЕСТЬ", "water":"ПИТЬ", "bandage":"БИНТ", "restart":"НОВАЯ ЖИЗНЬ", "sprint":"БЕГ", "save":"СОХРАНИТЬ", "inventory":"ВЕЩИ", "drop":"БРОСИТЬ", "equip":"НАДЕТЬ", "reload":"ЗАРЯД"}[id]
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 19)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.06, 0.09, 0.09, 0.75)
		style.border_color = Color(0.6, 0.68, 0.65, 0.65)
		style.set_border_width_all(1)
		style.set_corner_radius_all(8)
		button.add_theme_stylebox_override("normal", style)
		if id == "sprint":
			button.button_down.connect(func(): sprint = true)
			button.button_up.connect(func(): sprint = false)
		else:
			button.pressed.connect(func(): action_requested.emit(id))
		add_child(button)
		buttons[id] = button
	buttons["restart"].hide()
	panel = SurvivalInventoryPanel.new()
	add_child(panel)
	panel.action_requested.connect(func(action: String): action_requested.emit(action))
	panel.selection_changed.connect(func(id: String): selected_item = id)
	resized.connect(_layout)
	_layout()

func _label(content: String, at: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.text = content
	label.position = at
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#e6ebe3"))
	label.add_theme_color_override("font_outline_color", Color("#101a18"))
	label.add_theme_constant_override("outline_size", 7)
	add_child(label)
	return label

func _layout() -> void:
	var w := size.x
	var h := size.y
	_place("sprint", Vector2(207, h - 115), Vector2(105, 76))
	_place("attack", Vector2(w - 126, h - 123), Vector2(100, 84))
	_place("interact", Vector2(w - 245, h - 123), Vector2(105, 84))
	_place("camera", Vector2(w - 132, 30), Vector2(110, 67))
	_place("save", Vector2(w - 293, 30), Vector2(150, 67))
	_place("ration", Vector2(w - 360, h - 210), Vector2(105, 65))
	_place("water", Vector2(w - 242, h - 210), Vector2(105, 65))
	_place("bandage", Vector2(w - 124, h - 210), Vector2(100, 65))
	_place("inventory", Vector2(w - 245, h - 287), Vector2(105, 65))
	_place("equip", Vector2(w - 360, h - 287), Vector2(105, 65))
	_place("drop", Vector2(w - 124, h - 287), Vector2(100, 65))
	_place("reload", Vector2(w - 126, h - 364), Vector2(100, 65))
	_place("restart", Vector2(w * 0.5 - 110, h * 0.5 + 65), Vector2(220, 70))
	prompt.position = Vector2(0, h * 0.50 + 24)
	prompt.size = Vector2(w, 40)
	queue_redraw()

func _place(id: String, at: Vector2, extent: Vector2) -> void:
	var button: Button = buttons[id]
	button.position = at
	button.size = extent

func cycle_item(inv: SurvivalInventory) -> void:
	var ids := inv.counts.keys()
	ids.sort()
	if ids.is_empty():
		selected_item = ""
	else:
		selected_item = str(ids[(ids.find(selected_item) + 1) % ids.size()])

func refresh(player: SurvivalPlayer, hint: String, status: String, time_text: String) -> void:
	var v := player.vitals
	stats.text = "Здоровье %d    Голод %d    Вода %d    Силы %d\n%.1f °C    Раны %.1f    %s" % [v.health, v.food, v.water, v.stamina, v.temperature, v.bleeding, time_text]
	var inv := player.inventory
	inventory_label.text = "Груз %.1f / %.0f кг\nКонсервы %d · Фляги %d · Бинты %d · Металл %d" % [inv.weight(), inv.capacity(), inv.count("ration"), inv.count("water"), inv.count("bandage"), inv.count("scrap")]
	if inv.count(selected_item) == 0:
		cycle_item(inv)
	if not selected_item.is_empty():
		inventory_label.text += "\nВыбрано: " + str(SurvivalInventory.ITEMS[selected_item]["label"]) + " ×%d" % inv.count(selected_item)
	inventory_label.text += "\nОдежда: " + str(SurvivalInventory.ITEMS[inv.worn]["label"] if inv.worn != "" else "нет")
	for id in inv.extra_worn.values():
		inventory_label.text += " · " + str(SurvivalInventory.ITEMS[id]["label"])
	if inv.weapon != null:
		inventory_label.text += "\nРубеж: %d/%d · запас %d · износ %d%%" % [inv.weapon.loaded, inv.weapon.capacity, inv.count(SurvivalInventory.AMMO_ID), roundi((1.0 - inv.weapon.condition) * 100.0)]
	elif inv.count(SurvivalInventory.AMMO_ID) > 0:
		inventory_label.text += "\nПатроны: %d" % inv.count(SurvivalInventory.AMMO_ID)
	buttons["equip"].text = "СНЯТЬ" if inv.is_equipped(selected_item) else "НАДЕТЬ"
	if selected_item == SurvivalInventory.WEAPON_ID:
		buttons["equip"].text = "УБРАТЬ" if inv.is_armed() else "В РУКИ"
	buttons["equip"].disabled = not inv.can_equip(selected_item) or not v.alive()
	buttons["attack"].text = "ОГОНЬ" if inv.is_armed() else "УДАР"
	buttons["reload"].visible = inv.is_armed() and v.alive()
	buttons["reload"].disabled = not inv.is_armed() or inv.count(SurvivalInventory.AMMO_ID) == 0
	buttons["drop"].disabled = selected_item.is_empty() or not v.alive()
	message.text = status
	prompt.text = hint if v.alive() else "Вы погибли. Вещи остались на теле."
	buttons["restart"].visible = not v.alive()
	queue_redraw()

func set_inventory_open(open: bool, inv: SurvivalInventory, storage: SurvivalStorage, status: String) -> void:
	movement = Vector2.ZERO
	sprint = false
	stick_index = -1
	look_index = -1
	sprint_index = -1
	if open:
		panel.show_inventory(inv, storage, selected_item, status)
	else:
		panel.hide()
	queue_redraw()

func _input(event: InputEvent) -> void:
	if is_instance_valid(panel) and panel.visible:
		if event is InputEventScreenTouch:
			if event.pressed:
				panel.handle_touch(event.position)
			get_viewport().set_input_as_handled()
		elif event is InputEventScreenDrag:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			for id in buttons:
				var button: Button = buttons[id]
				if button.visible and not button.disabled and button.get_global_rect().has_point(p):
					if id == "sprint":
						sprint = true
						sprint_index = event.index
					else:
						action_requested.emit(id)
					get_viewport().set_input_as_handled()
					return
			if p.x < size.x * 0.45 and p.y > size.y * 0.45 and stick_index == -1:
				stick_index = event.index
				stick_origin = p
				stick_pos = p
			elif look_index == -1:
				look_index = event.index
		else:
			if event.index == sprint_index:
				sprint = false
				sprint_index = -1
			if event.index == stick_index:
				stick_index = -1
				movement = Vector2.ZERO
			if event.index == look_index:
				look_index = -1
		queue_redraw()
	elif event is InputEventScreenDrag:
		if event.index == stick_index:
			movement = ((event.position - stick_origin) / 65.0).limit_length(1.0)
			stick_pos = stick_origin + movement * 65.0
		elif event.index == look_index:
			look_requested.emit(event.relative)
		queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		movement = Vector2.ZERO
		sprint = false
		stick_index = -1
		look_index = -1
		sprint_index = -1

func _draw() -> void:
	if is_instance_valid(panel) and panel.visible:
		return
	var c := Vector2(112, size.y - 112) if stick_index == -1 else stick_origin
	var knob := c if stick_index == -1 else stick_pos
	draw_circle(c, 71, Color(0.04, 0.07, 0.07, 0.42))
	draw_arc(c, 71, 0, TAU, 48, Color(0.7, 0.78, 0.73, 0.6), 2)
	draw_circle(knob, 28, Color(0.8, 0.85, 0.8, 0.35))
	var mid := size * 0.5
	draw_line(mid - Vector2(7, 0), mid + Vector2(7, 0), Color("#dce4df"), 1.5)
	draw_line(mid - Vector2(0, 7), mid + Vector2(0, 7), Color("#dce4df"), 1.5)
