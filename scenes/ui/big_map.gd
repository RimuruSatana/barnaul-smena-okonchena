extends CanvasLayer
## Единое минималистичное меню GTA 6 и 3D-камера карты Барнаула (клавиши [M] и [Esc]).
## - Вкладка КАРТА: настоящая 3D-камера плавно взлетает над Барнаулом, вращение/зум/парение по городу,
##   проекция меток POI, красная 3D-зона оцепления полиции, 3D-линия GPS по дорогам и постановка GPS кликом.
## - Вкладка МАШИНА: карточка авто, статы, GPS к машине, эвакуатор к СТО (300 ₽), фары/радио и полный платный тюнинг как в СТО.
## - Вкладка НАСТРОЙКИ: минимализм по референсам GTA 6 (белая градиентная строка, pill-тумблеры, превью справа).

const MAP_MIN_X := BarnaulMapLayout.WORLD_MIN_X
const MAP_MAX_X := BarnaulMapLayout.WORLD_MAX_X
const MAP_MIN_Z := BarnaulMapLayout.WORLD_MIN_Z
const MAP_MAX_Z := BarnaulMapLayout.WORLD_MAX_Z

const COL_TEXT := Color(0.957, 0.957, 0.965, 1.0)        # #F4F4F6
const COL_MUTED := Color(0.62, 0.65, 0.70, 1.0)          # #9EA6B2
const COL_DARK_TEXT := Color(0.065, 0.070, 0.085, 1.0)
const COL_BACKDROP := Color(0.055, 0.060, 0.075, 0.86)
const COL_TOPBAR_BG := Color(0.04, 0.045, 0.058, 0.78)
const COL_DIVIDER := Color(1.0, 1.0, 1.0, 0.11)
const COL_ACCENT := Color(0.95, 0.34, 0.50, 1.0)         # Мягкий акцент GTA 6 для активных тумблеров
const COL_RED := Color(0.88, 0.18, 0.18, 1.0)
const COL_BLUE := Color(0.24, 0.56, 0.96, 1.0)
const COL_GOLD := Color(0.94, 0.74, 0.24, 1.0)

const TOP_TABS := [
	{"id": "map", "label": "КАРТА"},
	{"id": "car", "label": "МАШИНА"},
	{"id": "settings", "label": "НАСТРОЙКИ"},
]

const SETTINGS_SUBTABS := [
	{"id": "ui", "label": "ИНТЕРФЕЙС"},
	{"id": "camera", "label": "КАМЕРА"},
	{"id": "graphics", "label": "ГРАФИКА"},
	{"id": "audio", "label": "ЗВУК"},
	{"id": "game", "label": "ИГРА"},
]

const RETICLE_NAMES := ["Точка", "Крест", "Динамический", "Без прицела"]

const FILTERS := [
	{"id": "all", "icon": "◈", "label": "Все"},
	{"id": "mission", "icon": "★", "label": "Сюжет"},
	{"id": "police", "icon": "⛨", "label": "Полиция"},
	{"id": "robbery", "icon": "₽", "label": "Налёты"},
	{"id": "sto", "icon": "⚙", "label": "СТО"},
	{"id": "weapon", "icon": "⌖", "label": "Оружие"},
	{"id": "food", "icon": "☕", "label": "Еда"},
	{"id": "landmark", "icon": "▲", "label": "Места"},
]

const MARKERS := [
	{"name": "Завод «Барнаулмаш»", "pos": Vector2(-420, -650), "type": "landmark"},
	{"name": "Колледж сыроделия (Путиловская, 51)", "pos": Vector2(-82, -242), "type": "landmark"},
	{"name": "Дом Олега (Поток)", "pos": Vector2(-120, -476), "type": "landmark"},
	{"name": "Мария-Два №1", "pos": Vector2(-150, -374), "type": "robbery"},
	{"name": "Мария-Два №2", "pos": Vector2(-520, -80), "type": "robbery"},
	{"name": "СТО «На Коленке» №1", "pos": Vector2(160, -490), "type": "sto"},
	{"name": "Лавка Валерчика", "pos": Vector2(199, -490), "type": "weapon"},
	{"name": "Площадь Октября", "pos": Vector2(0, -200), "type": "landmark"},
	{"name": "Дом под шпилем", "pos": Vector2(65, -265), "type": "landmark"},
	{"name": "ЦУМ", "pos": Vector2(-58, 20), "type": "landmark"},
	{"name": "Семёрочка", "pos": Vector2(58, 100), "type": "robbery"},
	{"name": "Ярче-Темнее №1", "pos": Vector2(-510, 110), "type": "food"},
	{"name": "Ярче-Темнее №2", "pos": Vector2(-58, -100), "type": "food"},
	{"name": "Промбаза Силикона", "pos": Vector2(420, -240), "type": "landmark"},
	{"name": "Змеиногорский тракт", "pos": Vector2(-340, 340), "type": "landmark"},
	{"name": "Грильница №0", "pos": Vector2(-80, 355), "type": "food"},
	{"name": "Лента-Верёвка", "pos": Vector2(152, 448), "type": "robbery"},
	{"name": "Речной вокзал", "pos": Vector2(40, 580), "type": "landmark"},
	{"name": "Вилла Силикона", "pos": Vector2(-595, 575), "type": "landmark"},
	{"name": "СТО «На Коленке» №2", "pos": Vector2(-360, 420), "type": "sto"},
	{"name": "Новый мост", "pos": Vector2(320, 850), "type": "landmark"},
]

var _active_tab: String = "map"
var _active_settings_subtab: String = "ui"
var _active_filter: String = "all"
var _selected_paint_idx: int = 0
var _selected_setting_key: String = "reticle_style"

# 3D-камера карты и визуалы в мире
var _map_cam: Camera3D = null
var _prev_cam: Camera3D = null
var _cam_tween: Tween = null
var _is_closing: bool = false
var _orbit_focus: Vector3 = Vector3.ZERO
var _orbit_target_focus: Vector3 = Vector3.ZERO
var _orbit_yaw: float = 0.0
var _orbit_target_yaw: float = 0.0
var _orbit_pitch: float = deg_to_rad(56.0)
var _orbit_target_pitch: float = deg_to_rad(56.0)
var _orbit_dist: float = 240.0
var _orbit_target_dist: float = 240.0
var _dragging_pan: bool = false
var _dragging_orbit: bool = false
var _pan_drag_dist: float = 0.0
var _map_3d_root: Node3D = null
var _lockdown_ring_mesh: MeshInstance3D = null
var _lockdown_fill_mesh: MeshInstance3D = null
var _gps_3d_line: MeshInstance3D = null
var _gps_3d_im: ImmediateMesh = null
var _pulse_t: float = 0.0

# UI узлы
var _root: Control
var _backdrop: ColorRect
var _top_bar: Control
var _top_tab_buttons: Dictionary = {}
var _top_left_info: Label
var _top_right_money: Label
var _map_overlay: _Map3DOverlay
var _filter_panel: PanelContainer
var _filter_col: VBoxContainer
var _filter_buttons: Dictionary = {}
var _tooltip_panel: PanelContainer
var _tooltip_title: Label
var _tooltip_sub: Label
var _hints_label: Label
var _car_view: Control
var _car_list_box: VBoxContainer
var _car_stats_box: VBoxContainer
var _settings_view: Control
var _settings_subtab_btns: Dictionary = {}
var _settings_list_box: VBoxContainer
var _setting_row_refs: Array[Dictionary] = []
var _preview_title: Label
var _preview_desc: Label
var _preview_canvas: _SettingsPreviewCanvas

# Атмосферное аудио меню [M]: высотный ветер неба + спокойная музыка пользователя (шина MenuAudio)
const MENU_MUSIC_PATH := "res://assets/audio/music/map_menu_music.ogg"
const SKY_WIND_PATH := "res://assets/audio/sfx/sky_wind_loop.ogg"
var _menu_music_player: AudioStreamPlayer = null
var _menu_sky_player: AudioStreamPlayer = null
var _menu_music_resume_sec: float = 0.0
var _menu_audio_fade_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 16
	visible = false
	if not is_in_group("big_map"):
		add_to_group("big_map")
	_setup_menu_audio()
	_build_ui()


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
			_center_camera_on_player()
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
	_selected_paint_idx = int(GameManager.car_tuning.get("color_index", 0))
	_root.visible = true
	_root.modulate = Color.WHITE
	visible = true
	GameManager.set_ui_modal(true)
	GameManager.set_map_menu_audio_isolation(true, 0.72)
	_fade_menu_ambience(true)
	VoiceManager.play_ui_sfx("ui_map_open", -4.5)
	_activate_3d_map_camera()
	_switch_tab(tab_id, true)


func close_menu() -> void:
	if not visible or _is_closing:
		return
	_is_closing = true
	_dragging_pan = false
	_dragging_orbit = false
	VoiceManager.play_ui_sfx("ui_map_close", -4.5)
	GameManager.set_map_menu_audio_isolation(false, 0.65)
	_fade_menu_ambience(false)
	_hide_3d_visuals()
	_deactivate_3d_map_camera_smooth()


func _setup_menu_audio() -> void:
	GameManager.ensure_audio_buses()
	_menu_sky_player = AudioStreamPlayer.new()
	_menu_sky_player.name = "MenuSkyWindPlayer"
	_menu_sky_player.bus = "MenuAudio"
	_menu_sky_player.volume_db = -50.0
	_menu_sky_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_menu_sky_player)

	_menu_music_player = AudioStreamPlayer.new()
	_menu_music_player.name = "MenuRelaxMusicPlayer"
	_menu_music_player.bus = "MenuAudio"
	_menu_music_player.volume_db = -50.0
	_menu_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_menu_music_player)


func _load_loop_ogg(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var s := ResourceLoader.load(path) as AudioStream
	if s is AudioStreamOggVorbis:
		var dup := (s as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		dup.loop = true
		return dup
	return s


func _fade_menu_ambience(entering: bool) -> void:
	if not is_instance_valid(_menu_sky_player) or not is_instance_valid(_menu_music_player):
		return
	if _menu_audio_fade_tween != null and _menu_audio_fade_tween.is_valid():
		_menu_audio_fade_tween.kill()
	if entering:
		if _menu_sky_player.stream == null:
			_menu_sky_player.stream = _load_loop_ogg(SKY_WIND_PATH)
		if _menu_music_player.stream == null:
			_menu_music_player.stream = _load_loop_ogg(MENU_MUSIC_PATH)
		if _menu_sky_player.stream != null and not _menu_sky_player.playing:
			_menu_sky_player.volume_db = -46.0
			_menu_sky_player.play()
		if _menu_music_player.stream != null and not _menu_music_player.playing:
			_menu_music_player.volume_db = -48.0
			var dur := _menu_music_player.stream.get_length()
			var start_pos := fmod(_menu_music_resume_sec, maxf(1.0, dur)) if dur > 2.0 else 0.0
			_menu_music_player.play(start_pos)
		_menu_audio_fade_tween = create_tween().set_parallel(true)
		_menu_audio_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_menu_audio_fade_tween.tween_property(_menu_sky_player, "volume_db", -14.5, 0.90).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_menu_audio_fade_tween.tween_property(_menu_music_player, "volume_db", -7.5, 1.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_menu_audio_fade_tween = create_tween().set_parallel(true)
		_menu_audio_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_menu_audio_fade_tween.tween_property(_menu_sky_player, "volume_db", -52.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_menu_audio_fade_tween.tween_property(_menu_music_player, "volume_db", -52.0, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_menu_audio_fade_tween.chain().tween_callback(func() -> void:
			if not visible or _is_closing:
				if is_instance_valid(_menu_music_player) and _menu_music_player.playing:
					_menu_music_resume_sec = _menu_music_player.get_playback_position()
					_menu_music_player.stop()
				if is_instance_valid(_menu_sky_player) and _menu_sky_player.playing:
					_menu_sky_player.stop()
		)


func _cycle_top_tab(dir: int) -> void:
	var ids: Array[String] = ["map", "car", "settings"]
	var idx := ids.find(_active_tab)
	if idx < 0:
		idx = 0
	_switch_tab(ids[posmod(idx + dir, ids.size())])


func _switch_tab(tab_id: String, silent: bool = false) -> void:
	_active_tab = tab_id
	if not silent:
		VoiceManager.play_ui_sfx("ui_tab", -5.0)
	_update_top_tabs_visual()
	_map_overlay.visible = (tab_id == "map")
	if is_instance_valid(_filter_panel):
		_filter_panel.visible = (tab_id == "map")
	_filter_col.visible = (tab_id == "map")
	_tooltip_panel.visible = false
	_car_view.visible = (tab_id == "car")
	_settings_view.visible = (tab_id == "settings")
	_backdrop.visible = (tab_id != "map")
	if is_instance_valid(_map_3d_root):
		_map_3d_root.visible = (tab_id == "map")

	match tab_id:
		"map":
			_hints_label.text = "ЛКМ  Поставить GPS     ПКМ  Вращать город     WASD  Полёт     Колесо  Зум     Space  К игроку     M / Esc  Закрыть"
			_rebuild_3d_map_visuals()
		"car":
			_hints_label.text = "Q / E  Вкладки     ЛКМ  Выбрать / Купить     Esc  Закрыть"
			_rebuild_car_view()
		"settings":
			_hints_label.text = "Q / E  Вкладки     ЛКМ  Изменить     Esc  Закрыть"
			_rebuild_settings_view()


func _process(delta: float) -> void:
	if not visible:
		return
	_pulse_t += delta
	_update_header_info()

	if is_instance_valid(_map_cam) and not _is_closing:
		if _active_tab == "map":
			_process_3d_camera_controls(delta)
			_update_3d_zone_pulse()
			if is_instance_valid(_map_overlay):
				_map_overlay.queue_redraw()
		else:
			# На вкладках МАШИНА и НАСТРОЙКИ 3D-город красиво и медленно плывёт фоном!
			_orbit_target_yaw += delta * 0.08
			_apply_orbit_camera(delta)


func _update_header_info() -> void:
	if is_instance_valid(_top_right_money):
		var stars := ""
		if GameManager.wanted_level > 0:
			stars = "   " + "★".repeat(GameManager.wanted_level)
		_top_right_money.text = "%s ₽%s" % [_format_rubles(GameManager.money), stars]
	if is_instance_valid(_top_left_info):
		var wname := "Барнаул"
		var t_str := "18:30"
		var wm := get_node_or_null("/root/WeatherManager")
		if wm != null:
			if wm.has_method("get_weather_name"):
				wname = str(wm.call("get_weather_name"))
			if wm.has_method("get_formatted_time"):
				t_str = str(wm.call("get_formatted_time"))
		var ppos := _get_player_pos()
		_top_left_info.text = "%s   •   %s   •   %s" % [t_str, wname, _get_district_name(ppos)]


# ---------------------------------------------------------------------------
# 3D-КАМЕРА ОБЛЁТА ГОРОДА (ПЛАВНЫЙ ВЗЛЁТ, ВРАЩЕНИЕ, ЗУМ, GPS RAYCAST)
# ---------------------------------------------------------------------------

func _activate_3d_map_camera() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	_prev_cam = vp.get_camera_3d()
	var ppos := _get_player_pos()
	_orbit_focus = Vector3(ppos.x, 0.0, ppos.z)
	_orbit_target_focus = _orbit_focus
	_orbit_yaw = 0.0
	_orbit_target_yaw = 0.0
	_orbit_pitch = deg_to_rad(56.0)
	_orbit_target_pitch = deg_to_rad(56.0)
	_orbit_dist = 235.0
	_orbit_target_dist = 235.0

	if not is_instance_valid(_map_cam):
		_map_cam = Camera3D.new()
		_map_cam.name = "Gta6Map3DCamera"
		_map_cam.fov = 52.0
		_map_cam.near = 1.0
		_map_cam.far = 4200.0
		_map_cam.process_mode = Node.PROCESS_MODE_ALWAYS
		var parent_3d: Node = GameManager.world_node if is_instance_valid(GameManager.world_node) else (get_tree().current_scene if get_tree().current_scene != null else self)
		if parent_3d != null:
			parent_3d.add_child(_map_cam)

	if not is_instance_valid(_map_cam) or not _map_cam.is_inside_tree():
		return

	var target_xf := _compute_orbit_transform(_orbit_focus, _orbit_yaw, _orbit_pitch, _orbit_dist)
	if is_instance_valid(_prev_cam):
		_map_cam.global_transform = _prev_cam.global_transform
	else:
		_map_cam.global_transform = target_xf
	_map_cam.current = true

	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	_cam_tween = create_tween()
	_cam_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_cam_tween.tween_property(_map_cam, "global_transform", target_xf, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_ensure_3d_visuals()


func _exit_tree() -> void:
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	if _menu_audio_fade_tween != null and _menu_audio_fade_tween.is_valid():
		_menu_audio_fade_tween.kill()
	GameManager.set_map_menu_audio_isolation(false, 0.0)
	if is_instance_valid(_map_cam):
		_map_cam.queue_free()
	if is_instance_valid(_map_3d_root):
		_map_3d_root.queue_free()


func _deactivate_3d_map_camera_smooth() -> void:
	if is_instance_valid(_map_cam) and _map_cam.is_inside_tree() and is_instance_valid(_prev_cam) and _prev_cam.is_inside_tree():
		if _cam_tween != null and _cam_tween.is_valid():
			_cam_tween.kill()
		_cam_tween = create_tween()
		_cam_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_cam_tween.tween_property(_map_cam, "global_transform", _prev_cam.global_transform, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_cam_tween.finished.connect(_finish_close_menu)
		# Прячем UI сразу, чтобы игрок видел красивый пикирующий залёт камеры обратно в Олега!
		_root.visible = false
	else:
		_finish_close_menu()


func _finish_close_menu() -> void:
	if is_instance_valid(_map_cam):
		_map_cam.current = false
	if is_instance_valid(_prev_cam):
		_prev_cam.current = true
	_root.visible = true
	visible = false
	_is_closing = false
	GameManager.set_ui_modal(false)


func _compute_orbit_transform(focus: Vector3, yaw: float, pitch: float, dist: float) -> Transform3D:
	var h_dist := cos(pitch) * dist
	var v_dist := sin(pitch) * dist
	var cam_pos := focus + Vector3(sin(yaw) * h_dist, v_dist, cos(yaw) * h_dist)
	var look_dir := (focus - cam_pos).normalized()
	var basis := Basis.looking_at(look_dir, Vector3.UP)
	return Transform3D(basis, cam_pos)


func _process_3d_camera_controls(delta: float) -> void:
	# Не перебиваем вступительный Tween взлёта
	if _cam_tween != null and _cam_tween.is_running():
		return
	var pan_in := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		pan_in.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		pan_in.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		pan_in.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		pan_in.x += 1.0

	if pan_in.length_squared() > 0.01:
		pan_in = pan_in.normalized()
		var pan_spd := _orbit_dist * 0.95
		var fwd := Vector3(-sin(_orbit_yaw), 0.0, -cos(_orbit_yaw))
		var right := Vector3(cos(_orbit_yaw), 0.0, -sin(_orbit_yaw))
		_orbit_target_focus += (right * pan_in.x - fwd * pan_in.y) * pan_spd * delta
		_clamp_orbit_focus()

	_apply_orbit_camera(delta)


func _apply_orbit_camera(delta: float) -> void:
	if not is_instance_valid(_map_cam):
		return
	if _cam_tween != null and _cam_tween.is_running():
		return
	var t := clampf(delta * 10.5, 0.0, 1.0)
	_orbit_focus = _orbit_focus.lerp(_orbit_target_focus, t)
	_orbit_yaw = lerp_angle(_orbit_yaw, _orbit_target_yaw, t)
	_orbit_pitch = lerpf(_orbit_pitch, _orbit_target_pitch, t)
	_orbit_dist = lerpf(_orbit_dist, _orbit_target_dist, t)
	_map_cam.global_transform = _compute_orbit_transform(_orbit_focus, _orbit_yaw, _orbit_pitch, _orbit_dist)


func _clamp_orbit_focus() -> void:
	_orbit_target_focus.x = clampf(_orbit_target_focus.x, MAP_MIN_X, MAP_MAX_X)
	_orbit_target_focus.z = clampf(_orbit_target_focus.z, MAP_MIN_Z, MAP_MAX_Z)
	_orbit_target_focus.y = 0.0


func _center_camera_on_player() -> void:
	var ppos := _get_player_pos()
	_orbit_target_focus = Vector3(ppos.x, 0.0, ppos.z)
	_orbit_target_dist = 220.0


func _handle_map_gui_input(event: InputEvent) -> void:
	if _active_tab != "map" or _is_closing:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_orbit_target_dist = clampf(_orbit_target_dist * 0.86, 68.0, 2200.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_orbit_target_dist = clampf(_orbit_target_dist * 1.16, 68.0, 2200.0)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_orbit = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging_pan = true
				_pan_drag_dist = 0.0
			else:
				var was_click := _dragging_pan and _pan_drag_dist < 8.0
				_dragging_pan = false
				if was_click:
					_place_gps_at_screen_pos(mb.position)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging_orbit:
			_orbit_target_yaw -= mm.relative.x * 0.0055
			_orbit_target_pitch = clampf(_orbit_target_pitch + mm.relative.y * 0.0045, deg_to_rad(28.0), deg_to_rad(82.0))
		elif _dragging_pan:
			_pan_drag_dist += mm.relative.length()
			var scale := _orbit_dist * 0.0018
			var fwd := Vector3(-sin(_orbit_yaw), 0.0, -cos(_orbit_yaw))
			var right := Vector3(cos(_orbit_yaw), 0.0, -sin(_orbit_yaw))
			_orbit_target_focus += (-right * mm.relative.x + fwd * mm.relative.y) * scale
			_clamp_orbit_focus()
		else:
			_update_hover_tooltip(mm.position)


func _place_gps_at_screen_pos(screen_pos: Vector2) -> void:
	# Сначала проверяем клик по ближайшей иконке POI
	var hit_m := _find_hovered_marker(screen_pos, 26.0)
	var world_pt := Vector3.ZERO
	if not hit_m.is_empty():
		var mp: Vector2 = hit_m["pos"]
		world_pt = Vector3(mp.x, 0.2, mp.y)
		GameManager.set_custom_waypoint(world_pt)
		VoiceManager.play_ui_sfx("ui_waypoint", -2.5)
		GameManager.notify("GPS-маршрут: %s" % str(hit_m["name"]))
		_rebuild_3d_map_visuals()
		return

	# Иначе raycast в плоскость земли Y=0
	if not is_instance_valid(_map_cam):
		return
	var ray_o := _map_cam.project_ray_origin(screen_pos)
	var ray_d := _map_cam.project_ray_normal(screen_pos)
	if absf(ray_d.y) < 0.001:
		return
	var t := -ray_o.y / ray_d.y
	if t <= 0.0 or t > 3000.0:
		return
	world_pt = ray_o + ray_d * t
	world_pt.x = clampf(world_pt.x, MAP_MIN_X, MAP_MAX_X)
	world_pt.z = clampf(world_pt.z, MAP_MIN_Z, MAP_MAX_Z)
	world_pt.y = 0.2

	# Если кликнули рядом с уже стоящей GPS-меткой — снимаем её
	if GameManager.has_custom_waypoint and Vector2(world_pt.x - GameManager.custom_waypoint_pos.x, world_pt.z - GameManager.custom_waypoint_pos.z).length() < 22.0:
		GameManager.clear_custom_waypoint()
		VoiceManager.play_ui_sfx("ui_close", -4.0)
		GameManager.notify("GPS-метка снята")
	else:
		GameManager.set_custom_waypoint(world_pt)
		VoiceManager.play_ui_sfx("ui_waypoint", -2.5)
		GameManager.notify("GPS-маршрут установлен (%s)" % _get_district_name(world_pt))
	_rebuild_3d_map_visuals()


# ---------------------------------------------------------------------------
# 3D ВИЗУАЛЫ НА КАРТЕ (КРАСНАЯ ЗОНА ОЦЕПЛЕНИЯ + 3D GPS-МАРШРУТ)
# ---------------------------------------------------------------------------

func _ensure_3d_visuals() -> void:
	if is_instance_valid(_map_3d_root):
		_map_3d_root.visible = true
		_rebuild_3d_map_visuals()
		return
	var parent_3d: Node = GameManager.world_node if is_instance_valid(GameManager.world_node) else get_tree().current_scene
	if parent_3d == null:
		return

	_map_3d_root = Node3D.new()
	_map_3d_root.name = "Gta6Map3DVisuals"
	parent_3d.add_child(_map_3d_root)

	# Красный диск зоны оцепления / поиска полиции
	_lockdown_fill_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.6
	cyl.radial_segments = 48
	_lockdown_fill_mesh.mesh = cyl
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.albedo_color = Color(0.92, 0.14, 0.14, 0.22)
	fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_lockdown_fill_mesh.material_override = fmat
	_lockdown_fill_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lockdown_fill_mesh.visible = false
	_map_3d_root.add_child(_lockdown_fill_mesh)

	_lockdown_ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.975
	torus.outer_radius = 1.015
	torus.rings = 48
	torus.ring_segments = 8
	_lockdown_ring_mesh.mesh = torus
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(1.0, 0.22, 0.22, 0.85)
	_lockdown_ring_mesh.material_override = rmat
	_lockdown_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lockdown_ring_mesh.visible = false
	_map_3d_root.add_child(_lockdown_ring_mesh)

	# 3D-линия GPS по дорогам
	_gps_3d_im = ImmediateMesh.new()
	_gps_3d_line = MeshInstance3D.new()
	_gps_3d_line.mesh = _gps_3d_im
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.vertex_color_use_as_albedo = true
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_gps_3d_line.material_override = gmat
	_gps_3d_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_map_3d_root.add_child(_gps_3d_line)

	_rebuild_3d_map_visuals()


func _hide_3d_visuals() -> void:
	if is_instance_valid(_map_3d_root):
		_map_3d_root.visible = false


func _rebuild_3d_map_visuals() -> void:
	if not is_instance_valid(_map_3d_root):
		return
	var zone_on := GameManager.lockdown_zone_active or (GameManager.search_zone_active and GameManager.wanted_level > 0)
	var z_ctr := GameManager.lockdown_zone_center if GameManager.lockdown_zone_active else GameManager.search_zone_center
	var z_rad := GameManager.lockdown_zone_radius if GameManager.lockdown_zone_active else GameManager.search_zone_radius

	if is_instance_valid(_lockdown_fill_mesh) and is_instance_valid(_lockdown_ring_mesh):
		_lockdown_fill_mesh.visible = zone_on
		_lockdown_ring_mesh.visible = zone_on
		if zone_on:
			_lockdown_fill_mesh.global_position = Vector3(z_ctr.x, 3.2, z_ctr.z)
			_lockdown_fill_mesh.scale = Vector3(z_rad, 1.0, z_rad)
			_lockdown_ring_mesh.global_position = Vector3(z_ctr.x, 4.5, z_ctr.z)
			_lockdown_ring_mesh.scale = Vector3(z_rad, 3.0, z_rad)

	# Строим 3D-ленту GPS-маршрута по RoadGraph
	if _gps_3d_im == null:
		return
	_gps_3d_im.clear_surfaces()
	var target_pos := Vector3.ZERO
	var line_col := Color(0.95, 0.34, 0.50, 0.92)
	if GameManager.has_custom_waypoint:
		target_pos = GameManager.custom_waypoint_pos
		line_col = Color(0.95, 0.34, 0.50, 0.95)
	elif GameManager.has_mission_target:
		target_pos = GameManager.current_target_pos
		line_col = Color(0.96, 0.78, 0.24, 0.95)
	if target_pos == Vector3.ZERO:
		return

	var ppos := _get_player_pos()
	var pts := PackedVector3Array()
	if is_instance_valid(GameManager.world_node):
		var rg: Variant = GameManager.world_node.get("road_graph")
		if rg != null and rg.has_method("find_path"):
			pts = rg.call("find_path", ppos, target_pos)
	if pts.size() < 2:
		pts = PackedVector3Array([ppos, target_pos])

	_gps_3d_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var half_w := 3.2
	for i in range(pts.size()):
		var cur := Vector3(pts[i].x, 5.2, pts[i].z)
		var dir := Vector3.FORWARD
		if i < pts.size() - 1:
			dir = Vector3(pts[i + 1].x - cur.x, 0.0, pts[i + 1].z - cur.z)
		elif i > 0:
			dir = Vector3(cur.x - pts[i - 1].x, 0.0, cur.z - pts[i - 1].z)
		dir = dir.normalized() if dir.length_squared() > 0.01 else Vector3.FORWARD
		var right := Vector3(-dir.z, 0.0, dir.x) * half_w
		_gps_3d_im.surface_set_color(line_col)
		_gps_3d_im.surface_add_vertex(cur - right)
		_gps_3d_im.surface_set_color(line_col)
		_gps_3d_im.surface_add_vertex(cur + right)
	_gps_3d_im.surface_end()


func _update_3d_zone_pulse() -> void:
	if is_instance_valid(_lockdown_fill_mesh) and _lockdown_fill_mesh.visible:
		var mat := _lockdown_fill_mesh.material_override as StandardMaterial3D
		if mat != null:
			var pulse := 0.18 + 0.10 * sin(_pulse_t * 3.0)
			mat.albedo_color = Color(0.92, 0.14, 0.14, pulse)


# ---------------------------------------------------------------------------
# ПОСТРОЕНИЕ МИНИМАЛИСТИЧНОГО UI GTA 6 (ПО 2 ПРИКРЕПЛЁННЫМ ФОТО)
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# Затемняющий атмосферный фон (для вкладок МАШИНА и НАСТРОЙКИ; на КАРТЕ прозрачный 3D-город!)
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = COL_BACKDROP
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.visible = false
	_root.add_child(_backdrop)

	# Оверлей 3D-карты (векторные метки поверх 3D-города + обработка кликов/драга)
	_map_overlay = _Map3DOverlay.new()
	_map_overlay.owner_menu = self
	_map_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_overlay.gui_input.connect(_handle_map_gui_input)
	_root.add_child(_map_overlay)

	# Верхняя минималистичная полоса (как на Фото 2)
	_top_bar = PanelContainer.new()
	_top_bar.anchor_left = 0.0
	_top_bar.anchor_right = 1.0
	_top_bar.anchor_top = 0.0
	_top_bar.anchor_bottom = 0.0
	_top_bar.offset_bottom = 58.0
	var top_sb := StyleBoxFlat.new()
	top_sb.bg_color = COL_TOPBAR_BG
	top_sb.border_width_bottom = 1
	top_sb.border_color = COL_DIVIDER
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
	_top_left_info.add_theme_color_override("font_color", COL_MUTED)
	top_hbox.add_child(_top_left_info)

	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 10)
	tabs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_hbox.add_child(tabs_row)

	var q_badge := _make_key_badge("Q")
	tabs_row.add_child(q_badge)
	for td in TOP_TABS:
		var tid := str(td["id"])
		var btn := Button.new()
		btn.text = str(td["label"])
		btn.custom_minimum_size = Vector2(118, 34)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_switch_tab.bind(tid))
		tabs_row.add_child(btn)
		_top_tab_buttons[tid] = btn
	var e_badge := _make_key_badge("E")
	tabs_row.add_child(e_badge)

	_top_right_money = Label.new()
	_top_right_money.text = "0 ₽"
	_top_right_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_top_right_money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_right_money.add_theme_font_size_override("font_size", 17)
	_top_right_money.add_theme_color_override("font_color", COL_TEXT)
	top_hbox.add_child(_top_right_money)

	# Вертикальная колонка фильтров карты слева (как на Фото 2)
	_filter_panel = PanelContainer.new()
	_filter_panel.anchor_left = 0.0
	_filter_panel.anchor_top = 0.0
	_filter_panel.offset_left = 18.0
	_filter_panel.offset_top = 82.0
	var fp_sb := StyleBoxFlat.new()
	fp_sb.bg_color = Color(0.05, 0.055, 0.07, 0.80)
	fp_sb.corner_radius_top_left = 4
	fp_sb.corner_radius_top_right = 4
	fp_sb.corner_radius_bottom_left = 4
	fp_sb.corner_radius_bottom_right = 4
	fp_sb.content_margin_left = 6
	fp_sb.content_margin_right = 6
	fp_sb.content_margin_top = 8
	fp_sb.content_margin_bottom = 8
	_filter_panel.add_theme_stylebox_override("panel", fp_sb)
	_root.add_child(_filter_panel)

	_filter_col = VBoxContainer.new()
	_filter_col.add_theme_constant_override("separation", 4)
	_filter_panel.add_child(_filter_col)

	for flt in FILTERS:
		var fid := str(flt["id"])
		var b := Button.new()
		b.text = "%s  %s" % [str(flt["icon"]), str(flt["label"])]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(118, 30)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			_active_filter = fid
			_update_filter_visuals()
			VoiceManager.play_ui_sfx("ui_click", -5.0)
			if is_instance_valid(_map_overlay):
				_map_overlay.queue_redraw()
		)
		_filter_col.add_child(b)
		_filter_buttons[fid] = b
	_update_filter_visuals()

	# Тултип наведения на метку 3D-карты
	_tooltip_panel = PanelContainer.new()
	_tooltip_panel.visible = false
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.06, 0.065, 0.08, 0.92)
	tsb.border_width_left = 3
	tsb.border_color = COL_TEXT
	tsb.content_margin_left = 12
	tsb.content_margin_right = 12
	tsb.content_margin_top = 7
	tsb.content_margin_bottom = 7
	_tooltip_panel.add_theme_stylebox_override("panel", tsb)
	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 2)
	_tooltip_panel.add_child(tvb)
	_tooltip_title = Label.new()
	_tooltip_title.add_theme_font_size_override("font_size", 14)
	_tooltip_title.add_theme_color_override("font_color", COL_TEXT)
	tvb.add_child(_tooltip_title)
	_tooltip_sub = Label.new()
	_tooltip_sub.add_theme_font_size_override("font_size", 12)
	_tooltip_sub.add_theme_color_override("font_color", COL_MUTED)
	tvb.add_child(_tooltip_sub)
	_root.add_child(_tooltip_panel)

	# Построение вкладок МАШИНА и НАСТРОЙКИ
	_build_car_view()
	_build_settings_view()

	# Нижняя строка подсказок клавиш (как на обоих фото)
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
	_hints_label.add_theme_color_override("font_color", COL_MUTED)
	bot_bar.add_child(_hints_label)

	_update_top_tabs_visual()


func _make_key_badge(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.custom_minimum_size = Vector2(24, 22)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", COL_DARK_TEXT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.88, 0.89, 0.92, 0.90)
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 3
	sb.corner_radius_bottom_left = 3
	sb.corner_radius_bottom_right = 3
	l.add_theme_stylebox_override("normal", sb)
	return l


func _update_top_tabs_visual() -> void:
	for tid in _top_tab_buttons.keys():
		var btn: Button = _top_tab_buttons[tid]
		var is_act := (str(tid) == _active_tab)
		var sb := StyleBoxFlat.new()
		sb.bg_color = COL_TEXT if is_act else Color(0, 0, 0, 0)
		sb.corner_radius_top_left = 2
		sb.corner_radius_top_right = 2
		sb.corner_radius_bottom_left = 2
		sb.corner_radius_bottom_right = 2
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		btn.add_theme_stylebox_override("normal", sb)
		var hover_sb := sb.duplicate() as StyleBoxFlat
		if not is_act:
			hover_sb.bg_color = Color(1.0, 1.0, 1.0, 0.14)
		btn.add_theme_stylebox_override("hover", hover_sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.add_theme_color_override("font_color", COL_DARK_TEXT if is_act else COL_MUTED)
		btn.add_theme_color_override("font_hover_color", COL_DARK_TEXT if is_act else COL_TEXT)
		btn.add_theme_color_override("font_pressed_color", COL_DARK_TEXT if is_act else COL_TEXT)
		btn.add_theme_color_override("font_focus_color", COL_DARK_TEXT if is_act else COL_MUTED)
		btn.add_theme_font_size_override("font_size", 14)


func _update_filter_visuals() -> void:
	for fid in _filter_buttons.keys():
		var btn: Button = _filter_buttons[fid]
		var is_act := (str(fid) == _active_filter)
		var sb := StyleBoxFlat.new()
		sb.bg_color = COL_TEXT if is_act else Color(0, 0, 0, 0)
		sb.border_width_left = 3 if is_act else 0
		sb.border_color = COL_ACCENT
		sb.content_margin_left = 10
		sb.content_margin_right = 8
		btn.add_theme_stylebox_override("normal", sb)
		var hsb := sb.duplicate() as StyleBoxFlat
		if not is_act:
			hsb.bg_color = Color(1.0, 1.0, 1.0, 0.12)
		btn.add_theme_stylebox_override("hover", hsb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.add_theme_color_override("font_color", COL_DARK_TEXT if is_act else COL_MUTED)
		btn.add_theme_color_override("font_hover_color", COL_DARK_TEXT if is_act else COL_TEXT)
		btn.add_theme_color_override("font_pressed_color", COL_DARK_TEXT if is_act else COL_TEXT)
		btn.add_theme_font_size_override("font_size", 13)


# ---------------------------------------------------------------------------
# ВКЛАДКА «МАШИНА» (СТАТЫ + ПОЛНЫЙ ПЛАТНЫЙ ТЮНИНГ КАК В СТО + GPS + ЭВАКУАТОР)
# ---------------------------------------------------------------------------

func _build_car_view() -> void:
	_car_view = Control.new()
	_car_view.anchor_left = 0.0
	_car_view.anchor_right = 1.0
	_car_view.anchor_top = 0.0
	_car_view.anchor_bottom = 1.0
	_car_view.offset_top = 74.0
	_car_view.offset_bottom = -52.0
	_car_view.offset_left = 56.0
	_car_view.offset_right = -56.0
	_car_view.visible = false
	_root.add_child(_car_view)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 48)
	_car_view.add_child(hbox)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.25
	hbox.add_child(scroll)

	_car_list_box = VBoxContainer.new()
	_car_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_car_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_car_list_box)

	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 0.9
	right_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color(0.08, 0.085, 0.105, 0.72)
	rsb.border_width_top = 2
	rsb.border_color = COL_TEXT
	rsb.content_margin_left = 24
	rsb.content_margin_right = 24
	rsb.content_margin_top = 20
	rsb.content_margin_bottom = 22
	right_panel.add_theme_stylebox_override("panel", rsb)
	hbox.add_child(right_panel)

	_car_stats_box = VBoxContainer.new()
	_car_stats_box.add_theme_constant_override("separation", 12)
	right_panel.add_child(_car_stats_box)


func _get_managed_car() -> CarBase:
	if is_instance_valid(GameManager.current_car) and GameManager.current_car is CarBase:
		return GameManager.current_car as CarBase
	if is_instance_valid(GameManager.player_home_car) and GameManager.player_home_car is CarBase:
		return GameManager.player_home_car as CarBase
	return null


func _rebuild_car_view() -> void:
	for c in _car_list_box.get_children():
		c.queue_free()
	for c in _car_stats_box.get_children():
		c.queue_free()

	var car := _get_managed_car()
	var t := GameManager.car_tuning

	_add_section_header(_car_list_box, "УПРАВЛЕНИЕ И СЕРВИС")
	_add_flat_action_row(_car_list_box, "Поставить GPS к своей машине", "Бесплатно", func() -> void:
		if is_instance_valid(car):
			GameManager.set_custom_waypoint(car.global_position)
			VoiceManager.play_ui_sfx("ui_waypoint", -3.0)
			GameManager.notify("GPS-маршрут проложен к %s" % car.display_name)
			_switch_tab("map")
		else:
			GameManager.notify("Личная машина не найдена")
	)
	_add_flat_action_row(_car_list_box, "Эвакуатор к ближайшему СТО", "300 ₽", func() -> void:
		if not is_instance_valid(car):
			GameManager.notify("Машина не найдена")
			return
		if not GameManager.spend_money(300):
			VoiceManager.play_ui_sfx("ui_error", -4.0)
			GameManager.notify("Нужно 300 ₽ для вызова эвакуатора")
			return
		var ppos := _get_player_pos()
		var sto1 := Vector3(160.0, 0.7, -482.0)
		var sto2 := Vector3(-360.0, 0.7, 412.0)
		var dst := sto1 if ppos.distance_squared_to(sto1) <= ppos.distance_squared_to(sto2) else sto2
		car.teleport_to(dst, 0.0)
		GameManager.set_custom_waypoint(dst)
		VoiceManager.play_ui_sfx("repair_wrench", -2.0)
		GameManager.notify("Машина доставлена на СТО, GPS проложен!")
		_rebuild_car_view()
	)
	var radio_name := "Выкл"
	var rm := get_node_or_null("/root/RadioManager")
	if rm != null and rm.has_method("get_current_station_name"):
		radio_name = str(rm.call("get_current_station_name"))
	_add_flat_action_row(_car_list_box, "Переключить радиостанцию", "< %s >" % radio_name, func() -> void:
		if rm != null and rm.has_method("next_station"):
			rm.call("next_station")
		VoiceManager.play_ui_sfx("ui_click", -5.0)
		_rebuild_car_view()
	)

	_add_section_header(_car_list_box, "ТЮНИНГ АВТО (ПРАЙС СТО «НА КОЛЕНКЕ»)")
	var col_idx := clampi(_selected_paint_idx, 0, GameManager.CAR_COLORS.size() - 1)
	var col_name := str(GameManager.CAR_COLORS[col_idx]["name"])
	_add_flat_action_row(_car_list_box, "Выбор цвета кузова", "< %s  %d / %d >" % [col_name, col_idx + 1, GameManager.CAR_COLORS.size()], func() -> void:
		_selected_paint_idx = (_selected_paint_idx + 1) % GameManager.CAR_COLORS.size()
		VoiceManager.play_ui_sfx("ui_click", -5.0)
		_rebuild_car_view()
	)
	_add_flat_action_row(_car_list_box, "Покраска + ремонт 100% + снятие приметы авто", "500 ₽", func() -> void:
		if not GameManager.spend_money(500):
			VoiceManager.play_ui_sfx("ui_error", -4.0)
			GameManager.notify("Не хватает денег! Нужно 500 ₽")
			return
		GameManager.car_tuning["color_index"] = _selected_paint_idx
		GameManager.clear_vehicle_trait()
		if not GameManager.police_seeing_player:
			GameManager.clear_wanted()
		_apply_car_tuning_live(car, true)
		VoiceManager.play_ui_sfx("repair_wrench", -2.0)
		GameManager.notify("Авто перекрашено (%s) и отремонтировано!" % col_name)
		_rebuild_car_view()
	)

	var eng_lvl := int(t.get("engine_level", 0))
	var eng_prices := [1200, 2500, 4500]
	if eng_lvl < 3:
		var ep: int = eng_prices[eng_lvl]
		_add_flat_action_row(_car_list_box, "Улучшить двигатель -> Ур. %d" % (eng_lvl + 1), "%d ₽" % ep, func() -> void:
			if not GameManager.spend_money(ep):
				VoiceManager.play_ui_sfx("ui_error", -4.0)
				GameManager.notify("Не хватает денег! Нужно %d ₽" % ep)
				return
			GameManager.car_tuning["engine_level"] = eng_lvl + 1
			_apply_car_tuning_live(car, false)
			VoiceManager.play_ui_sfx("repair_wrench", -2.0)
			GameManager.notify("Двигатель улучшен до Ур. %d!" % (eng_lvl + 1))
			_rebuild_car_view()
		)
	else:
		_add_flat_action_row(_car_list_box, "Двигатель", "Максимум (Ур. 3)", Callable(), true)

	var arm_lvl := int(t.get("armor_level", 0))
	var arm_prices := [1000, 2200, 4000]
	if arm_lvl < 3:
		var ap: int = arm_prices[arm_lvl]
		_add_flat_action_row(_car_list_box, "Усилить броню кузова -> Ур. %d" % (arm_lvl + 1), "%d ₽" % ap, func() -> void:
			if not GameManager.spend_money(ap):
				VoiceManager.play_ui_sfx("ui_error", -4.0)
				GameManager.notify("Не хватает денег! Нужно %d ₽" % ap)
				return
			GameManager.car_tuning["armor_level"] = arm_lvl + 1
			_apply_car_tuning_live(car, true)
			VoiceManager.play_ui_sfx("repair_wrench", -2.0)
			GameManager.notify("Броня усилена до Ур. %d!" % (arm_lvl + 1))
			_rebuild_car_view()
		)
	else:
		_add_flat_action_row(_car_list_box, "Броня кузова", "Максимум (Ур. 3)", Callable(), true)

	var is_offroad := str(t.get("tire_mode", "city")) == "offroad"
	_add_flat_action_row(_car_list_box, "Переобуть резину (%s)" % ("Городская" if is_offroad else "Внедорожная"), "1500 ₽", func() -> void:
		if not GameManager.spend_money(1500):
			VoiceManager.play_ui_sfx("ui_error", -4.0)
			GameManager.notify("Не хватает денег! Нужно 1500 ₽")
			return
		GameManager.car_tuning["tire_mode"] = "city" if is_offroad else "offroad"
		_apply_car_tuning_live(car, false)
		VoiceManager.play_ui_sfx("repair_wrench", -2.0)
		GameManager.notify("Резина обновлена!")
		_rebuild_car_view()
	)

	var style_items: Array[Dictionary] = [
		{"key": "spoiler", "name": "Спойлер (прижим на скорости)", "cost": 900},
		{"key": "tint", "name": "Тонировка стёкол", "cost": 600},
		{"key": "alloys", "name": "Литые диски", "cost": 800},
	]
	for style_item: Dictionary in style_items:
		var skey := str(style_item["key"])
		var scost := int(style_item["cost"])
		var owned := bool(t.get(skey, false))
		_add_flat_action_row(_car_list_box, str(style_item["name"]), "Установлено ✓" if owned else ("%d ₽" % scost), func() -> void:
			if not GameManager.spend_money(scost):
				VoiceManager.play_ui_sfx("ui_error", -4.0)
				GameManager.notify("Не хватает денег! Нужно %d ₽" % scost)
				return
			GameManager.car_tuning[skey] = true
			_apply_car_tuning_live(car, false)
			VoiceManager.play_ui_sfx("repair_wrench", -2.0)
			GameManager.notify("Установлено: %s" % str(style_item["name"]))
			_rebuild_car_view()
		, owned)

	# Правая карточка характеристик автомобиля
	var title_lbl := Label.new()
	title_lbl.text = (car.display_name if is_instance_valid(car) else "ВАЗ-2109").to_upper()
	title_lbl.add_theme_font_size_override("font_size", 22)
	title_lbl.add_theme_color_override("font_color", COL_TEXT)
	_car_stats_box.add_child(title_lbl)

	var sub_lbl := Label.new()
	var drive_str := str(car._chassis_profile.get("drive", "FWD")) if (is_instance_valid(car) and not car._chassis_profile.is_empty()) else "FWD"
	var dist_str := "%d м от вас" % int(round(_get_player_pos().distance_to(car.global_position))) if is_instance_valid(car) else "—"
	var wanted_tag := "В ОРИЕНТИРОВКЕ ПОЛИЦИИ" if bool(GameManager.wanted_traits.get("vehicle_matched", false)) else "Чистая (не в розыске)"
	sub_lbl.text = "Привод: %s   •   %s\nСтатус: %s" % [drive_str, dist_str, wanted_tag]
	sub_lbl.add_theme_font_size_override("font_size", 13)
	sub_lbl.add_theme_color_override("font_color", COL_RED if bool(GameManager.wanted_traits.get("vehicle_matched", false)) else COL_MUTED)
	_car_stats_box.add_child(sub_lbl)

	var top_spd := car.get_effective_top_speed_kmh() if is_instance_valid(car) else 154.0
	var hp_ratio := (car.hp / maxf(1.0, car.max_hp)) if is_instance_valid(car) else 1.0
	_add_stat_bar(_car_stats_box, "МАКС. СКОРОСТЬ (%d км/ч)" % int(round(top_spd)), clampf(top_spd / 230.0, 0.15, 1.0))
	_add_stat_bar(_car_stats_box, "ДВИГАТЕЛЬ (УР. %d / 3)" % eng_lvl, clampf(0.35 + float(eng_lvl) * 0.21, 0.0, 1.0))
	_add_stat_bar(_car_stats_box, "БРОНЯ (УР. %d / 3)" % arm_lvl, clampf(0.28 + float(arm_lvl) * 0.24, 0.0, 1.0))
	_add_stat_bar(_car_stats_box, "СОСТОЯНИЕ КУЗОВА (%d%%)" % int(round(hp_ratio * 100.0)), hp_ratio)


func _apply_car_tuning_live(car: CarBase, full_repair: bool) -> void:
	if is_instance_valid(car):
		car.apply_tuning(GameManager.car_tuning)
		if full_repair:
			car.repair_and_restore()
	if is_instance_valid(GameManager.player_home_car) and GameManager.player_home_car != car:
		GameManager.player_home_car.call("apply_tuning", GameManager.car_tuning)
		if full_repair:
			GameManager.player_home_car.call("repair_and_restore")


# ---------------------------------------------------------------------------
# ВКЛАДКА «НАСТРОЙКИ» (1-В-1 ПО ФОТО 1: ПОЛОСА ВЫДЕЛЕНИЯ + PILL-ТУМБЛЕРЫ + ПРЕВЬЮ)
# ---------------------------------------------------------------------------

func _build_settings_view() -> void:
	_settings_view = Control.new()
	_settings_view.anchor_left = 0.0
	_settings_view.anchor_right = 1.0
	_settings_view.anchor_top = 0.0
	_settings_view.anchor_bottom = 1.0
	_settings_view.offset_top = 72.0
	_settings_view.offset_bottom = -52.0
	_settings_view.offset_left = 56.0
	_settings_view.offset_right = -56.0
	_settings_view.visible = false
	_root.add_child(_settings_view)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 18)
	_settings_view.add_child(vbox)

	# Подвкладки настроек (как на Фото 1: CONTROL / GAMEPLAY / DISPLAY / UI / CAMERA / AUDIO)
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
			_active_settings_subtab = sid
			VoiceManager.play_ui_sfx("ui_tab", -5.0)
			_rebuild_settings_view()
		)
		sub_row.add_child(b)
		_settings_subtab_btns[sid] = b

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 56)
	vbox.add_child(cols)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.2
	cols.add_child(scroll)

	_settings_list_box = VBoxContainer.new()
	_settings_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_settings_list_box)

	# Правая карточка превью выбранной опции (как RETICLE SHAPE на Фото 1)
	var prev_box := VBoxContainer.new()
	prev_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_box.size_flags_stretch_ratio = 0.85
	prev_box.add_theme_constant_override("separation", 12)
	cols.add_child(prev_box)

	_preview_title = Label.new()
	_preview_title.text = "ФОРМА ПРИЦЕЛА"
	_preview_title.add_theme_font_size_override("font_size", 16)
	_preview_title.add_theme_color_override("font_color", COL_TEXT)
	prev_box.add_child(_preview_title)

	_preview_canvas = _SettingsPreviewCanvas.new()
	_preview_canvas.custom_minimum_size = Vector2(320, 185)
	prev_box.add_child(_preview_canvas)

	_preview_desc = Label.new()
	_preview_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_desc.add_theme_font_size_override("font_size", 13)
	_preview_desc.add_theme_color_override("font_color", COL_MUTED)
	prev_box.add_child(_preview_desc)


func _rebuild_settings_view() -> void:
	for sid in _settings_subtab_btns.keys():
		var b: Button = _settings_subtab_btns[sid]
		var act := (str(sid) == _active_settings_subtab)
		var sb := StyleBoxFlat.new()
		sb.bg_color = COL_TEXT if act else Color(0, 0, 0, 0)
		sb.corner_radius_top_left = 2
		sb.corner_radius_top_right = 2
		sb.corner_radius_bottom_left = 2
		sb.corner_radius_bottom_right = 2
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		b.add_theme_stylebox_override("normal", sb)
		var b_hov := sb.duplicate() as StyleBoxFlat
		if not act:
			b_hov.bg_color = Color(1.0, 1.0, 1.0, 0.14)
		b.add_theme_stylebox_override("hover", b_hov)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", COL_DARK_TEXT if act else COL_MUTED)
		b.add_theme_color_override("font_hover_color", COL_DARK_TEXT if act else COL_TEXT)
		b.add_theme_color_override("font_pressed_color", COL_DARK_TEXT if act else COL_TEXT)
		b.add_theme_font_size_override("font_size", 12)

	_setting_row_refs.clear()
	for c in _settings_list_box.get_children():
		c.queue_free()

	match _active_settings_subtab:
		"ui":
			_add_section_header(_settings_list_box, "ПРИЦЕЛ И ИНТЕРФЕЙС")
			var r_idx := clampi(GameManager.reticle_style, 0, RETICLE_NAMES.size() - 1)
			_add_setting_row("reticle_style", "Форма прицела", "< %s  %d / %d >" % [RETICLE_NAMES[r_idx], r_idx + 1, RETICLE_NAMES.size()],
				"Как отображается прицел оружия на экране.", false, false, func() -> void:
					GameManager.reticle_style = (GameManager.reticle_style + 1) % RETICLE_NAMES.size()
					GameManager.save_settings()
					_rebuild_settings_view()
			)
			_add_setting_row("show_fps", "Счётчик FPS", "Вкл" if GameManager.show_fps else "Выкл",
				"Минималистичный счётчик кадров в верхнем левом углу экрана.", true, GameManager.show_fps, func() -> void:
					GameManager.set_show_fps(not GameManager.show_fps)
					_rebuild_settings_view()
			)
			_add_setting_row("ui_blur", "Размытие фонов меню", "Вкл" if GameManager.ui_blur_enabled else "Выкл",
				"Мягкое размытие под модальными окнами. Отключите для экономии FPS.", true, GameManager.ui_blur_enabled, func() -> void:
					GameManager.ui_blur_enabled = not GameManager.ui_blur_enabled
					GameManager.save_settings()
					_rebuild_settings_view()
			)
		"camera":
			_add_section_header(_settings_list_box, "КАМЕРА И УПРАВЛЕНИЕ")
			_add_setting_row("sprint_cam", "Спринт-камера GTA 6", "Вкл" if GameManager.sprint_camera_fx else "Выкл",
				"Динамический FOV, пружинное отставание, удар стопы и операторский крен на быстром беге.", true, GameManager.sprint_camera_fx, func() -> void:
					GameManager.sprint_camera_fx = not GameManager.sprint_camera_fx
					GameManager.save_settings()
					_rebuild_settings_view()
			)
			var sens_step := clampi(int(round(GameManager.mouse_sensitivity / 0.0005)), 1, 12)
			_add_setting_row("mouse_sens", "Чувствительность мыши", "< %d / 12 >" % sens_step,
				"Скорость вращения камеры от мыши пешком и в автомобиле.", false, false, func() -> void:
					var next_s := (sens_step % 12) + 1
					GameManager.mouse_sensitivity = float(next_s) * 0.0005
					GameManager.save_settings()
					_rebuild_settings_view()
			)
		"graphics":
			_add_section_header(_settings_list_box, "ГРАФИКА И ПОГОДА")
			var wm := get_node_or_null("/root/WeatherManager")
			var q_name := str(wm.call("get_quality_name")) if (wm != null and wm.has_method("get_quality_name")) else "Высокое"
			var q_desc := str(wm.call("get_quality_description")) if (wm != null and wm.has_method("get_quality_description")) else "Переключает графику (Низкое / Среднее / Высокое / Ультра)."
			_add_setting_row("quality", "Качество графики", "< %s >" % q_name,
				q_desc, false, false, func() -> void:
					if wm != null and wm.has_method("cycle_graphics_quality"):
						wm.call("cycle_graphics_quality")
						if wm.get("graphics_quality") != null:
							GameManager.graphics_quality = str(wm.get("graphics_quality"))
					GameManager.save_settings()
					_rebuild_settings_view()
			)
			var w_name := str(wm.call("get_weather_name")) if (wm != null and wm.has_method("get_weather_name")) else "Алтайский закат"
			_add_setting_row("weather", "Погода Барнаула", "< %s >" % w_name,
				"Мгновенная смена погоды: Алтайский закат, Солнечный день, Пасмурно, Дождь, Гроза, Туман, Ночь.", false, false, func() -> void:
					if wm != null and wm.has_method("next_weather"):
						wm.call("next_weather")
					_rebuild_settings_view()
			)
			_add_setting_row("vsync", "Вертикальная синхронизация", "Вкл" if GameManager.vsync_enabled else "Выкл",
				"Убирает разрывы кадра на мониторе.", true, GameManager.vsync_enabled, func() -> void:
					GameManager.vsync_enabled = not GameManager.vsync_enabled
					if DisplayServer.get_name() != "headless":
						DisplayServer.window_set_vsync_mode(
							DisplayServer.VSYNC_ENABLED if GameManager.vsync_enabled else DisplayServer.VSYNC_DISABLED
						)
					GameManager.save_settings()
					_rebuild_settings_view()
			)
			_add_setting_row("fullscreen", "Полноэкранный режим", "Вкл" if GameManager.fullscreen_enabled else "Выкл",
				"Переключает игру между полным экраном и окном.", true, GameManager.fullscreen_enabled, func() -> void:
					GameManager.fullscreen_enabled = not GameManager.fullscreen_enabled
					if DisplayServer.get_name() != "headless":
						DisplayServer.window_set_mode(
							DisplayServer.WINDOW_MODE_FULLSCREEN if GameManager.fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED
						)
					GameManager.save_settings()
					_rebuild_settings_view()
			)
		"audio":
			_add_section_header(_settings_list_box, "ГРОМКОСТЬ")
			var bus_specs: Array[Dictionary] = [
				{"key": "vol_master", "bus": "Master", "label": "Общая громкость"},
				{"key": "vol_sfx", "bus": "SFX", "label": "Эффекты, моторы и басс"},
				{"key": "vol_voice", "bus": "Voice", "label": "Озвучка и рация ДПС"},
				{"key": "vol_radio", "bus": "Radio", "label": "Авторадио и музыка"},
			]
			for bus_spec: Dictionary in bus_specs:
				var bname := str(bus_spec["bus"])
				var pct := _get_bus_percent(bname)
				_add_setting_row(str(bus_spec["key"]), str(bus_spec["label"]), "< %d%% >" % pct,
					"Регулировка громкости канала «%s» (шаг 10%%)." % str(bus_spec["label"]), false, false, func() -> void:
						var npct := (pct + 10) % 110
						_set_bus_percent(bname, npct)
						_rebuild_settings_view()
				)
		"game":
			_add_section_header(_settings_list_box, "СЕССИЯ И СОХРАНЕНИЕ")
			_add_setting_row("resume", "Продолжить игру", "Enter / Esc", "Вернуться в Барнаул.", false, false, func() -> void:
				close_menu()
			)
			_add_setting_row("save", "Сохранить контрольную точку", "savegame.json", "Сохранить текущую главу, деньги, оружие и тюнинг машины.", false, false, func() -> void:
				if GameManager.save_checkpoint("manual"):
					GameManager.notify("Контрольная точка сохранена!")
			)
			_add_setting_row("restart_mission", "Перезапустить текущую миссию", "Рестарт", "Начать текущую сюжетную главу заново.", false, false, func() -> void:
				close_menu()
				var mm := get_node_or_null("/root/MissionManager")
				if mm != null and mm.has_method("restart_current_mission"):
					mm.call("restart_current_mission")
			)
			_add_setting_row("freeroam", "Свободный режим", "Открытый город", "Снять сюжетные ограничения и открыть весь арсенал.", false, false, func() -> void:
				close_menu()
				var mm := get_node_or_null("/root/MissionManager")
				if mm != null and mm.has_method("start_free_roam"):
					mm.call("start_free_roam")
				GameManager.unlock_free_roam_loadout()
			)
			_add_setting_row("main_menu", "Выйти в главное меню", "В меню", "Завершить текущую сессию и вернуться в главное меню.", false, false, func() -> void:
				close_menu()
				var vm := get_node_or_null("/root/VoiceManager")
				if vm != null and vm.has_method("stop_all_gameplay_audio"):
					vm.call("stop_all_gameplay_audio")
				var rm := get_node_or_null("/root/RadioManager")
				if rm != null and rm.has_method("stop_and_reset"):
					rm.call("stop_and_reset")
				GameManager.set_ui_modal(false)
				GameManager.game_started = false
				close_menu()
				if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("exit_to_main_menu_smooth"):
					GameManager.world_node.call("exit_to_main_menu_smooth")
				else:
					get_tree().paused = false
					Engine.time_scale = 1.0
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
					get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
			)

	_update_settings_preview()


func _add_section_header(parent: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", COL_MUTED)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_bottom", 4)
	m.add_child(l)
	parent.add_child(m)


func _add_flat_action_row(parent: VBoxContainer, label_text: String, right_text: String, cb: Callable, disabled: bool = false) -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 40)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.disabled = disabled
	btn.focus_mode = Control.FOCUS_NONE
	_style_gta6_row_button(btn, false)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hbox)

	var l_left := Label.new()
	l_left.text = "  " + label_text
	l_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_left.add_theme_font_size_override("font_size", 14)
	l_left.add_theme_color_override("font_color", COL_MUTED if disabled else COL_TEXT)
	hbox.add_child(l_left)

	var l_right := Label.new()
	l_right.text = right_text + "  "
	l_right.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_right.add_theme_font_size_override("font_size", 13)
	l_right.add_theme_color_override("font_color", COL_MUTED if disabled else COL_TEXT)
	hbox.add_child(l_right)

	btn.mouse_entered.connect(func() -> void:
		if not disabled:
			l_left.add_theme_color_override("font_color", COL_DARK_TEXT)
			l_right.add_theme_color_override("font_color", COL_DARK_TEXT)
			VoiceManager.play_ui_sfx("ui_hover", -10.0)
	)
	btn.mouse_exited.connect(func() -> void:
		l_left.add_theme_color_override("font_color", COL_MUTED if disabled else COL_TEXT)
		l_right.add_theme_color_override("font_color", COL_MUTED if disabled else COL_TEXT)
	)
	if cb.is_valid() and not disabled:
		btn.pressed.connect(cb)
	parent.add_child(btn)


func _add_setting_row(key: String, title: String, value_text: String, desc: String, is_toggle: bool, toggle_val: bool, cb: Callable) -> void:
	var is_sel := (_selected_setting_key == key)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 42)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	_style_gta6_row_button(btn, is_sel)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hbox)

	var l_left := Label.new()
	l_left.text = "  " + title
	l_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_left.add_theme_font_size_override("font_size", 14)
	l_left.add_theme_color_override("font_color", COL_DARK_TEXT if is_sel else COL_TEXT)
	hbox.add_child(l_left)

	var l_val := Label.new()
	l_val.text = value_text + "  "
	l_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_val.add_theme_font_size_override("font_size", 13)
	l_val.add_theme_color_override("font_color", COL_DARK_TEXT if is_sel else COL_MUTED)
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

	_setting_row_refs.append({
		"key": key,
		"btn": btn,
		"left": l_left,
		"val": l_val,
	})

	btn.mouse_entered.connect(func() -> void:
		_selected_setting_key = key
		_sync_setting_rows_visual(key)
		_preview_title.text = title.to_upper()
		_preview_desc.text = desc
		if is_instance_valid(_preview_canvas):
			_preview_canvas.preview_key = key
			_preview_canvas.queue_redraw()
		VoiceManager.play_ui_sfx("ui_hover", -8.0)
	)
	btn.mouse_exited.connect(func() -> void:
		_sync_setting_rows_visual(_selected_setting_key)
	)
	btn.pressed.connect(func() -> void:
		_selected_setting_key = key
		VoiceManager.play_ui_sfx("ui_click", -5.0)
		cb.call()
	)
	_settings_list_box.add_child(btn)


func _sync_setting_rows_visual(active_key: String) -> void:
	for entry in _setting_row_refs:
		var btn: Button = entry["btn"] as Button
		var l_left: Label = entry["left"] as Label
		var l_val: Label = entry["val"] as Label
		if not is_instance_valid(btn) or not is_instance_valid(l_left) or not is_instance_valid(l_val):
			continue
		var sel := (str(entry["key"]) == active_key)
		_style_gta6_row_button(btn, sel)
		l_left.add_theme_color_override("font_color", COL_DARK_TEXT if sel else COL_TEXT)
		l_val.add_theme_color_override("font_color", COL_DARK_TEXT if sel else COL_MUTED)


func _style_gta6_row_button(btn: Button, selected: bool) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color(0.95, 0.96, 0.98, 0.96) if selected else Color(1.0, 1.0, 1.0, 0.04)
	norm.border_width_bottom = 1
	norm.border_color = COL_DIVIDER
	norm.corner_radius_top_left = 2
	norm.corner_radius_top_right = 2
	norm.corner_radius_bottom_left = 2
	norm.corner_radius_bottom_right = 2
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.96, 0.97, 0.99, 0.98)
	var dis := norm.duplicate() as StyleBoxFlat
	dis.bg_color = Color(1.0, 1.0, 1.0, 0.02)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_stylebox_override("disabled", dis)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _add_stat_bar(parent: VBoxContainer, label_txt: String, ratio: float) -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = label_txt
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", COL_MUTED)
	vb.add_child(l)
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = 1.0
	pb.value = clampf(ratio, 0.0, 1.0)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 6)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1.0, 1.0, 1.0, 0.14)
	var fg := StyleBoxFlat.new()
	fg.bg_color = COL_TEXT
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	vb.add_child(pb)
	parent.add_child(vb)


func _update_settings_preview() -> void:
	if is_instance_valid(_preview_canvas):
		_preview_canvas.preview_key = _selected_setting_key
		_preview_canvas.queue_redraw()


func _get_bus_percent(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return 100
	var lin := db_to_linear(AudioServer.get_bus_volume_db(idx))
	return clampi(int(round(lin * 100.0 / 10.0)) * 10, 0, 100)


func _set_bus_percent(bus_name: String, pct: int) -> void:
	var lin := clampf(float(pct) / 100.0, 0.0, 1.0)
	match bus_name:
		"Master": GameManager.vol_master = lin
		"SFX": GameManager.vol_sfx = lin
		"Voice": GameManager.vol_voice = lin
		"Radio", "Music": GameManager.vol_radio = lin
	GameManager.save_settings()


# ---------------------------------------------------------------------------
# ХЕЛПЕРЫ ДАННЫХ КАРТЫ И ПРОЕКЦИИ
# ---------------------------------------------------------------------------

func _get_player_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node.global_position
	return Vector3.ZERO


func _get_all_markers() -> Array:
	var out: Array = []
	for m in BarnaulMapLayout.get_map_markers():
		out.append(m)
	# Реальные 5 отделов полиции из barnaul_world.gd
	if is_instance_valid(GameManager.world_node):
		var sts: Variant = GameManager.world_node.get("POLICE_STATIONS")
		if sts is Array:
			for st in sts:
				var p3: Vector3 = st.get("pos", Vector3.ZERO)
				out.append({"name": str(st.get("name", "Отдел полиции")), "pos": Vector2(p3.x, p3.z), "type": "police"})
	if GameManager.has_mission_target:
		var tp := GameManager.current_target_pos
		out.append({"name": GameManager.current_objective_title if GameManager.current_objective_title != "" else "Цель задания", "pos": Vector2(tp.x, tp.z), "type": "mission"})
	if is_instance_valid(GameManager.player_home_car):
		var cp := GameManager.player_home_car.global_position
		out.append({"name": "Личный ВАЗ-2109", "pos": Vector2(cp.x, cp.z), "type": "sto"})
	return out


func _find_hovered_marker(screen_pos: Vector2, radius_px: float = 24.0) -> Dictionary:
	if not is_instance_valid(_map_cam) or not _map_cam.is_inside_tree():
		return {}
	var best: Dictionary = {}
	var best_d := radius_px
	for m in _get_all_markers():
		var mtype := str(m["type"])
		if _active_filter != "all" and mtype != _active_filter:
			continue
		var mp: Vector2 = m["pos"]
		var w3 := Vector3(mp.x, 4.0, mp.y)
		if _map_cam.is_position_behind(w3):
			continue
		var sp := _map_cam.unproject_position(w3)
		var d := sp.distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best = m
	return best


func _update_hover_tooltip(mouse_pos: Vector2) -> void:
	var m := _find_hovered_marker(mouse_pos, 26.0)
	if m.is_empty():
		_tooltip_panel.visible = false
		return
	var mp: Vector2 = m["pos"]
	var dist := int(round(_get_player_pos().distance_to(Vector3(mp.x, 0.0, mp.y))))
	_tooltip_title.text = str(m["name"])
	_tooltip_sub.text = "%d м  •  ЛКМ — проложить GPS" % dist
	_tooltip_panel.position = mouse_pos + Vector2(18, -12)
	_tooltip_panel.visible = true


func _get_district_name(p: Vector3) -> String:
	return BarnaulMapLayout.get_district_name(p)


func _format_rubles(val: int) -> String:
	var s := str(val)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		if c > 0 and c % 3 == 0:
			out = " " + out
		out = s[i] + out
		c += 1
	return out


# ---------------------------------------------------------------------------
# ВНУТРЕННИЕ CANVAS-КЛАССЫ (ПРОЕКЦИЯ МЕТОК 3D-КАРТЫ, PILL-ТУМБЛЕР, ПРЕВЬЮ)
# ---------------------------------------------------------------------------

class _Map3DOverlay extends Control:
	var owner_menu: Node = null

	func _draw() -> void:
		if owner_menu == null:
			return
		var cam: Camera3D = owner_menu.get("_map_cam") as Camera3D
		if not is_instance_valid(cam) or not cam.is_inside_tree():
			return
		var vp := size
		var active_filter := str(owner_menu.get("_active_filter"))

		# Метки всех POI поверх 3D-Барнаула
		var markers: Array = owner_menu.call("_get_all_markers")
		for m in markers:
			var mtype := str(m["type"])
			if active_filter != "all" and mtype != active_filter:
				continue
			var mp: Vector2 = m["pos"]
			var w3 := Vector3(mp.x, 5.0, mp.y)
			if cam.is_position_behind(w3):
				continue
			var sp := cam.unproject_position(w3)
			if sp.x < 135.0 or sp.x > vp.x - 24.0 or sp.y < 64.0 or sp.y > vp.y - 48.0:
				continue
			var col := _color_for_type(mtype)
			var r := 9.5 if mtype == "mission" else 7.5
			draw_circle(sp, r + 2.0, Color(0.04, 0.045, 0.06, 0.88))
			draw_circle(sp, r, col)
			draw_arc(sp, r + 2.0, 0.0, TAU, 20, Color(1.0, 1.0, 1.0, 0.65), 1.3, true)

		# Пользовательская GPS-метка
		if GameManager.has_custom_waypoint:
			var gp := GameManager.custom_waypoint_pos + Vector3(0.0, 6.0, 0.0)
			if not cam.is_position_behind(gp):
				var sp := cam.unproject_position(gp)
				draw_circle(sp, 11.0, Color(0.05, 0.05, 0.07, 0.9))
				draw_circle(sp, 8.0, Color(0.95, 0.34, 0.50, 1.0))
				draw_arc(sp, 13.5, 0.0, TAU, 24, Color(0.95, 0.34, 0.50, 0.85), 2.0, true)

		# Патрули полиции в реальном времени (мигающие красно-синие точки!)
		if GameManager.wanted_level > 0:
			var spawner := get_tree().get_first_node_in_group("police_spawner")
			if spawner != null and spawner.has_method("get_nearby_police_positions"):
				var cops: Array = spawner.call("get_nearby_police_positions", 900.0)
				var flash_red := fmod(Time.get_ticks_msec() * 0.008, 1.0) < 0.5
				var pcol := Color(0.95, 0.2, 0.2, 1.0) if flash_red else Color(0.22, 0.55, 1.0, 1.0)
				for c in cops:
					var cpos: Vector3 = c["pos"] + Vector3(0.0, 4.0, 0.0)
					if cam.is_position_behind(cpos):
						continue
					var sp := cam.unproject_position(cpos)
					draw_circle(sp, 6.0, Color(0.04, 0.04, 0.06, 0.9))
					draw_circle(sp, 4.2, pcol)
			# Активные полицейские кордоны / перекрытия дорог
			if spawner != null and spawner.has_method("get_active_roadblocks"):
				var rbs: Array = spawner.call("get_active_roadblocks")
				for rb in rbs:
					var rpos: Vector3 = (rb["pos"] as Vector3) + Vector3(0.0, 4.5, 0.0)
					if cam.is_position_behind(rpos):
						continue
					var sp := cam.unproject_position(rpos)
					draw_rect(Rect2(sp - Vector2(10, 6), Vector2(20, 12)), Color(0.08, 0.05, 0.05, 0.92), true)
					draw_rect(Rect2(sp - Vector2(10, 6), Vector2(20, 12)), Color(1.0, 0.34, 0.20, 0.95), false, 1.8)
					draw_line(sp - Vector2(6, 3), sp + Vector2(6, 3), Color(1.0, 0.68, 0.22, 1.0), 2.0, true)
					draw_line(sp + Vector2(-6, 3), sp + Vector2(6, -3), Color(1.0, 0.68, 0.22, 1.0), 2.0, true)

		# Маркер игрока (белый шеврон с ободком)
		var ppos: Vector3 = owner_menu.call("_get_player_pos") + Vector3(0.0, 4.0, 0.0)
		if not cam.is_position_behind(ppos):
			var sp := cam.unproject_position(ppos)
			draw_circle(sp, 10.5, Color(0.04, 0.045, 0.06, 0.92))
			draw_circle(sp, 7.5, Color(0.96, 0.97, 0.99, 1.0))
			draw_arc(sp, 14.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.6), 1.6, true)

	func _color_for_type(t: String) -> Color:
		match t:
			"mission": return Color(0.96, 0.78, 0.24, 1.0)
			"police": return Color(0.26, 0.58, 0.96, 1.0)
			"robbery": return Color(0.90, 0.24, 0.24, 1.0)
			"sto": return Color(0.96, 0.62, 0.22, 1.0)
			"weapon": return Color(0.94, 0.94, 0.96, 1.0)
			"food": return Color(0.32, 0.82, 0.58, 1.0)
			_: return Color(0.76, 0.80, 0.86, 0.92)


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
		var knob_x := (w - r) if is_on else r
		draw_circle(Vector2(knob_x, r), r - 3.0, Color(0.97, 0.97, 0.99, 1.0))


class _SettingsPreviewCanvas extends Control:
	var preview_key: String = "reticle_style"

	func _draw() -> void:
		var vp := size
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.11, 0.11, 0.16, 0.88), true)
		draw_rect(Rect2(Vector2.ZERO, vp), Color(1.0, 1.0, 1.0, 0.16), false, 1.0)
		# Минималистичный схематичный городской силуэт (в духе превью на Фото 1)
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
				0: # Точка
					draw_circle(ctr, 3.0, Color(1, 1, 1, 0.95))
				1: # Крест
					draw_circle(ctr, 2.0, Color(1, 1, 1, 0.95))
					var dirs: Array[Vector2] = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
					for d: Vector2 in dirs:
						draw_line(ctr + d * 6.0, ctr + d * 14.0, Color(1, 1, 1, 0.92), 2.0)
				2: # Динамический
					draw_arc(ctr, 14.0, 0.0, TAU, 24, Color(1, 1, 1, 0.55), 1.5, true)
					draw_circle(ctr, 2.5, Color(0.95, 0.34, 0.50, 0.95))
				_: # Без прицела
					pass
		else:
			# Минималистичная иконка-индикатор для остальных опций
			draw_arc(ctr, 24.0, 0.0, TAU, 32, Color(0.95, 0.34, 0.50, 0.75), 2.0, true)
			draw_circle(ctr, 4.0, Color(1, 1, 1, 0.9))
