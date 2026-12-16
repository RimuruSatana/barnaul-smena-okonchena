extends Control
## Главное меню «Барнаул: Смена окончена» - минималистичный стиль GTA 6 (1-в-1 с меню [M]).
## Координирует подмодули: фоновый пролет, вкладки Игра / Настройки / Управление и аудио меню.

const MenuStyle := preload("res://scenes/menu/menu_style.gd")
const MenuFlyoverControllerScript := preload("res://scenes/menu/menu_flyover_controller.gd")
const MenuGameTabScript := preload("res://scenes/menu/menu_game_tab.gd")
const MenuSettingsTabScript := preload("res://scenes/menu/menu_settings_tab.gd")
const MenuControlsTabScript := preload("res://scenes/menu/menu_controls_tab.gd")

const MENU_MUSIC_PATH := "res://assets/audio/music/map_menu_music.ogg"
const SKY_WIND_PATH := "res://assets/audio/sfx/sky_wind_loop.ogg"

const TOP_TABS: Array[Dictionary] = [
	{"id": "game", "label": "ИГРА"},
	{"id": "settings", "label": "НАСТРОЙКИ"},
	{"id": "controls", "label": "УПРАВЛЕНИЕ"},
]

var _active_tab: String = "game"
var _save_data: Dictionary = {}
var _has_save: bool = false

var _fly_mod: MenuFlyoverControllerScript = null
var _game_tab: MenuGameTabScript = null
var _settings_tab: MenuSettingsTabScript = null
var _controls_tab: MenuControlsTabScript = null

var _ui_root: Control = null
var _panel_scrim: ColorRect = null
var _left_scrim: TextureRect = null
var _top_weather_lbl: Label = null
var _top_save_lbl: Label = null
var _tab_buttons: Dictionary = {}
var _tab_views: Dictionary = {}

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

	var mm_audio: Node = get_node_or_null("/root/MusicManager")
	if mm_audio != null and mm_audio.has_method("stop_music"):
		mm_audio.call("stop_music")

	_save_data = GameManager.load_savegame_file()
	_has_save = not _save_data.is_empty()

	_fly_mod = MenuFlyoverControllerScript.new()
	_game_tab = MenuGameTabScript.new()
	_settings_tab = MenuSettingsTabScript.new()
	_controls_tab = MenuControlsTabScript.new()
	for mod in [_fly_mod, _game_tab, _settings_tab, _controls_tab]:
		add_child(mod)

	_fly_mod.launch_started.connect(func() -> void:
		_fade_out_menu_audio(0.75)
	)
	_game_tab.start_mode_requested.connect(func(mode: String) -> void:
		_fly_mod.start_world_transition(mode, _has_save, _save_data, _ui_root, _left_scrim, _panel_scrim)
	)
	_game_tab.open_settings_requested.connect(func() -> void:
		switch_tab("settings", true)
	)
	_settings_tab.top_status_refresh_requested.connect(_refresh_top_status)

	_build_ui()
	_setup_menu_audio()
	switch_tab("game", false)

	var mdata: Dictionary = GameManager.pending_menu_cam_data.duplicate(true)
	GameManager.pending_menu_cam_data.clear()
	_fly_mod.apply_entry_blend(mdata)
	if bool(mdata.get("active", false)) and DisplayServer.get_name() != "headless":
		if is_instance_valid(_ui_root):
			_ui_root.modulate.a = 0.0
			create_tween().tween_property(_ui_root, "modulate:a", 1.0, 0.65).set_trans(Tween.TRANS_CUBIC)
		if is_instance_valid(_left_scrim):
			_left_scrim.modulate.a = 0.0
			create_tween().tween_property(_left_scrim, "modulate:a", 1.0, 0.70)


func _exit_tree() -> void:
	if _audio_tween != null and _audio_tween.is_valid():
		_audio_tween.kill()
	if is_instance_valid(_music_player):
		_music_player.stop()
	if is_instance_valid(_wind_player):
		_wind_player.stop()
	var wm: Node = get_node_or_null("/root/WeatherManager")
	if wm != null:
		RenderingServer.global_shader_parameter_set("weather_wetness", float(wm.get("current_wetness")))
		RenderingServer.global_shader_parameter_set("weather_rain", float(wm.get("current_rain")))


func _unhandled_input(event: InputEvent) -> void:
	if _fly_mod != null and _fly_mod.launching:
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
		_game_tab.step_selection(-1 if ke.keycode == KEY_UP else 1)
		get_viewport().set_input_as_handled()
	elif _active_tab == "game" and (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER):
		_game_tab.activate_selected()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _fly_mod != null:
		_fly_mod.tick(delta, get_viewport_rect().size, get_viewport().get_mouse_position(), self)


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiGlass.get_shared_theme()

	_fly_mod.build_viewport_and_loading(self)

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

	_panel_scrim = ColorRect.new()
	_panel_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_scrim.color = MenuStyle.COL_SCRIM_PANEL
	_panel_scrim.visible = false
	add_child(_panel_scrim)

	_ui_root = Control.new()
	_ui_root.name = "MenuUIRoot"
	_ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_ui_root)

	_build_top_bar(_ui_root)
	_game_tab.build(_ui_root, _has_save, _save_data)
	_tab_views["game"] = _game_tab.view
	_settings_tab.build(_ui_root, func() -> Node3D: return _fly_mod.fly_world)
	_tab_views["settings"] = _settings_tab.view
	_controls_tab.build(_ui_root)
	_tab_views["controls"] = _controls_tab.view
	_build_bottom_hints(_ui_root)
	_fly_mod.build_loading_overlay(self)


func _build_top_bar(parent: Control) -> void:
	var bar := PanelContainer.new()
	bar.name = "TopNavBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 66.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = MenuStyle.COL_BG_BAR
	sb.border_width_bottom = 1
	sb.border_color = MenuStyle.COL_BORDER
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

	var left_box := HBoxContainer.new()
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(left_box)

	_top_weather_lbl = Label.new()
	_top_weather_lbl.add_theme_font_size_override("font_size", 13)
	_top_weather_lbl.add_theme_color_override("font_color", MenuStyle.COL_MUTED)
	left_box.add_child(_top_weather_lbl)
	_refresh_top_status()

	var nav_center := HBoxContainer.new()
	nav_center.alignment = BoxContainer.ALIGNMENT_CENTER
	nav_center.add_theme_constant_override("separation", 8)
	hbox.add_child(nav_center)

	nav_center.add_child(MenuStyle.make_key_chip("Q"))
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
			MenuStyle.play_ui_sfx(self, "ui_hover", -8.0)
		)
		nav_center.add_child(btn)
		_tab_buttons[tid] = btn
	nav_center.add_child(MenuStyle.make_key_chip("E"))

	var right_box := HBoxContainer.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_box.alignment = BoxContainer.ALIGNMENT_END
	hbox.add_child(right_box)

	_top_save_lbl = Label.new()
	_top_save_lbl.add_theme_font_size_override("font_size", 13)
	_top_save_lbl.add_theme_color_override("font_color", MenuStyle.COL_MUTED)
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
	var wm: Node = get_node_or_null("/root/WeatherManager")
	var w_name := str(wm.call("get_weather_name")) if (wm != null and wm.has_method("get_weather_name")) else "Алтайский закат"
	var t_str := str(wm.call("get_formatted_time")) if (wm != null and wm.has_method("get_formatted_time")) else "18:30"
	var q_name := str(wm.call("get_quality_name")) if (wm != null and wm.has_method("get_quality_name")) else "Высокое"
	_top_weather_lbl.text = "БАРНАУЛ  •  %s  •  %s  •  Графика: %s" % [t_str, w_name, q_name]


func _build_bottom_hints(parent: Control) -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -42.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = MenuStyle.COL_BG_BAR
	sb.border_width_top = 1
	sb.border_color = MenuStyle.COL_BORDER
	sb.content_margin_left = 28.0
	sb.content_margin_right = 28.0
	bar.add_theme_stylebox_override("panel", sb)
	parent.add_child(bar)

	var lbl := Label.new()
	lbl.text = "Q / E  Вкладки     •     ↑ / ↓  Выбор     •     ЛКМ / Enter  Подтвердить     •     Esc  Назад"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", MenuStyle.COL_MUTED)
	bar.add_child(lbl)


func switch_tab(tab_id: String, play_sfx: bool = true) -> void:
	_active_tab = tab_id
	if play_sfx:
		MenuStyle.play_ui_sfx(self, "ui_tab", -5.0)

	for tid_v in _tab_views.keys():
		var tid := str(tid_v)
		var v: Control = _tab_views[tid]
		v.visible = (tid == _active_tab)

	for tid_v in _tab_buttons.keys():
		var tid := str(tid_v)
		var btn: Button = _tab_buttons[tid]
		var active := (tid == _active_tab)
		var sb := StyleBoxFlat.new()
		sb.bg_color = MenuStyle.COL_WHITE if active else Color(0.0, 0.0, 0.0, 0.0)
		sb.set_corner_radius_all(3)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_color_override("font_color", MenuStyle.COL_DARK if active else MenuStyle.COL_MUTED)
		btn.add_theme_color_override("font_hover_color", MenuStyle.COL_DARK if active else MenuStyle.COL_WHITE)

	if is_instance_valid(_panel_scrim):
		_panel_scrim.visible = (_active_tab != "game")
	if is_instance_valid(_left_scrim):
		_left_scrim.visible = (_active_tab == "game")
	if _active_tab == "settings" and _settings_tab != null:
		_settings_tab.rebuild()


func switch_settings_subtab(sub_id: String, play_sfx: bool = true) -> void:
	if _settings_tab != null:
		_settings_tab.switch_subtab(sub_id, play_sfx)


func _cycle_top_tab(step: int) -> void:
	var idx := 0
	for i in range(TOP_TABS.size()):
		if str(TOP_TABS[i]["id"]) == _active_tab:
			idx = i
			break
	switch_tab(str(TOP_TABS[posmod(idx + step, TOP_TABS.size())]["id"]), true)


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
