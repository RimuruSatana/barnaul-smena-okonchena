extends Node
## Единый кинематографический режиссёр кат-сцен GTA 6 («Барнаул: Смена окончена»).
## Обеспечивает:
##  - бесшовные Entry/Exit налёты и отлёты камеры без чёрных склеек,
##  - розовые неоновые титры глав GTA 6 («ГЛАВА I..V») с замедлением времени 0.35x,
##  - подключение всех 17 моделей персонажей Blender, 12 пропсов (в т.ч. на костях рук) и 158 анимаций,
##  - изоляцию зоны кат-сцены, удержание Space/Esc (1.0 с) для пропуска, жестикуляцию и живой взгляд.

signal cutscene_finished(cutscene_id: String)

const CutsceneGestureModScript := preload("res://scripts/cutscene_gesture_modifier.gd")
const CutsceneDataScript := preload("res://scripts/cutscene_scripts_data.gd")
const CharacterAssetLoaderScript := preload("res://scripts/character_asset_loader.gd")

const SKIP_HOLD_DURATION: float = 1.0
const BRIDGE_DECK_Y: float = 8.02
const BRIDGE_LANE_SOUTH_X: float = 316.8
const BRIDGE_LANE_NORTH_X: float = 323.15
const BRIDGE_TURN_CENTER_X: float = 319.90
const BRIDGE_TURN_RADIUS: float = 3.25

var _camera: Camera3D
var _prev_camera: Camera3D = null
var _is_playing: bool = false
var _current_id: String = ""
var _play_token: int = 0
var _skip_requested: bool = false
var _skip_hold_time: float = 0.0
var _test_skip_holding: bool = false

# Отладочный множитель времени для быстрых автотестов (в игре всегда 1.0)
var debug_time_scale: float = 1.0

var _spawned_actors: Array[Node3D] = []
var _actor_map: Dictionary = {} # id -> Node3D
var _spawned_props: Array[Node3D] = []
var _gesture_modifiers: Dictionary = {} # id -> CutsceneGestureModifier
var _isolated_records: Array[Dictionary] = []

var _finale_root: Node3D = null
var _finale_entities: Array[Node] = []
var _finale_prev_car: Node3D = null
var _finale_debug_state: Dictionary = {}

# Неоновый оверлей титров глав GTA 6
var _title_layer: CanvasLayer = null
var _title_root: Control = null
var _title_vignette: ColorRect = null
var _title_line: ColorRect = null
var _title_roman_lbl: Label = null
var _title_sub_lbl: Label = null
var _title_loc_lbl: Label = null
var _chapter_title_active: bool = false

var _cam_sway_time: float = 0.0
var _last_safe_cam_pos: Vector3 = Vector3.ZERO
var _has_last_cam_pos: bool = false
var _active_gaze_targets: Dictionary = {} # actor_id -> String|Vector3
var _saved_pre_beat_pos: Vector3 = Vector3.ZERO
var _restore_pos_after_beat: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_camera = Camera3D.new()
	_camera.name = "CutsceneCamera"
	_camera.fov = 50.0
	_camera.near = 0.08
	_camera.far = 1800.0
	_camera.current = false
	add_child(_camera)
	_build_chapter_title_overlay()


func _build_chapter_title_overlay() -> void:
	_title_layer = CanvasLayer.new()
	_title_layer.name = "GTA6ChapterTitleLayer"
	_title_layer.layer = 45
	add_child(_title_layer)

	_title_root = Control.new()
	_title_root.name = "ChapterTitleRoot"
	_title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_root.visible = false
	_title_root.modulate.a = 0.0
	_title_layer.add_child(_title_root)

	_title_vignette = ColorRect.new()
	_title_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_vignette.color = Color(0.18, 0.02, 0.12, 0.42)
	_title_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_root.add_child(_title_vignette)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.offset_left = -520.0
	vbox.offset_right = 520.0
	vbox.offset_top = -120.0
	vbox.offset_bottom = 120.0
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_root.add_child(vbox)

	_title_loc_lbl = Label.new()
	_title_loc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_loc_lbl.add_theme_font_size_override("font_size", 18)
	_title_loc_lbl.add_theme_color_override("font_color", Color(0.42, 0.92, 1.0, 0.92))
	_title_loc_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08, 0.85))
	_title_loc_lbl.add_theme_constant_override("outline_size", 3)
	_title_loc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title_loc_lbl)

	_title_roman_lbl = Label.new()
	_title_roman_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_roman_lbl.add_theme_font_size_override("font_size", 72)
	_title_roman_lbl.add_theme_color_override("font_color", Color(1.0, 0.24, 0.64, 1.0))
	_title_roman_lbl.add_theme_color_override("font_outline_color", Color(0.32, 0.02, 0.18, 0.95))
	_title_roman_lbl.add_theme_constant_override("outline_size", 8)
	_title_roman_lbl.add_theme_color_override("font_shadow_color", Color(1.0, 0.10, 0.55, 0.65))
	_title_roman_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_title_roman_lbl.add_theme_constant_override("shadow_offset_y", 5)
	_title_roman_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title_roman_lbl)

	_title_line = ColorRect.new()
	_title_line.custom_minimum_size = Vector2(440.0, 4.0)
	_title_line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title_line.color = Color(1.0, 0.34, 0.72, 0.95)
	_title_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title_line)

	_title_sub_lbl = Label.new()
	_title_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_sub_lbl.add_theme_font_size_override("font_size", 32)
	_title_sub_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.97, 0.98))
	_title_sub_lbl.add_theme_color_override("font_outline_color", Color(0.18, 0.02, 0.12, 0.90))
	_title_sub_lbl.add_theme_constant_override("outline_size", 5)
	_title_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title_sub_lbl)


func show_chapter_title(roman: String, subtitle: String, location_tag: String = "БАРНАУЛ • ОКТЯБРЬ 2006", duration: float = 3.6, use_slowmo: bool = true) -> void:
	## Показывает фирменный розовый неоновый титр главы GTA 6 с замедлением времени 0.35x.
	if not is_instance_valid(_title_root):
		return
	_chapter_title_active = true
	_title_loc_lbl.text = location_tag
	_title_roman_lbl.text = roman
	_title_sub_lbl.text = subtitle
	_title_root.visible = true
	_title_root.modulate.a = 0.0
	GameManager.chapter_title_requested.emit(roman, subtitle)

	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "wanted_star_bass", -4.5, 0.85)

	if DisplayServer.get_name() == "headless":
		_title_root.modulate.a = 1.0
		_title_root.visible = false
		_chapter_title_active = false
		return

	if use_slowmo:
		Engine.time_scale = 0.35

	var tw_in := create_tween()
	tw_in.set_ignore_time_scale(true)
	tw_in.tween_property(_title_root, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	var hold_t := maxf(1.2, duration - 1.15)
	var elapsed_real := 0.0
	while elapsed_real < hold_t and not _skip_requested:
		var dt_real := get_process_delta_time() / maxf(0.05, Engine.time_scale)
		await get_tree().process_frame
		elapsed_real += clampf(dt_real, 0.004, 0.05)

	var tw_out := create_tween()
	tw_out.set_ignore_time_scale(true)
	tw_out.tween_property(_title_root, "modulate:a", 0.0, 0.60).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw_out.finished

	_title_root.visible = false
	_chapter_title_active = false
	Engine.time_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if not _is_playing:
		return
	if event is InputEventKey:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_SPACE or kc == KEY_ESCAPE:
			# Блокируем прыжок/ручник/паузу на время кат-сцены; пропуск срабатывает по удержанию в _process
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _is_playing:
		_skip_hold_time = 0.0
		return
	var dt := delta * maxf(0.1, debug_time_scale)
	_cam_sway_time += dt
	var holding := _test_skip_holding \
		or Input.is_physical_key_pressed(KEY_SPACE) \
		or Input.is_physical_key_pressed(KEY_ESCAPE) \
		or Input.is_key_pressed(KEY_SPACE) \
		or Input.is_key_pressed(KEY_ESCAPE)
	_update_skip_hold(delta, holding)
	_update_live_gaze_targets()


func _update_skip_hold(delta: float, holding: bool) -> void:
	if holding:
		_skip_hold_time += delta
		if _skip_hold_time >= SKIP_HOLD_DURATION:
			_skip_hold_time = 0.0
			skip_cutscene()
	else:
		_skip_hold_time = maxf(0.0, _skip_hold_time - delta * 2.8)


func set_test_skip_holding(holding: bool) -> void:
	_test_skip_holding = holding


func get_skip_progress() -> float:
	if not _is_playing:
		return 0.0
	return clampf(_skip_hold_time / SKIP_HOLD_DURATION, 0.0, 1.0)


func is_playing() -> bool:
	return _is_playing


func get_finale_debug_state() -> Dictionary:
	return _finale_debug_state.duplicate(true)


func get_active_gesture_modifiers() -> Dictionary:
	return _gesture_modifiers.duplicate()


func skip_cutscene() -> void:
	if not _is_playing:
		return
	_skip_requested = true
	_skip_hold_time = 0.0
	_play_token += 1
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("stop_voice"):
		vm.call("stop_voice")
	_finish_cutscene()


func play_cutscene_by_id(cutscene_id: String) -> void:
	if cutscene_id == "cs_intro_tram" or cutscene_id == "cs_ch1_intro":
		await play_chapter_intro_cutscene(1)
		return
	if cutscene_id == "cs_ch2_intro":
		await play_chapter_intro_cutscene(2)
		return
	if cutscene_id == "cs_ch3_intro":
		await play_chapter_intro_cutscene(3)
		return
	if cutscene_id == "cs_ch4_intro":
		await play_chapter_intro_cutscene(4)
		return
	if cutscene_id == "cs_ch5_intro":
		await play_chapter_intro_cutscene(5)
		return
	if cutscene_id == "cs_8b":
		await play_finale_bridge_cutscene()
		return
	var data := _get_cutscene_data(cutscene_id)
	if data.is_empty():
		cutscene_finished.emit(cutscene_id)
		return
	var actors: Array = data.get("actors", [])
	var props: Array = data.get("props", [])
	var steps: Array = data.get("steps", [])
	var entry: Dictionary = data.get("entry", {})
	var zone_center: Vector3 = data.get("zone_center", _infer_zone_center(actors, entry))
	var zone_radius: float = float(data.get("zone_radius", 40.0))
	await play_cutscene(steps, cutscene_id, actors, props, entry, zone_center, zone_radius)


func play_cutscene(
	steps: Array,
	cutscene_id: String = "custom",
	actors: Array = [],
	props: Array = [],
	entry: Dictionary = {},
	zone_center: Vector3 = Vector3.ZERO,
	zone_radius: float = 40.0
) -> void:
	if _is_playing:
		var vm := get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("stop_voice"):
			vm.call("stop_voice")
		_finish_cutscene()

	_play_token += 1
	var token := _play_token
	_is_playing = true
	_skip_requested = false
	_skip_hold_time = 0.0
	_current_id = cutscene_id
	_has_last_cam_pos = false
	_active_gaze_targets.clear()

	_prev_camera = get_viewport().get_camera_3d()
	GameManager.in_cutscene = true
	GameManager.clear_interaction_prompts()

	# Если игрок приехал на триггер пешей диалоговой сцены в машине — аккуратно высаживаем его перед подходом
	if is_instance_valid(GameManager.current_car):
		var c := GameManager.current_car
		if c is RigidBody3D:
			(c as RigidBody3D).linear_velocity = Vector3.ZERO
			(c as RigidBody3D).angular_velocity = Vector3.ZERO
		if c is VehicleBody3D:
			(c as VehicleBody3D).engine_force = 0.0
			(c as VehicleBody3D).brake = 80.0
			(c as VehicleBody3D).steering = 0.0
		if not entry.is_empty() and is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("force_exit_car"):
			GameManager.player_node.call("force_exit_car")

	GameManager.cutscene_started.emit(cutscene_id)

	var effective_center := zone_center
	if effective_center == Vector3.ZERO:
		effective_center = _infer_zone_center(actors, entry)

	_spawn_cutscene_actors(actors)
	_spawn_cutscene_props(props)
	_isolate_cutscene_zone(effective_center, zone_radius, false)
	_attach_all_gesture_modifiers()

	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("set_cutscene_driven"):
		GameManager.player_node.call("set_cutscene_driven", true, true)

	if is_instance_valid(_prev_camera) and _prev_camera != _camera:
		_camera.global_transform = _prev_camera.global_transform
		_camera.fov = _prev_camera.fov
	_camera.current = true

	# Бесшовный GTA 6 Entry-перелёт камеры из игровой позиции в первый план кат-сцены
	if DisplayServer.get_name() != "headless" and is_instance_valid(_prev_camera):
		var first_cam_pos := Vector3.ZERO
		var first_look_pos := Vector3.ZERO
		var first_fov := 50.0
		if not entry.is_empty() and entry.has("cam_from"):
			first_cam_pos = entry["cam_from"] as Vector3
			first_look_pos = entry.get("look_from", effective_center + Vector3(0.0, 1.45, 0.0)) as Vector3
			first_fov = float(entry.get("fov", 50.0))
		elif not steps.is_empty() and steps[0] is Dictionary:
			var st0 := steps[0] as Dictionary
			if st0.has("sub_shots") and not (st0["sub_shots"] as Array).is_empty():
				var sh0 := (st0["sub_shots"] as Array)[0] as Dictionary
				first_cam_pos = sh0.get("cam_from", Vector3.ZERO) as Vector3
				first_look_pos = sh0.get("look_from", sh0.get("look_at", effective_center)) as Vector3
				first_fov = float(sh0.get("fov", 50.0))
			elif st0.has("cam_from"):
				first_cam_pos = st0["cam_from"] as Vector3
				first_look_pos = st0.get("look_from", st0.get("look_at", effective_center)) as Vector3
				first_fov = float(st0.get("fov", 50.0))
		if first_cam_pos != Vector3.ZERO and _camera.global_position.distance_to(first_cam_pos) <= 45.0:
			await _run_seamless_entry_swoop(first_cam_pos, first_look_pos, first_fov, 0.85, token)

	# Естественный подход Олега к точке диалога на установочном плане
	if not entry.is_empty():
		await _run_player_approach(entry, token)

	for step_var in steps:
		if not _is_playing or _play_token != token or _skip_requested:
			break
		if typeof(step_var) != TYPE_DICTIONARY:
			continue
		await _run_step(step_var as Dictionary, token)

	# Бесшовный GTA 6 Exit-отлёт камеры обратно за спину активного героя
	if _play_token == token and _is_playing and not _skip_requested and DisplayServer.get_name() != "headless":
		await _run_seamless_exit_swoop(0.68, token)

	if _play_token == token and _is_playing:
		_finish_cutscene()


func _run_seamless_entry_swoop(target_pos: Vector3, target_look: Vector3, target_fov: float, dur: float, token: int) -> void:
	if not is_instance_valid(_camera):
		return
	var start_pos := _camera.global_position
	var start_look := start_pos - _camera.global_transform.basis.z * 8.0
	var start_fov := _camera.fov
	var elapsed := 0.0
	while elapsed < dur:
		if not _is_playing or _play_token != token or _skip_requested:
			return
		var dt := clampf(get_process_delta_time(), 0.002, 0.05) * maxf(0.1, debug_time_scale)
		var t := clampf(elapsed / maxf(0.05, dur), 0.0, 1.0)
		var st := t * t * (3.0 - 2.0 * t)
		var pos := start_pos.lerp(target_pos, st)
		var lk := start_look.lerp(target_look, st)
		_apply_camera_pose(pos, lk, lerpf(start_fov, target_fov, st), 0.006, elapsed <= 0.001, dt, true)
		await get_tree().process_frame
		elapsed += dt


func _run_seamless_exit_swoop(dur: float, token: int) -> void:
	if not is_instance_valid(_camera):
		return
	var dst_cam: Camera3D = null
	if is_instance_valid(GameManager.current_car):
		dst_cam = GameManager.current_car.get_node_or_null("CarCamPivot/SpringArm3D/Camera3D") as Camera3D
	elif is_instance_valid(GameManager.player_node):
		dst_cam = GameManager.player_node.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if not is_instance_valid(dst_cam):
		return
	var start_pos := _camera.global_position
	var start_look := start_pos - _camera.global_transform.basis.z * 8.0
	var start_fov := _camera.fov
	var dst_pos := dst_cam.global_position
	var dst_look := dst_pos - dst_cam.global_transform.basis.z * 8.0
	if start_pos.distance_to(dst_pos) > 55.0:
		return
	var elapsed := 0.0
	while elapsed < dur:
		if not _is_playing or _play_token != token or _skip_requested:
			return
		var dt := clampf(get_process_delta_time(), 0.002, 0.05) * maxf(0.1, debug_time_scale)
		var t := clampf(elapsed / maxf(0.05, dur), 0.0, 1.0)
		var st := t * t * (3.0 - 2.0 * t)
		var pos := start_pos.lerp(dst_pos, st)
		var lk := start_look.lerp(dst_look, st)
		_apply_camera_pose(pos, lk, lerpf(start_fov, dst_cam.fov, st), 0.004, false, dt, false)
		await get_tree().process_frame
		elapsed += dt


# ==============================================================================
# ЕСТЕСТВЕННЫЙ ПОДХОД ОЛЕГА К СОБЕСЕДНИКУ
# ==============================================================================
func _run_player_approach(entry: Dictionary, token: int) -> void:
	var player := GameManager.player_node
	var total_dur: float = maxf(0.65, float(entry.get("duration", 1.25)))
	var stand_pos: Vector3 = entry.get("player_stand", Vector3.ZERO)
	var fallback_start: Vector3 = entry.get("player_start", stand_pos)
	var face_pos: Vector3 = entry.get("player_face", stand_pos + Vector3(0.0, 0.0, -2.0))

	var cam_from: Vector3 = entry.get("cam_from", stand_pos + Vector3(3.5, 2.4, 4.5))
	var cam_to: Vector3 = entry.get("cam_to", cam_from)
	var look_from: Vector3 = entry.get("look_from", stand_pos + Vector3(0.0, 1.45, 0.0))
	var look_to: Vector3 = entry.get("look_to", face_pos.lerp(stand_pos, 0.5) + Vector3(0.0, 1.45, 0.0))
	var fov_val: float = float(entry.get("fov", 50.0))

	# Применяем живые начальные жесты ожидающим актёрам и наводим их взгляд на подходящего Олега
	var init_gestures: Dictionary = entry.get("actor_gestures", {})
	for aid_var in _actor_map.keys():
		var aid := str(aid_var)
		if aid == "player":
			continue
		var raw_mod: Variant = _gesture_modifiers.get(aid, null)
		if is_instance_valid(raw_mod):
			var mod := raw_mod as CutsceneGestureModScript
			var gmode := str(init_gestures.get(aid, "idle_alive"))
			mod.configure(gmode, false, stand_pos + Vector3(0.0, 1.56, 0.0), true)
			_active_gaze_targets[aid] = "player"

	var start_pos := _snap_pos_to_ground(fallback_start)
	stand_pos = _snap_pos_to_ground(stand_pos)

	if is_instance_valid(player):
		var cur_p := player.global_position
		var dist_to_stand := Vector2(cur_p.x - stand_pos.x, cur_p.z - stand_pos.z).length()
		if dist_to_stand >= 1.35 and dist_to_stand <= 6.2 and _is_walk_path_clear(cur_p, stand_pos):
			start_pos = _snap_pos_to_ground(cur_p)
		elif dist_to_stand < 1.35 and dist_to_stand > 0.25 and _is_walk_path_clear(cur_p, stand_pos):
			start_pos = _snap_pos_to_ground(cur_p)
		player.global_position = start_pos
		var vr := player.get_node_or_null("VisualRoot") as Node3D
		if is_instance_valid(vr):
			vr.position = Vector3.ZERO
			vr.rotation.x = 0.0
			vr.rotation.z = 0.0
		if start_pos.distance_squared_to(stand_pos) > 0.09 and player.has_method("cutscene_face_point"):
			player.call("cutscene_face_point", stand_pos, 1.0)
		elif player.has_method("cutscene_face_point"):
			player.call("cutscene_face_point", face_pos, 1.0)

		var raw_pmod: Variant = _gesture_modifiers.get("player", null)
		if is_instance_valid(raw_pmod):
			var pmod := raw_pmod as CutsceneGestureModScript
			pmod.configure("idle_alive", false, face_pos + Vector3(0.0, 1.56, 0.0), true, 0.55)
			_active_gaze_targets["player"] = face_pos + Vector3(0.0, 1.56, 0.0)

	_has_last_cam_pos = false
	var walk_dist := Vector2(start_pos.x - stand_pos.x, start_pos.z - stand_pos.z).length()
	var walk_frac := 0.78 if walk_dist > 0.45 else 0.35
	var walk_dur := total_dur * walk_frac
	var stopped_anim := false
	var step_sfx_timer := 0.22

	if is_instance_valid(player) and walk_dist > 0.35 and player.has_method("cutscene_play_anim"):
		player.call("cutscene_play_anim", "Walk", 0.16, 1.05)
	elif is_instance_valid(player) and player.has_method("cutscene_play_anim"):
		player.call("cutscene_play_anim", "Idle", 0.18, 1.0)

	var elapsed := 0.0
	while elapsed < total_dur:
		if not _is_playing or _play_token != token or _skip_requested:
			return
		var dt := get_process_delta_time() * maxf(0.1, debug_time_scale)
		var t_all := clampf(elapsed / total_dur, 0.0, 1.0)
		var st_cam := t_all * t_all * (3.0 - 2.0 * t_all)
		var cpos := cam_from.lerp(cam_to, st_cam)
		var lpos := look_from.lerp(look_to, st_cam)
		_apply_camera_pose(cpos, lpos, fov_val, 0.016, false, dt)

		if is_instance_valid(player):
			if elapsed < walk_dur and walk_dist > 0.35:
				var wt := clampf(elapsed / maxf(0.05, walk_dur), 0.0, 1.0)
				# Плавное замедление перед остановкой
				var ease_w := 1.0 - pow(1.0 - wt, 1.65)
				var next_p := start_pos.lerp(stand_pos, ease_w)
				next_p.y = lerpf(start_pos.y, stand_pos.y, ease_w)
				player.global_position = next_p
				if wt < 0.72:
					player.call("cutscene_face_point", stand_pos, clampf(dt * 9.0, 0.0, 1.0))
				else:
					player.call("cutscene_face_point", face_pos, clampf(dt * 8.5, 0.0, 1.0))
				step_sfx_timer -= dt
				if step_sfx_timer <= 0.0:
					step_sfx_timer = 0.45
					var vm := get_node_or_null("/root/VoiceManager")
					if vm != null and vm.has_method("play_sfx_3d"):
						vm.call("play_sfx_3d", "footstep_asphalt", next_p, -14.0, randf_range(0.94, 1.06))
			else:
				player.global_position = stand_pos
				if not stopped_anim:
					stopped_anim = true
					if walk_dist > 0.45 and player.has_method("cutscene_play_anim"):
						player.call("cutscene_play_anim", "Walk_Stop", 0.14, 1.0)
				elif elapsed > walk_dur + 0.24 and player.has_method("cutscene_play_anim"):
					player.call("cutscene_play_anim", "Idle", 0.20, 1.0)
				if player.has_method("cutscene_face_point"):
					player.call("cutscene_face_point", face_pos, clampf(dt * 11.0, 0.0, 1.0))

		await get_tree().process_frame
		elapsed += dt

	if is_instance_valid(player):
		player.global_position = stand_pos
		if player.has_method("cutscene_face_point"):
			player.call("cutscene_face_point", face_pos, 1.0)
		if player.has_method("cutscene_play_anim"):
			player.call("cutscene_play_anim", "Idle", 0.20, 1.0)


# ==============================================================================
# GTA 6 ВСТУПИТЕЛЬНЫЕ КАТ-СЦЕНЫ ГЛАВ I–V (БЕЗ ТРАМВАЕВ, С НЕОНОВЫМИ ТИТРАМИ)
# ==============================================================================
const CHAPTER_INTROS := {
	1: {
		"id": "cs_ch1_intro",
		"roman": "ГЛАВА I",
		"subtitle": "ПОСЛЕДНЯЯ СМЕНА",
		"loc": "ЗАВОД «БАРНАУЛМАШ» • ПРОМЗОНА • ЗАКАТ",
		"poi": "oleg_spawn",
		"track": "prologue",
		"drop_track": "starting_from_zero",
		"hero": "oleg",
		"player_anim": "Idle_Tired",
		"player_prop": "folder_docs",
		"gazelle_wipe": true,
		"actors": [
			{"id": "semyonych", "npc_id": "semyonych", "name": "Семёныч", "offset": Vector3(2.4, 0.0, -2.0), "anim": "Hold_Paper_Fidget"},
		],
		"lines": [
			{"spk": "Семёныч", "txt": "Всё, Олег... Свет в третьем цехе отрубили. Московские закрыли завод. Сказали — логистика тут будет."},
			{"spk": "Олег", "txt": "Три месяца в долг, Семёныч. Мне за съём на Потоке завтра нечем платить. Где деньги?"},
			{"spk": "Семёныч", "txt": "Какие деньги... Артур Белов — Силикон — уже свою охрану у ворот поставил. Не лезь туда, Олежа. Смена окончена."},
			{"spk": "Олег", "txt": "Они так думают."},
		],
	},
	2: {
		"id": "cs_ch2_intro",
		"roman": "ГЛАВА II",
		"subtitle": "ГОРЯЧИЙ АСФАЛЬТ",
		"loc": "ПАРКОВКА ТРЦ «ГАЛАКТИКА» • НОЧНОЙ БАРНАУЛ",
		"poi": "mall_galaxy",
		"track": "party_down",
		"drop_track": "party_hard",
		"hero": "alya",
		"player_anim": "Sit_Hood_Relaxed",
		"player_prop": "keys",
		"actors": [
			{"id": "oleg_partner", "npc_id": "oleg", "name": "Олег", "offset": Vector3(-2.1, 0.0, -1.6), "anim": "Lean_Car_Door"},
		],
		"lines": [
			{"spk": "Аля", "txt": "Гляди, Олежа. Сверху — семьям скидки на кроссовки. А в подвале Силикон каждую неделю три ляма наличкой прокручивает. Без охраны. Почти."},
			{"spk": "Олег", "txt": "«Почти» — это сколько стволов на квадратный метр?"},
			{"spk": "Аля", "txt": "Нам хватит моей правой ноги на педали и твоей дурной башки. Садись, заводчанин, пока не протухли!"},
		],
	},
	3: {
		"id": "cs_ch3_intro",
		"roman": "ГЛАВА III",
		"subtitle": "ЧЁРНЫЙ ТРАФИК",
		"loc": "ДВОР НА ПОТОКЕ • УТРО ПОСЛЕ ПОЖАРА",
		"poi": "oleg_yard",
		"track": "nights_coming",
		"drop_track": "pusher",
		"hero": "oleg",
		"player_anim": "Kneel_Inspect_Debris",
		"player_prop": "hat_cap_kolya",
		"actors": [
			{"id": "alya_partner", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.9, 0.0, -1.4), "anim": "Idle_Alya"},
			{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "offset": Vector3(-2.3, 0.0, -1.8), "anim": "Wipe_Hands_Rag"},
		],
		"lines": [
			{"spk": "Валерчик", "txt": "Хром в три ночи залетел с канистрами. Колю скрутили, кинули в багажник и на промбазу увезли. Сказали — не вернёшься с деньгами до вечера, по кускам соберёшь."},
			{"spk": "Олег", "txt": "Валер. Ключи от джипа. И всё, что есть тяжёлого."},
			{"spk": "Аля", "txt": "Без «по-тихому» на этот раз, да?"},
			{"spk": "Олег", "txt": "Без. Выжигаем всю их базу."},
		],
	},
	4: {
		"id": "cs_ch4_intro",
		"roman": "ГЛАВА IV",
		"subtitle": "ОСАДА ЦЕНТРА",
		"loc": "ВЕРАНДА «ГРИЛЬНИЦЫ» • ЦЕНТР БАРНАУЛА",
		"poi": "grilnitsa",
		"track": "checked_in",
		"drop_track": "my_only_vice",
		"hero": "oleg",
		"player_anim": "Talk_CrossedArms",
		"player_prop": "folder_docs",
		"actors": [
			{"id": "shchukin", "npc_id": "shchukin_suit", "name": "Майор Щукин", "offset": Vector3(2.8, 0.0, -2.5), "anim": "Sit_Stir_Coffee"},
			{"id": "alya_ch4", "npc_id": "alya", "name": "Аля", "offset": Vector3(-1.8, 0.0, -1.4), "anim": "Talk_CrossedArms"},
		],
		"lines": [
			{"spk": "Щукин", "txt": "Силикон начал палить из автоматов посреди дня. В Москве это называют «неуправляемой ситуацией». Закроете его конторы в Центре — ваши дела с базы МВД исчезнут к утру."},
			{"spk": "Аля", "txt": "И сколько стоит такая доброта, товарищ майор?"},
			{"spk": "Щукин", "txt": "Просто оставьте его сейфы мне. А за себя — берите наличку. Неделя у вас, пока он не вывез золото на виллу. Приятного аппетита."},
		],
	},
	5: {
		"id": "cs_ch5_intro",
		"roman": "ГЛАВА V",
		"subtitle": "СМЕНА ОКОНЧЕНА",
		"loc": "НАГОРНЫЙ ПАРК • НАД ОБЬЮ • ЗАКАТ",
		"poi": "nagorny",
		"track": "la_mano_de_la_suerte",
		"drop_track": "flower_in_hurricane",
		"hero": "oleg",
		"player_anim": "Stand_Side_By_Side_Lookout",
		"player_prop": "keys",
		"actors": [
			{"id": "alya_final", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.5, 0.0, -0.7), "anim": "Stand_Side_By_Side_Lookout"},
		],
		"lines": [
			{"spk": "Олег", "txt": "Завтра в шесть утра Щукин садится на чартер в Аэропорту. С деньгами всего города и ордерами на наши головы."},
			{"spk": "Аля", "txt": "У нас две обоймы, пробитый бампер и весь ОМОН города на ушах. Звучит как отличный план на утро, Соколов."},
			{"spk": "Олег", "txt": "Пристегнись, Громова. Домой выезжаем по Новому мосту. На ту сторону."},
		],
	},
}


func play_story_beat(
	beat_id: String,
	anchor: Vector3,
	actor_specs: Array,
	lines: Array,
	player_anim: String = "Idle",
	player_prop: String = "",
	music_track: String = "",
	music_var: String = "FILTERED_CUTSCENE",
	remote_scene: bool = false
) -> void:
	## Универсальный бесшовный режиссёр сюжетных бит-сцен (Entry / Mid / Outro) для всех 40 миссий:
	## реальные Blender-модели (17), пропсы в руках (12), анимации (158), живая «восьмёрка» камер и Entry/Exit налёт.
	if _is_playing:
		_finish_cutscene()
	_play_token += 1
	var token := _play_token
	_is_playing = true
	_skip_requested = false
	_skip_hold_time = 0.0
	_current_id = beat_id
	_has_last_cam_pos = false
	_active_gaze_targets.clear()
	_restore_pos_after_beat = false
	_prev_camera = get_viewport().get_camera_3d()

	GameManager.in_cutscene = true
	GameManager.clear_interaction_prompts()
	GameManager.cutscene_started.emit(beat_id)

	var player := GameManager.player_node
	if is_instance_valid(player):
		if remote_scene:
			_saved_pre_beat_pos = player.global_position
			_restore_pos_after_beat = true
		if player.has_method("force_exit_car") and bool(player.get("is_in_car")):
			player.call("force_exit_car")
			if remote_scene:
				_saved_pre_beat_pos = player.global_position

	var safe_anchor := _snap_pos_to_ground(anchor)
	if not remote_scene and is_instance_valid(player):
		safe_anchor = _resolve_safe_beat_anchor(safe_anchor, player)
	if safe_anchor.y > -20.0:
		var world_n := _get_world()
		if is_instance_valid(world_n) and world_n.has_method("get_clear_surface_pos"):
			safe_anchor = _snap_pos_to_ground(world_n.call("get_clear_surface_pos", safe_anchor, 3.0) as Vector3)
	_isolate_cutscene_zone(safe_anchor, 36.0, false)

	if music_track != "":
		var mmus := get_node_or_null("/root/MusicManager")
		if mmus != null and mmus.has_method("set_mission_music"):
			mmus.call("set_mission_music", music_track, music_var, 0.7)

	if is_instance_valid(player):
		if remote_scene:
			player.visible = false
		else:
			_ground_and_reset_player_for_cutscene(player, safe_anchor)
			if player.has_method("set_cutscene_driven"):
				player.call("set_cutscene_driven", true, true)
			if player_anim != "" and player.has_method("cutscene_play_anim"):
				player.call("cutscene_play_anim", player_anim, 0.14, 1.0)
			if player_prop != "" and player.has_method("get_cutscene_skeleton"):
				var pskel := player.call("get_cutscene_skeleton") as Skeleton3D
				if pskel != null:
					var pnode := CharacterAssetLoaderScript.attach_prop_to_bone(pskel, "Hand_R", player_prop)
					if pnode != null:
						_spawned_props.append(pnode)

	var normalized_actors: Array = []
	for spec_v in actor_specs:
		if not (spec_v is Dictionary):
			continue
		var s: Dictionary = spec_v
		var raw_ap: Vector3 = s.get("pos", safe_anchor + (s.get("offset", Vector3(2.2, 0.0, -1.8)) as Vector3))
		normalized_actors.append({
			"id": str(s.get("id", "actor_%d" % normalized_actors.size())),
			"kind": str(s.get("kind", "quest")),
			"npc_id": str(s.get("npc_id", "kolya")),
			"enemy_type": str(s.get("enemy_type", "bandit")),
			"name": str(s.get("name", "Собеседник")),
			"pos": _snap_pos_to_ground(raw_ap),
			"look_at": s.get("look_at", safe_anchor),
			"init_anim": str(s.get("anim", "Talk_Calm")),
		})
	_spawn_cutscene_actors(normalized_actors)
	if is_instance_valid(player) and not _spawned_actors.is_empty() and player.has_method("cutscene_face_point"):
		player.call("cutscene_face_point", _spawned_actors[0].global_position, 1.0)
	_attach_all_gesture_modifiers()

	# Навешиваем пропсы на руки актёрам, если заданы в actor_specs
	for spec_v in actor_specs:
		if spec_v is Dictionary and str((spec_v as Dictionary).get("prop", "")) != "":
			var aid := str((spec_v as Dictionary).get("id", ""))
			var anode := _actor_map.get(aid, null) as Node3D
			if is_instance_valid(anode):
				var skel := anode.find_child("Skeleton3D", true, false) as Skeleton3D
				if skel != null:
					var pn := CharacterAssetLoaderScript.attach_prop_to_bone(skel, "Hand_R", str((spec_v as Dictionary)["prop"]))
					if pn != null:
						_spawned_props.append(pn)

	if is_instance_valid(_prev_camera) and _prev_camera != _camera:
		_camera.global_transform = _prev_camera.global_transform
		_camera.fov = _prev_camera.fov
	_camera.current = true

	var vm := get_node_or_null("/root/VoiceManager")
	if DisplayServer.get_name() != "headless":
		var first_cam := safe_anchor + Vector3(-2.6, 1.72, 3.1)
		var first_look := safe_anchor + Vector3(0.4, 1.48, -0.4)
		await _run_seamless_entry_swoop(first_cam, first_look, 46.0, 0.72, token)
		for idx in range(lines.size()):
			if _skip_requested or _play_token != token:
				break
			var ln: Dictionary = lines[idx]
			if vm != null:
				vm.emit_signal("subtitle_changed", str(ln.get("spk", "")), str(ln.get("txt", "")), true)
			if ln.has("player_anim") and is_instance_valid(player) and player.has_method("cutscene_play_anim"):
				player.call("cutscene_play_anim", str(ln["player_anim"]), 0.14, 1.0)
			if ln.has("actor_anim") and ln.has("actor_id"):
				var an := _actor_map.get(str(ln["actor_id"]), null) as Node3D
				if is_instance_valid(an) and an.has_method("play_anim"):
					an.call("play_anim", str(ln["actor_anim"]), 0.14, 1.0)
			var dur := float(ln.get("dur", 2.9))
			var c_a := safe_anchor + (Vector3(-2.4, 1.66, 2.7) if idx % 2 == 0 else Vector3(2.8, 1.62, 2.3))
			var c_b := safe_anchor + (Vector3(-1.9, 1.60, 2.2) if idx % 2 == 0 else Vector3(2.1, 1.56, 1.8))
			await _tween_camera_shot(c_a, c_b, first_look, first_look + Vector3(0.0, 0.04, -0.2), dur, token, 45.0, 41.0)
		if vm != null:
			vm.emit_signal("subtitle_changed", "", "", false)
		if not _skip_requested and _play_token == token:
			await _run_seamless_exit_swoop(0.62, token)
	else:
		await get_tree().process_frame

	if _play_token == token and _is_playing:
		_finish_cutscene()


func play_chapter_intro_cutscene(chapter_num: int) -> void:
	## Полноценное вступление главы GTA 6 (Главы I–V): пролёт камеры -> живая сценка с 17 моделями/пропсами ->
	## розовый неоновый титр главы в замедлении 0.35x + музыкальный дроп -> бесшовный переход в геймплей!
	var ch := clampi(chapter_num, 1, 5)
	var cfg: Dictionary = CHAPTER_INTROS.get(ch, CHAPTER_INTROS[1])
	var cs_id := str(cfg["id"])

	if _is_playing:
		var vm_old := get_node_or_null("/root/VoiceManager")
		if vm_old != null and vm_old.has_method("stop_voice"):
			vm_old.call("stop_voice")
		_finish_cutscene()

	_play_token += 1
	var token := _play_token
	_is_playing = true
	_skip_requested = false
	_skip_hold_time = 0.0
	_current_id = cs_id
	_has_last_cam_pos = false
	_active_gaze_targets.clear()
	_prev_camera = get_viewport().get_camera_3d()

	GameManager.in_cutscene = true
	GameManager.clear_interaction_prompts()
	GameManager.cutscene_started.emit(cs_id)

	var player := GameManager.player_node
	if is_instance_valid(player) and player.has_method("force_exit_car") and bool(player.get("is_in_car")):
		player.call("force_exit_car")

	var poi_key := str(cfg["poi"])
	var anchor: Vector3 = BarnaulMapLayout.POIS.get(poi_key, BarnaulMapLayout.POIS["oleg_spawn"])
	var world_n := _get_world()
	if is_instance_valid(world_n) and world_n.has_method("get_clear_surface_pos") and anchor.y > -20.0:
		anchor = world_n.call("get_clear_surface_pos", anchor, 3.0) as Vector3
	anchor = _snap_pos_to_ground(anchor)
	if is_instance_valid(player):
		anchor = _resolve_safe_beat_anchor(anchor, player)
		if is_instance_valid(world_n) and world_n.has_method("get_clear_surface_pos") and anchor.y > -20.0:
			anchor = _snap_pos_to_ground(world_n.call("get_clear_surface_pos", anchor, 2.8) as Vector3)
	_isolate_cutscene_zone(anchor, 45.0, false)

	# Переключаем музыку в приглушённый кат-сценовый фильтр GTA 6
	var mmus := get_node_or_null("/root/MusicManager")
	if mmus != null and mmus.has_method("set_mission_music"):
		mmus.call("set_mission_music", str(cfg["track"]), "FILTERED_CUTSCENE", 0.8)

	# Позиционируем активного героя строго на земле и спавним актёров сцены
	if is_instance_valid(player):
		_ground_and_reset_player_for_cutscene(player, anchor)
		if player.has_method("set_cutscene_driven"):
			player.call("set_cutscene_driven", true, true)
		if player.has_method("cutscene_play_anim"):
			player.call("cutscene_play_anim", str(cfg["player_anim"]), 0.14, 1.0)
		var p_prop := str(cfg.get("player_prop", ""))
		if p_prop != "" and player.has_method("get_cutscene_skeleton"):
			var pskel := player.call("get_cutscene_skeleton") as Skeleton3D
			if pskel != null:
				var pnode := CharacterAssetLoaderScript.attach_prop_to_bone(pskel, "Hand_R", p_prop)
				if pnode != null:
					_spawned_props.append(pnode)

	var actor_defs: Array = []
	for ad_var in (cfg.get("actors", []) as Array):
		var ad: Dictionary = ad_var
		actor_defs.append({
			"id": str(ad["id"]),
			"kind": "quest",
			"npc_id": str(ad["npc_id"]),
			"name": str(ad["name"]),
			"pos": _snap_pos_to_ground(anchor + (ad["offset"] as Vector3)),
			"look_at": anchor,
			"init_anim": str(ad.get("anim", "Idle")),
		})
	_spawn_cutscene_actors(actor_defs)
	if is_instance_valid(player) and not _spawned_actors.is_empty() and player.has_method("cutscene_face_point"):
		player.call("cutscene_face_point", _spawned_actors[0].global_position, 1.0)
	_attach_all_gesture_modifiers()

	_camera.current = true
	_camera.fov = 56.0
	var vm := get_node_or_null("/root/VoiceManager")

	if DisplayServer.get_name() != "headless":
		# Кадр 1: Широкий кинематографичный пролёт над районом Барнаула к точке начала главы
		await _tween_camera_shot(
			anchor + Vector3(18.0, 14.0, 22.0),
			anchor + Vector3(4.5, 2.2, 5.2),
			anchor + Vector3(0.0, 2.0, -4.0),
			anchor + Vector3(0.4, 1.45, 0.0),
			2.6, token, 58.0, 46.0
		)

		# Кадры 2–3: Реплики диалога с живой сменой ракурсов (восьмёрка)
		var lines: Array = cfg.get("lines", [])
		for idx in range(lines.size()):
			if _skip_requested or _play_token != token:
				break
			var ln: Dictionary = lines[idx]
			if vm != null:
				vm.emit_signal("subtitle_changed", str(ln["spk"]), str(ln["txt"]), true)
			var c_a := anchor + (Vector3(-2.4, 1.65, 2.8) if idx % 2 == 0 else Vector3(2.6, 1.60, 2.4))
			var c_b := anchor + (Vector3(-1.8, 1.58, 2.2) if idx % 2 == 0 else Vector3(1.9, 1.56, 1.9))
			await _tween_camera_shot(c_a, c_b, anchor + Vector3(0.0, 1.48, 0.0), anchor + Vector3(0.2, 1.48, -0.3), 3.1, token, 44.0, 40.0)

		if vm != null:
			vm.emit_signal("subtitle_changed", "", "", false)

		# Кадр 4: Музыкальный FULL_DROP + Розовый неоновый титр главы GTA 6 в 0.35x slow-mo!
		if not _skip_requested and _play_token == token:
			if mmus != null and mmus.has_method("set_mission_music"):
				mmus.call("set_mission_music", str(cfg["drop_track"]), "FULL_DROP", 0.45)
			await show_chapter_title(str(cfg["roman"]), str(cfg["subtitle"]), str(cfg["loc"]), 3.4, true)

		# Кадр 5: Бесшовный наезд камеры обратно за плечо героя
		if not _skip_requested and _play_token == token:
			await _run_seamless_exit_swoop(0.75, token)
	else:
		await get_tree().process_frame
		await show_chapter_title(str(cfg["roman"]), str(cfg["subtitle"]), str(cfg["loc"]), 0.2, false)
		await get_tree().process_frame

	if _play_token == token and _is_playing:
		_finish_cutscene()


# ==============================================================================
# КИНЕМАТОГРАФИЧНЫЙ ФИНАЛ НА НОВОМ МОСТУ (cs_8b)
# ==============================================================================
func play_finale_bridge_cutscene() -> void:
	## Полноценный динамический финал на Новом мосту через Обь:
	##  - Белая ВАЗ-2109 РЕАЛЬНО едет по правой полосе моста (крутятся колёса, звук мотора, ветра и Оби, finale_theme)
	##  - В салоне Олег за рулём (руки на руле, взгляды на Колю) и Дядя Коля на переднем пассажирском кресле с жестикуляцией
	##  - Позади преследуют 2 экипажа ДПС с включёнными мигалками и сиренами
	##  - В кульминационный момент полиция выключает мигалки/сирены, плавно тормозит и аккуратно разворачивается на мосту обратно в Барнаул!
	if _is_playing:
		var vm_old := get_node_or_null("/root/VoiceManager")
		if vm_old != null and vm_old.has_method("stop_voice"):
			vm_old.call("stop_voice")
		_finish_cutscene()

	_play_token += 1
	var token := _play_token
	_is_playing = true
	_skip_requested = false
	_skip_hold_time = 0.0
	_current_id = "cs_8b"
	_has_last_cam_pos = false
	_active_gaze_targets.clear()

	_finale_debug_state = {
		"started": true,
		"completed": false,
		"hero_start_pos": Vector3.ZERO,
		"hero_end_pos": Vector3.ZERO,
		"hero_distance_z": 0.0,
		"hero_min_y": 999.0,
		"hero_max_y": -999.0,
		"hero_wheel_spin_frames": 0,
		"oleg_seated": false,
		"kolya_seated": false,
		"oleg_gesture_attached": false,
		"kolya_gesture_attached": false,
		"dps_sirens_started_on": false,
		"dps_sirens_turned_off": false,
		"dps_uturn_completed": false,
		"dps_min_x": 999.0,
		"dps_max_x": -999.0,
		"dps1_final_yaw": 0.0,
		"dps2_final_yaw": 0.0,
		"shots_visited": [],
	}

	_prev_camera = get_viewport().get_camera_3d()
	_finale_prev_car = GameManager.current_car if is_instance_valid(GameManager.current_car) else null

	GameManager.in_cutscene = true
	GameManager.clear_interaction_prompts()

	# Аккуратно высаживаем Олега из машины прибытия, чтобы посадить в постановочную белую ВАЗ-2109
	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("force_exit_car"):
		GameManager.player_node.call("force_exit_car")
	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("set_cutscene_driven"):
		GameManager.player_node.call("set_cutscene_driven", true, true)

	GameManager.cutscene_started.emit("cs_8b")

	# Изолируем весь Новый мост от случайного трафика, машин прибытия и обычной полиции
	_isolate_cutscene_zone(Vector3(320.0, 8.0, 820.0), 310.0, true)

	var world := _get_world()
	if world == null:
		_finish_cutscene()
		return

	_cleanup_finale_entities()
	_finale_root = Node3D.new()
	_finale_root.name = "FinaleBridgeStage"
	world.add_child(_finale_root)
	_finale_entities.append(_finale_root)

	# 1. Спавним постановочную белую ВАЗ-2109 (прозрачные стёкла, фары, колёса ровно на асфальте моста)
	var car_2109_pk := load("res://scenes/entities/car_2109.tscn") as PackedScene
	var car_dps_pk := load("res://scenes/entities/car_dps.tscn") as PackedScene
	var npc_quest_pk := load("res://scenes/entities/npc_quest.tscn") as PackedScene
	if car_2109_pk == null or car_dps_pk == null or npc_quest_pk == null:
		_finish_cutscene()
		return

	var hero_car := car_2109_pk.instantiate() as Node3D
	hero_car.name = "FinaleHeroVaz2109"
	hero_car.set("is_player_home_car", false)
	hero_car.set("default_paint_color", Color(0.90, 0.90, 0.88))
	_finale_root.add_child(hero_car)
	_finale_entities.append(hero_car)
	if hero_car.has_method("_apply_paint_color"):
		hero_car.call("_apply_paint_color", Color(0.90, 0.90, 0.88))
	if hero_car.has_method("set_cutscene_controlled"):
		hero_car.call("set_cutscene_controlled", true)
	if hero_car.has_method("set_cutscene_clear_glass"):
		hero_car.call("set_cutscene_clear_glass", 0.16)
	if hero_car.has_method("set_cutscene_headlights"):
		hero_car.call("set_cutscene_headlights", true)
	if hero_car.has_method("set_cutscene_taillights"):
		hero_car.call("set_cutscene_taillights", false)

	var hero_z: float = 684.0
	hero_car.global_position = Vector3(BRIDGE_LANE_SOUTH_X, BRIDGE_DECK_Y, hero_z)
	hero_car.rotation = Vector3.ZERO
	_finale_debug_state["hero_start_pos"] = hero_car.global_position

	# 2. Сажаем Дядю Колю на переднее пассажирское кресло ВАЗ-2109
	var kolya := npc_quest_pk.instantiate() as Node3D
	kolya.name = "FinalePassengerKolya"
	kolya.set("npc_id", "kolya")
	kolya.set("display_name", "Дядя Коля")
	_finale_root.add_child(kolya)
	_finale_entities.append(kolya)
	kolya.set_physics_process(false)
	if kolya is CollisionObject3D:
		(kolya as CollisionObject3D).collision_layer = 0
		(kolya as CollisionObject3D).collision_mask = 0
	if kolya.has_method("play_anim"):
		kolya.call("play_anim", "Car_Passenger_Idle", 0.08, 1.0)
	_actor_map["kolya"] = kolya

	# Привязываем модификаторы жестикуляции к Олегу (водитель) и Коле (пассажир)
	var player := GameManager.player_node
	var oleg_mod: CutsceneGestureModScript = null
	var kolya_mod: CutsceneGestureModScript = null
	if is_instance_valid(player):
		oleg_mod = _attach_modifier_to_node("player", player)
		if is_instance_valid(oleg_mod):
			oleg_mod.configure("drive_driver", false, Vector3.ZERO, false, 1.0)
			oleg_mod.driver_glance_to_passenger = false
			_finale_debug_state["oleg_gesture_attached"] = true
		if player.has_method("cutscene_play_anim"):
			player.call("cutscene_play_anim", "Drive_Idle", 0.08, 1.0)
	kolya_mod = _attach_modifier_to_node("kolya", kolya)
	if is_instance_valid(kolya_mod):
		kolya_mod.configure("drive_passenger_listen", false, Vector3.ZERO, false, 1.0)
		_finale_debug_state["kolya_gesture_attached"] = true

	# 3. Спавним 2 патрульных экипажа ДПС позади девятки с включёнными мигалками и сиренами
	var dps_cars: Array[Node3D] = []
	var dps_states: Array[Dictionary] = []
	var dps_configs := [
		{"name": "FinaleDps1", "x": BRIDGE_LANE_SOUTH_X, "z": 671.5, "siren_off_t": 9.30, "siren_db": -12.0},
		{"name": "FinaleDps2", "x": BRIDGE_LANE_SOUTH_X + 0.55, "z": 660.5, "siren_off_t": 9.85, "siren_db": -16.5},
	]
	for cfg in dps_configs:
		var dps := car_dps_pk.instantiate() as Node3D
		dps.name = str(cfg["name"])
		_finale_root.add_child(dps)
		_finale_entities.append(dps)
		if dps.has_method("set_cutscene_controlled"):
			dps.call("set_cutscene_controlled", true)
		if dps.has_method("set_cutscene_headlights"):
			dps.call("set_cutscene_headlights", true)
		if dps.has_method("set_cutscene_taillights"):
			dps.call("set_cutscene_taillights", false)
		if dps.has_method("set_siren"):
			dps.call("set_siren", true)
		if dps.has_method("set_siren_audio_volume_db"):
			dps.call("set_siren_audio_volume_db", float(cfg["siren_db"]))
		dps.global_position = Vector3(float(cfg["x"]), BRIDGE_DECK_Y, float(cfg["z"]))
		dps.rotation = Vector3.ZERO
		dps_cars.append(dps)
		dps_states.append({
			"phase": "chase", # chase -> brake -> uturn -> retreat
			"x": float(cfg["x"]),
			"z": float(cfg["z"]),
			"yaw": 0.0,
			"speed": 11.4,
			"siren_on": true,
			"siren_off_t": float(cfg["siren_off_t"]),
			"phase_t": 0.0,
			"turn_anchor_z": 0.0,
			"turn_start_x": float(cfg["x"]),
		})
	_finale_debug_state["dps_sirens_started_on"] = true

	# 4. Атмосфера реки Обь и ветра на мосту (в дополнение к finale_theme от MusicManager и мотору ВАЗ-2109)
	_spawn_finale_ambience("res://assets/audio/sfx/ambience_river_ob.ogg", -15.0)
	_spawn_finale_ambience("res://assets/audio/sfx/ambience_park_wind.ogg", -17.5)

	_camera.current = true
	_camera.fov = 54.0

	var vm := get_node_or_null("/root/VoiceManager")
	var kolya_line_started := false
	var oleg_line_started := false
	var kolya_line_dur := 7.224
	var oleg_line_dur := 5.92
	var total_dur := 18.6

	var t_kolya_start := 2.35
	var t_oleg_start := 10.65
	var prev_shot_name := ""
	var crane_anchor_z := 920.0
	var crane_anchored := false

	var elapsed := 0.0
	while elapsed < total_dur:
		if not _is_playing or _play_token != token or _skip_requested:
			break
		var dt := clampf(get_process_delta_time(), 0.002, 0.05) * maxf(0.1, debug_time_scale)

		# --- Запуск реплик финала точно в тайминг ---
		if not kolya_line_started and elapsed >= t_kolya_start:
			kolya_line_started = true
			var txt1 := "Сделали мы их, Олежка! Новый мост за нами, Обь шумит, а в багажнике — на всю оставшуюся жизнь хватит!"
			if vm != null and vm.has_method("play_voice"):
				kolya_line_dur = maxf(6.8, float(vm.call("play_voice", "m8_kolya1", "Дядя Коля", txt1)))
			elif vm != null:
				vm.emit_signal("subtitle_changed", "Дядя Коля", txt1, true)
			if is_instance_valid(kolya_mod):
				kolya_mod.configure("drive_passenger_talk", true, Vector3.ZERO, false, 1.05)
			if is_instance_valid(oleg_mod):
				oleg_mod.configure("drive_driver", false, Vector3.ZERO, false, 1.0)
				oleg_mod.driver_glance_to_passenger = true

		if not oleg_line_started and elapsed >= maxf(t_oleg_start, t_kolya_start + kolya_line_dur + 0.55):
			oleg_line_started = true
			var txt2 := "Вот теперь — смена точно окончена. Погнали кататься по нашему Барнаулу!"
			if vm != null and vm.has_method("play_voice"):
				oleg_line_dur = maxf(5.4, float(vm.call("play_voice", "m8_oleg2", "Олег", txt2)))
			elif vm != null:
				vm.emit_signal("subtitle_changed", "Олег", txt2, true)
			total_dur = maxf(total_dur, elapsed + oleg_line_dur + 2.35)
			if is_instance_valid(kolya_mod):
				kolya_mod.configure("drive_passenger_listen", false, Vector3.ZERO, false, 1.0)
			if is_instance_valid(oleg_mod):
				oleg_mod.configure("drive_driver", true, Vector3.ZERO, false, 1.0)
				oleg_mod.driver_glance_to_passenger = true

		# После реплики Олега — спокойное вождение вперёд вдаль
		if oleg_line_started and elapsed > t_oleg_start + oleg_line_dur + 0.2:
			if is_instance_valid(oleg_mod):
				oleg_mod.is_speaking = false
				oleg_mod.driver_glance_to_passenger = false

		# --- 1. Плавное движение белой ВАЗ-2109 по правой полосе Нового моста ---
		var hero_speed := lerpf(11.6, 12.6, smoothstep(14.0, 18.0, elapsed))
		if hero_z > 988.0:
			hero_speed *= clampf((999.0 - hero_z) / 11.0, 0.15, 1.0)
		hero_z = minf(998.5, hero_z + hero_speed * dt)
		var lane_micro_x := sin(elapsed * 0.55) * 0.08
		var road_bob := sin(elapsed * 11.5) * 0.008 + cos(elapsed * 18.0) * 0.004
		var hero_yaw := cos(elapsed * 0.55) * 0.004
		hero_car.global_position = Vector3(BRIDGE_LANE_SOUTH_X + lane_micro_x, BRIDGE_DECK_Y + road_bob, hero_z)
		hero_car.rotation = Vector3(sin(elapsed * 6.0) * 0.002, hero_yaw, -lane_micro_x * 0.02)
		if hero_car.has_method("spin_cutscene_wheels"):
			hero_car.call("spin_cutscene_wheels", hero_speed, hero_yaw * 4.0, dt)
			_finale_debug_state["hero_wheel_spin_frames"] = int(_finale_debug_state["hero_wheel_spin_frames"]) + 1
		if hero_car.has_method("set_cutscene_engine_audio"):
			hero_car.call("set_cutscene_engine_audio", true, hero_speed * 3.6, 0.58, dt)

		_finale_debug_state["hero_end_pos"] = hero_car.global_position
		_finale_debug_state["hero_distance_z"] = hero_car.global_position.z - (_finale_debug_state["hero_start_pos"] as Vector3).z
		_finale_debug_state["hero_min_y"] = minf(float(_finale_debug_state["hero_min_y"]), hero_car.global_position.y)
		_finale_debug_state["hero_max_y"] = maxf(float(_finale_debug_state["hero_max_y"]), hero_car.global_position.y)

		# Синхронизируем посадку Олега (водитель) и Дяди Коли (пассажир) в салоне
		_sync_seated_character(player, hero_car.call("get_driver_seat_transform") as Transform3D)
		_sync_seated_character(kolya, hero_car.call("get_passenger_seat_transform") as Transform3D)
		if is_instance_valid(player):
			_finale_debug_state["oleg_seated"] = true
		if is_instance_valid(kolya):
			_finale_debug_state["kolya_seated"] = true

		# --- 2. Погоня, отключение мигалок/сирен и аккуратный разворот 2 патрулей ДПС ---
		var all_sirens_off := true
		var all_uturns_done := true
		for i in range(dps_cars.size()):
			var dps := dps_cars[i]
			var st: Dictionary = dps_states[i]
			_step_finale_dps_car(dps, st, elapsed, dt)
			if bool(st["siren_on"]):
				all_sirens_off = false
			if str(st["phase"]) != "retreat":
				all_uturns_done = false
			_finale_debug_state["dps_min_x"] = minf(float(_finale_debug_state["dps_min_x"]), dps.global_position.x)
			_finale_debug_state["dps_max_x"] = maxf(float(_finale_debug_state["dps_max_x"]), dps.global_position.x)
			if i == 0:
				_finale_debug_state["dps1_final_yaw"] = float(st["yaw"])
			elif i == 1:
				_finale_debug_state["dps2_final_yaw"] = float(st["yaw"])

		if all_sirens_off:
			_finale_debug_state["dps_sirens_turned_off"] = true
		if all_uturns_done:
			_finale_debug_state["dps_uturn_completed"] = true

		# --- 3. 6-плановая кинематографическая постановка камеры ---
		var car_pos := hero_car.global_position
		var shot_name := ""
		var cam_pos := Vector3.ZERO
		var look_pos := Vector3.ZERO
		var fov_now := 48.0
		var sway_amp := 0.012
		var use_wall_guard := false

		if elapsed < 2.35:
			# План 1: Динамичный внешний пролёт вдоль едущей ВАЗ-2109 и преследующих ДПС на мосту
			shot_name = "bridge_flyby"
			var u := clampf(elapsed / 2.35, 0.0, 1.0)
			var su := u * u * (3.0 - 2.0 * u)
			cam_pos = car_pos + Vector3(3.6, 1.55, 7.6).lerp(Vector3(4.5, 2.35, -3.2), su)
			look_pos = car_pos + Vector3(0.0, 0.92, 0.8).lerp(Vector3(0.0, 0.95, -5.5), su)
			fov_now = lerpf(54.0, 50.0, su)
			sway_amp = 0.016
		elif elapsed < 6.25:
			# План 2: Вид через лобовое стекло с капота на Олега за рулём и жестикулирующего Колю
			shot_name = "hood_windshield"
			var u := clampf((elapsed - 2.35) / 3.90, 0.0, 1.0)
			cam_pos = car_pos + Vector3(0.08, 1.32, 2.05).lerp(Vector3(-0.22, 1.29, 1.88), u)
			look_pos = car_pos + Vector3(-0.04, 1.12, 0.04).lerp(Vector3(-0.14, 1.14, 0.04), u)
			fov_now = lerpf(44.0, 41.0, u)
			sway_amp = 0.008
		elif elapsed < 9.15:
			# План 3: Салонный боковой двухплан на обоих героев (снаружи у правого окна)
			shot_name = "cabin_side_twoshot"
			var u := clampf((elapsed - 6.25) / 2.90, 0.0, 1.0)
			cam_pos = car_pos + Vector3(-2.05, 1.24, 0.56).lerp(Vector3(-1.85, 1.22, 0.16), u)
			look_pos = car_pos + Vector3(0.24, 1.16, 0.04)
			fov_now = lerpf(43.0, 40.0, u)
			sway_amp = 0.009
		elif elapsed < 13.75:
			# План 4: Вид через заднее стекло / с багажника — КУЛЬМИНАЦИЯ: ДПС вырубают мигалки и разворачиваются!
			shot_name = "rear_window_police_uturn"
			var u := clampf((elapsed - 9.15) / 4.60, 0.0, 1.0)
			var su := u * u * (3.0 - 2.0 * u)
			cam_pos = car_pos + Vector3(0.05, 1.56, -1.65).lerp(Vector3(0.85, 2.25, -3.50), su)
			var dps1_pos := dps_cars[0].global_position if not dps_cars.is_empty() else (car_pos + Vector3(0.0, 0.0, -24.0))
			var dps2_pos := dps_cars[1].global_position if dps_cars.size() > 1 else dps1_pos
			var chase_mid := dps1_pos.lerp(dps2_pos, 0.35) + Vector3(0.0, 0.95, 0.0)
			look_pos = (car_pos + Vector3(0.0, 1.05, -14.0)).lerp(chase_mid, smoothstep(0.0, 0.25, u))
			fov_now = lerpf(50.0, 44.0, su)
			sway_amp = 0.014
		elif elapsed < 16.05:
			# План 5: Крупный героический план Олега за рулём на финальной фразе
			shot_name = "oleg_closeup"
			var u := clampf((elapsed - 13.75) / 2.30, 0.0, 1.0)
			cam_pos = car_pos + Vector3(-0.78, 1.25, 1.55).lerp(Vector3(-0.46, 1.23, 1.44), u)
			look_pos = car_pos + Vector3(0.32, 1.18, 0.06)
			fov_now = lerpf(39.0, 36.0, u)
			sway_amp = 0.007
		else:
			# План 6: Прощальный парящий кран — провожаем уезжающую вдаль по Новому мосту белую «девятку»
			shot_name = "farewell_crane"
			if not crane_anchored:
				crane_anchored = true
				crane_anchor_z = car_pos.z - 6.0
			var u := clampf((elapsed - 16.05) / maxf(0.5, total_dur - 16.05), 0.0, 1.0)
			var su := 1.0 - pow(1.0 - u, 2.0)
			cam_pos = Vector3(lerpf(318.8, 320.0, su), lerpf(10.6, 17.6, su), lerpf(crane_anchor_z, crane_anchor_z - 8.5, su))
			look_pos = car_pos + Vector3(0.0, 1.0, 4.0)
			fov_now = lerpf(50.0, 58.0, su)
			sway_amp = 0.012
			use_wall_guard = false

		var is_cut := (shot_name != prev_shot_name)
		if is_cut:
			prev_shot_name = shot_name
			var visited: Array = _finale_debug_state["shots_visited"]
			if not (shot_name in visited):
				visited.append(shot_name)

		_apply_camera_pose(cam_pos, look_pos, fov_now, sway_amp, is_cut, dt, use_wall_guard)

		await get_tree().process_frame
		elapsed += dt

	_finale_debug_state["completed"] = not _skip_requested
	if _play_token == token and _is_playing:
		_finish_cutscene()


func _step_finale_dps_car(dps: Node3D, st: Dictionary, elapsed: float, dt: float) -> void:
	var phase := str(st["phase"])
	var steer_vis := 0.0
	var speed := float(st["speed"])

	if phase == "chase":
		if elapsed >= float(st["siren_off_t"]):
			st["phase"] = "brake"
			st["phase_t"] = 0.0
			st["siren_on"] = false
			if dps.has_method("set_siren"):
				dps.call("set_siren", false)
			if dps.has_method("set_cutscene_taillights"):
				dps.call("set_cutscene_taillights", true)
		else:
			st["z"] = float(st["z"]) + speed * dt
			st["yaw"] = 0.0
	elif phase == "brake":
		var pt := float(st["phase_t"]) + dt
		st["phase_t"] = pt
		var brake_dur := 1.10
		var u := clampf(pt / brake_dur, 0.0, 1.0)
		speed = lerpf(11.4, 4.2, 1.0 - pow(1.0 - u, 2.0))
		st["speed"] = speed
		st["z"] = float(st["z"]) + speed * dt
		# Слегка прижимаемся к внешней границе правой полосы перед дугой разворота
		st["x"] = lerpf(float(st["turn_start_x"]), BRIDGE_TURN_CENTER_X - BRIDGE_TURN_RADIUS, u)
		st["yaw"] = 0.0
		if pt >= brake_dur:
			st["phase"] = "uturn"
			st["phase_t"] = 0.0
			st["turn_anchor_z"] = float(st["z"])
	elif phase == "uturn":
		var pt := float(st["phase_t"]) + dt
		st["phase_t"] = pt
		var turn_dur := 2.45
		var u := clampf(pt / turn_dur, 0.0, 1.0)
		var su := u * u * (3.0 - 2.0 * u)
		var angle := su * PI
		# Гладкая полукруговая траектория строго внутри отбойников моста (X ∈ [316.65, 323.15])
		st["x"] = BRIDGE_TURN_CENTER_X - BRIDGE_TURN_RADIUS * cos(angle)
		st["z"] = float(st["turn_anchor_z"]) + BRIDGE_TURN_RADIUS * sin(angle)
		st["yaw"] = angle
		speed = lerpf(4.4, 5.2, sin(u * PI))
		st["speed"] = speed
		steer_vis = 0.46 * sin(u * PI)
		if u > 0.55 and dps.has_method("set_cutscene_taillights"):
			dps.call("set_cutscene_taillights", false)
		if pt >= turn_dur:
			st["phase"] = "retreat"
			st["phase_t"] = 0.0
			st["x"] = BRIDGE_TURN_CENTER_X + BRIDGE_TURN_RADIUS
			st["yaw"] = PI
	else:
		# Спокойный возврат обратно в Барнаул по встречной полосе (-Z) с выключенными мигалками
		var pt := float(st["phase_t"]) + dt
		st["phase_t"] = pt
		speed = lerpf(5.0, 10.8, clampf(pt / 2.2, 0.0, 1.0))
		st["speed"] = speed
		st["z"] = float(st["z"]) - speed * dt
		st["yaw"] = PI

	var road_vib := sin(elapsed * 10.5 + float(st["siren_off_t"])) * 0.007
	dps.global_position = Vector3(float(st["x"]), BRIDGE_DECK_Y + road_vib, float(st["z"]))
	dps.rotation = Vector3(0.0, float(st["yaw"]), -steer_vis * 0.06)
	if dps.has_method("spin_cutscene_wheels"):
		dps.call("spin_cutscene_wheels", speed, steer_vis, dt)
	if dps.has_method("set_cutscene_engine_audio"):
		dps.call("set_cutscene_engine_audio", false, 0.0, 0.0, dt)


func _sync_seated_character(actor: Node3D, seat_xf: Transform3D) -> void:
	if not is_instance_valid(actor):
		return
	actor.global_transform = seat_xf
	var vr := actor.get_node_or_null("VisualRoot") as Node3D
	if is_instance_valid(vr):
		vr.position = Vector3(0.0, -0.52, 0.0)
		vr.rotation = Vector3(0.0, PI, 0.0)


func _spawn_finale_ambience(stream_path: String, volume_db: float) -> void:
	if not is_instance_valid(_finale_root) or not ResourceLoader.exists(stream_path):
		return
	var st := load(stream_path) as AudioStream
	if st == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.bus = "SFX"
	p.volume_db = volume_db
	_finale_root.add_child(p)
	p.play()


# ==============================================================================
# МНОГОПЛАНОВОЕ ВОСПРОИЗВЕДЕНИЕ ШАГА ДИАЛОГА (sub_shots + ЖЕСТЫ + КАМЕРА)
# ==============================================================================
func _run_step(step: Dictionary, token: int) -> void:
	var min_dur: float = float(step.get("duration", 2.8))
	var voice_id: String = str(step.get("voice_id", ""))
	var speaker: String = str(step.get("speaker", ""))
	var line_text: String = str(step.get("text", ""))

	var voice_dur := 0.0
	var vm := get_node_or_null("/root/VoiceManager")
	if voice_id != "" and vm != null and vm.has_method("play_voice"):
		voice_dur = float(vm.call("play_voice", voice_id, speaker, line_text))
	elif line_text != "" and vm != null:
		vm.emit_signal("subtitle_changed", speaker, line_text, true)

	var step_dur := maxf(min_dur, voice_dur + (0.28 if voice_dur > 0.0 else 0.0))

	# Применяем базовые анимации, жесты и взгляды для шага
	_apply_step_choreography(step, step_dur)

	# Строим список подпланов (поддерживает и новый формат sub_shots, и старый одиночный формат)
	var sub_shots: Array = step.get("sub_shots", [])
	if sub_shots.is_empty():
		var cf: Vector3 = step.get("cam_from", Vector3(0.0, 4.0, 10.0))
		var ct: Vector3 = step.get("cam_to", cf)
		var lf: Vector3 = step.get("look_at", Vector3.ZERO)
		var lt: Vector3 = step.get("look_at_to", lf)
		sub_shots = [{
			"t": 0.0,
			"cam_from": cf,
			"cam_to": ct,
			"look_from": lf,
			"look_to": lt,
			"fov": float(step.get("fov", 50.0)),
			"sway": 0.018,
		}]

	var prev_idx := -1
	var elapsed := 0.0
	while elapsed < step_dur:
		if not _is_playing or _play_token != token or _skip_requested:
			return
		var dt := clampf(get_process_delta_time(), 0.002, 0.05) * maxf(0.1, debug_time_scale)
		var norm_t := clampf(elapsed / maxf(0.05, step_dur), 0.0, 1.0)
		var sidx := _pick_subshot_index(sub_shots, norm_t)
		var sh: Dictionary = sub_shots[sidx]
		var is_cut := (sidx != prev_idx)
		if is_cut:
			prev_idx = sidx
			# Если у подплана есть переопределения жестов/взгляда — мягко переключаем их!
			if sh.has("anims") or sh.has("gestures") or sh.has("gaze") or sh.has("point_targets"):
				var merged := step.duplicate()
				for key in ["anims", "gestures", "gaze", "point_targets"]:
					if sh.has(key):
						merged[key] = sh[key]
				_apply_step_choreography(merged, step_dur * (1.0 - norm_t))

		var t0 := float(sh.get("t", 0.0))
		var t1 := float((sub_shots[sidx + 1] as Dictionary).get("t", 1.0)) if (sidx + 1 < sub_shots.size()) else 1.0
		var local_t := clampf((norm_t - t0) / maxf(0.02, t1 - t0), 0.0, 1.0)
		var st := local_t * local_t * (3.0 - 2.0 * local_t)

		var c_from: Vector3 = sh.get("cam_from", Vector3(0.0, 2.0, 5.0))
		var c_to: Vector3 = sh.get("cam_to", c_from)
		var l_from: Vector3 = sh.get("look_from", sh.get("look_at", Vector3.ZERO))
		var l_to: Vector3 = sh.get("look_to", sh.get("look_at_to", l_from))
		var fov0 := float(sh.get("fov", step.get("fov", 48.0)))
		var fov1 := float(sh.get("fov_to", fov0))
		var sway_amp := float(sh.get("sway", 0.018))

		var c_pos := c_from.lerp(c_to, st)
		var l_pos := l_from.lerp(l_to, st)
		_apply_camera_pose(c_pos, l_pos, lerpf(fov0, fov1, st), sway_amp, is_cut, dt, true)

		await get_tree().process_frame
		elapsed += dt


func _pick_subshot_index(sub_shots: Array, norm_t: float) -> int:
	var best := 0
	for i in range(sub_shots.size()):
		if typeof(sub_shots[i]) == TYPE_DICTIONARY:
			if norm_t >= float((sub_shots[i] as Dictionary).get("t", 0.0)) - 0.0001:
				best = i
	return best


func _tween_camera_shot(
	c_from: Vector3, c_to: Vector3,
	l_from: Vector3, l_to: Vector3,
	dur: float, token: int,
	fov_from: float = 52.0, fov_to: float = 52.0
) -> void:
	_has_last_cam_pos = false
	var elapsed := 0.0
	while elapsed < dur:
		if _skip_requested or _play_token != token:
			return
		var dt := clampf(get_process_delta_time(), 0.002, 0.05) * maxf(0.1, debug_time_scale)
		var t := clampf(elapsed / maxf(0.05, dur), 0.0, 1.0)
		var st := t * t * (3.0 - 2.0 * t)
		var p := c_from.lerp(c_to, st)
		var l := l_from.lerp(l_to, st)
		_apply_camera_pose(p, l, lerpf(fov_from, fov_to, st), 0.012, elapsed <= 0.001, dt, false)
		await get_tree().process_frame
		elapsed += dt


# ==============================================================================
# КАМЕРА: ДЫХАНИЕ + ЗАЩИТА ОТ ПРОХОДА СКВОЗЬ СТЕНЫ И ГЕОМЕТРИЮ (RAYCAST)
# ==============================================================================
func _apply_camera_pose(
	desired_pos: Vector3,
	look_target: Vector3,
	fov_val: float,
	sway_amp: float,
	is_hard_cut: bool,
	dt: float,
	check_world_collision: bool = true
) -> void:
	if not is_instance_valid(_camera):
		return
	var target_pos := desired_pos
	if check_world_collision:
		target_pos = resolve_safe_camera_pos(look_target, desired_pos)

	if is_hard_cut or not _has_last_cam_pos:
		_last_safe_cam_pos = target_pos
		_has_last_cam_pos = true
	else:
		# Плавное сглаживание, если raycast сдвинул камеру вдоль стены
		_last_safe_cam_pos = _last_safe_cam_pos.lerp(target_pos, clampf(dt * 18.0, 0.0, 1.0))

	var base_pos := _last_safe_cam_pos
	_camera.fov = fov_val
	_camera.global_position = base_pos
	if base_pos.distance_squared_to(look_target) > 0.008:
		_camera.look_at(look_target, Vector3.UP)

	# Очень лёгкое живое «дыхание» ручной кинокамеры
	if sway_amp > 0.0001:
		var t := _cam_sway_time
		var dx := (sin(t * 0.85) * 0.62 + sin(t * 1.92 + 1.1) * 0.38) * sway_amp
		var dy := (sin(t * 1.18 + 0.45) * 0.65 + cos(t * 2.25) * 0.35) * sway_amp * 0.72
		var roll := sin(t * 0.68 + 0.3) * clampf(sway_amp * 0.18, 0.0, 0.0055)
		var right_v := _camera.global_transform.basis.x
		var up_v := _camera.global_transform.basis.y
		_camera.global_position = base_pos + right_v * dx + up_v * dy
		if _camera.global_position.distance_squared_to(look_target) > 0.008:
			_camera.look_at(look_target, Vector3.UP)
		_camera.rotate_object_local(Vector3.FORWARD, roll)


func resolve_safe_camera_pos(look_target: Vector3, desired_pos: Vector3) -> Vector3:
	var world := _get_world()
	if world == null or not world.is_inside_tree():
		return desired_pos
	var w3d := world.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return desired_pos
	var space := w3d.direct_space_state
	var seg := desired_pos - look_target
	var dist := seg.length()
	if dist < 0.35:
		return desired_pos

	var exclude: Array[RID] = []
	if is_instance_valid(GameManager.player_node) and GameManager.player_node is CollisionObject3D:
		exclude.append((GameManager.player_node as CollisionObject3D).get_rid())
	for a in _spawned_actors:
		if is_instance_valid(a) and a is CollisionObject3D:
			exclude.append((a as CollisionObject3D).get_rid())

	var safe_pos := desired_pos
	# Для ближних/средних планов (<=18 м) проверяем прямую видимость от цели (лица героя) до камеры.
	# Для дальних панорам на горизонт (>18 м) проверяем лишь ближайшую окрестность камеры,
	# чтобы не срабатывать на далёкие мосты/здания в 100-200 м от площадки.
	if dist <= 18.0:
		var q := PhysicsRayQueryParameters3D.create(look_target, desired_pos, 1)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"]
			var hit_dist := look_target.distance_to(hit_pos)
			var dir := seg / dist
			var clamped_dist := maxf(0.85, hit_dist - 0.38)
			if clamped_dist < dist:
				safe_pos = look_target + dir * clamped_dist
	else:
		var to_look := -seg / dist
		var probe_from := desired_pos + to_look * 5.0
		var q := PhysicsRayQueryParameters3D.create(probe_from, desired_pos, 1)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"]
			safe_pos = hit_pos + to_look * 0.45

	# Проверяем, чтобы камера не проваливалась под землю/асфальт
	var gq := PhysicsRayQueryParameters3D.create(safe_pos + Vector3(0.0, 2.2, 0.0), safe_pos + Vector3(0.0, -3.5, 0.0), 1)
	gq.exclude = exclude
	var ghit := space.intersect_ray(gq)
	if not ghit.is_empty():
		var gy: float = (ghit["position"] as Vector3).y
		if safe_pos.y < gy + 0.45:
			safe_pos.y = gy + 0.45

	return safe_pos


func _resolve_safe_beat_anchor(requested_anchor: Vector3, player: Node3D) -> Vector3:
	if not is_instance_valid(player):
		return requested_anchor
	var p := player.global_position
	var flat_dist := Vector2(p.x - requested_anchor.x, p.z - requested_anchor.z).length()
	if flat_dist <= 28.0:
		return _snap_pos_to_ground(p)
	return requested_anchor


func _ground_and_reset_player_for_cutscene(player: Node3D, target_pos: Vector3) -> void:
	## Гарантированно ставит героя ногами на асфальт/землю без левитации, крена и смещений салона.
	var grounded := _snap_pos_to_ground(target_pos)
	player.global_transform = Transform3D(Basis.IDENTITY, grounded)
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	var vr := player.get_node_or_null("VisualRoot") as Node3D
	if is_instance_valid(vr):
		vr.position = Vector3.ZERO
		vr.rotation = Vector3.ZERO
		vr.scale = Vector3.ONE


func _snap_pos_to_ground(pos: Vector3) -> Vector3:
	if pos.y < -20.0:
		return pos
	var clean_pos := pos
	var world := _get_world()
	if is_instance_valid(world) and world.has_method("get_clear_surface_pos"):
		clean_pos = world.call("get_clear_surface_pos", pos, 1.4) as Vector3
	if world == null or not world.is_inside_tree():
		return Vector3(clean_pos.x, maxf(0.0, clean_pos.y) if clean_pos.y > 2.0 else 0.0, clean_pos.z)
	var w3d := world.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return Vector3(clean_pos.x, 0.0, clean_pos.z)
	# Стреляем лучом сверху (над уровнем земли/моста/Нагорного парка) строго по слою 1 (World)
	var from_y := clampf(clean_pos.y + 6.0, 8.0, 45.0)
	var q := PhysicsRayQueryParameters3D.create(Vector3(clean_pos.x, from_y, clean_pos.z), Vector3(clean_pos.x, -12.0, clean_pos.z), 1)
	var hit := w3d.direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var hp: Vector3 = hit["position"]
		# Защита от крыши высокого здания прямо над точкой
		if absf(hp.y - clean_pos.y) <= 10.0:
			return Vector3(clean_pos.x, hp.y, clean_pos.z)
	# Фолбэк для ровной плоскости города: y = 0.0 (никогда не оставляем +0.4..+0.5 в воздухе!)
	return Vector3(clean_pos.x, 0.0 if absf(clean_pos.y) < 3.0 else clean_pos.y, clean_pos.z)


func _is_walk_path_clear(from_pos: Vector3, to_pos: Vector3) -> bool:
	var world := _get_world()
	if world == null or not world.is_inside_tree():
		return false
	var w3d := world.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(from_pos + Vector3(0.0, 0.9, 0.0), to_pos + Vector3(0.0, 0.9, 0.0), 1)
	if is_instance_valid(GameManager.player_node) and GameManager.player_node is CollisionObject3D:
		q.exclude = [(GameManager.player_node as CollisionObject3D).get_rid()]
	return w3d.direct_space_state.intersect_ray(q).is_empty()


# ==============================================================================
# ЖЕСТИКУЛЯЦИЯ, АНИМАЦИИ И ОТСЛЕЖИВАНИЕ ВЗГЛЯДА АКТЁРОВ
# ==============================================================================
func _attach_all_gesture_modifiers() -> void:
	_cleanup_gesture_modifiers()
	if is_instance_valid(GameManager.player_node):
		_attach_modifier_to_node("player", GameManager.player_node)
		_actor_map["player"] = GameManager.player_node
	for actor in _spawned_actors:
		if not is_instance_valid(actor):
			continue
		var aid := str(actor.get_meta("cs_actor_id", ""))
		if aid != "":
			_attach_modifier_to_node(aid, actor)
			_actor_map[aid] = actor


func _attach_modifier_to_node(actor_id: String, node: Node3D) -> CutsceneGestureModScript:
	var skel: Skeleton3D = null
	if node.has_method("get_cutscene_skeleton"):
		skel = node.call("get_cutscene_skeleton") as Skeleton3D
	if skel == null:
		skel = node.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return null
	var existing_raw: Variant = skel.get_node_or_null("CutsceneGestureMod")
	if is_instance_valid(existing_raw) and not (existing_raw as Node).is_queued_for_deletion():
		var existing := existing_raw as CutsceneGestureModScript
		_gesture_modifiers[actor_id] = existing
		return existing
	var mod := CutsceneGestureModScript.new() as CutsceneGestureModScript
	mod.name = "CutsceneGestureMod"
	skel.add_child(mod)
	_gesture_modifiers[actor_id] = mod
	return mod


func _cleanup_gesture_modifiers() -> void:
	for k in _gesture_modifiers.keys():
		var raw: Variant = _gesture_modifiers[k]
		if is_instance_valid(raw):
			var mod := raw as CutsceneGestureModScript
			mod.disable_modifier()
			if mod.get_parent() != null:
				mod.get_parent().remove_child(mod)
			mod.queue_free()
	_gesture_modifiers.clear()
	_active_gaze_targets.clear()


func _apply_step_choreography(step: Dictionary, step_dur: float) -> void:
	var anims: Dictionary = step.get("anims", {})
	var gestures: Dictionary = step.get("gestures", {})
	var gaze: Dictionary = step.get("gaze", {})
	var point_targets: Dictionary = step.get("point_targets", {})
	var speaker_name := str(step.get("speaker", "")).to_lower()

	# Определяем ID говорящего для автоматического направления взглядов, если gaze не задан
	var speaker_id := ""
	if "олег" in speaker_name:
		speaker_id = "player"
	else:
		for actor in _spawned_actors:
			if not is_instance_valid(actor):
				continue
			var aid := str(actor.get_meta("cs_actor_id", ""))
			var aname := str(actor.get("display_name")).to_lower() if actor.get("display_name") != null else ""
			if (aname != "" and aname in speaker_name) or (aid != "" and str(anims.get(aid, "")) == "Talk_Gesture"):
				speaker_id = aid
				break

	# 1. Базовые анимации актёров
	for actor in _spawned_actors:
		if not is_instance_valid(actor):
			continue
		var aid := str(actor.get_meta("cs_actor_id", ""))
		var anim_name := str(anims.get(aid, "Idle"))
		if actor.has_method("set_talking"):
			actor.call("set_talking", anim_name == "Talk_Gesture")
		if actor.has_method("set_hands_up"):
			actor.call("set_hands_up", anim_name == "Hands_Up")
		if actor.has_method("play_anim"):
			actor.call("play_anim", anim_name, 0.22, 1.0)

	if is_instance_valid(GameManager.player_node):
		var p := GameManager.player_node
		var p_anim := str(anims.get("player", "Idle"))
		if p.has_method("cutscene_play_anim"):
			p.call("cutscene_play_anim", p_anim, 0.22, 1.0)
		elif p.has_method("play_action_anim"):
			p.call("play_action_anim", p_anim, step_dur)

	# 2. Процедурные жесты и взгляды (CutsceneGestureModifier)
	for aid_var in _gesture_modifiers.keys():
		var aid := str(aid_var)
		var raw_mod: Variant = _gesture_modifiers[aid]
		if not is_instance_valid(raw_mod):
			continue
		var mod := raw_mod as CutsceneGestureModScript
		var is_spk := (aid == speaker_id)
		var default_g := "talk_explain" if is_spk else "listen_nod"
		var gmode := str(gestures.get(aid, default_g))

		var gaze_spec: Variant = null
		if gaze.has(aid):
			gaze_spec = gaze[aid]
		elif is_spk:
			# Говорящий смотрит на собеседника
			gaze_spec = _pick_default_listener(aid)
		elif speaker_id != "":
			gaze_spec = speaker_id

		var use_look := (gaze_spec != null)
		var look_w := _resolve_gaze_world_pos(gaze_spec) if use_look else Vector3.ZERO
		if use_look:
			_active_gaze_targets[aid] = gaze_spec
		else:
			_active_gaze_targets.erase(aid)

		mod.configure(gmode, is_spk, look_w, use_look, 1.0)
		if point_targets.has(aid) and point_targets[aid] is Vector3:
			mod.set_point_target(point_targets[aid] as Vector3, true)
		else:
			mod.set_point_target(Vector3.ZERO, false)

		# Мягкий разворот корпуса актёра к собеседнику, если взгляд задан на персонажа
		if gaze_spec is String:
			var raw_actor: Variant = _actor_map.get(aid, null)
			var raw_target: Variant = _actor_map.get(str(gaze_spec), null)
			if is_instance_valid(raw_actor) and is_instance_valid(raw_target) and raw_actor != raw_target:
				var actor_node := raw_actor as Node3D
				var target_node := raw_target as Node3D
				if actor_node.has_method("cutscene_face_point"):
					actor_node.call("cutscene_face_point", target_node.global_position, 0.55)


func _pick_default_listener(speaker_id: String) -> Variant:
	if speaker_id != "player" and _actor_map.has("player"):
		return "player"
	for k in _actor_map.keys():
		if str(k) != speaker_id:
			return str(k)
	return null


func _resolve_gaze_world_pos(spec: Variant) -> Vector3:
	if spec is Vector3:
		return spec as Vector3
	if spec is String:
		var raw_node: Variant = _actor_map.get(str(spec), null)
		if is_instance_valid(raw_node):
			return (raw_node as Node3D).global_position + Vector3(0.0, 1.56, 0.0)
	return Vector3.ZERO


func _update_live_gaze_targets() -> void:
	for aid_var in _active_gaze_targets.keys():
		var aid := str(aid_var)
		var raw_mod: Variant = _gesture_modifiers.get(aid, null)
		if not is_instance_valid(raw_mod):
			continue
		var mod := raw_mod as CutsceneGestureModScript
		if not mod.look_target_enabled:
			continue
		mod.look_target_world = _resolve_gaze_world_pos(_active_gaze_targets[aid])


# ==============================================================================
# ИЗОЛЯЦИЯ ЗОНЫ КАТ-СЦЕНЫ (МАРКЕРЫ, КОЛЬЦА, ДУБЛИ NPC, ТРАФИК, ПРОХОЖИЕ)
# ==============================================================================
func _isolate_cutscene_zone(center: Vector3, radius: float, hide_all_vehicles: bool) -> void:
	_restore_isolated_nodes()
	var world := _get_world()
	if world != null:
		# 1. Страховочное скрытие 3D GPS-маяка задания
		var beacon := world.get_node_or_null("MissionGPSBeacon") as Node3D
		if is_instance_valid(beacon):
			_record_and_hide(beacon, false)

	# 2. Скрываем все напольные кольца и маркеры магазинов/СТО/зон ограбления/ларьков
	for grp in ["sto_garages", "weapon_shops", "robbery_zones", "food_kiosks"]:
		for shop in get_tree().get_nodes_in_group(grp):
			if not is_instance_valid(shop):
				continue
			for child in _find_marker_descendants(shop):
				_record_and_hide(child, false)

	# 3. Скрываем постоянных фоновых квестовых NPC рядом (чтобы не было двойников Коли/Валерчика)
	for qnpc in get_tree().get_nodes_in_group("quest_npcs"):
		if not is_instance_valid(qnpc) or not (qnpc is Node3D):
			continue
		if qnpc in _spawned_actors or qnpc in _finale_entities:
			continue
		var n3 := qnpc as Node3D
		if n3.global_position.distance_to(center) <= maxf(28.0, radius * 0.85):
			_record_and_hide(n3, true)

	# 4. Убираем/морозим трафик, прохожих, полицию, врагов, вертолёты и напарника в зоне сцены
	for grp in ["traffic", "pedestrians", "police", "enemies", "police_helicopters", "partner_hero"]:
		var r_eff := maxf(radius, 95.0) if grp == "police_helicopters" else radius
		for node in get_tree().get_nodes_in_group(grp):
			if not is_instance_valid(node) or not (node is Node3D):
				continue
			if node in _spawned_actors or node in _finale_entities:
				continue
			var n3 := node as Node3D
			if n3.global_position.distance_to(center) <= r_eff:
				if n3.has_method("set_siren"):
					n3.call("set_siren", false)
				_record_and_hide(n3, true)

	# 5. Машины: останавливаем все рядом; в финале на мосту скрываем машины прибытия, чтобы не мешали ВАЗ-2109
	for v in get_tree().get_nodes_in_group("vehicles"):
		if not is_instance_valid(v) or not (v is Node3D):
			continue
		if v in _finale_entities:
			continue
		var v3 := v as Node3D
		var d := v3.global_position.distance_to(center)
		if d > radius:
			continue
		if v3 is RigidBody3D:
			var rb := v3 as RigidBody3D
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
		if v3 is VehicleBody3D:
			(v3 as VehicleBody3D).engine_force = 0.0
			(v3 as VehicleBody3D).brake = 80.0
			(v3 as VehicleBody3D).steering = 0.0
		if v3.has_method("set_siren"):
			v3.call("set_siren", false)
		if hide_all_vehicles or d < 4.5:
			_record_and_hide(v3, true)


func _record_and_hide(node: Node3D, disable_collision: bool) -> void:
	for rec in _isolated_records:
		if rec.get("node") == node:
			return
	var entry := {
		"node": node,
		"visible": node.visible,
		"had_col": false,
		"col_layer": 0,
		"col_mask": 0,
		"was_frozen": false,
		"is_rb": false,
	}
	node.visible = false
	if disable_collision and node is CollisionObject3D:
		var co := node as CollisionObject3D
		entry["had_col"] = true
		entry["col_layer"] = co.collision_layer
		entry["col_mask"] = co.collision_mask
		co.collision_layer = 0
		co.collision_mask = 0
	if disable_collision and node is RigidBody3D:
		var rb := node as RigidBody3D
		entry["is_rb"] = true
		entry["was_frozen"] = rb.freeze
		rb.freeze = true
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
	_isolated_records.append(entry)


func _restore_isolated_nodes() -> void:
	for rec in _isolated_records:
		var raw_node: Variant = rec.get("node")
		if not is_instance_valid(raw_node):
			continue
		var node := raw_node as Node3D
		if node.name == "MissionGPSBeacon":
			# Видимость GPS-маяка корректно восстановит MissionManager._on_cutscene_ended
			continue
		node.visible = bool(rec.get("visible", true))
		if bool(rec.get("had_col", false)) and node is CollisionObject3D:
			var co := node as CollisionObject3D
			co.collision_layer = int(rec.get("col_layer", 0))
			co.collision_mask = int(rec.get("col_mask", 0))
		if bool(rec.get("is_rb", false)) and node is RigidBody3D:
			var rb := node as RigidBody3D
			rb.freeze = bool(rec.get("was_frozen", false))
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
			if not rb.freeze and rb.has_method("reset_suspension_and_wake"):
				rb.call("reset_suspension_and_wake")
	_isolated_records.clear()


func _find_marker_descendants(root_node: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for c in root_node.get_children():
		if c is Node3D:
			var nlow := c.name.to_lower()
			if nlow == "baymarker" or nlow == "zonering" or "marker" in nlow or "ring" in nlow:
				out.append(c as Node3D)
		out.append_array(_find_marker_descendants(c))
	return out


# ==============================================================================
# ЗАВЕРШЕНИЕ И ОЧИСТКА КАТ-СЦЕНЫ
# ==============================================================================
func _finish_cutscene() -> void:
	if not _is_playing:
		return
	_is_playing = false
	_skip_hold_time = 0.0
	var ended_id := _current_id
	_current_id = ""

	_cleanup_gesture_modifiers()
	_cleanup_cutscene_actors()
	_cleanup_cutscene_props()
	_cleanup_finale_entities()
	_restore_isolated_nodes()
	if is_instance_valid(_title_root):
		_title_root.visible = false
	_chapter_title_active = false
	Engine.time_scale = 1.0

	# Корректно возвращаем Олега в игровое состояние (включая посадку после финала на мосту)
	if is_instance_valid(GameManager.player_node):
		var p := GameManager.player_node
		p.visible = true
		if _restore_pos_after_beat:
			_restore_pos_after_beat = false
			p.global_position = _snap_pos_to_ground(_saved_pre_beat_pos)
			if p is CharacterBody3D:
				(p as CharacterBody3D).velocity = Vector3.ZERO
		var vr := p.get_node_or_null("VisualRoot") as Node3D
		if is_instance_valid(vr):
			vr.position = Vector3.ZERO
			vr.rotation.x = 0.0
			vr.rotation.z = 0.0
		if ended_id == "cs_8b":
			# Ставим Олега и его машину безопасно на ровной площадке Нового моста для свободного режима
			p.global_position = Vector3(315.4, 8.25, 912.0)
			p.rotation = Vector3.ZERO
			if is_instance_valid(_finale_prev_car):
				if _finale_prev_car.has_method("teleport_to"):
					_finale_prev_car.call("teleport_to", Vector3(318.2, 8.35, 912.0), 0.0)
				else:
					_finale_prev_car.global_position = Vector3(318.2, 8.35, 912.0)
					_finale_prev_car.rotation = Vector3.ZERO
		if p.has_method("set_cutscene_driven"):
			p.call("set_cutscene_driven", false, false)
		if p.has_method("reset_action_anim"):
			p.call("reset_action_anim")

	_finale_prev_car = null
	_camera.current = false
	_restore_gameplay_camera()

	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null:
		vm.emit_signal("subtitle_changed", "", "", false)

	GameManager.in_cutscene = false
	if GameManager.game_started and not GameManager.ui_modal_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	GameManager.cutscene_ended.emit(ended_id)
	cutscene_finished.emit(ended_id)


func _restore_gameplay_camera() -> void:
	if is_instance_valid(GameManager.current_car):
		var cam := GameManager.current_car.get_node_or_null("CarCamPivot/SpringArm3D/Camera3D") as Camera3D
		if cam != null:
			cam.current = true
			return
	if is_instance_valid(GameManager.player_node):
		var cam := GameManager.player_node.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if cam != null:
			cam.current = true
			return
	if is_instance_valid(_prev_camera) and _prev_camera != _camera:
		_prev_camera.current = true


func _cleanup_finale_entities() -> void:
	if is_instance_valid(_finale_root):
		_finale_root.queue_free()
	_finale_root = null
	_finale_entities.clear()


# ==============================================================================
# СПАВН АКТЁРОВ И РЕКВИЗИТА
# ==============================================================================
func _spawn_cutscene_actors(actors: Array) -> void:
	_cleanup_cutscene_actors()
	var world := _get_world()
	if world == null:
		return

	var quest_scene: PackedScene = load("res://scenes/entities/npc_quest.tscn") as PackedScene
	var enemy_scene: PackedScene = load("res://scenes/entities/npc_enemy.tscn") as PackedScene

	for a_var in actors:
		if typeof(a_var) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = a_var
		var kind := str(a.get("kind", "quest"))
		var actor_node: Node3D = null
		if kind == "enemy" and enemy_scene != null:
			var en := enemy_scene.instantiate() as Node3D
			en.set("enemy_type", str(a.get("enemy_type", "bandit")))
			en.set("boss_silikon", bool(a.get("boss", false)))
			actor_node = en
		elif quest_scene != null:
			var q := quest_scene.instantiate() as Node3D
			q.set("npc_id", str(a.get("npc_id", "kolya")))
			q.set("display_name", str(a.get("name", "Собеседник")))
			actor_node = q

		if actor_node == null:
			continue
		var aid := str(a.get("id", str(_spawned_actors.size())))
		actor_node.name = "CSActor_" + aid
		actor_node.set_meta("cs_actor_id", aid)
		world.add_child(actor_node)
		var raw_pos: Vector3 = a.get("pos", Vector3.ZERO)
		var grounded := _snap_pos_to_ground(raw_pos)
		actor_node.global_transform = Transform3D(Basis.IDENTITY, grounded)
		var avr := actor_node.get_node_or_null("VisualRoot") as Node3D
		if is_instance_valid(avr):
			avr.position = Vector3.ZERO
			avr.rotation = Vector3.ZERO
			avr.scale = Vector3.ONE
		if a.has("look_at") and actor_node.has_method("cutscene_face_point"):
			actor_node.call("cutscene_face_point", a["look_at"] as Vector3, 1.0)
		if a.has("init_anim"):
			var ia := str(a["init_anim"])
			if actor_node.has_method("set_hands_up"):
				actor_node.call("set_hands_up", ia == "Hands_Up")
			if actor_node.has_method("play_anim"):
				actor_node.call("play_anim", ia, 0.08, 1.0)
		actor_node.set_physics_process(false)
		_spawned_actors.append(actor_node)
		_actor_map[aid] = actor_node


func _cleanup_cutscene_actors() -> void:
	for a in _spawned_actors:
		if is_instance_valid(a):
			a.queue_free()
	_spawned_actors.clear()
	_actor_map.clear()


func _spawn_cutscene_props(props: Array) -> void:
	_cleanup_cutscene_props()
	if props.is_empty():
		return
	var world := _get_world()
	if world == null:
		return
	for p_var in props:
		if typeof(p_var) != TYPE_DICTIONARY:
			continue
		var p: Dictionary = p_var
		var kind := str(p.get("kind", "folder_docs"))
		var attach_actor := str(p.get("attach_actor", ""))
		if attach_actor != "" and _actor_map.has(attach_actor):
			var actor_n := _actor_map[attach_actor] as Node3D
			if is_instance_valid(actor_n):
				var skel: Skeleton3D = actor_n.call("get_cutscene_skeleton") as Skeleton3D if actor_n.has_method("get_cutscene_skeleton") else (actor_n.find_child("Skeleton3D", true, false) as Skeleton3D)
				if skel != null:
					var bone_n := str(p.get("bone", "Hand_R"))
					var attached := CharacterAssetLoaderScript.attach_prop_to_bone(skel, bone_n, kind)
					if attached != null:
						_spawned_props.append(attached)
						continue
		var prop_node := _build_story_prop_node(kind)
		if prop_node == null:
			continue
		prop_node.name = "CSProp_" + kind + "_" + str(_spawned_props.size())
		world.add_child(prop_node)
		prop_node.global_position = p.get("pos", Vector3.ZERO)
		prop_node.rotation_degrees = p.get("rot", Vector3.ZERO)
		_spawned_props.append(prop_node)


func _build_story_prop_node(kind: String) -> Node3D:
	# Приоритет №1: 12 реальных Blender-пропсов из assets/blender/props/
	var prop_aliases := {
		"coffee_mug": "coffee_cup",
		"paper_act": "folder_docs",
		"invoice": "folder_docs",
		"plan_sheet": "folder_docs",
		"usb": "usb_drive",
		"crowbar": "crowbar_small",
		"cap_kolya": "hat_cap_kolya",
	}
	var mapped_kind: String = prop_aliases.get(kind, kind)
	if CharacterAssetLoaderScript.has_prop(mapped_kind):
		var glb_prop := CharacterAssetLoaderScript.instantiate_prop(mapped_kind)
		if glb_prop != null:
			return glb_prop
	if kind == "cash_bundle" and ResourceLoader.exists("res://assets/blender/prop_cash_bundle.glb"):
		var pk := load("res://assets/blender/prop_cash_bundle.glb") as PackedScene
		if pk != null:
			return pk.instantiate() as Node3D
	if kind == "briefcase" and ResourceLoader.exists("res://assets/blender/prop_briefcase.glb"):
		var pk := load("res://assets/blender/prop_briefcase.glb") as PackedScene
		if pk != null:
			return pk.instantiate() as Node3D

	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	match kind:
		"crate_table":
			var box := BoxMesh.new()
			box.size = Vector3(0.68, 0.70, 0.56)
			mi.mesh = box
			mi.position = Vector3(0.0, 0.35, 0.0)
			mat.albedo_color = Color(0.42, 0.31, 0.21)
			mat.roughness = 0.88
		"paper_act", "invoice", "plan_sheet":
			var box := BoxMesh.new()
			box.size = Vector3(0.32, 0.008, 0.42)
			mi.mesh = box
			mat.albedo_color = Color(0.94, 0.91, 0.82)
			mat.roughness = 0.92
		"cash_bill":
			var box := BoxMesh.new()
			box.size = Vector3(0.16, 0.006, 0.075)
			mi.mesh = box
			mat.albedo_color = Color(0.42, 0.24, 0.48)
		"coffee_mug":
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.045
			cyl.bottom_radius = 0.04
			cyl.height = 0.11
			mi.mesh = cyl
			mi.position = Vector3(0.0, 0.055, 0.0)
			mat.albedo_color = Color(0.86, 0.84, 0.80)
		"food_bag":
			var box := BoxMesh.new()
			box.size = Vector3(0.28, 0.34, 0.16)
			mi.mesh = box
			mi.position = Vector3(0.0, 0.17, 0.0)
			mat.albedo_color = Color(0.78, 0.16, 0.18)
		"pm_wrapped":
			var box := BoxMesh.new()
			box.size = Vector3(0.24, 0.08, 0.16)
			mi.mesh = box
			mi.position = Vector3(0.0, 0.04, 0.0)
			mat.albedo_color = Color(0.30, 0.28, 0.25)
			mat.roughness = 0.85
		"broken_glasses":
			var box := BoxMesh.new()
			box.size = Vector3(0.15, 0.03, 0.06)
			mi.mesh = box
			mat.albedo_color = Color(0.12, 0.14, 0.16)
		_:
			var box := BoxMesh.new()
			box.size = Vector3(0.20, 0.12, 0.14)
			mi.mesh = box
			mat.albedo_color = Color(0.65, 0.65, 0.65)
	mi.material_override = mat
	root.add_child(mi)
	return root


func _cleanup_cutscene_props() -> void:
	for p in _spawned_props:
		if is_instance_valid(p):
			p.queue_free()
	_spawned_props.clear()


func _infer_zone_center(actors: Array, entry: Dictionary) -> Vector3:
	if entry.has("player_stand"):
		return entry["player_stand"] as Vector3
	if not actors.is_empty() and actors[0] is Dictionary and (actors[0] as Dictionary).has("pos"):
		return (actors[0] as Dictionary)["pos"] as Vector3
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node.global_position
	return Vector3.ZERO


func _get_world() -> Node3D:
	if is_instance_valid(GameManager.world_node):
		return GameManager.world_node
	return get_tree().current_scene as Node3D


func _get_cutscene_data(id: String) -> Dictionary:
	return CutsceneDataScript.get_cutscene_data(id)
