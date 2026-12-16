extends CanvasLayer
## Координатор меню GTA 6 (КАРТА / МАШИНА / НАСТРОЙКИ): делегирует логику модулям в scenes/ui/big_map/.

const BigMapStyle := preload("res://scenes/ui/big_map/big_map_style.gd")
const BigMapCameraScript := preload("res://scenes/ui/big_map/big_map_camera.gd")
const BigMapMarkersScript := preload("res://scenes/ui/big_map/big_map_markers.gd")
const BigMapCarTabScript := preload("res://scenes/ui/big_map/big_map_car_tab.gd")
const BigMapSettingsTabScript := preload("res://scenes/ui/big_map/big_map_settings_tab.gd")
const BigMapAudioScript := preload("res://scenes/ui/big_map/big_map_audio.gd")

const TOP_TABS := [
	{"id": "map", "label": "КАРТА"},
	{"id": "car", "label": "МАШИНА"},
	{"id": "settings", "label": "НАСТРОЙКИ"},
]

var _active_tab: String = "map"
var _is_closing: bool = false
var _pulse_t: float = 0.0

var _root: Control
var _backdrop: ColorRect
var _top_bar: Control
var _top_tab_buttons: Dictionary = {}
var _top_left_info: Label
var _top_right_money: Label
var _filter_panel: PanelContainer
var _filter_col: VBoxContainer
var _filter_buttons: Dictionary = {}
var _hints_label: Label

var _cam_mod: BigMapCameraScript
var _markers_mod: BigMapMarkersScript
var _car_mod: BigMapCarTabScript
var _settings_mod: BigMapSettingsTabScript
var _audio_mod: BigMapAudioScript


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 16
	visible = false
	if not is_in_group("big_map"):
		add_to_group("big_map")
	_cam_mod = BigMapCameraScript.new()
	_markers_mod = BigMapMarkersScript.new()
	_car_mod = BigMapCarTabScript.new()
	_settings_mod = BigMapSettingsTabScript.new()
	_audio_mod = BigMapAudioScript.new()
	for mod in [_cam_mod, _markers_mod, _car_mod, _settings_mod, _audio_mod]:
		add_child(mod)
	_car_mod.switch_to_map_requested.connect(func() -> void: _switch_tab("map"))
	_settings_mod.close_menu_requested.connect(close_menu)
	_audio_mod.setup()
	_build_ui()


func _exit_tree() -> void:
	GameManager.set_map_menu_audio_isolation(false, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not GameManager.game_started or GameManager.in_cutscene or GameManager.hp <= 0.0:
		return
	if event.is_action_pressed("map_toggle"):
		if visible and _active_tab == "map":
			close_menu()
		elif visible:
			_switch_tab("map")
		else:
			open_menu("map")
		get_viewport().set_input_as_handled()
		return
	if visible and event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_ESCAPE:
			close_menu()
			get_viewport().set_input_as_handled()
		elif k == KEY_Q:
			_cycle_top_tab(-1)
			get_viewport().set_input_as_handled()
		elif k == KEY_E:
			_cycle_top_tab(1)
			get_viewport().set_input_as_handled()
		elif k == KEY_SPACE and _active_tab == "map":
			_cam_mod.center_on_player(_get_player_pos())
			get_viewport().set_input_as_handled()


func toggle_map() -> void:
	if visible:
		close_menu()
	else:
		open_menu("map")


func open_menu(tab_id: String = "map") -> void:
	if visible:
		_switch_tab(tab_id)
		return
	if GameManager.ui_modal_open or _is_closing:
		return
	_car_mod.selected_paint_idx = int(GameManager.car_tuning.get("color_index", 0))
	_root.visible = true
	_root.modulate = Color.WHITE
	visible = true
	GameManager.set_ui_modal(true)
	GameManager.set_map_menu_audio_isolation(true, 0.72)
	_audio_mod.fade_ambience(true, func() -> bool: return visible and not _is_closing)
	VoiceManager.play_ui_sfx("ui_map_open", -4.5)
	_cam_mod.activate(_get_player_pos(), self)
	_markers_mod.ensure_3d_visuals(self, _get_player_pos())
	_switch_tab(tab_id, true)


func close_menu() -> void:
	if not visible or _is_closing:
		return
	_is_closing = true
	VoiceManager.play_ui_sfx("ui_map_close", -4.5)
	GameManager.set_map_menu_audio_isolation(false, 0.65)
	_audio_mod.fade_ambience(false, func() -> bool: return visible and not _is_closing)
	_markers_mod.hide_3d_visuals()
	_cam_mod.deactivate_smooth(_root, _finish_close_menu)


func _finish_close_menu() -> void:
	_cam_mod.restore_prev_camera()
	_root.visible = true
	visible = false
	_is_closing = false
	GameManager.set_ui_modal(false)


func _cycle_top_tab(dir: int) -> void:
	var ids: Array[String] = ["map", "car", "settings"]
	var idx := maxi(0, ids.find(_active_tab))
	_switch_tab(ids[posmod(idx + dir, ids.size())])


func _switch_tab(tab_id: String, silent: bool = false) -> void:
	_active_tab = tab_id
	if not silent:
		VoiceManager.play_ui_sfx("ui_tab", -5.0)
	_update_top_tabs_visual()
	_markers_mod.map_overlay.visible = (tab_id == "map")
	if is_instance_valid(_filter_panel):
		_filter_panel.visible = (tab_id == "map")
	_filter_col.visible = (tab_id == "map")
	_markers_mod.tooltip_panel.visible = false
	_car_mod.car_view.visible = (tab_id == "car")
	_settings_mod.settings_view.visible = (tab_id == "settings")
	_backdrop.visible = (tab_id != "map")
	if is_instance_valid(_markers_mod.map_3d_root):
		_markers_mod.map_3d_root.visible = (tab_id == "map")

	match tab_id:
		"map":
			_hints_label.text = "ЛКМ  Поставить GPS     ПКМ  Вращать город     WASD  Полёт     Колесо  Зум     Space  К игроку     M / Esc  Закрыть"
			_markers_mod.rebuild_3d_map_visuals(_get_player_pos())
		"car":
			_hints_label.text = "Q / E  Вкладки     ЛКМ  Выбрать / Купить     Esc  Закрыть"
			_car_mod.rebuild(_get_player_pos())
		"settings":
			_hints_label.text = "Q / E  Вкладки     ЛКМ  Изменить     Esc  Закрыть"
			_settings_mod.rebuild()


func _process(delta: float) -> void:
	if not visible:
		return
	_pulse_t += delta
	_update_header_info()
	if is_instance_valid(_cam_mod.map_cam) and not _is_closing:
		if _active_tab == "map":
			_cam_mod.process_controls(delta)
			_markers_mod.update_3d_zone_pulse(_pulse_t)
			if is_instance_valid(_markers_mod.map_overlay):
				_markers_mod.map_overlay.queue_redraw()
		else:
			_cam_mod.orbit_target_yaw += delta * 0.08
			_cam_mod.apply_orbit(delta)


func _update_header_info() -> void:
	if is_instance_valid(_top_right_money):
		var stars := ("   " + "★".repeat(GameManager.wanted_level)) if GameManager.wanted_level > 0 else ""
		_top_right_money.text = "%s ₽%s" % [BigMapStyle.format_rubles(GameManager.money), stars]
	if is_instance_valid(_top_left_info):
		var wname := "Барнаул"
		var t_str := "18:30"
		var wm := get_node_or_null("/root/WeatherManager")
		if wm != null:
			if wm.has_method("get_weather_name"): wname = str(wm.call("get_weather_name"))
			if wm.has_method("get_formatted_time"): t_str = str(wm.call("get_formatted_time"))
		_top_left_info.text = "%s   •   %s   •   %s" % [t_str, wname, BarnaulMapLayout.get_district_name(_get_player_pos())]


func _handle_map_gui_input(event: InputEvent) -> void:
	if _active_tab != "map" or _is_closing:
		return
	_cam_mod.handle_gui_input(
		event,
		func(pos: Vector2) -> void: _markers_mod.place_gps_at_screen_pos(_cam_mod, pos, _get_player_pos()),
		func(pos: Vector2) -> void: _markers_mod.update_hover_tooltip(_cam_mod.map_cam, pos, _get_player_pos())
	)


func _get_map_cam() -> Camera3D:
	return _cam_mod.map_cam


func _get_player_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car): return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node): return GameManager.player_node.global_position
	return Vector3.ZERO


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = BigMapStyle.COL_BACKDROP
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.visible = false
	_root.add_child(_backdrop)

	_markers_mod.build_overlay_and_tooltip(_root, self, _handle_map_gui_input)
	_build_top_bar()
	_build_filters_panel()
	_car_mod.build(_root, self)
	_settings_mod.build(_root)
	_build_bottom_bar()
	_update_top_tabs_visual()


func _build_top_bar() -> void:
	_top_bar = PanelContainer.new()
	_top_bar.anchor_left = 0.0
	_top_bar.anchor_right = 1.0
	_top_bar.offset_bottom = 58.0
	var top_sb := StyleBoxFlat.new()
	top_sb.bg_color = BigMapStyle.COL_TOPBAR_BG
	top_sb.border_width_bottom = 1
	top_sb.border_color = BigMapStyle.COL_DIVIDER
	top_sb.content_margin_left = 24
	top_sb.content_margin_right = 24
	top_sb.content_margin_top = 8
	top_sb.content_margin_bottom = 8
	_top_bar.add_theme_stylebox_override("panel", top_sb)
	_root.add_child(_top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	top_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_bar.add_child(top_hbox)

	_top_left_info = Label.new()
	_top_left_info.text = "Барнаул"
	_top_left_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_left_info.add_theme_font_size_override("font_size", 13)
	_top_left_info.add_theme_color_override("font_color", BigMapStyle.COL_MUTED)
	top_hbox.add_child(_top_left_info)

	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 10)
	tabs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_hbox.add_child(tabs_row)
	tabs_row.add_child(BigMapStyle.make_key_badge("Q"))
	for td in TOP_TABS:
		var tid := str(td["id"])
		var btn := Button.new()
		btn.text = str(td["label"])
		btn.custom_minimum_size = Vector2(118, 34)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_switch_tab.bind(tid))
		tabs_row.add_child(btn)
		_top_tab_buttons[tid] = btn
	tabs_row.add_child(BigMapStyle.make_key_badge("E"))

	_top_right_money = Label.new()
	_top_right_money.text = "0 ₽"
	_top_right_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_top_right_money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_right_money.add_theme_font_size_override("font_size", 17)
	_top_right_money.add_theme_color_override("font_color", BigMapStyle.COL_TEXT)
	top_hbox.add_child(_top_right_money)


func _build_filters_panel() -> void:
	_filter_panel = PanelContainer.new()
	_filter_panel.offset_left = 18.0
	_filter_panel.offset_top = 82.0
	var fp_sb := StyleBoxFlat.new()
	fp_sb.bg_color = Color(0.05, 0.055, 0.07, 0.80)
	fp_sb.set_corner_radius_all(4)
	fp_sb.content_margin_left = 6
	fp_sb.content_margin_right = 6
	fp_sb.content_margin_top = 8
	fp_sb.content_margin_bottom = 8
	_filter_panel.add_theme_stylebox_override("panel", fp_sb)
	_root.add_child(_filter_panel)

	_filter_col = VBoxContainer.new()
	_filter_col.add_theme_constant_override("separation", 4)
	_filter_panel.add_child(_filter_col)

	for flt in _markers_mod.FILTERS:
		var fid := str(flt["id"])
		var b := Button.new()
		b.text = "%s  %s" % [str(flt["icon"]), str(flt["label"])]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(118, 30)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			_markers_mod.active_filter = fid
			_update_filter_visuals()
			VoiceManager.play_ui_sfx("ui_click", -5.0)
			if is_instance_valid(_markers_mod.map_overlay):
				_markers_mod.map_overlay.queue_redraw()
		)
		_filter_col.add_child(b)
		_filter_buttons[fid] = b
	_update_filter_visuals()


func _build_bottom_bar() -> void:
	var bot_bar := PanelContainer.new()
	bot_bar.anchor_left = 0.0
	bot_bar.anchor_right = 1.0
	bot_bar.anchor_top = 1.0
	bot_bar.anchor_bottom = 1.0
	bot_bar.offset_top = -42.0
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.04, 0.045, 0.058, 0.72)
	bsb.content_margin_left = 24
	bsb.content_margin_right = 24
	bsb.content_margin_top = 8
	bsb.content_margin_bottom = 8
	bot_bar.add_theme_stylebox_override("panel", bsb)
	_root.add_child(bot_bar)

	_hints_label = Label.new()
	_hints_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hints_label.add_theme_font_size_override("font_size", 12)
	_hints_label.add_theme_color_override("font_color", BigMapStyle.COL_MUTED)
	bot_bar.add_child(_hints_label)


func _update_top_tabs_visual() -> void:
	for tid in _top_tab_buttons.keys():
		var btn: Button = _top_tab_buttons[tid]
		var is_act := (str(tid) == _active_tab)
		var sb := StyleBoxFlat.new()
		sb.bg_color = BigMapStyle.COL_TEXT if is_act else Color(0, 0, 0, 0)
		sb.set_corner_radius_all(2)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		btn.add_theme_stylebox_override("normal", sb)
		var hover_sb := sb.duplicate() as StyleBoxFlat
		if not is_act: hover_sb.bg_color = Color(1.0, 1.0, 1.0, 0.14)
		btn.add_theme_stylebox_override("hover", hover_sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.add_theme_color_override("font_color", BigMapStyle.COL_DARK_TEXT if is_act else BigMapStyle.COL_MUTED)
		btn.add_theme_color_override("font_hover_color", BigMapStyle.COL_DARK_TEXT if is_act else BigMapStyle.COL_TEXT)
		btn.add_theme_color_override("font_pressed_color", BigMapStyle.COL_DARK_TEXT if is_act else BigMapStyle.COL_TEXT)
		btn.add_theme_font_size_override("font_size", 14)


func _update_filter_visuals() -> void:
	for fid in _filter_buttons.keys():
		var btn: Button = _filter_buttons[fid]
		var is_act := (str(fid) == _markers_mod.active_filter)
		var sb := StyleBoxFlat.new()
		sb.bg_color = BigMapStyle.COL_TEXT if is_act else Color(0, 0, 0, 0)
		sb.border_width_left = 3 if is_act else 0
		sb.border_color = BigMapStyle.COL_ACCENT
		sb.content_margin_left = 10
		sb.content_margin_right = 8
		btn.add_theme_stylebox_override("normal", sb)
		var hsb := sb.duplicate() as StyleBoxFlat
		if not is_act: hsb.bg_color = Color(1.0, 1.0, 1.0, 0.12)
		btn.add_theme_stylebox_override("hover", hsb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.add_theme_color_override("font_color", BigMapStyle.COL_DARK_TEXT if is_act else BigMapStyle.COL_MUTED)
		btn.add_theme_color_override("font_hover_color", BigMapStyle.COL_DARK_TEXT if is_act else BigMapStyle.COL_TEXT)
		btn.add_theme_color_override("font_pressed_color", BigMapStyle.COL_DARK_TEXT if is_act else BigMapStyle.COL_TEXT)
		btn.add_theme_font_size_override("font_size", 13)
