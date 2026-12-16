extends Node
## Модальное окно СТО: покраска, ремонт, двигатель, броня, резина и стайлинг.

const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")

signal close_requested()

var sto_panel: PanelContainer
var _sto_car: Node3D = null
var _sto_garage_name: String = ""
var _sto_status_label: Label
var _sto_buttons_box: VBoxContainer


func build(root: Control) -> void:
	sto_panel = PanelContainer.new()
	sto_panel.visible = false
	sto_panel.set_anchors_preset(Control.PRESET_CENTER)
	sto_panel.offset_left = -350.0
	sto_panel.offset_top = -300.0
	sto_panel.offset_right = 350.0
	sto_panel.offset_bottom = 300.0
	var sto_sb := StyleBoxFlat.new()
	sto_sb.bg_color = Color(0.055, 0.062, 0.082, 0.94)
	sto_sb.set_border_width_all(1)
	sto_sb.border_color = Color(1.0, 1.0, 1.0, 0.18)
	sto_sb.border_width_top = 2
	sto_sb.set_corner_radius_all(4)
	sto_sb.content_margin_left = 24.0
	sto_sb.content_margin_right = 24.0
	sto_sb.content_margin_top = 20.0
	sto_sb.content_margin_bottom = 18.0
	sto_panel.add_theme_stylebox_override("panel", sto_sb)
	root.add_child(sto_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	sto_panel.add_child(v)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)

	var title := Label.new()
	title.text = "СТО «НА КОЛЕНКЕ»"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.96, 0.97, 0.99, 1.0))
	hdr.add_child(title)

	var sub_tag := Label.new()
	sub_tag.text = "ТЮНИНГ И ПОКРАСКА"
	sub_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub_tag.add_theme_font_size_override("font_size", 12)
	sub_tag.add_theme_color_override("font_color", Color(0.95, 0.34, 0.50, 1.0))
	hdr.add_child(sub_tag)

	_sto_status_label = Label.new()
	_sto_status_label.add_theme_font_size_override("font_size", 13)
	_sto_status_label.add_theme_color_override("font_color", Color(0.70, 0.74, 0.82, 0.94))
	v.add_child(_sto_status_label)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 1.0)
	div.color = Color(1.0, 1.0, 1.0, 0.12)
	v.add_child(div)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)

	_sto_buttons_box = VBoxContainer.new()
	_sto_buttons_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sto_buttons_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_sto_buttons_box)

	var close_btn := Button.new()
	close_btn.text = "ВЫЕХАТЬ ИЗ СТО   [Esc]"
	HudStyle.style_gta6_modal_row(close_btn, Color(0.95, 0.34, 0.50, 1.0))
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	v.add_child(close_btn)


func open(context: Dictionary) -> void:
	_sto_car = context.get("car", null) as Node3D
	_sto_garage_name = str(context.get("garage_name", "СТО"))
	refresh()
	sto_panel.visible = true
	HudStyle.tween_modal_open(self, sto_panel)
	HudStyle.play_ui_sfx(self, "ui_open", -4.0, 1.0)


func refresh() -> void:
	for c in _sto_buttons_box.get_children():
		c.queue_free()

	var t := GameManager.car_tuning
	_sto_status_label.text = "БАЛАНС: %d ₽   •   ДВИГАТЕЛЬ %d/3   •   БРОНЯ %d/3   •   РЕЗИНА: %s" % [
		GameManager.money, int(t["engine_level"]), int(t["armor_level"]),
		"ВНЕДОРОЖЬЕ" if str(t["tire_mode"]) == "offroad" else "ГОРОД"
	]

	_add_section_header("ПОКРАСКА КУЗОВА + РЕМОНТ 100% + СБРОС ОРИЕНТИРОВКИ (500 ₽)")
	var colors_grid := GridContainer.new()
	colors_grid.columns = 2
	colors_grid.add_theme_constant_override("h_separation", 8)
	colors_grid.add_theme_constant_override("v_separation", 6)
	_sto_buttons_box.add_child(colors_grid)

	for i in range(GameManager.CAR_COLORS.size()):
		var col_info: Dictionary = GameManager.CAR_COLORS[i]
		var swatch_col: Color = col_info["color"]
		var btn := Button.new()
		btn.text = "●  %s — 500 ₽" % str(col_info["name"])
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		HudStyle.style_gta6_modal_row(btn, swatch_col.lightened(0.20))
		btn.pressed.connect(_on_buy_paint.bind(i))
		colors_grid.add_child(btn)

	_add_section_header("ТЕХНИЧЕСКИЙ ТЮНИНГ")
	_add_upgrade_row("Двигатель", int(t["engine_level"]), [1200, 2500, 4500], _on_upgrade_engine)
	_add_upgrade_row("Броня кузова", int(t["armor_level"]), [1000, 2200, 4000], _on_upgrade_armor)

	var is_offroad := str(t["tire_mode"]) == "offroad"
	var tire_btn := Button.new()
	tire_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	tire_btn.text = "Резина  →  Внедорожная (1500 ₽)" if not is_offroad else "Резина  →  Городская (1500 ₽)"
	HudStyle.style_gta6_modal_row(tire_btn)
	tire_btn.pressed.connect(_on_toggle_tires)
	_sto_buttons_box.add_child(tire_btn)

	_add_section_header("СТАЙЛИНГ")
	var style_row := HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 6)
	_sto_buttons_box.add_child(style_row)
	for spec in [
		{"key": "spoiler", "label": "Спойлер", "cost": 900},
		{"key": "tint", "label": "Тонировка", "cost": 600},
		{"key": "alloys", "label": "Диски", "cost": 800},
	]:
		var owned := bool(t[spec["key"]])
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = ("%s ✓" % spec["label"]) if owned else ("%s (%d ₽)" % [spec["label"], int(spec["cost"])])
		btn.disabled = owned
		HudStyle.style_gta6_modal_row(btn)
		btn.pressed.connect(_on_buy_style.bind(str(spec["key"]), int(spec["cost"])))
		style_row.add_child(btn)


func _add_section_header(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.34, 0.50, 1.0))
	_sto_buttons_box.add_child(lbl)


func _add_upgrade_row(title: String, lvl: int, prices: Array, cb: Callable) -> void:
	var btn := Button.new()
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if lvl < 3:
		var price: int = int(prices[lvl])
		btn.text = "%s  →  Ур. %d   (%d ₽)" % [title, lvl + 1, price]
		btn.pressed.connect(cb.bind(lvl + 1, price))
	else:
		btn.text = "%s  —  Максимум (Ур. 3)" % title
		btn.disabled = true
	HudStyle.style_gta6_modal_row(btn)
	_sto_buttons_box.add_child(btn)


func _on_buy_paint(color_idx: int) -> void:
	if not GameManager.spend_money(500):
		HudStyle.play_ui_sfx(self, "ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег! Нужно 500 ₽")
		return
	GameManager.car_tuning["color_index"] = color_idx
	GameManager.clear_vehicle_trait()
	GameManager.clear_wanted()
	_apply_to_car(true)
	GameManager.notify("Авто перекрашено, отремонтировано, розыск сброшен!")
	refresh()


func _on_upgrade_engine(next_lvl: int, cost: int) -> void:
	if not GameManager.spend_money(cost):
		HudStyle.play_ui_sfx(self, "ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег! Нужно %d ₽" % cost)
		return
	GameManager.car_tuning["engine_level"] = next_lvl
	_apply_to_car(false)
	GameManager.notify("Двигатель улучшен до Ур. %d!" % next_lvl)
	refresh()


func _on_upgrade_armor(next_lvl: int, cost: int) -> void:
	if not GameManager.spend_money(cost):
		HudStyle.play_ui_sfx(self, "ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег! Нужно %d ₽" % cost)
		return
	GameManager.car_tuning["armor_level"] = next_lvl
	_apply_to_car(true)
	GameManager.notify("Броня усилена до Ур. %d!" % next_lvl)
	refresh()


func _on_toggle_tires() -> void:
	if not GameManager.spend_money(1500):
		HudStyle.play_ui_sfx(self, "ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег! Нужно 1500 ₽")
		return
	var cur := str(GameManager.car_tuning["tire_mode"])
	GameManager.car_tuning["tire_mode"] = "city" if cur == "offroad" else "offroad"
	_apply_to_car(false)
	GameManager.notify("Резина установлена: %s" % ("Внедорожье" if GameManager.car_tuning["tire_mode"] == "offroad" else "Город"))
	refresh()


func _on_buy_style(key: String, cost: int) -> void:
	if not GameManager.spend_money(cost):
		HudStyle.play_ui_sfx(self, "ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег! Нужно %d ₽" % cost)
		return
	GameManager.car_tuning[key] = true
	_apply_to_car(false)
	GameManager.notify("Стайлинг установлен!")
	refresh()


func _apply_to_car(full_repair: bool) -> void:
	var target: Node3D = _sto_car if is_instance_valid(_sto_car) else GameManager.player_home_car
	if is_instance_valid(target):
		if target.has_method("apply_tuning"):
			target.call("apply_tuning", GameManager.car_tuning)
		if full_repair:
			target.set("is_destroyed", false)
			target.set("hp", float(target.get("max_hp")))
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "repair_wrench", -3.0)
		vm.call("play_sfx", "cash_register")
	var mm := get_node_or_null("/root/MissionManager")
	if mm != null and mm.has_method("notify_sto_used"):
		mm.call("notify_sto_used", _sto_garage_name, target)
