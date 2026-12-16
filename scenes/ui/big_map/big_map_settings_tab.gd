extends Node
## Вкладка «НАСТРОЙКИ» в BigMap: подвкладки, pill-тумблеры и превью выбранного параметра.

const BigMapStyle := preload("res://scenes/ui/big_map/big_map_style.gd")

signal close_menu_requested()

const SETTINGS_SUBTABS := [
	{"id": "ui", "label": "ИНТЕРФЕЙС"},
	{"id": "camera", "label": "КАМЕРА"},
	{"id": "graphics", "label": "ГРАФИКА"},
	{"id": "audio", "label": "ЗВУК"},
	{"id": "game", "label": "ИГРА"},
]
const RETICLE_NAMES := ["Точка", "Крест", "Динамический", "Без прицела"]

var settings_view: Control
var active_subtab: String = "ui"
var selected_setting_key: String = "reticle_style"

var _subtab_btns: Dictionary = {}
var _list_box: VBoxContainer
var _row_refs: Array[Dictionary] = []
var _preview_title: Label
var _preview_desc: Label
var _preview_canvas: _SettingsPreviewCanvas


func build(root: Control) -> void:
	settings_view = Control.new()
	settings_view.anchor_left = 0.0
	settings_view.anchor_right = 1.0
	settings_view.anchor_top = 0.0
	settings_view.anchor_bottom = 1.0
	settings_view.offset_top = 72.0
	settings_view.offset_bottom = -52.0
	settings_view.offset_left = 56.0
	settings_view.offset_right = -56.0
	settings_view.visible = false
	root.add_child(settings_view)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 18)
	settings_view.add_child(vbox)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 8)
	vbox.add_child(sub_row)
	for st in SETTINGS_SUBTABS:
		var sid := str(st["id"])
		var b := Button.new()
		b.text = str(st["label"])
		b.custom_minimum_size = Vector2(104, 28)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			active_subtab = sid
			VoiceManager.play_ui_sfx("ui_tab", -5.0)
			rebuild()
		)
		sub_row.add_child(b)
		_subtab_btns[sid] = b

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 56)
	vbox.add_child(cols)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.2
	cols.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_box)

	var prev_box := VBoxContainer.new()
	prev_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_box.size_flags_stretch_ratio = 0.85
	prev_box.add_theme_constant_override("separation", 12)
	cols.add_child(prev_box)

	_preview_title = Label.new()
	_preview_title.text = "ФОРМА ПРИЦЕЛА"
	_preview_title.add_theme_font_size_override("font_size", 16)
	_preview_title.add_theme_color_override("font_color", BigMapStyle.COL_TEXT)
	prev_box.add_child(_preview_title)

	_preview_canvas = _SettingsPreviewCanvas.new()
	_preview_canvas.custom_minimum_size = Vector2(320, 185)
	prev_box.add_child(_preview_canvas)

	_preview_desc = Label.new()
	_preview_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_desc.add_theme_font_size_override("font_size", 13)
	_preview_desc.add_theme_color_override("font_color", BigMapStyle.COL_MUTED)
	prev_box.add_child(_preview_desc)


func rebuild() -> void:
	for sid in _subtab_btns.keys():
		var b: Button = _subtab_btns[sid]
		var act := (str(sid) == active_subtab)
		var sb := StyleBoxFlat.new()
		sb.bg_color = BigMapStyle.COL_TEXT if act else Color(0, 0, 0, 0)
		sb.set_corner_radius_all(2)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		b.add_theme_stylebox_override("normal", sb)
		var b_hov := sb.duplicate() as StyleBoxFlat
		if not act:
			b_hov.bg_color = Color(1.0, 1.0, 1.0, 0.14)
		b.add_theme_stylebox_override("hover", b_hov)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", BigMapStyle.COL_DARK_TEXT if act else BigMapStyle.COL_MUTED)
		b.add_theme_color_override("font_hover_color", BigMapStyle.COL_DARK_TEXT if act else BigMapStyle.COL_TEXT)
		b.add_theme_color_override("font_pressed_color", BigMapStyle.COL_DARK_TEXT if act else BigMapStyle.COL_TEXT)
		b.add_theme_font_size_override("font_size", 12)

	_row_refs.clear()
	for c in _list_box.get_children():
		c.queue_free()

	match active_subtab:
		"ui": _build_ui_rows()
		"camera": _build_camera_rows()
		"graphics": _build_graphics_rows()
		"audio": _build_audio_rows()
		"game": _build_game_rows()

	if is_instance_valid(_preview_canvas):
		_preview_canvas.preview_key = selected_setting_key
		_preview_canvas.queue_redraw()


func _build_ui_rows() -> void:
	BigMapStyle.add_section_header(_list_box, "ПРИЦЕЛ И ИНТЕРФЕЙС")
	var r_idx := clampi(GameManager.reticle_style, 0, RETICLE_NAMES.size() - 1)
	_add_setting_row("reticle_style", "Форма прицела", "< %s  %d / %d >" % [RETICLE_NAMES[r_idx], r_idx + 1, RETICLE_NAMES.size()],
		"Как отображается прицел оружия на экране.", false, false, func() -> void:
			GameManager.reticle_style = (GameManager.reticle_style + 1) % RETICLE_NAMES.size()
			GameManager.save_settings()
			rebuild()
	)
	_add_setting_row("show_fps", "Счётчик FPS", "Вкл" if GameManager.show_fps else "Выкл",
		"Минималистичный счётчик кадров в верхнем левом углу экрана.", true, GameManager.show_fps, func() -> void:
			GameManager.set_show_fps(not GameManager.show_fps)
			rebuild()
	)
	_add_setting_row("ui_blur", "Размытие фонов меню", "Вкл" if GameManager.ui_blur_enabled else "Выкл",
		"Мягкое размытие под модальными окнами. Отключите для экономии FPS.", true, GameManager.ui_blur_enabled, func() -> void:
			GameManager.ui_blur_enabled = not GameManager.ui_blur_enabled
			GameManager.save_settings()
			rebuild()
	)


func _build_camera_rows() -> void:
	BigMapStyle.add_section_header(_list_box, "КАМЕРА И УПРАВЛЕНИЕ")
	_add_setting_row("sprint_cam", "Спринт-камера GTA 6", "Вкл" if GameManager.sprint_camera_fx else "Выкл",
		"Динамический FOV, пружинное отставание, удар стопы и операторский крен на быстром беге.", true, GameManager.sprint_camera_fx, func() -> void:
			GameManager.sprint_camera_fx = not GameManager.sprint_camera_fx
			GameManager.save_settings()
			rebuild()
	)
	var sens_step := clampi(int(round(GameManager.mouse_sensitivity / 0.0005)), 1, 12)
	_add_setting_row("mouse_sens", "Чувствительность мыши", "< %d / 12 >" % sens_step,
		"Скорость вращения камеры от мыши пешком и в автомобиле.", false, false, func() -> void:
			GameManager.mouse_sensitivity = float((sens_step % 12) + 1) * 0.0005
			GameManager.save_settings()
			rebuild()
	)


func _build_graphics_rows() -> void:
	BigMapStyle.add_section_header(_list_box, "ГРАФИКА И ПОГОДА")
	var wm := get_node_or_null("/root/WeatherManager")
	var q_name := str(wm.call("get_quality_name")) if (wm != null and wm.has_method("get_quality_name")) else "Высокое"
	var q_desc := str(wm.call("get_quality_description")) if (wm != null and wm.has_method("get_quality_description")) else "Переключает графику (Низкое / Среднее / Высокое / Ультра)."
	_add_setting_row("quality", "Качество графики", "< %s >" % q_name, q_desc, false, false, func() -> void:
		if wm != null and wm.has_method("cycle_graphics_quality"):
			wm.call("cycle_graphics_quality")
			if wm.get("graphics_quality") != null:
				GameManager.graphics_quality = str(wm.get("graphics_quality"))
		GameManager.save_settings()
		rebuild()
	)
	var w_name := str(wm.call("get_weather_name")) if (wm != null and wm.has_method("get_weather_name")) else "Алтайский закат"
	_add_setting_row("weather", "Погода Барнаула", "< %s >" % w_name,
		"Мгновенная смена погоды: Алтайский закат, Солнечный день, Пасмурно, Дождь, Гроза, Туман, Ночь.", false, false, func() -> void:
			if wm != null and wm.has_method("next_weather"):
				wm.call("next_weather")
			rebuild()
	)
	_add_setting_row("vsync", "Вертикальная синхронизация", "Вкл" if GameManager.vsync_enabled else "Выкл",
		"Убирает разрывы кадра на мониторе.", true, GameManager.vsync_enabled, func() -> void:
			GameManager.vsync_enabled = not GameManager.vsync_enabled
			if DisplayServer.get_name() != "headless":
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if GameManager.vsync_enabled else DisplayServer.VSYNC_DISABLED)
			GameManager.save_settings()
			rebuild()
	)
	_add_setting_row("fullscreen", "Полноэкранный режим", "Вкл" if GameManager.fullscreen_enabled else "Выкл",
		"Переключает игру между полным экраном и окном.", true, GameManager.fullscreen_enabled, func() -> void:
			GameManager.fullscreen_enabled = not GameManager.fullscreen_enabled
			if DisplayServer.get_name() != "headless":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if GameManager.fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED)
			GameManager.save_settings()
			rebuild()
	)


func _build_audio_rows() -> void:
	BigMapStyle.add_section_header(_list_box, "ГРОМКОСТЬ")
	for bus_spec: Dictionary in [
		{"key": "vol_master", "bus": "Master", "label": "Общая громкость"},
		{"key": "vol_sfx", "bus": "SFX", "label": "Эффекты, моторы и басс"},
		{"key": "vol_voice", "bus": "Voice", "label": "Озвучка и рация ДПС"},
		{"key": "vol_radio", "bus": "Radio", "label": "Авторадио и музыка"},
	]:
		var bname := str(bus_spec["bus"])
		var pct := _get_bus_percent(bname)
		_add_setting_row(str(bus_spec["key"]), str(bus_spec["label"]), "< %d%% >" % pct,
			"Регулировка громкости канала «%s» (шаг 10%%)." % str(bus_spec["label"]), false, false, func() -> void:
				_set_bus_percent(bname, (pct + 10) % 110)
				rebuild()
		)


func _build_game_rows() -> void:
	BigMapStyle.add_section_header(_list_box, "СЕССИЯ И СОХРАНЕНИЕ")
	_add_setting_row("resume", "Продолжить игру", "Enter / Esc", "Вернуться в Барнаул.", false, false, func() -> void:
		close_menu_requested.emit()
	)
	_add_setting_row("save", "Сохранить контрольную точку", "savegame.json", "Сохранить текущую главу, деньги, оружие и тюнинг машины.", false, false, func() -> void:
		if GameManager.save_checkpoint("manual"):
			GameManager.notify("Контрольная точка сохранена!")
	)
	_add_setting_row("restart_mission", "Перезапустить текущую миссию", "Рестарт", "Начать текущую сюжетную главу заново.", false, false, func() -> void:
		close_menu_requested.emit()
		var mm := get_node_or_null("/root/MissionManager")
		if mm != null and mm.has_method("restart_current_mission"):
			mm.call("restart_current_mission")
	)
	_add_setting_row("freeroam", "Свободный режим", "Открытый город", "Снять сюжетные ограничения и открыть весь арсенал.", false, false, func() -> void:
		close_menu_requested.emit()
		var mm := get_node_or_null("/root/MissionManager")
		if mm != null and mm.has_method("start_free_roam"):
			mm.call("start_free_roam")
		GameManager.unlock_free_roam_loadout()
	)
	_add_setting_row("main_menu", "Выйти в главное меню", "В меню", "Завершить текущую сессию и вернуться в главное меню.", false, false, func() -> void:
		close_menu_requested.emit()
		var vm := get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("stop_all_gameplay_audio"): vm.call("stop_all_gameplay_audio")
		var rm := get_node_or_null("/root/RadioManager")
		if rm != null and rm.has_method("stop_and_reset"): rm.call("stop_and_reset")
		GameManager.set_ui_modal(false)
		GameManager.game_started = false
		if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("exit_to_main_menu_smooth"):
			GameManager.world_node.call("exit_to_main_menu_smooth")
		else:
			get_tree().paused = false
			Engine.time_scale = 1.0
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
	)


func _add_setting_row(key: String, title: String, value_text: String, desc: String, is_toggle: bool, toggle_val: bool, cb: Callable) -> void:
	var is_sel := (selected_setting_key == key)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 42)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	BigMapStyle.style_gta6_row_button(btn, is_sel)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hbox)

	var l_left := Label.new()
	l_left.text = "  " + title
	l_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_left.add_theme_font_size_override("font_size", 14)
	l_left.add_theme_color_override("font_color", BigMapStyle.COL_DARK_TEXT if is_sel else BigMapStyle.COL_TEXT)
	hbox.add_child(l_left)

	var l_val := Label.new()
	l_val.text = value_text + "  "
	l_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_val.add_theme_font_size_override("font_size", 13)
	l_val.add_theme_color_override("font_color", BigMapStyle.COL_DARK_TEXT if is_sel else BigMapStyle.COL_MUTED)
	hbox.add_child(l_val)

	if is_toggle:
		var pill := _PillToggleIndicator.new()
		pill.is_on = toggle_val
		pill.custom_minimum_size = Vector2(44, 22)
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hbox.add_child(pill)
		var pad := Control.new()
		pad.custom_minimum_size = Vector2(10, 1)
		hbox.add_child(pad)

	_row_refs.append({"key": key, "btn": btn, "left": l_left, "val": l_val})
	btn.mouse_entered.connect(func() -> void:
		selected_setting_key = key
		_sync_rows_visual(key)
		_preview_title.text = title.to_upper()
		_preview_desc.text = desc
		if is_instance_valid(_preview_canvas):
			_preview_canvas.preview_key = key
			_preview_canvas.queue_redraw()
		VoiceManager.play_ui_sfx("ui_hover", -8.0)
	)
	btn.mouse_exited.connect(func() -> void: _sync_rows_visual(selected_setting_key))
	btn.pressed.connect(func() -> void:
		selected_setting_key = key
		VoiceManager.play_ui_sfx("ui_click", -5.0)
		cb.call()
	)
	_list_box.add_child(btn)


func _sync_rows_visual(active_key: String) -> void:
	for entry in _row_refs:
		var btn := entry["btn"] as Button
		var l_left := entry["left"] as Label
		var l_val := entry["val"] as Label
		if not is_instance_valid(btn) or not is_instance_valid(l_left) or not is_instance_valid(l_val):
			continue
		var sel := (str(entry["key"]) == active_key)
		BigMapStyle.style_gta6_row_button(btn, sel)
		l_left.add_theme_color_override("font_color", BigMapStyle.COL_DARK_TEXT if sel else BigMapStyle.COL_TEXT)
		l_val.add_theme_color_override("font_color", BigMapStyle.COL_DARK_TEXT if sel else BigMapStyle.COL_MUTED)


func _get_bus_percent(bus_name: String) -> int:
	var lin := 0.85
	match bus_name:
		"Master": lin = GameManager.vol_master
		"SFX": lin = GameManager.vol_sfx
		"Voice": lin = GameManager.vol_voice
		"Radio", "Music": lin = GameManager.vol_radio
	return clampi(int(round(lin * 100.0 / 10.0)) * 10, 0, 100)


func _set_bus_percent(bus_name: String, pct: int) -> void:
	var lin := clampf(float(pct) / 100.0, 0.0, 1.0)
	match bus_name:
		"Master": GameManager.vol_master = lin
		"SFX": GameManager.vol_sfx = lin
		"Voice": GameManager.vol_voice = lin
		"Radio", "Music": GameManager.vol_radio = lin
	GameManager.save_settings()


class _PillToggleIndicator extends Control:
	var is_on: bool = false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var r := h * 0.5
		var bg := Color(0.95, 0.34, 0.50, 1.0) if is_on else Color(0.36, 0.38, 0.44, 0.85)
		draw_circle(Vector2(r, r), r, bg)
		draw_circle(Vector2(w - r, r), r, bg)
		draw_rect(Rect2(r, 0.0, w - h, h), bg, true)
		draw_circle(Vector2((w - r) if is_on else r, r), r - 3.0, Color(0.97, 0.97, 0.99, 1.0))


class _SettingsPreviewCanvas extends Control:
	var preview_key: String = "reticle_style"

	func _draw() -> void:
		var vp := size
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.11, 0.11, 0.16, 0.88), true)
		draw_rect(Rect2(Vector2.ZERO, vp), Color(1.0, 1.0, 1.0, 0.16), false, 1.0)
		var hy := vp.y * 0.66
		var line_c := Color(1.0, 1.0, 1.0, 0.16)
		draw_line(Vector2(0, hy), Vector2(vp.x, hy), line_c, 1.0)
		draw_rect(Rect2(14, hy - 54, 48, 54), line_c, false, 1.0)
		draw_rect(Rect2(vp.x - 74, hy - 72, 62, 72), line_c, false, 1.0)
		draw_line(Vector2(vp.x * 0.25, vp.y), Vector2(vp.x * 0.45, hy), line_c, 1.0)
		draw_line(Vector2(vp.x * 0.75, vp.y), Vector2(vp.x * 0.55, hy), line_c, 1.0)

		var ctr := vp * 0.5
		if preview_key == "reticle_style":
			match GameManager.reticle_style:
				0: draw_circle(ctr, 3.0, Color(1, 1, 1, 0.95))
				1:
					draw_circle(ctr, 2.0, Color(1, 1, 1, 0.95))
					for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
						draw_line(ctr + d * 6.0, ctr + d * 14.0, Color(1, 1, 1, 0.92), 2.0)
				2:
					draw_arc(ctr, 14.0, 0.0, TAU, 24, Color(1, 1, 1, 0.55), 1.5, true)
					draw_circle(ctr, 2.5, Color(0.95, 0.34, 0.50, 0.95))
				_: pass
		else:
			draw_arc(ctr, 24.0, 0.0, TAU, 32, Color(0.95, 0.34, 0.50, 0.75), 2.0, true)
			draw_circle(ctr, 4.0, Color(1, 1, 1, 0.9))
