extends Node
## Модальное окно паузы и быстрых настроек звука/мыши/графики.

const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")

signal toggle_requested()
signal return_menu_requested()

var pause_panel: PanelContainer
var pause_resume_btn: Button = null
var _pause_weather_btn: Button
var _pause_quality_btn: Button
var _volume_value_labels: Dictionary = {}


func build(root: Control) -> void:
	pause_panel = PanelContainer.new()
	pause_panel.visible = false
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.offset_left = -255.0
	pause_panel.offset_top = -325.0
	pause_panel.offset_right = 255.0
	pause_panel.offset_bottom = 325.0
	pause_panel.add_theme_stylebox_override("panel", HudStyle.make_glass_style(HudStyle.GLASS_BG_MODAL, HudStyle.GLASS_BORDER, 16, 1, 18))
	root.add_child(pause_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	pause_panel.add_child(v)

	var title := Label.new()
	title.text = "ПАУЗА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	v.add_child(title)
	v.add_child(UiGlass.create_hairline(false, Color(HudStyle.COL_AMBER.r, HudStyle.COL_AMBER.g, HudStyle.COL_AMBER.b, 0.55)))

	pause_resume_btn = Button.new()
	pause_resume_btn.text = "ПРОДОЛЖИТЬ"
	HudStyle.style_glass_button(self, pause_resume_btn, HudStyle.COL_AMBER, 9)
	pause_resume_btn.pressed.connect(func() -> void: toggle_requested.emit())
	v.add_child(pause_resume_btn)

	_add_action_button(v, "Перезапустить текущую миссию", HudStyle.COL_AMBER, func() -> void:
		toggle_requested.emit()
		var mm := get_node_or_null("/root/MissionManager")
		if mm != null:
			mm.call("restart_current_mission")
	)
	_add_action_button(v, "Переключиться в Свободный режим", HudStyle.COL_CYAN, func() -> void:
		toggle_requested.emit()
		var mm := get_node_or_null("/root/MissionManager")
		if mm != null:
			mm.call("start_free_roam")
		GameManager.unlock_free_roam_loadout()
	)
	_add_action_button(v, "Сохранить контрольную точку", HudStyle.COL_CYAN, func() -> void:
		if GameManager.save_checkpoint("manual"):
			GameManager.notify("Контрольная точка сохранена")
		toggle_requested.emit()
	)

	_build_settings_card(v)
	_build_nav_footer(v)


func _add_action_button(parent: Control, label: String, col: Color, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = label
	HudStyle.style_glass_button(self, btn, col, 8)
	btn.pressed.connect(cb)
	parent.add_child(btn)


func _build_settings_card(v: VBoxContainer) -> void:
	var settings_card := PanelContainer.new()
	settings_card.add_theme_stylebox_override("panel", HudStyle.make_glass_style(Color(0.07, 0.09, 0.14, 0.72), HudStyle.GLASS_BORDER, 12, 1, 10))
	v.add_child(settings_card)

	var settings_v := VBoxContainer.new()
	settings_v.add_theme_constant_override("separation", 6)
	settings_card.add_child(settings_v)

	var settings_hdr := Label.new()
	settings_hdr.text = "НАСТРОЙКИ"
	settings_hdr.add_theme_font_size_override("font_size", 11)
	settings_hdr.add_theme_color_override("font_color", HudStyle.COL_MUTED)
	settings_v.add_child(settings_hdr)

	_add_bus_slider(settings_v, "Master", "Общая")
	_add_bus_slider(settings_v, "SFX", "Эффекты")
	_add_bus_slider(settings_v, "Radio", "Радио")
	_add_bus_slider(settings_v, "Voice", "Голос")

	var sens_row := HBoxContainer.new()
	sens_row.add_theme_constant_override("separation", 8)
	var sens_lbl := Label.new()
	sens_lbl.text = "Мышь"
	sens_lbl.custom_minimum_size = Vector2(74.0, 0.0)
	sens_lbl.add_theme_font_size_override("font_size", 12)
	sens_lbl.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	sens_row.add_child(sens_lbl)
	var sens_slider := HSlider.new()
	sens_slider.min_value = 0.0008
	sens_slider.max_value = 0.0080
	sens_slider.step = 0.0002
	sens_slider.value = GameManager.mouse_sensitivity
	sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_slider.value_changed.connect(func(val: float) -> void:
		GameManager.mouse_sensitivity = val
		GameManager.save_settings()
	)
	sens_row.add_child(sens_slider)
	settings_v.add_child(sens_row)

	var env_row := HBoxContainer.new()
	env_row.add_theme_constant_override("separation", 6)
	settings_v.add_child(env_row)

	_pause_quality_btn = Button.new()
	_pause_quality_btn.text = "Графика: Высокое"
	_pause_quality_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HudStyle.style_glass_button(self, _pause_quality_btn, HudStyle.COL_CYAN, 7)
	_pause_quality_btn.pressed.connect(func() -> void:
		var wm := get_node_or_null("/root/WeatherManager")
		if wm != null and wm.has_method("cycle_graphics_quality"):
			wm.call("cycle_graphics_quality")
			if wm.get("graphics_quality") != null:
				GameManager.graphics_quality = str(wm.get("graphics_quality"))
		GameManager.save_settings()
		sync_weather_ui()
	)
	env_row.add_child(_pause_quality_btn)

	var vsync_btn := Button.new()
	vsync_btn.text = "VSync: ВКЛ" if GameManager.vsync_enabled else "VSync: ВЫКЛ"
	vsync_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HudStyle.style_glass_button(self, vsync_btn, HudStyle.COL_AMBER, 7)
	vsync_btn.pressed.connect(func() -> void:
		GameManager.vsync_enabled = not GameManager.vsync_enabled
		vsync_btn.text = "VSync: ВКЛ" if GameManager.vsync_enabled else "VSync: ВЫКЛ"
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if GameManager.vsync_enabled else DisplayServer.VSYNC_DISABLED)
		GameManager.save_settings()
	)
	env_row.add_child(vsync_btn)

	var fs_btn := Button.new()
	fs_btn.text = "Экран: Полный" if GameManager.fullscreen_enabled else "Экран: Окно"
	fs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HudStyle.style_glass_button(self, fs_btn, HudStyle.COL_MUTED, 7)
	fs_btn.pressed.connect(func() -> void:
		GameManager.fullscreen_enabled = not GameManager.fullscreen_enabled
		fs_btn.text = "Экран: Полный" if GameManager.fullscreen_enabled else "Экран: Окно"
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if GameManager.fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED)
		GameManager.save_settings()
	)
	env_row.add_child(fs_btn)


func _build_nav_footer(v: VBoxContainer) -> void:
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 8)
	v.add_child(nav_row)

	var menu_btn := Button.new()
	menu_btn.text = "Главное меню"
	menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HudStyle.style_glass_button(self, menu_btn, HudStyle.COL_MUTED, 8)
	menu_btn.pressed.connect(func() -> void: return_menu_requested.emit())
	nav_row.add_child(menu_btn)

	var quit_btn := Button.new()
	quit_btn.text = "Выход из игры"
	quit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HudStyle.style_glass_button(self, quit_btn, HudStyle.COL_CRIMSON, 8)
	quit_btn.pressed.connect(func() -> void: get_tree().quit())
	nav_row.add_child(quit_btn)

	var controls := Label.new()
	controls.text = "WASD — движение / руль • Shift — спринт • Пробел — прыжок / ручник • X — свич Олег/Аля\nTab / Q — оружие • R — перезарядка • N — радио • M — карта • E — действие • F6 — погода • F7 — графика"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_theme_font_size_override("font_size", 11)
	controls.add_theme_color_override("font_color", HudStyle.COL_MUTED)
	v.add_child(controls)


func _add_bus_slider(parent: VBoxContainer, bus_name: String, label_txt: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(78.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	row.add_child(lbl)

	var bus_idx := AudioServer.get_bus_index(bus_name)
	var cur_val := 0.85
	if bus_idx != -1:
		cur_val = 0.0 if AudioServer.is_bus_mute(bus_idx) else clampf(db_to_linear(AudioServer.get_bus_volume_db(bus_idx)), 0.0, 1.0)

	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = cur_val
	row.add_child(slider)

	var pct_lbl := Label.new()
	pct_lbl.text = "%d%%" % int(roundf(cur_val * 100.0))
	pct_lbl.custom_minimum_size = Vector2(38.0, 0.0)
	pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct_lbl.add_theme_font_size_override("font_size", 11)
	pct_lbl.add_theme_color_override("font_color", HudStyle.COL_CYAN)
	row.add_child(pct_lbl)
	_volume_value_labels[bus_name] = pct_lbl

	slider.value_changed.connect(func(val: float) -> void:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx != -1:
			AudioServer.set_bus_mute(idx, val <= 0.01)
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(0.001, val)))
		if _volume_value_labels.has(bus_name):
			(_volume_value_labels[bus_name] as Label).text = "%d%%" % int(roundf(val * 100.0))
	)


func sync_weather_ui() -> void:
	var wm := get_node_or_null("/root/WeatherManager")
	var w_name := "Алтайский закат"
	var q_name := "Высокое"
	if wm != null:
		if wm.has_method("get_weather_name"):
			w_name = str(wm.call("get_weather_name"))
		if wm.has_method("get_quality_name"):
			q_name = str(wm.call("get_quality_name"))
	if is_instance_valid(_pause_weather_btn):
		_pause_weather_btn.text = "[F6] Погода: %s" % w_name
	if is_instance_valid(_pause_quality_btn):
		_pause_quality_btn.text = "[F7] Графика: %s" % q_name


func on_weather_changed(_weather_id: String, display_name: String, _icon: String) -> void:
	if is_instance_valid(_pause_weather_btn):
		_pause_weather_btn.text = "[F6] Погода: %s" % display_name


func on_quality_changed(quality_name: String) -> void:
	if is_instance_valid(_pause_quality_btn):
		_pause_quality_btn.text = "[F7] Графика: %s" % quality_name
