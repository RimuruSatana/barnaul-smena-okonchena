extends Node
## Вкладка «НАСТРОЙКИ» главного меню: подвкладки (Интерфейс / Камера / Графика / Звук) и превью прицела.

const MenuStyle := preload("res://scenes/menu/menu_style.gd")

const SENS_MIN := 0.0010
const SENS_MAX := 0.0060

const SETTINGS_SUBTABS: Array[Dictionary] = [
	{"id": "ui", "label": "ИНТЕРФЕЙС"},
	{"id": "camera", "label": "КАМЕРА"},
	{"id": "graphics", "label": "ГРАФИКА"},
	{"id": "audio", "label": "ЗВУК"},
]

const RETICLE_NAMES: Array[String] = ["Точка", "Крест", "Круг", "Нет"]

signal top_status_refresh_requested()

var view: Control = null
var _settings_subtab: String = "ui"
var _hovered_setting_key: String = ""
var _subtab_buttons: Dictionary = {}
var _settings_list: VBoxContainer = null
var _setting_rows: Array[Dictionary] = []
var _setting_preview_title: Label = null
var _setting_preview_desc: Label = null
var _reticle_preview: Control = null
var _fly_world_getter: Callable = Callable()


func build(parent: Control, fly_world_getter: Callable = Callable()) -> void:
	_fly_world_getter = fly_world_getter
	view = Control.new()
	view.name = "TabView_settings"
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.offset_top = 66.0
	view.offset_bottom = -46.0
	view.visible = false
	parent.add_child(view)

	var outer := VBoxContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.offset_left = 56.0
	outer.offset_right = -56.0
	outer.offset_top = 24.0
	outer.offset_bottom = -20.0
	outer.add_theme_constant_override("separation", 18)
	view.add_child(outer)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	outer.add_child(header)

	var h_lbl := Label.new()
	h_lbl.text = "НАСТРОЙКИ"
	h_lbl.add_theme_font_size_override("font_size", 24)
	h_lbl.add_theme_color_override("font_color", MenuStyle.COL_WHITE)
	h_lbl.custom_minimum_size = Vector2(180.0, 0.0)
	header.add_child(h_lbl)

	for st in SETTINGS_SUBTABS:
		var sid: String = str(st["id"])
		var btn := Button.new()
		btn.name = "SubTab_%s" % sid
		btn.text = str(st["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(118.0, 32.0)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void:
			switch_subtab(sid, true)
		)
		header.add_child(btn)
		_subtab_buttons[sid] = btn

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 36)
	outer.add_child(cols)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.15
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(scroll)

	_settings_list = VBoxContainer.new()
	_settings_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_settings_list)

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 0.85
	right_col.add_theme_constant_override("separation", 14)
	cols.add_child(right_col)

	_setting_preview_title = Label.new()
	_setting_preview_title.add_theme_font_size_override("font_size", 18)
	_setting_preview_title.add_theme_color_override("font_color", MenuStyle.COL_WHITE)
	right_col.add_child(_setting_preview_title)

	_reticle_preview = _ReticlePreviewCanvas.new()
	_reticle_preview.custom_minimum_size = Vector2(0.0, 195.0)
	right_col.add_child(_reticle_preview)

	_setting_preview_desc = Label.new()
	_setting_preview_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_setting_preview_desc.add_theme_font_size_override("font_size", 14)
	_setting_preview_desc.add_theme_color_override("font_color", MenuStyle.COL_MUTED)
	right_col.add_child(_setting_preview_desc)

	switch_subtab("ui", false)


func switch_subtab(sub_id: String, play_sfx: bool = true) -> void:
	_settings_subtab = sub_id
	if play_sfx:
		MenuStyle.play_ui_sfx(self, "ui_tab", -5.0)
	for sid_v in _subtab_buttons.keys():
		var sid := str(sid_v)
		var btn: Button = _subtab_buttons[sid]
		var active := (sid == _settings_subtab)
		var sb := StyleBoxFlat.new()
		sb.bg_color = MenuStyle.COL_WHITE if active else Color(1.0, 1.0, 1.0, 0.08)
		sb.set_corner_radius_all(3)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_color_override("font_color", MenuStyle.COL_DARK if active else MenuStyle.COL_WHITE)
		btn.add_theme_color_override("font_hover_color", MenuStyle.COL_DARK if active else MenuStyle.COL_WHITE)
	rebuild()


func rebuild() -> void:
	if not is_instance_valid(_settings_list):
		return
	for ch in _settings_list.get_children():
		ch.queue_free()
	_setting_rows.clear()
	_hovered_setting_key = ""

	if is_instance_valid(_reticle_preview):
		_reticle_preview.visible = (_settings_subtab == "ui")
		_reticle_preview.queue_redraw()

	var wm: Node = get_node_or_null("/root/WeatherManager")

	match _settings_subtab:
		"ui":
			var r_idx := clampi(GameManager.reticle_style, 0, RETICLE_NAMES.size() - 1)
			_add_setting_row("reticle", "Форма прицела", "< %s >" % RETICLE_NAMES[r_idx],
				"Переключает стиль прицела: Точка (минималистичный GTA 6), Крест, Круг или скрытый.",
				false, false, func() -> void:
					GameManager.reticle_style = (GameManager.reticle_style + 1) % RETICLE_NAMES.size()
					GameManager.save_settings()
					rebuild()
			)
			_add_setting_row("show_fps", "Счётчик FPS", "",
				"Показывает текущий счётчик кадров в секунду в углу экрана во время игры.",
				true, GameManager.show_fps, func() -> void:
					GameManager.set_show_fps(not GameManager.show_fps)
					GameManager.save_settings()
					rebuild()
			)
			_add_setting_row("ui_blur", "Матовое стекло UI", "",
				"Мягкое размытие фона за панелями интерфейса и магазинами. Отключите на слабых ПК для прироста FPS.",
				true, GameManager.ui_blur_enabled, func() -> void:
					GameManager.ui_blur_enabled = not GameManager.ui_blur_enabled
					GameManager.save_settings()
					rebuild()
			)
		"camera":
			var sens_pct := int(roundf(((GameManager.mouse_sensitivity - SENS_MIN) / maxf(SENS_MAX - SENS_MIN, 0.0001)) * 100.0))
			_add_setting_row("mouse_sens", "Чувствительность мыши", "< %d%% >" % clampi(sens_pct, 10, 100),
				"Регулирует скорость поворота камеры пешком и за рулём.",
				false, false, func() -> void:
					var next_s := GameManager.mouse_sensitivity + 0.0006
					if next_s > SENS_MAX:
						next_s = SENS_MIN
					GameManager.mouse_sensitivity = clampf(next_s, SENS_MIN, SENS_MAX)
					GameManager.save_settings()
					rebuild()
			)
			_add_setting_row("sprint_cam", "Динамическая камера бега (GTA 6)", "",
				"Кинематографичный зум, лёгкая инерция плеча и дыхание камеры во время быстрого спринта.",
				true, GameManager.sprint_camera_fx, func() -> void:
					GameManager.sprint_camera_fx = not GameManager.sprint_camera_fx
					GameManager.save_settings()
					rebuild()
			)
		"graphics":
			var q_name := str(wm.call("get_quality_name")) if (wm != null and wm.has_method("get_quality_name")) else "Высокое"
			var q_desc := str(wm.call("get_quality_description")) if (wm != null and wm.has_method("get_quality_description")) else "4 пресета графики: Низкое / Среднее / Высокое / Ультра."
			_add_setting_row("quality", "Качество графики", "< %s >" % q_name,
				q_desc, false, false, func() -> void:
					if wm != null and wm.has_method("cycle_graphics_quality"):
						wm.call("cycle_graphics_quality")
						if wm.get("graphics_quality") != null:
							GameManager.graphics_quality = str(wm.get("graphics_quality"))
					var fly_world: Node3D = _fly_world_getter.call() as Node3D if _fly_world_getter.is_valid() else null
					if is_instance_valid(fly_world) and fly_world.has_method("apply_graphics_quality_tier"):
						fly_world.call("apply_graphics_quality_tier", GameManager.graphics_quality)
					GameManager.save_settings()
					top_status_refresh_requested.emit()
					rebuild()
			)
			var w_name := str(wm.call("get_weather_name")) if (wm != null and wm.has_method("get_weather_name")) else "Алтайский закат"
			_add_setting_row("weather", "Погода Барнаула", "< %s >" % w_name,
				"Выбор стартовой погоды: Алтайский закат, Солнечный день, Пасмурно, Дождь, Гроза, Сибирский туман или Ночь.",
				false, false, func() -> void:
					if wm != null and wm.has_method("next_weather"):
						wm.call("next_weather")
						GameManager.default_weather = str(wm.get("current_weather_id"))
					GameManager.save_settings()
					top_status_refresh_requested.emit()
					rebuild()
			)
			_add_setting_row("vsync", "Вертикальная синхронизация (VSync)", "",
				"Убирает разрывы кадра, синхронизируя частоту с монитором. Выключите для минимальной задержки.",
				true, GameManager.vsync_enabled, func() -> void:
					GameManager.vsync_enabled = not GameManager.vsync_enabled
					if DisplayServer.get_name() != "headless":
						DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if GameManager.vsync_enabled else DisplayServer.VSYNC_DISABLED)
					GameManager.save_settings()
					rebuild()
			)
			_add_setting_row("fullscreen", "Полноэкранный режим", "",
				"Переключает окно игры между полноэкранным и оконным режимом.",
				true, GameManager.fullscreen_enabled, func() -> void:
					GameManager.fullscreen_enabled = not GameManager.fullscreen_enabled
					if DisplayServer.get_name() != "headless":
						DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if GameManager.fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED)
					GameManager.save_settings()
					rebuild()
			)
		"audio":
			_add_volume_row("vol_master", "Общая громкость", "Общий уровень звука всей игры.", GameManager.vol_master, func(v: float) -> void: GameManager.vol_master = v)
			_add_volume_row("vol_sfx", "Громкость эффектов (SFX)", "Звуки двигателей, выстрелов, полиции, сирен и города.", GameManager.vol_sfx, func(v: float) -> void: GameManager.vol_sfx = v)
			_add_volume_row("vol_radio", "Музыка и радио в машине", "Громкость радиостанций в транспорте и фоновой музыки.", GameManager.vol_radio, func(v: float) -> void: GameManager.vol_radio = v)
			_add_volume_row("vol_voice", "Громкость озвучки", "Громкость диалогов персонажей и полицейских реплик.", GameManager.vol_voice, func(v: float) -> void: GameManager.vol_voice = v)

	if not _setting_rows.is_empty():
		_hovered_setting_key = str(_setting_rows[0]["key"])
		_sync_rows_visual()


func _add_volume_row(key: String, title: String, desc: String, cur_val: float, setter: Callable) -> void:
	_add_setting_row(key, title, "< %d%% >" % int(roundf(cur_val * 100.0)), desc, false, false, func() -> void:
		setter.call(_cycle_volume(cur_val))
		GameManager.save_settings()
		rebuild()
	)


func _cycle_volume(v: float) -> float:
	var nv := snappedf(v + 0.15, 0.05)
	if nv > 1.05:
		nv = 0.0
	return clampf(nv, 0.0, 1.0)


func _add_setting_row(key: String, title: String, val_text: String, desc: String, is_toggle: bool, toggle_val: bool, on_click: Callable) -> void:
	var row := Button.new()
	row.name = "SettingRow_%s" % key
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0.0, 46.0)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 16.0
	hb.offset_right = -16.0
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hb)

	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t_lbl.add_theme_font_size_override("font_size", 15)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(t_lbl)

	var v_lbl := Label.new()
	v_lbl.text = ("Вкл" if toggle_val else "Выкл") if is_toggle else val_text
	v_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v_lbl.add_theme_font_size_override("font_size", 14)
	v_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(v_lbl)

	var pill: Control = null
	if is_toggle:
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(12.0, 0.0)
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(sp)
		pill = _PillToggleVisual.new()
		(pill as _PillToggleVisual).checked = toggle_val
		pill.custom_minimum_size = Vector2(44.0, 22.0)
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(pill)

	row.mouse_entered.connect(func() -> void:
		if _hovered_setting_key != key:
			_hovered_setting_key = key
			MenuStyle.play_ui_sfx(self, "ui_hover", -9.0)
			_sync_rows_visual()
	)
	row.pressed.connect(func() -> void:
		_hovered_setting_key = key
		MenuStyle.play_ui_sfx(self, "ui_click", -5.0)
		if on_click.is_valid():
			on_click.call()
	)

	_settings_list.add_child(row)
	_setting_rows.append({
		"key": key,
		"title": title,
		"desc": desc,
		"btn": row,
		"t_lbl": t_lbl,
		"v_lbl": v_lbl,
		"pill": pill,
	})


func _sync_rows_visual() -> void:
	for r in _setting_rows:
		var is_sel := (str(r["key"]) == _hovered_setting_key)
		var btn: Button = r["btn"]
		var t_lbl: Label = r["t_lbl"]
		var v_lbl: Label = r["v_lbl"]
		var sb := StyleBoxFlat.new()
		sb.bg_color = MenuStyle.COL_WHITE if is_sel else Color(1.0, 1.0, 1.0, 0.04)
		sb.border_width_bottom = 1
		sb.border_color = MenuStyle.COL_WHITE if is_sel else Color(1.0, 1.0, 1.0, 0.09)
		sb.set_corner_radius_all(2)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		t_lbl.add_theme_color_override("font_color", MenuStyle.COL_DARK if is_sel else MenuStyle.COL_WHITE)
		v_lbl.add_theme_color_override("font_color", MenuStyle.COL_DARK if is_sel else MenuStyle.COL_MUTED)
		if is_sel:
			if is_instance_valid(_setting_preview_title):
				_setting_preview_title.text = str(r["title"]).to_upper()
			if is_instance_valid(_setting_preview_desc):
				_setting_preview_desc.text = str(r["desc"])


class _PillToggleVisual extends Control:
	var checked: bool = false

	func _draw() -> void:
		var r := size.y * 0.5
		var bg := Color(0.95, 0.34, 0.50, 1.0) if checked else Color(0.32, 0.34, 0.40, 0.90)
		draw_circle(Vector2(r, r), r, bg)
		draw_circle(Vector2(size.x - r, r), r, bg)
		draw_rect(Rect2(r, 0.0, size.x - r * 2.0, size.y), bg, true)
		var knob_x := (size.x - r) if checked else r
		draw_circle(Vector2(knob_x, r), r - 3.0, Color(0.98, 0.98, 1.0, 1.0))


class _ReticlePreviewCanvas extends Control:
	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.08, 0.085, 0.115, 0.92), true)
		draw_rect(rect, Color(1.0, 1.0, 1.0, 0.14), false, 1.0)
		var line_col := Color(0.55, 0.58, 0.68, 0.28)
		var horizon_y := size.y * 0.60
		draw_line(Vector2(0.0, horizon_y), Vector2(size.x, horizon_y), line_col, 1.0)
		draw_line(Vector2(size.x * 0.16, size.y), Vector2(size.x * 0.42, horizon_y), line_col, 1.0)
		draw_line(Vector2(size.x * 0.84, size.y), Vector2(size.x * 0.58, horizon_y), line_col, 1.0)
		draw_rect(Rect2(size.x * 0.72, size.y * 0.26, size.x * 0.24, horizon_y - size.y * 0.26), line_col, false, 1.0)
		draw_rect(Rect2(size.x * 0.05, size.y * 0.20, size.x * 0.18, horizon_y - size.y * 0.20), line_col, false, 1.0)

		var c := size * 0.5
		var style := GameManager.reticle_style
		var rcol := Color(0.98, 0.99, 1.0, 0.96)
		match style:
			0:
				draw_circle(c, 3.2, Color(0.0, 0.0, 0.0, 0.7))
				draw_circle(c, 2.2, rcol)
			1:
				for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
					draw_line(c + dir * 5.0, c + dir * 13.0, rcol, 2.0, true)
				draw_circle(c, 1.8, rcol)
			2:
				draw_arc(c, 11.0, 0.0, TAU, 32, rcol, 1.8, true)
				draw_circle(c, 2.0, rcol)
			_:
				pass
