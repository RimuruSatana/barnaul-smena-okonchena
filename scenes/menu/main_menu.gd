extends Control
## Главное меню «Барнаул: Смена окончена» — единый минималистичный стиль GTA 6 (1-в-1 с меню [M]).
## Камера плавно парит высоко над живым Барнаулом под расслабляющую мелодию и ветер неба;
## при нажатии «Играть / Продолжить» камера перелетает к сохранённой позиции во время фоновой
## загрузки мира и бесшовно спускается прямо в персонажа.

const WORLD_SCENE_PATH := "res://scenes/world/barnaul_world.tscn"
const MENU_MUSIC_PATH := "res://assets/audio/music/map_menu_music.ogg"
const SKY_WIND_PATH := "res://assets/audio/sfx/sky_wind_loop.ogg"
const DEFAULT_SPAWN_POS := BarnaulMapLayout.POIS["oleg_spawn"]

const SENS_MIN := 0.0010
const SENS_MAX := 0.0060

const COL_BG_BAR := Color(0.055, 0.06, 0.08, 0.82)
const COL_SCRIM_PANEL := Color(0.06, 0.065, 0.085, 0.72)
const COL_WHITE := Color(0.96, 0.97, 0.99, 1.0)
const COL_MUTED := Color(0.70, 0.74, 0.82, 0.92)
const COL_DARK := Color(0.07, 0.08, 0.11, 1.0)
const COL_ACCENT := Color(0.95, 0.34, 0.50, 1.0)
const COL_CARD := Color(0.08, 0.088, 0.115, 0.78)
const COL_BORDER := Color(1.0, 1.0, 1.0, 0.14)

const TOP_TABS: Array[Dictionary] = [
	{"id": "game", "label": "ИГРА"},
	{"id": "settings", "label": "НАСТРОЙКИ"},
	{"id": "controls", "label": "УПРАВЛЕНИЕ"},
]

const SETTINGS_SUBTABS: Array[Dictionary] = [
	{"id": "ui", "label": "ИНТЕРФЕЙС"},
	{"id": "camera", "label": "КАМЕРА"},
	{"id": "graphics", "label": "ГРАФИКА"},
	{"id": "audio", "label": "ЗВУК"},
]

const RETICLE_NAMES: Array[String] = ["Точка", "Крест", "Круг", "Нет"]

# Состояние меню
var _active_tab: String = "game"
var _settings_subtab: String = "ui"
var _hovered_game_key: String = ""
var _hovered_setting_key: String = ""
var _save_data: Dictionary = {}
var _has_save: bool = false

# 3D-парящая камера над Барнаулом
var _fly_vp: SubViewport = null
var _fly_world: Node3D = null
var _cam: Camera3D = null
var _hover_time: float = 0.0
var _mouse_parallax: Vector2 = Vector2.ZERO
var _entry_blend_active: bool = false
var _entry_blend_t: float = 0.0
var _entry_from_pos: Vector3 = Vector3.ZERO
var _entry_from_look: Vector3 = Vector3.ZERO

# Плавный GTA-перелёт и фоновая загрузка мира
var _launching: bool = false
var _launch_mode: String = ""
var _launch_cam_from_pos: Vector3 = Vector3.ZERO
var _launch_cam_from_look: Vector3 = Vector3.ZERO
var _launch_cam_to_pos: Vector3 = Vector3.ZERO
var _launch_cam_to_look: Vector3 = Vector3.ZERO
var _launch_target_pos: Vector3 = DEFAULT_SPAWN_POS
var _launch_fly_t: float = 0.0
var _launch_fly_dur: float = 1.65
var _launch_progress: float = 0.0
var _launch_load_requested: bool = false
var _launch_promote_fly_world: bool = false
var _launch_switched: bool = false

# Узлы UI
var _ui_root: Control = null
var _panel_scrim: ColorRect = null
var _left_scrim: TextureRect = null
var _top_weather_lbl: Label = null
var _top_save_lbl: Label = null
var _tab_buttons: Dictionary = {} # id -> Button
var _tab_views: Dictionary = {} # id -> Control

# Вкладка ИГРА
var _game_rows: Array[Dictionary] = []
var _game_info_title: Label = null
var _game_info_desc: Label = null
var _game_info_meta: Label = null

# Вкладка НАСТРОЙКИ
var _subtab_buttons: Dictionary = {} # id -> Button
var _settings_list: VBoxContainer = null
var _setting_rows: Array[Dictionary] = []
var _setting_preview_title: Label = null
var _setting_preview_desc: Label = null
var _reticle_preview: Control = null

# Индикатор загрузки
var _loading_overlay: Control = null
var _loading_spinner: Control = null
var _loading_title_lbl: Label = null
var _loading_sub_lbl: Label = null

# Аудио меню (расслабляющая музыка + мягкий ветер неба на MenuAudio)
var _music_player: AudioStreamPlayer = null
var _wind_player: AudioStreamPlayer = null
var _audio_tween: Tween = null


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	GameManager.ensure_audio_buses()
	GameManager.game_started = false
	GameManager.in_cutscene = false
	GameManager.ui_modal_open = false
	GameManager.set_map_menu_audio_isolation(false, 0.0)

	var mm_audio := get_node_or_null("/root/MusicManager")
	if mm_audio != null and mm_audio.has_method("stop_music"):
		mm_audio.call("stop_music")

	_save_data = GameManager.load_savegame_file()
	_has_save = not _save_data.is_empty()

	_build_ui()
	_setup_menu_audio()
	switch_tab("game", false)

	# Если вышли в меню из живой игры — начинаем с той же небесной точки и плавно проявляем UI!
	var mdata: Dictionary = GameManager.pending_menu_cam_data.duplicate(true)
	GameManager.pending_menu_cam_data.clear()
	if bool(mdata.get("active", false)) and DisplayServer.get_name() != "headless":
		_entry_blend_active = true
		_entry_blend_t = 0.0
		_entry_from_pos = mdata.get("cam_pos", Vector3(0.0, 165.0, 80.0))
		_entry_from_look = mdata.get("look_pos", Vector3.ZERO)
		if is_instance_valid(_cam):
			_cam.look_at_from_position(_entry_from_pos, _entry_from_look, Vector3.UP)
		if is_instance_valid(_ui_root):
			_ui_root.modulate.a = 0.0
			var tw := create_tween()
			tw.tween_property(_ui_root, "modulate:a", 1.0, 0.65).set_trans(Tween.TRANS_CUBIC)
		if is_instance_valid(_left_scrim):
			_left_scrim.modulate.a = 0.0
			var tw2 := create_tween()
			tw2.tween_property(_left_scrim, "modulate:a", 1.0, 0.70)


func _exit_tree() -> void:
	if _audio_tween != null and _audio_tween.is_valid():
		_audio_tween.kill()
	if is_instance_valid(_music_player):
		_music_player.stop()
	if is_instance_valid(_wind_player):
		_wind_player.stop()
	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null:
		RenderingServer.global_shader_parameter_set("weather_wetness", float(wm.get("current_wetness")))
		RenderingServer.global_shader_parameter_set("weather_rain", float(wm.get("current_rain")))


func _unhandled_input(event: InputEvent) -> void:
	if _launching:
		return
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return

	if ke.keycode == KEY_Q:
		_cycle_top_tab(-1)
		get_viewport().set_input_as_handled()
	elif ke.keycode == KEY_E:
		_cycle_top_tab(1)
		get_viewport().set_input_as_handled()
	elif ke.keycode == KEY_ESCAPE:
		if _active_tab != "game":
			switch_tab("game", true)
			get_viewport().set_input_as_handled()
	elif _active_tab == "game" and (ke.keycode == KEY_UP or ke.keycode == KEY_DOWN):
		_step_game_row_selection(-1 if ke.keycode == KEY_UP else 1)
		get_viewport().set_input_as_handled()
	elif _active_tab == "game" and (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER):
		_activate_selected_game_row()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_hover_time += delta

	# 1. Плавный параллакс от мыши
	var vp_size := get_viewport_rect().size
	var target_px := Vector2.ZERO
	if vp_size.x > 1.0 and vp_size.y > 1.0 and not _launching:
		var mp := get_viewport().get_mouse_position()
		target_px = Vector2(
			clampf((mp.x / vp_size.x) * 2.0 - 1.0, -1.0, 1.0),
			clampf((mp.y / vp_size.y) * 2.0 - 1.0, -1.0, 1.0)
		)
	_mouse_parallax = _mouse_parallax.lerp(target_px, minf(1.0, delta * 2.2))

	# 2. Режим перелёта к сохранённой позиции + фоновая загрузка мира
	if _launching:
		_process_launch_transition(delta)
		return

	# 3. Спокойное парение камеры высоко над Барнаулом (без склеек и затемнений!)
	if is_instance_valid(_cam):
		var pose := _compute_hover_pose(_hover_time)
		var pos: Vector3 = pose["pos"]
		var look: Vector3 = pose["look"]
		if _entry_blend_active:
			_entry_blend_t += delta / 2.6
			if _entry_blend_t >= 1.0:
				_entry_blend_active = false
			else:
				var e := _entry_blend_t * _entry_blend_t * (3.0 - 2.0 * _entry_blend_t)
				pos = _entry_from_pos.lerp(pos, e)
				look = _entry_from_look.lerp(look, e)
		var side := (look - pos).cross(Vector3.UP)
		side.y = 0.0
		side = side.normalized() if side.length_squared() > 0.001 else Vector3.RIGHT
		pos += side * (_mouse_parallax.x * 6.5) + Vector3(0.0, -_mouse_parallax.y * 3.0, 0.0)
		_cam.look_at_from_position(pos, look, Vector3.UP)


func _compute_hover_pose(t: float) -> Dictionary:
	# Медленная плавная траектория парения высоко над центром, рекой и проспектами Барнаула 3.0
	var a := t * 0.028
	var ok: Vector3 = BarnaulMapLayout.POIS["oktyabrya"]
	var cam_x := ok.x + 120.0 + sin(a) * 320.0 + cos(a * 0.55) * 90.0
	var cam_z := ok.z + 240.0 + cos(a * 0.85) * 340.0
	var cam_y := 215.0 + sin(a * 1.4) * 22.0
	var look_x := ok.x + 140.0 + sin(a + 0.55) * 180.0
	var look_z := ok.z + 200.0 + cos((a + 0.55) * 0.85) * 210.0
	return {
		"pos": Vector3(cam_x, cam_y, cam_z),
		"look": Vector3(look_x, 10.0, look_z),
	}


# ==============================================================================
# ПОСТРОЕНИЕ ИНТЕРФЕЙСА (МИНИМАЛИСТИЧНЫЙ GTA 6 СТИЛЬ 1-В-1 С [M])
# ==============================================================================
func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiGlass.get_shared_theme()

	# 1. Живой 3D Барнаул на фоне (парящая камера)
	var vpc := SubViewportContainer.new()
	vpc.name = "CityHoverViewportContainer"
	vpc.set_anchors_preset(Control.PRESET_FULL_RECT)
	vpc.stretch = true
	add_child(vpc)

	_fly_vp = SubViewport.new()
	_fly_vp.name = "CityHoverViewport"
	_fly_vp.size = Vector2i(1280, 720)
	_fly_vp.own_world_3d = true
	_fly_vp.msaa_3d = Viewport.MSAA_DISABLED
	_fly_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vpc.add_child(_fly_vp)

	_setup_city_hover_world(_fly_vp)

	# 2. Лёгкий левый градиент для читаемости текста на вкладке ИГРА (не закрывает парящий город!)
	_left_scrim = TextureRect.new()
	_left_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_left_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.05, 0.055, 0.075, 0.78),
		Color(0.05, 0.055, 0.075, 0.44),
		Color(0.05, 0.055, 0.075, 0.08),
		Color(0.05, 0.055, 0.075, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.24, 0.48, 0.72])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 512
	gtex.height = 16
	gtex.fill_from = Vector2(0.0, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	_left_scrim.texture = gtex
	_left_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(_left_scrim)

	# 3. Матовое затемнение фона для вкладок НАСТРОЙКИ и УПРАВЛЕНИЕ (как в [M])
	_panel_scrim = ColorRect.new()
	_panel_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_scrim.color = COL_SCRIM_PANEL
	_panel_scrim.visible = false
	add_child(_panel_scrim)

	# 4. Контейнер основного UI (плавно исчезает при старте загрузки)
	_ui_root = Control.new()
	_ui_root.name = "MenuUIRoot"
	_ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_ui_root)

	_build_top_bar(_ui_root)
	_build_game_tab(_ui_root)
	_build_settings_tab(_ui_root)
	_build_controls_tab(_ui_root)
	_build_bottom_hints(_ui_root)
	_build_loading_overlay()


func _setup_city_hover_world(vp: SubViewport) -> void:
	_cam = Camera3D.new()
	_cam.name = "MenuHoverCamera"
	_cam.fov = 52.0
	_cam.near = 0.5
	_cam.far = 1400.0
	_cam.current = true
	vp.add_child(_cam)
	var pose := _compute_hover_pose(0.0)
	_cam.look_at_from_position(pose["pos"], pose["look"], Vector3.UP)
	if DisplayServer.get_name() == "headless":
		# В headless-режиме (автотесты) создаём лёгкую пустую камеру без тяжёлой 3D-генерации
		return
	call_deferred("_deferred_spawn_hover_world", vp)


func _deferred_spawn_hover_world(vp: SubViewport) -> void:
	if not is_instance_valid(vp) or _launching or _fly_world != null:
		return
	if ResourceLoader.exists(WORLD_SCENE_PATH):
		var packed := load(WORLD_SCENE_PATH) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				inst.set("menu_flyover_mode", true)
				vp.add_child(inst)
				_fly_world = inst
				if is_instance_valid(_cam):
					var pose := _compute_hover_pose(_hover_time)
					_cam.look_at_from_position(pose["pos"], pose["look"], Vector3.UP)


func _build_top_bar(parent: Control) -> void:
	var bar := PanelContainer.new()
	bar.name = "TopNavBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 66.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_BG_BAR
	sb.border_width_bottom = 1
	sb.border_color = COL_BORDER
	sb.content_margin_left = 28.0
	sb.content_margin_right = 28.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	bar.add_theme_stylebox_override("panel", sb)
	parent.add_child(bar)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 14)
	bar.add_child(hbox)

	# Слева — город и погода
	var left_box := HBoxContainer.new()
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(left_box)

	_top_weather_lbl = Label.new()
	_top_weather_lbl.add_theme_font_size_override("font_size", 13)
	_top_weather_lbl.add_theme_color_override("font_color", COL_MUTED)
	left_box.add_child(_top_weather_lbl)
	_refresh_top_status()

	# Центр — [Q] ИГРА | НАСТРОЙКИ | УПРАВЛЕНИЕ [E]
	var nav_center := HBoxContainer.new()
	nav_center.alignment = BoxContainer.ALIGNMENT_CENTER
	nav_center.add_theme_constant_override("separation", 8)
	hbox.add_child(nav_center)

	nav_center.add_child(_make_key_chip("Q"))
	for tab in TOP_TABS:
		var tid: String = str(tab["id"])
		var btn := Button.new()
		btn.name = "TabBtn_%s" % tid
		btn.text = str(tab["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(126.0, 34.0)
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(func() -> void:
			switch_tab(tid, true)
		)
		btn.mouse_entered.connect(func() -> void:
			_play_ui_sfx("ui_hover", -8.0)
		)
		nav_center.add_child(btn)
		_tab_buttons[tid] = btn
	nav_center.add_child(_make_key_chip("E"))

	# Справа — статус сохранения
	var right_box := HBoxContainer.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_box.alignment = BoxContainer.ALIGNMENT_END
	hbox.add_child(right_box)

	_top_save_lbl = Label.new()
	_top_save_lbl.add_theme_font_size_override("font_size", 13)
	_top_save_lbl.add_theme_color_override("font_color", COL_MUTED)
	if _has_save:
		var ch := int(_save_data.get("chapter", 1))
		var cash := int(_save_data.get("money", 500))
		_top_save_lbl.text = "СОХРАНЕНИЕ: ГЛАВА %d  •  %d ₽" % [ch, cash]
	else:
		_top_save_lbl.text = "НОВАЯ КАМПАНИЯ"
	right_box.add_child(_top_save_lbl)


func _refresh_top_status() -> void:
	if not is_instance_valid(_top_weather_lbl):
		return
	var wm := get_node_or_null("/root/WeatherManager")
	var w_name := str(wm.call("get_weather_name")) if (wm != null and wm.has_method("get_weather_name")) else "Алтайский закат"
	var t_str := str(wm.call("get_formatted_time")) if (wm != null and wm.has_method("get_formatted_time")) else "18:30"
	var q_name := str(wm.call("get_quality_name")) if (wm != null and wm.has_method("get_quality_name")) else "Высокое"
	_top_weather_lbl.text = "БАРНАУЛ  •  %s  •  %s  •  Графика: %s" % [t_str, w_name, q_name]


func _make_key_chip(key_txt: String) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 1.0, 1.0, 0.12)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(1.0, 1.0, 1.0, 0.32)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	pc.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = key_txt
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", COL_WHITE)
	pc.add_child(lbl)
	return pc


func _build_game_tab(parent: Control) -> void:
	var view := Control.new()
	view.name = "TabView_game"
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.offset_top = 66.0
	view.offset_bottom = -46.0
	parent.add_child(view)
	_tab_views["game"] = view

	# Левая минималистичная колонка
	var left_col := VBoxContainer.new()
	left_col.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left_col.offset_left = 56.0
	left_col.offset_right = 470.0
	left_col.offset_top = 56.0
	left_col.offset_bottom = -42.0
	left_col.add_theme_constant_override("separation", 6)
	view.add_child(left_col)

	var title := Label.new()
	title.text = "БАРНАУЛ"
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", COL_WHITE)
	left_col.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "С М Е Н А   О К О Н Ч Е Н А"
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", COL_ACCENT)
	left_col.add_child(subtitle)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0.0, 34.0)
	left_col.add_child(sp)

	var items: Array[Dictionary] = []
	if _has_save:
		var ch := int(_save_data.get("chapter", 1))
		var cash := int(_save_data.get("money", 500))
		var is_fr := bool(_save_data.get("free_roam_mode", false))
		var mode_str := "Свободный город" if is_fr else ("Сюжет — Глава %d" % ch)
		items.append({
			"key": "continue",
			"title": "ПРОДОЛЖИТЬ",
			"tag": "ГЛ. %d" % ch if not is_fr else "СВОБОД.",
			"desc": "Камера плавно перелетит к вашей последней точке сохранения и спустится прямо в персонажа.",
			"meta": "%s  •  Баланс: %d ₽" % [mode_str, cash],
			"action": func() -> void: _start_world_transition("continue"),
		})
	items.append({
		"key": "new_game",
		"title": "НОВАЯ ИГРА",
		"tag": "СЮЖЕТ",
		"desc": "Начать историю Олега с первой главы: увольнение с завода «Барнаулмаш», разборки в городе и погони по проспектам.",
		"meta": "Старт: Двор на Потоке  •  Глава 1",
		"action": func() -> void: _start_world_transition("new_game"),
	})
	items.append({
		"key": "free_roam",
		"title": "СВОБОДНЫЙ ГОРОД",
		"tag": "ПЕСОЧНИЦА",
		"desc": "Открытый Барнаул без сюжетных ограничений: СТО и тюнинг, гонки, трафик, полиция с кордонами и все районы города.",
		"meta": "Свободный режим  •  Все районы открыты",
		"action": func() -> void: _start_world_transition("free_roam"),
	})
	items.append({
		"key": "test_mode",
		"title": "ТЕСТ-РЕЖИМ (F9)",
		"tag": "DEV MENU",
		"desc": "Мгновенный запуск с меню разработчика [F9]: любые из 40 миссий, неоновые титры глав, свич Олег ↔ Аля, Drive-By, 158 анимаций и 51 трек GTA 6.",
		"meta": "Полный арсенал + 50 000 ₽  •  F9 открывает меню в игре",
		"action": func() -> void: _start_world_transition("test_mode"),
	})
	items.append({
		"key": "settings_shortcut",
		"title": "НАСТРОЙКИ",
		"tag": "Q / E",
		"desc": "Настройка графики (Низкое — Ультра), прицела, динамической камеры бега, погоды и громкости каналов.",
		"meta": "4 пресета оптимизации  •  Мгновенное применение",
		"action": func() -> void: switch_tab("settings", true),
	})
	items.append({
		"key": "quit",
		"title": "ВЫХОД",
		"tag": "",
		"desc": "Завершить игру и вернуться на рабочий стол.",
		"meta": "Все настройки сохраняются автоматически",
		"action": func() -> void:
			_play_ui_sfx("ui_click", -4.0)
			get_tree().quit(),
	})

	_game_rows.clear()
	for it in items:
		_add_game_row(left_col, it)

	# Правая минималистичная карточка контекста (внизу справа, не мешает виду на город)
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	card.offset_left = -430.0
	card.offset_right = -48.0
	card.offset_top = -175.0
	card.offset_bottom = -32.0
	var csb := StyleBoxFlat.new()
	csb.bg_color = COL_CARD
	csb.border_width_left = 2
	csb.border_color = COL_WHITE
	csb.content_margin_left = 18.0
	csb.content_margin_right = 18.0
	csb.content_margin_top = 14.0
	csb.content_margin_bottom = 14.0
	card.add_theme_stylebox_override("panel", csb)
	view.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	card.add_child(cv)

	_game_info_title = Label.new()
	_game_info_title.add_theme_font_size_override("font_size", 16)
	_game_info_title.add_theme_color_override("font_color", COL_WHITE)
	cv.add_child(_game_info_title)

	_game_info_desc = Label.new()
	_game_info_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_game_info_desc.add_theme_font_size_override("font_size", 13)
	_game_info_desc.add_theme_color_override("font_color", COL_MUTED)
	cv.add_child(_game_info_desc)

	_game_info_meta = Label.new()
	_game_info_meta.add_theme_font_size_override("font_size", 12)
	_game_info_meta.add_theme_color_override("font_color", COL_ACCENT)
	cv.add_child(_game_info_meta)

	if not _game_rows.is_empty():
		_hovered_game_key = str(_game_rows[0]["key"])
		_sync_game_rows_visual()


func _add_game_row(parent: VBoxContainer, item: Dictionary) -> void:
	var key: String = str(item["key"])
	var row := Button.new()
	row.name = "GameRow_%s" % key
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(360.0, 46.0)
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 16.0
	hb.offset_right = -16.0
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hb)

	var lbl := Label.new()
	lbl.text = str(item["title"])
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 17)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lbl)

	var tag_lbl := Label.new()
	tag_lbl.text = str(item.get("tag", ""))
	tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag_lbl.add_theme_font_size_override("font_size", 12)
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tag_lbl)

	row.mouse_entered.connect(func() -> void:
		if _hovered_game_key != key:
			_hovered_game_key = key
			_play_ui_sfx("ui_hover", -8.0)
			_sync_game_rows_visual()
	)
	row.pressed.connect(func() -> void:
		_hovered_game_key = key
		_sync_game_rows_visual()
		var cb: Callable = item["action"]
		if cb.is_valid():
			cb.call()
	)

	parent.add_child(row)
	_game_rows.append({
		"key": key,
		"btn": row,
		"lbl": lbl,
		"tag": tag_lbl,
		"item": item,
	})


func _sync_game_rows_visual() -> void:
	for r in _game_rows:
		var is_sel := (str(r["key"]) == _hovered_game_key)
		var btn: Button = r["btn"]
		var lbl: Label = r["lbl"]
		var tag_lbl: Label = r["tag"]
		var sb := StyleBoxFlat.new()
		sb.bg_color = COL_WHITE if is_sel else Color(0.08, 0.09, 0.12, 0.42)
		sb.border_width_bottom = 1
		sb.border_color = COL_WHITE if is_sel else Color(1.0, 1.0, 1.0, 0.10)
		sb.corner_radius_top_left = 2
		sb.corner_radius_top_right = 2
		sb.corner_radius_bottom_left = 2
		sb.corner_radius_bottom_right = 2
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		lbl.add_theme_color_override("font_color", COL_DARK if is_sel else COL_WHITE)
		tag_lbl.add_theme_color_override("font_color", Color(0.18, 0.20, 0.26, 0.85) if is_sel else COL_MUTED)
		if is_sel:
			var it: Dictionary = r["item"]
			if is_instance_valid(_game_info_title):
				_game_info_title.text = str(it["title"])
			if is_instance_valid(_game_info_desc):
				_game_info_desc.text = str(it["desc"])
			if is_instance_valid(_game_info_meta):
				_game_info_meta.text = str(it["meta"])


func _step_game_row_selection(dir: int) -> void:
	if _game_rows.is_empty():
		return
	var cur_idx := 0
	for i in range(_game_rows.size()):
		if str(_game_rows[i]["key"]) == _hovered_game_key:
			cur_idx = i
			break
	var next_idx := posmod(cur_idx + dir, _game_rows.size())
	_hovered_game_key = str(_game_rows[next_idx]["key"])
	_play_ui_sfx("ui_hover", -8.0)
	_sync_game_rows_visual()


func _activate_selected_game_row() -> void:
	for r in _game_rows:
		if str(r["key"]) == _hovered_game_key:
			var cb: Callable = r["item"]["action"]
			if cb.is_valid():
				cb.call()
			return


# ==============================================================================
# ВКЛАДКА «НАСТРОЙКИ» (ПОЛНЫЙ ПАРИТЕТ С МЕНЮ [M])
# ==============================================================================
func _build_settings_tab(parent: Control) -> void:
	var view := Control.new()
	view.name = "TabView_settings"
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.offset_top = 66.0
	view.offset_bottom = -46.0
	view.visible = false
	parent.add_child(view)
	_tab_views["settings"] = view

	var outer := VBoxContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.offset_left = 56.0
	outer.offset_right = -56.0
	outer.offset_top = 24.0
	outer.offset_bottom = -20.0
	outer.add_theme_constant_override("separation", 18)
	view.add_child(outer)

	# Заголовок + подвкладки (ИНТЕРФЕЙС | КАМЕРА | ГРАФИКА | ЗВУК)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	outer.add_child(header)

	var h_lbl := Label.new()
	h_lbl.text = "НАСТРОЙКИ"
	h_lbl.add_theme_font_size_override("font_size", 24)
	h_lbl.add_theme_color_override("font_color", COL_WHITE)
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
			switch_settings_subtab(sid, true)
		)
		header.add_child(btn)
		_subtab_buttons[sid] = btn

	# Основная 2-колоночная область (слева список параметров, справа карточка превью)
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

	# Правая панель превью и описания (как в GTA 6!)
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 0.85
	right_col.add_theme_constant_override("separation", 14)
	cols.add_child(right_col)

	_setting_preview_title = Label.new()
	_setting_preview_title.add_theme_font_size_override("font_size", 18)
	_setting_preview_title.add_theme_color_override("font_color", COL_WHITE)
	right_col.add_child(_setting_preview_title)

	_reticle_preview = _ReticlePreviewCanvas.new()
	_reticle_preview.custom_minimum_size = Vector2(0.0, 195.0)
	right_col.add_child(_reticle_preview)

	_setting_preview_desc = Label.new()
	_setting_preview_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_setting_preview_desc.add_theme_font_size_override("font_size", 14)
	_setting_preview_desc.add_theme_color_override("font_color", COL_MUTED)
	right_col.add_child(_setting_preview_desc)

	switch_settings_subtab("ui", false)


func switch_settings_subtab(sub_id: String, play_sfx: bool = true) -> void:
	_settings_subtab = sub_id
	if play_sfx:
		_play_ui_sfx("ui_tab", -5.0)
	for sid_v in _subtab_buttons.keys():
		var sid := str(sid_v)
		var btn: Button = _subtab_buttons[sid]
		var active := (sid == _settings_subtab)
		var sb := StyleBoxFlat.new()
		sb.bg_color = COL_WHITE if active else Color(1.0, 1.0, 1.0, 0.08)
		sb.corner_radius_top_left = 3
		sb.corner_radius_top_right = 3
		sb.corner_radius_bottom_left = 3
		sb.corner_radius_bottom_right = 3
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_color_override("font_color", COL_DARK if active else COL_WHITE)
		btn.add_theme_color_override("font_hover_color", COL_DARK if active else COL_WHITE)
	_rebuild_settings_view()


func _rebuild_settings_view() -> void:
	if not is_instance_valid(_settings_list):
		return
	for ch in _settings_list.get_children():
		ch.queue_free()
	_setting_rows.clear()
	_hovered_setting_key = ""

	if is_instance_valid(_reticle_preview):
		_reticle_preview.visible = (_settings_subtab == "ui")
		_reticle_preview.queue_redraw()

	var wm := get_node_or_null("/root/WeatherManager")

	match _settings_subtab:
		"ui":
			var r_idx := clampi(GameManager.reticle_style, 0, RETICLE_NAMES.size() - 1)
			_add_setting_row("reticle", "Форма прицела", "< %s >" % RETICLE_NAMES[r_idx],
				"Переключает стиль прицела: Точка (минималистичный GTA 6), Крест, Круг или скрытый.",
				false, false, func() -> void:
					GameManager.reticle_style = (GameManager.reticle_style + 1) % RETICLE_NAMES.size()
					GameManager.save_settings()
					_rebuild_settings_view()
			)
			_add_setting_row("show_fps", "Счётчик FPS", "",
				"Показывает текущий счётчик кадров в секунду в углу экрана во время игры.",
				true, GameManager.show_fps, func() -> void:
					GameManager.set_show_fps(not GameManager.show_fps)
					GameManager.save_settings()
					_rebuild_settings_view()
			)
			_add_setting_row("ui_blur", "Матовое стекло UI", "",
				"Мягкое размытие фона за панелями интерфейса и магазинами. Отключите на слабых ПК для прироста FPS.",
				true, GameManager.ui_blur_enabled, func() -> void:
					GameManager.ui_blur_enabled = not GameManager.ui_blur_enabled
					GameManager.save_settings()
					_rebuild_settings_view()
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
					_rebuild_settings_view()
			)
			_add_setting_row("sprint_cam", "Динамическая камера бега (GTA 6)", "",
				"Кинематографичный зум, лёгкая инерция плеча и дыхание камеры во время быстрого спринта.",
				true, GameManager.sprint_camera_fx, func() -> void:
					GameManager.sprint_camera_fx = not GameManager.sprint_camera_fx
					GameManager.save_settings()
					_rebuild_settings_view()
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
					if is_instance_valid(_fly_world) and _fly_world.has_method("apply_graphics_quality_tier"):
						_fly_world.call("apply_graphics_quality_tier", GameManager.graphics_quality)
					GameManager.save_settings()
					_refresh_top_status()
					_rebuild_settings_view()
			)
			var w_name := str(wm.call("get_weather_name")) if (wm != null and wm.has_method("get_weather_name")) else "Алтайский закат"
			_add_setting_row("weather", "Погода Барнаула", "< %s >" % w_name,
				"Выбор стартовой погоды: Алтайский закат, Солнечный день, Пасмурно, Дождь, Гроза, Сибирский туман или Ночь.",
				false, false, func() -> void:
					if wm != null and wm.has_method("next_weather"):
						wm.call("next_weather")
						GameManager.default_weather = str(wm.get("current_weather_id"))
					GameManager.save_settings()
					_refresh_top_status()
					_rebuild_settings_view()
			)
			_add_setting_row("vsync", "Вертикальная синхронизация (VSync)", "",
				"Убирает разрывы кадра, синхронизируя частоту с монитором. Выключите для минимальной задержки.",
				true, GameManager.vsync_enabled, func() -> void:
					GameManager.vsync_enabled = not GameManager.vsync_enabled
					if DisplayServer.get_name() != "headless":
						DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if GameManager.vsync_enabled else DisplayServer.VSYNC_DISABLED)
					GameManager.save_settings()
					_rebuild_settings_view()
			)
			_add_setting_row("fullscreen", "Полноэкранный режим", "",
				"Переключает окно игры между полноэкранным и оконным режимом.",
				true, GameManager.fullscreen_enabled, func() -> void:
					GameManager.fullscreen_enabled = not GameManager.fullscreen_enabled
					if DisplayServer.get_name() != "headless":
						DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if GameManager.fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED)
					GameManager.save_settings()
					_rebuild_settings_view()
			)
		"audio":
			_add_setting_row("vol_master", "Общая громкость", "< %d%% >" % int(roundf(GameManager.vol_master * 100.0)),
				"Общий уровень звука всей игры.", false, false, func() -> void:
					GameManager.vol_master = _cycle_volume(GameManager.vol_master)
					GameManager.save_settings()
					_rebuild_settings_view()
			)
			_add_setting_row("vol_sfx", "Громкость эффектов (SFX)", "< %d%% >" % int(roundf(GameManager.vol_sfx * 100.0)),
				"Звуки двигателей, выстрелов, полиции, сирен и города.", false, false, func() -> void:
					GameManager.vol_sfx = _cycle_volume(GameManager.vol_sfx)
					GameManager.save_settings()
					_rebuild_settings_view()
			)
			_add_setting_row("vol_radio", "Музыка и радио в машине", "< %d%% >" % int(roundf(GameManager.vol_radio * 100.0)),
				"Громкость радиостанций в транспорте и фоновой музыки.", false, false, func() -> void:
					GameManager.vol_radio = _cycle_volume(GameManager.vol_radio)
					GameManager.save_settings()
					_rebuild_settings_view()
			)
			_add_setting_row("vol_voice", "Громкость озвучки", "< %d%% >" % int(roundf(GameManager.vol_voice * 100.0)),
				"Громкость диалогов персонажей и полицейских реплик.", false, false, func() -> void:
					GameManager.vol_voice = _cycle_volume(GameManager.vol_voice)
					GameManager.save_settings()
					_rebuild_settings_view()
			)

	if not _setting_rows.is_empty():
		_hovered_setting_key = str(_setting_rows[0]["key"])
		_sync_setting_rows_visual()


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
			_play_ui_sfx("ui_hover", -9.0)
			_sync_setting_rows_visual()
	)
	row.pressed.connect(func() -> void:
		_hovered_setting_key = key
		_play_ui_sfx("ui_click", -5.0)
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


func _sync_setting_rows_visual() -> void:
	for r in _setting_rows:
		var is_sel := (str(r["key"]) == _hovered_setting_key)
		var btn: Button = r["btn"]
		var t_lbl: Label = r["t_lbl"]
		var v_lbl: Label = r["v_lbl"]
		var sb := StyleBoxFlat.new()
		sb.bg_color = COL_WHITE if is_sel else Color(1.0, 1.0, 1.0, 0.04)
		sb.border_width_bottom = 1
		sb.border_color = COL_WHITE if is_sel else Color(1.0, 1.0, 1.0, 0.09)
		sb.corner_radius_top_left = 2
		sb.corner_radius_top_right = 2
		sb.corner_radius_bottom_left = 2
		sb.corner_radius_bottom_right = 2
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		t_lbl.add_theme_color_override("font_color", COL_DARK if is_sel else COL_WHITE)
		v_lbl.add_theme_color_override("font_color", COL_DARK if is_sel else COL_MUTED)
		if is_sel:
			if is_instance_valid(_setting_preview_title):
				_setting_preview_title.text = str(r["title"]).to_upper()
			if is_instance_valid(_setting_preview_desc):
				_setting_preview_desc.text = str(r["desc"])


# ==============================================================================
# ВКЛАДКА «УПРАВЛЕНИЕ»
# ==============================================================================
func _build_controls_tab(parent: Control) -> void:
	var view := Control.new()
	view.name = "TabView_controls"
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.offset_top = 66.0
	view.offset_bottom = -46.0
	view.visible = false
	parent.add_child(view)
	_tab_views["controls"] = view

	var outer := VBoxContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.offset_left = 56.0
	outer.offset_right = -56.0
	outer.offset_top = 24.0
	outer.offset_bottom = -20.0
	outer.add_theme_constant_override("separation", 18)
	view.add_child(outer)

	var h_lbl := Label.new()
	h_lbl.text = "УПРАВЛЕНИЕ"
	h_lbl.add_theme_font_size_override("font_size", 24)
	h_lbl.add_theme_color_override("font_color", COL_WHITE)
	outer.add_child(h_lbl)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 42)
	outer.add_child(cols)

	_build_control_column(cols, "ПЕШКОМ И БОЙ", [
		["W A S D", "Движение"],
		["Shift", "Быстрый бег (спринт-камера GTA 6)"],
		["Alt", "Спокойная ходьба"],
		["Пробел", "Прыжок"],
		["C", "Присесть / Укрытие"],
		["ЛКМ / ПКМ", "Стрельба / Прицеливание"],
		["R", "Перезарядка"],
		["1 — 4", "Смена оружия"],
		["E", "Взаимодействие / Сесть в авто"],
	])

	_build_control_column(cols, "ТРАНСПОРТ И КАРТА", [
		["W / S", "Газ / Тормоз и задний ход"],
		["A / D", "Рулевое управление"],
		["Пробел", "Ручной тормоз / Дрифт"],
		["V", "Дистанция камеры"],
		["N", "Переключить радиостанцию"],
		["H / G", "Сигнал / Сирена ДПС"],
		["M", "3D-карта города, GPS и меню"],
		["F6 / F7", "Быстрая смена погоды / графики"],
	])


func _build_control_column(parent: HBoxContainer, heading: String, rows: Array) -> void:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	parent.add_child(col)

	var hdr := Label.new()
	hdr.text = heading
	hdr.add_theme_font_size_override("font_size", 13)
	hdr.add_theme_color_override("font_color", COL_ACCENT)
	col.add_child(hdr)

	for pair in rows:
		var hb := HBoxContainer.new()
		hb.custom_minimum_size = Vector2(0.0, 34.0)
		col.add_child(hb)

		var chip := _make_key_chip(str(pair[0]))
		chip.custom_minimum_size = Vector2(106.0, 28.0)
		hb.add_child(chip)

		var sp := Control.new()
		sp.custom_minimum_size = Vector2(14.0, 0.0)
		hb.add_child(sp)

		var desc := Label.new()
		desc.text = str(pair[1])
		desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		desc.add_theme_font_size_override("font_size", 14)
		desc.add_theme_color_override("font_color", COL_WHITE)
		hb.add_child(desc)


func _build_bottom_hints(parent: Control) -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -42.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_BG_BAR
	sb.border_width_top = 1
	sb.border_color = COL_BORDER
	sb.content_margin_left = 28.0
	sb.content_margin_right = 28.0
	bar.add_theme_stylebox_override("panel", sb)
	parent.add_child(bar)

	var lbl := Label.new()
	lbl.text = "Q / E  Вкладки     •     ↑ / ↓  Выбор     •     ЛКМ / Enter  Подтвердить     •     Esc  Назад"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", COL_MUTED)
	bar.add_child(lbl)


func _build_loading_overlay() -> void:
	_loading_overlay = Control.new()
	_loading_overlay.name = "LoadingOverlay"
	_loading_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading_overlay.visible = false
	_loading_overlay.modulate.a = 0.0
	add_child(_loading_overlay)

	var box := PanelContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	box.offset_left = -360.0
	box.offset_right = -40.0
	box.offset_top = -104.0
	box.offset_bottom = -34.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.06, 0.08, 0.84)
	sb.border_width_left = 2
	sb.border_color = COL_WHITE
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	box.add_theme_stylebox_override("panel", sb)
	_loading_overlay.add_child(box)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	box.add_child(hb)

	_loading_spinner = _LoadingRingSpinner.new()
	_loading_spinner.custom_minimum_size = Vector2(34.0, 34.0)
	_loading_spinner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(_loading_spinner)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(vb)

	_loading_title_lbl = Label.new()
	_loading_title_lbl.text = "ЗАГРУЗКА..."
	_loading_title_lbl.add_theme_font_size_override("font_size", 15)
	_loading_title_lbl.add_theme_color_override("font_color", COL_WHITE)
	vb.add_child(_loading_title_lbl)

	_loading_sub_lbl = Label.new()
	_loading_sub_lbl.text = "Переход к точке сохранения"
	_loading_sub_lbl.add_theme_font_size_override("font_size", 12)
	_loading_sub_lbl.add_theme_color_override("font_color", COL_MUTED)
	vb.add_child(_loading_sub_lbl)


# ==============================================================================
# ПЕРЕКЛЮЧЕНИЕ ВКЛАДОК
# ==============================================================================
func switch_tab(tab_id: String, play_sfx: bool = true) -> void:
	_active_tab = tab_id
	if play_sfx:
		_play_ui_sfx("ui_tab", -5.0)

	for tid_v in _tab_views.keys():
		var tid := str(tid_v)
		var v: Control = _tab_views[tid]
		v.visible = (tid == _active_tab)

	for tid_v in _tab_buttons.keys():
		var tid := str(tid_v)
		var btn: Button = _tab_buttons[tid]
		var active := (tid == _active_tab)
		var sb := StyleBoxFlat.new()
		sb.bg_color = COL_WHITE if active else Color(0.0, 0.0, 0.0, 0.0)
		sb.corner_radius_top_left = 3
		sb.corner_radius_top_right = 3
		sb.corner_radius_bottom_left = 3
		sb.corner_radius_bottom_right = 3
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_color_override("font_color", COL_DARK if active else COL_MUTED)
		btn.add_theme_color_override("font_hover_color", COL_DARK if active else COL_WHITE)

	if is_instance_valid(_panel_scrim):
		_panel_scrim.visible = (_active_tab != "game")
	if is_instance_valid(_left_scrim):
		_left_scrim.visible = (_active_tab == "game")
	if _active_tab == "settings":
		_rebuild_settings_view()


func _cycle_top_tab(step: int) -> void:
	var idx := 0
	for i in range(TOP_TABS.size()):
		if str(TOP_TABS[i]["id"]) == _active_tab:
			idx = i
			break
	var next_idx := posmod(idx + step, TOP_TABS.size())
	switch_tab(str(TOP_TABS[next_idx]["id"]), true)


# ==============================================================================
# GTA V / GTA 6 ЗАПУСК: ПЕРЕЛЁТ КАМЕРЫ К ПОЗИЦИИ СОХРАНЕНИЯ + ЗАГРУЗКА + СПУСК
# ==============================================================================
func _start_world_transition(mode: String) -> void:
	if _launching:
		return
	_launching = true
	_launch_mode = mode
	_play_ui_sfx("ui_click", -3.0)

	# 1. Подготавливаем состояние GameManager и определяем целевую точку на карте
	_launch_target_pos = DEFAULT_SPAWN_POS
	if mode == "continue" and _has_save:
		GameManager.prepare_continue_game()
		var p_arr: Variant = _save_data.get("player_pos", [])
		if p_arr is Array and (p_arr as Array).size() == 3:
			_launch_target_pos = Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		if is_instance_valid(_loading_sub_lbl):
			_loading_sub_lbl.text = "Перелёт к точке сохранения..."
	elif mode == "free_roam":
		GameManager.reset_new_game(true)
		if is_instance_valid(_loading_sub_lbl):
			_loading_sub_lbl.text = "Загрузка свободного Барнаула..."
	elif mode == "test_mode":
		GameManager.reset_new_game(true)
		var ddm := get_node_or_null("/root/DevDebugMenu")
		if ddm != null:
			ddm.set("open_on_world_start", true)
		if is_instance_valid(_loading_sub_lbl):
			_loading_sub_lbl.text = "Загрузка тест-режима (DevDebugMenu F9)..."
	else:
		GameManager.reset_new_game(false)
		if is_instance_valid(_loading_sub_lbl):
			_loading_sub_lbl.text = "Загрузка кампании (Глава 1)..."

	# В headless-режиме переходим сразу без визуального перелёта
	if DisplayServer.get_name() == "headless":
		GameManager.pending_entry_cam_data.clear()
		get_tree().change_scene_to_file(WORLD_SCENE_PATH)
		return

	# 2. Фиксируем текущее положение парящей камеры и точку зависания прямо над персонажем
	var cur_pose := _compute_hover_pose(_hover_time)
	_launch_cam_from_pos = _cam.global_position if is_instance_valid(_cam) else (cur_pose["pos"] as Vector3)
	_launch_cam_from_look = cur_pose["look"] as Vector3
	_launch_cam_to_pos = _launch_target_pos + Vector3(0.0, 145.0, 62.0)
	_launch_cam_to_look = _launch_target_pos + Vector3(0.0, 1.4, 0.0)
	_launch_fly_t = 0.0
	_launch_promote_fly_world = is_instance_valid(_fly_world) and is_instance_valid(_fly_vp)
	_launch_fly_dur = 1.05 if _launch_promote_fly_world else 1.65
	_launch_progress = 1.0 if _launch_promote_fly_world else 0.0
	_launch_switched = false

	# 3. Плавно убираем UI меню, показываем индикатор ЗАГРУЗКА и мягко гасим музыку меню
	if is_instance_valid(_ui_root):
		var tw := create_tween()
		tw.tween_property(_ui_root, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_CUBIC)
	if is_instance_valid(_left_scrim):
		var tw2 := create_tween()
		tw2.tween_property(_left_scrim, "modulate:a", 0.0, 0.40)
	if is_instance_valid(_panel_scrim):
		_panel_scrim.visible = false
	if is_instance_valid(_loading_overlay):
		_loading_overlay.visible = true
		var tw3 := create_tween()
		tw3.tween_property(_loading_overlay, "modulate:a", 1.0, 0.35)

	_fade_out_menu_audio(1.0)

	# 4. Если фоновый город уже собран — повторно сцену не загружаем; иначе грузим в фоне
	if _launch_promote_fly_world:
		_launch_load_requested = false
	else:
		var err := ResourceLoader.load_threaded_request(WORLD_SCENE_PATH, "PackedScene")
		_launch_load_requested = (err == OK)


func _process_launch_transition(delta: float) -> void:
	_launch_fly_t += delta
	var u := clampf(_launch_fly_t / maxf(_launch_fly_dur, 0.1), 0.0, 1.0)
	var ease_u := u * u * (3.0 - 2.0 * u)

	# Плавный перелёт по высокой дуге прямо над точкой сохранения
	if is_instance_valid(_cam):
		var arc_boost := sin(u * PI) * 28.0
		var pos := _launch_cam_from_pos.lerp(_launch_cam_to_pos, ease_u) + Vector3(0.0, arc_boost, 0.0)
		var look := _launch_cam_from_look.lerp(_launch_cam_to_look, ease_u)
		_cam.look_at_from_position(pos, look, Vector3.UP)

	var load_done := false
	var prog_arr: Array = []
	if _launch_load_requested:
		var st := ResourceLoader.load_threaded_get_status(WORLD_SCENE_PATH, prog_arr)
		if not prog_arr.is_empty():
			_launch_progress = maxf(_launch_progress, float(prog_arr[0]))
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_launch_progress = 1.0
			load_done = true
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_launch_load_requested = false
			load_done = true
	else:
		load_done = true
		_launch_progress = 1.0

	var display_pct := int(roundf(clampf(minf(ease_u, _launch_progress) * 100.0, 5.0, 100.0)))
	if is_instance_valid(_loading_title_lbl):
		_loading_title_lbl.text = "ЗАГРУЗКА... %d%%" % display_pct
	if is_instance_valid(_loading_spinner):
		_loading_spinner.queue_redraw()

	if u >= 1.0 and load_done and not _launch_switched:
		_launch_switched = true
		GameManager.pending_entry_cam_data = {
			"active": true,
			"cam_pos": _launch_cam_to_pos,
			"look_pos": _launch_cam_to_look,
			"fov": 52.0,
		}
		if _launch_promote_fly_world and is_instance_valid(_fly_world) and is_instance_valid(_fly_vp):
			var world := _fly_world
			_fly_world = null
			if is_instance_valid(_cam):
				_cam.current = false
				_cam.queue_free()
				_cam = null
			_fly_vp.remove_child(world)
			var tree := get_tree()
			tree.root.add_child(world)
			tree.current_scene = world
			world.call("activate_from_menu_flyover")
			queue_free()
			return
		if _launch_load_requested:
			var packed := ResourceLoader.load_threaded_get(WORLD_SCENE_PATH) as PackedScene
			if packed != null:
				get_tree().change_scene_to_packed(packed)
				return
		get_tree().change_scene_to_file(WORLD_SCENE_PATH)


# ==============================================================================
# АУДИО ГЛАВНОГО МЕНЮ (РАССЛАБЛЯЮЩАЯ МЕЛОДИЯ + НЕБЕСНЫЙ ВЕТЕР НА MenuAudio)
# ==============================================================================
func _setup_menu_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var bus_name := "MenuAudio" if AudioServer.get_bus_index("MenuAudio") != -1 else "Master"

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MainMenuMusicPlayer"
	_music_player.bus = bus_name
	_music_player.volume_db = -42.0
	add_child(_music_player)

	_wind_player = AudioStreamPlayer.new()
	_wind_player.name = "MainMenuSkyWindPlayer"
	_wind_player.bus = bus_name
	_wind_player.volume_db = -42.0
	add_child(_wind_player)

	var mus_stream := _load_ogg_loop(MENU_MUSIC_PATH)
	if mus_stream != null:
		_music_player.stream = mus_stream
		_music_player.play()
	var wind_stream := _load_ogg_loop(SKY_WIND_PATH)
	if wind_stream != null:
		_wind_player.stream = wind_stream
		_wind_player.play()

	_audio_tween = create_tween()
	_audio_tween.set_parallel(true)
	if _music_player.playing:
		_audio_tween.tween_property(_music_player, "volume_db", -9.5, 1.1).set_trans(Tween.TRANS_SINE)
	if _wind_player.playing:
		_audio_tween.tween_property(_wind_player, "volume_db", -13.5, 1.1).set_trans(Tween.TRANS_SINE)


func _fade_out_menu_audio(dur: float) -> void:
	if _audio_tween != null and _audio_tween.is_valid():
		_audio_tween.kill()
	_audio_tween = create_tween()
	_audio_tween.set_parallel(true)
	if is_instance_valid(_music_player) and _music_player.playing:
		_audio_tween.tween_property(_music_player, "volume_db", -46.0, dur).set_trans(Tween.TRANS_SINE)
	if is_instance_valid(_wind_player) and _wind_player.playing:
		_audio_tween.tween_property(_wind_player, "volume_db", -46.0, dur).set_trans(Tween.TRANS_SINE)


func _load_ogg_loop(path: String) -> AudioStream:
	var st: AudioStream = null
	if ResourceLoader.exists(path):
		st = ResourceLoader.load(path) as AudioStream
	if st == null and FileAccess.file_exists(path):
		st = AudioStreamOggVorbis.load_from_file(path)
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	return st


func _play_ui_sfx(sfx_name: String, vol_db: float = -5.0) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", sfx_name, vol_db)


# ==============================================================================
# ВИЗУАЛЬНЫЕ МИНИ-КОМПОНЕНТЫ (PILL-ТУМБЛЕР, ПРЕВЬЮ ПРИЦЕЛА, СПИННЕР ЗАГРУЗКИ)
# ==============================================================================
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
		# Минималистичная схема улицы (как в GTA 6 настройках прицела!)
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


class _LoadingRingSpinner extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.40
		draw_arc(c, r, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.16), 2.5, true)
		var ang := fmod(Time.get_ticks_msec() * 0.0055, TAU)
		draw_arc(c, r, ang, ang + PI * 0.78, 24, Color(0.95, 0.34, 0.50, 1.0), 3.0, true)
