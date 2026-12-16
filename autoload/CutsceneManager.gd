extends Node
## Координатор кинематографических кат-сцен (CutscenePlayer): интро глав GTA 6, бит-сцены и пропуск по Space/Esc.

signal cutscene_finished(cutscene_id: String)

const CutsceneDataScript := preload("res://scripts/cutscene_scripts_data.gd")
const ChapterTitleUIScript := preload("res://scripts/cutscenes/cutscene_chapter_title_ui.gd")
const CameraControllerScript := preload("res://scripts/cutscenes/cutscene_camera_controller.gd")
const ActorDirectorScript := preload("res://scripts/cutscenes/cutscene_actor_director.gd")
const ZoneAndPropsScript := preload("res://scripts/cutscenes/cutscene_zone_and_props.gd")
const ChapterIntrosScript := preload("res://scripts/cutscenes/cutscene_chapter_intros.gd")
const FinaleBridgeScript := preload("res://scripts/cutscenes/finale_bridge_cutscene.gd")

const SKIP_HOLD_DURATION: float = 1.0
const CHAPTER_INTROS: Dictionary = ChapterIntrosScript.CHAPTER_INTROS

var _is_playing: bool = false
var _current_id: String = ""
var _play_token: int = 0
var _skip_requested: bool = false
var _skip_hold_time: float = 0.0
var _test_skip_holding: bool = false
var _chapter_title_active: bool = false
var debug_time_scale: float = 1.0
var _saved_pre_beat_pos: Vector3 = Vector3.ZERO
var _restore_pos_after_beat: bool = false

var _title_ui: ChapterTitleUIScript
var _cam_ctrl: CameraControllerScript
var _director: ActorDirectorScript
var _zones: ZoneAndPropsScript
var _intros: ChapterIntrosScript
var _finale: FinaleBridgeScript


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cam_ctrl = CameraControllerScript.new()
	_director = ActorDirectorScript.new()
	_zones = ZoneAndPropsScript.new()
	_title_ui = ChapterTitleUIScript.new()
	_intros = ChapterIntrosScript.new()
	_finale = FinaleBridgeScript.new()
	for mod in [_cam_ctrl, _director, _zones, _title_ui, _intros, _finale]:
		add_child(mod)
	_cam_ctrl.setup(self)
	_director.setup(self, _cam_ctrl)
	_zones.setup(self, _director)
	_title_ui.setup(self)
	_intros.setup(self, _cam_ctrl, _director, _zones)
	_finale.setup(self, _cam_ctrl, _director)
	_cam_ctrl.init_camera()
	_title_ui.build_overlay()
	set_process(false)


func _exit_tree() -> void:
	if _director != null:
		_director.cleanup_gesture_modifiers()
		_director.cleanup_cutscene_actors()
	if _zones != null:
		_zones.cleanup_cutscene_props()
		_zones.restore_isolated_nodes()
	if _finale != null:
		_finale.cleanup_finale_entities()


func show_chapter_title(roman: String, subtitle: String, location_tag: String = "БАРНАУЛ • ОКТЯБРЬ 2006", duration: float = 3.6, use_slowmo: bool = true) -> void:
	_chapter_title_active = true
	await _title_ui.show_chapter_title(roman, subtitle, location_tag, duration, use_slowmo)
	_chapter_title_active = false


func _unhandled_input(event: InputEvent) -> void:
	if not _is_playing:
		return
	if event is InputEventKey:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_SPACE or kc == KEY_ESCAPE:
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _is_playing:
		_skip_hold_time = 0.0
		set_process(false)
		return
	_cam_ctrl.advance_sway_time(delta * maxf(0.1, debug_time_scale))
	var holding := _test_skip_holding \
		or Input.is_physical_key_pressed(KEY_SPACE) \
		or Input.is_physical_key_pressed(KEY_ESCAPE) \
		or Input.is_key_pressed(KEY_SPACE) \
		or Input.is_key_pressed(KEY_ESCAPE)
	if holding:
		_skip_hold_time += delta
		if _skip_hold_time >= SKIP_HOLD_DURATION:
			_skip_hold_time = 0.0
			skip_cutscene()
	else:
		_skip_hold_time = maxf(0.0, _skip_hold_time - delta * 2.8)
	_director.update_live_gaze_targets()


func set_test_skip_holding(holding: bool) -> void: _test_skip_holding = holding
func get_skip_progress() -> float: return clampf(_skip_hold_time / SKIP_HOLD_DURATION, 0.0, 1.0) if _is_playing else 0.0
func is_playing() -> bool: return _is_playing
func get_finale_debug_state() -> Dictionary: return _finale.get_debug_state()
func get_active_gesture_modifiers() -> Dictionary: return _director.get_modifiers_copy()
func resolve_safe_camera_pos(look_target: Vector3, desired_pos: Vector3) -> Vector3: return _cam_ctrl.resolve_safe_camera_pos(look_target, desired_pos)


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
	match cutscene_id:
		"cs_intro_tram", "cs_ch1_intro": await play_chapter_intro_cutscene(1); return
		"cs_ch2_intro": await play_chapter_intro_cutscene(2); return
		"cs_ch3_intro": await play_chapter_intro_cutscene(3); return
		"cs_ch4_intro": await play_chapter_intro_cutscene(4); return
		"cs_ch5_intro": await play_chapter_intro_cutscene(5); return
		"cs_8b": await play_finale_bridge_cutscene(); return
	var data := _get_cutscene_data(cutscene_id)
	if data.is_empty():
		cutscene_finished.emit(cutscene_id)
		return
	var actors: Array = data.get("actors", [])
	var entry: Dictionary = data.get("entry", {})
	await play_cutscene(data.get("steps", []), cutscene_id, actors, data.get("props", []), entry, data.get("zone_center", _infer_zone_center(actors, entry)), float(data.get("zone_radius", 40.0)))


func _begin_cutscene_session(cutscene_id: String) -> int:
	if _is_playing:
		var vm := get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("stop_voice"):
			vm.call("stop_voice")
		_finish_cutscene()
	_play_token += 1
	_is_playing = true
	_skip_requested = false
	_skip_hold_time = 0.0
	_current_id = cutscene_id
	_restore_pos_after_beat = false
	_cam_ctrl.capture_prev_camera()
	set_process(true)
	return _play_token


func play_cutscene(steps: Array, cutscene_id: String = "custom", actors: Array = [], props: Array = [], entry: Dictionary = {}, zone_center: Vector3 = Vector3.ZERO, zone_radius: float = 40.0) -> void:
	var token := _begin_cutscene_session(cutscene_id)
	GameManager.in_cutscene = true
	GameManager.clear_interaction_prompts()

	if is_instance_valid(GameManager.current_car):
		var c := GameManager.current_car
		if c is RigidBody3D: (c as RigidBody3D).linear_velocity = Vector3.ZERO; (c as RigidBody3D).angular_velocity = Vector3.ZERO
		if c is VehicleBody3D: (c as VehicleBody3D).engine_force = 0.0; (c as VehicleBody3D).brake = 80.0; (c as VehicleBody3D).steering = 0.0
		if not entry.is_empty() and is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("force_exit_car"):
			GameManager.player_node.call("force_exit_car")

	GameManager.cutscene_started.emit(cutscene_id)
	var effective_center := zone_center if zone_center != Vector3.ZERO else _infer_zone_center(actors, entry)
	_director.spawn_cutscene_actors(actors)
	_zones.spawn_cutscene_props(props)
	_zones.isolate_cutscene_zone(effective_center, zone_radius, false, _finale.finale_entities, _director.get_actors())
	_director.attach_all_gesture_modifiers()

	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("set_cutscene_driven"):
		GameManager.player_node.call("set_cutscene_driven", true, true)
	_cam_ctrl.activate_camera(true)

	if DisplayServer.get_name() != "headless" and is_instance_valid(_cam_ctrl.get_prev_camera()):
		var first := _extract_first_shot(entry, steps, effective_center)
		if (first["cam"] as Vector3) != Vector3.ZERO and _cam_ctrl.get_camera().global_position.distance_to(first["cam"] as Vector3) <= 45.0:
			await _cam_ctrl.run_seamless_entry_swoop(first["cam"] as Vector3, first["look"] as Vector3, float(first["fov"]), 0.85, token)

	if not entry.is_empty():
		await _director.run_player_approach(entry, token)
	for step_var in steps:
		if not _is_playing or _play_token != token or _skip_requested: break
		if typeof(step_var) == TYPE_DICTIONARY:
			await _run_step(step_var as Dictionary, token)
	if _play_token == token and _is_playing and not _skip_requested and DisplayServer.get_name() != "headless":
		await _cam_ctrl.run_seamless_exit_swoop(0.68, token)
	if _play_token == token and _is_playing:
		_finish_cutscene()


func _extract_first_shot(entry: Dictionary, steps: Array, center: Vector3) -> Dictionary:
	var c := Vector3.ZERO; var l := Vector3.ZERO; var f := 50.0
	if not entry.is_empty() and entry.has("cam_from"):
		c = entry["cam_from"] as Vector3; l = entry.get("look_from", center + Vector3(0.0, 1.45, 0.0)) as Vector3; f = float(entry.get("fov", 50.0))
	elif not steps.is_empty() and steps[0] is Dictionary:
		var st0 := steps[0] as Dictionary
		if st0.has("sub_shots") and not (st0["sub_shots"] as Array).is_empty():
			var sh0 := (st0["sub_shots"] as Array)[0] as Dictionary
			c = sh0.get("cam_from", Vector3.ZERO) as Vector3; l = sh0.get("look_from", sh0.get("look_at", center)) as Vector3; f = float(sh0.get("fov", 50.0))
		elif st0.has("cam_from"):
			c = st0["cam_from"] as Vector3; l = st0.get("look_from", st0.get("look_at", center)) as Vector3; f = float(st0.get("fov", 50.0))
	return {"cam": c, "look": l, "fov": f}


func play_story_beat(beat_id: String, anchor: Vector3, actor_specs: Array, lines: Array, player_anim: String = "Idle", player_prop: String = "", music_track: String = "", music_var: String = "FILTERED_CUTSCENE", remote_scene: bool = false) -> void:
	var token := _begin_cutscene_session(beat_id)
	GameManager.in_cutscene = true
	GameManager.clear_interaction_prompts()
	GameManager.cutscene_started.emit(beat_id)

	var player := GameManager.player_node
	if is_instance_valid(player):
		if remote_scene: _saved_pre_beat_pos = player.global_position; _restore_pos_after_beat = true
		if player.has_method("force_exit_car") and bool(player.get("is_in_car")):
			player.call("force_exit_car")
			if remote_scene: _saved_pre_beat_pos = player.global_position

	var safe_anchor: Vector3 = _director.snap_pos_to_ground(anchor)
	if not remote_scene and is_instance_valid(player): safe_anchor = _director.resolve_safe_beat_anchor(safe_anchor, player)
	var world_n := _get_world()
	if safe_anchor.y > -20.0 and is_instance_valid(world_n) and world_n.has_method("get_clear_surface_pos"):
		safe_anchor = _director.snap_pos_to_ground(world_n.call("get_clear_surface_pos", safe_anchor, 3.0) as Vector3)
	_zones.isolate_cutscene_zone(safe_anchor, 36.0, false, _finale.finale_entities, _director.get_actors())

	if music_track != "":
		var mmus := get_node_or_null("/root/MusicManager")
		if mmus != null and mmus.has_method("set_mission_music"): mmus.call("set_mission_music", music_track, music_var, 0.7)

	if is_instance_valid(player):
		if remote_scene: player.visible = false
		else:
			_director.ground_and_reset_player(player, safe_anchor)
			if player.has_method("set_cutscene_driven"): player.call("set_cutscene_driven", true, true)
			if player_anim != "" and player.has_method("cutscene_play_anim"): player.call("cutscene_play_anim", player_anim, 0.14, 1.0)
			_zones.attach_player_prop(player, player_prop)

	var normalized_actors: Array = []
	for spec_v in actor_specs:
		if not (spec_v is Dictionary): continue
		var s: Dictionary = spec_v
		normalized_actors.append({
			"id": str(s.get("id", "actor_%d" % normalized_actors.size())), "kind": str(s.get("kind", "quest")),
			"npc_id": str(s.get("npc_id", "kolya")), "enemy_type": str(s.get("enemy_type", "bandit")),
			"name": str(s.get("name", "Собеседник")),
			"pos": _director.snap_pos_to_ground(s.get("pos", safe_anchor + (s.get("offset", Vector3(2.2, 0.0, -1.8)) as Vector3)) as Vector3),
			"look_at": s.get("look_at", safe_anchor), "init_anim": str(s.get("anim", "Talk_Calm")),
		})
	_director.spawn_cutscene_actors(normalized_actors)
	if is_instance_valid(player) and not _director.get_actors().is_empty() and player.has_method("cutscene_face_point"):
		player.call("cutscene_face_point", _director.get_actors()[0].global_position, 1.0)
	_director.attach_all_gesture_modifiers()

	for spec_v in actor_specs:
		if spec_v is Dictionary and str((spec_v as Dictionary).get("prop", "")) != "":
			_zones.spawn_cutscene_props([{"kind": str((spec_v as Dictionary)["prop"]), "attach_actor": str((spec_v as Dictionary).get("id", ""))}])

	_cam_ctrl.activate_camera(true)
	var vm := get_node_or_null("/root/VoiceManager")
	if DisplayServer.get_name() != "headless":
		var first_look := safe_anchor + Vector3(0.4, 1.48, -0.4)
		await _cam_ctrl.run_seamless_entry_swoop(safe_anchor + Vector3(-2.6, 1.72, 3.1), first_look, 46.0, 0.72, token)
		for idx in range(lines.size()):
			if _skip_requested or _play_token != token: break
			var ln: Dictionary = lines[idx]
			if vm != null: vm.emit_signal("subtitle_changed", str(ln.get("spk", "")), str(ln.get("txt", "")), true)
			if ln.has("player_anim") and is_instance_valid(player) and player.has_method("cutscene_play_anim"): player.call("cutscene_play_anim", str(ln["player_anim"]), 0.14, 1.0)
			if ln.has("actor_anim") and ln.has("actor_id"):
				var an := _director.get_actor(str(ln["actor_id"]))
				if is_instance_valid(an) and an.has_method("play_anim"): an.call("play_anim", str(ln["actor_anim"]), 0.14, 1.0)
			var c_a := safe_anchor + (Vector3(-2.4, 1.66, 2.7) if idx % 2 == 0 else Vector3(2.8, 1.62, 2.3))
			var c_b := safe_anchor + (Vector3(-1.9, 1.60, 2.2) if idx % 2 == 0 else Vector3(2.1, 1.56, 1.8))
			await _cam_ctrl.tween_camera_shot(c_a, c_b, first_look, first_look + Vector3(0.0, 0.04, -0.2), float(ln.get("dur", 2.9)), token, 45.0, 41.0)
		if vm != null: vm.emit_signal("subtitle_changed", "", "", false)
		if not _skip_requested and _play_token == token: await _cam_ctrl.run_seamless_exit_swoop(0.62, token)
	else:
		await get_tree().process_frame
	if _play_token == token and _is_playing: _finish_cutscene()


func play_chapter_intro_cutscene(chapter_num: int) -> void:
	await _intros.play_chapter_intro_cutscene(chapter_num)


func play_finale_bridge_cutscene() -> void:
	var token := _begin_cutscene_session("cs_8b")
	await _finale.play_finale_bridge_cutscene(token)
	if _play_token == token and _is_playing:
		_finish_cutscene()


func _run_step(step: Dictionary, token: int) -> void:
	var min_dur := float(step.get("duration", 2.8))
	var voice_id := str(step.get("voice_id", ""))
	var speaker := str(step.get("speaker", ""))
	var line_text := str(step.get("text", ""))
	var voice_dur := 0.0
	var vm := get_node_or_null("/root/VoiceManager")
	if voice_id != "" and vm != null and vm.has_method("play_voice"):
		voice_dur = float(vm.call("play_voice", voice_id, speaker, line_text))
	elif line_text != "" and vm != null:
		vm.emit_signal("subtitle_changed", speaker, line_text, true)

	var step_dur := maxf(min_dur, voice_dur + (0.28 if voice_dur > 0.0 else 0.0))
	_director.apply_step_choreography(step, step_dur)
	var sub_shots: Array = step.get("sub_shots", [])
	if sub_shots.is_empty():
		var cf: Vector3 = step.get("cam_from", Vector3(0.0, 4.0, 10.0))
		var lf: Vector3 = step.get("look_at", Vector3.ZERO)
		sub_shots = [{"t": 0.0, "cam_from": cf, "cam_to": step.get("cam_to", cf), "look_from": lf, "look_to": step.get("look_at_to", lf), "fov": float(step.get("fov", 50.0)), "sway": 0.018}]

	var prev_idx := -1; var elapsed := 0.0
	while elapsed < step_dur:
		if not _is_playing or _play_token != token or _skip_requested: return
		var dt := clampf(get_process_delta_time(), 0.002, 0.05) * maxf(0.1, debug_time_scale)
		var norm_t := clampf(elapsed / maxf(0.05, step_dur), 0.0, 1.0)
		var sidx := _pick_subshot_index(sub_shots, norm_t)
		var sh: Dictionary = sub_shots[sidx]
		var is_cut := (sidx != prev_idx)
		if is_cut:
			prev_idx = sidx
			if sh.has("anims") or sh.has("gestures") or sh.has("gaze") or sh.has("point_targets"):
				var merged := step.duplicate()
				for key in ["anims", "gestures", "gaze", "point_targets"]:
					if sh.has(key): merged[key] = sh[key]
				_director.apply_step_choreography(merged, step_dur * (1.0 - norm_t))

		var t0 := float(sh.get("t", 0.0))
		var t1 := float((sub_shots[sidx + 1] as Dictionary).get("t", 1.0)) if (sidx + 1 < sub_shots.size()) else 1.0
		var local_t := clampf((norm_t - t0) / maxf(0.02, t1 - t0), 0.0, 1.0)
		var st := local_t * local_t * (3.0 - 2.0 * local_t)
		var c_from: Vector3 = sh.get("cam_from", Vector3(0.0, 2.0, 5.0))
		var l_from: Vector3 = sh.get("look_from", sh.get("look_at", Vector3.ZERO))
		var fov0 := float(sh.get("fov", step.get("fov", 48.0)))
		_cam_ctrl.apply_camera_pose(c_from.lerp(sh.get("cam_to", c_from) as Vector3, st), l_from.lerp(sh.get("look_to", sh.get("look_at_to", l_from)) as Vector3, st), lerpf(fov0, float(sh.get("fov_to", fov0)), st), float(sh.get("sway", 0.018)), is_cut, dt, true)
		await get_tree().process_frame
		elapsed += dt


func _pick_subshot_index(sub_shots: Array, norm_t: float) -> int:
	var best := 0
	for i in range(sub_shots.size()):
		if typeof(sub_shots[i]) == TYPE_DICTIONARY and norm_t >= float((sub_shots[i] as Dictionary).get("t", 0.0)) - 0.0001:
			best = i
	return best


func _finish_cutscene() -> void:
	if not _is_playing: return
	_is_playing = false
	_chapter_title_active = false
	set_process(false)
	_skip_hold_time = 0.0
	var ended_id := _current_id
	_current_id = ""

	_director.cleanup_gesture_modifiers()
	_director.cleanup_cutscene_actors()
	_zones.cleanup_cutscene_props()
	_finale.cleanup_finale_entities()
	_zones.restore_isolated_nodes()
	_title_ui.hide_immediate()

	if is_instance_valid(GameManager.player_node):
		var p := GameManager.player_node
		p.visible = true
		if _restore_pos_after_beat:
			_restore_pos_after_beat = false
			p.global_position = _director.snap_pos_to_ground(_saved_pre_beat_pos)
			if p is CharacterBody3D: (p as CharacterBody3D).velocity = Vector3.ZERO
		var vr := p.get_node_or_null("VisualRoot") as Node3D
		if is_instance_valid(vr): vr.position = Vector3.ZERO; vr.rotation.x = 0.0; vr.rotation.z = 0.0
		_finale.restore_finale_player_exit(ended_id, p)
		if p.has_method("set_cutscene_driven"): p.call("set_cutscene_driven", false, false)
		if p.has_method("reset_action_anim"): p.call("reset_action_anim")

	_cam_ctrl.restore_gameplay_camera()
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null: vm.emit_signal("subtitle_changed", "", "", false)
	GameManager.in_cutscene = false
	if GameManager.game_started and not GameManager.ui_modal_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	GameManager.cutscene_ended.emit(ended_id)
	cutscene_finished.emit(ended_id)


func _infer_zone_center(actors: Array, entry: Dictionary) -> Vector3:
	if entry.has("player_stand"): return entry["player_stand"] as Vector3
	if not actors.is_empty() and actors[0] is Dictionary and (actors[0] as Dictionary).has("pos"): return (actors[0] as Dictionary)["pos"] as Vector3
	if is_instance_valid(GameManager.player_node): return GameManager.player_node.global_position
	return Vector3.ZERO


func _get_world() -> Node3D:
	if is_instance_valid(GameManager.world_node): return GameManager.world_node
	return get_tree().current_scene as Node3D


func _get_cutscene_data(id: String) -> Dictionary:
	return CutsceneDataScript.get_cutscene_data(id)
