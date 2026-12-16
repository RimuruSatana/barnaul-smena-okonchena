extends Node
## Постановочный финал на Новом мосту через Обь (cs_8b): едущая ВАЗ-2109, 2 экипажа ДПС и 6-плановая камера.

const CutsceneGestureModScript := preload("res://scripts/cutscene_gesture_modifier.gd")

const BRIDGE_DECK_Y: float = 8.02
const BRIDGE_LANE_SOUTH_X: float = 316.8
const BRIDGE_LANE_NORTH_X: float = 323.15
const BRIDGE_TURN_CENTER_X: float = 319.90
const BRIDGE_TURN_RADIUS: float = 3.25

var _cm: Node
var _cam_ctrl: Node
var _director: Node
var _finale_root: Node3D = null
var finale_entities: Array[Node] = []
var _finale_prev_car: Node3D = null
var _finale_debug_state: Dictionary = {}


func setup(cm: Node, cam_ctrl: Node, director: Node) -> void:
	_cm = cm
	_cam_ctrl = cam_ctrl
	_director = director


func get_debug_state() -> Dictionary:
	return _finale_debug_state.duplicate(true)


func cleanup_finale_entities() -> void:
	if is_instance_valid(_finale_root):
		_finale_root.queue_free()
	_finale_root = null
	finale_entities.clear()


func restore_finale_player_exit(ended_id: String, player: Node3D) -> void:
	if ended_id == "cs_8b" and is_instance_valid(player):
		player.global_position = Vector3(315.4, 8.25, 912.0)
		player.rotation = Vector3.ZERO
		if is_instance_valid(_finale_prev_car):
			if _finale_prev_car.has_method("teleport_to"):
				_finale_prev_car.call("teleport_to", Vector3(318.2, 8.35, 912.0), 0.0)
			else:
				_finale_prev_car.global_position = Vector3(318.2, 8.35, 912.0)
				_finale_prev_car.rotation = Vector3.ZERO
	_finale_prev_car = null


func play_finale_bridge_cutscene(token: int) -> void:
	_finale_debug_state = {
		"started": true, "completed": false,
		"hero_start_pos": Vector3.ZERO, "hero_end_pos": Vector3.ZERO, "hero_distance_z": 0.0,
		"hero_min_y": 999.0, "hero_max_y": -999.0, "hero_wheel_spin_frames": 0,
		"oleg_seated": false, "kolya_seated": false,
		"oleg_gesture_attached": false, "kolya_gesture_attached": false,
		"dps_sirens_started_on": false, "dps_sirens_turned_off": false, "dps_uturn_completed": false,
		"dps_min_x": 999.0, "dps_max_x": -999.0, "dps1_final_yaw": 0.0, "dps2_final_yaw": 0.0,
		"shots_visited": [],
	}

	_finale_prev_car = GameManager.current_car if is_instance_valid(GameManager.current_car) else null

	GameManager.in_cutscene = true
	GameManager.clear_interaction_prompts()

	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("force_exit_car"):
		GameManager.player_node.call("force_exit_car")
	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("set_cutscene_driven"):
		GameManager.player_node.call("set_cutscene_driven", true, true)

	GameManager.cutscene_started.emit("cs_8b")
	_cm._zones.isolate_cutscene_zone(Vector3(320.0, 8.0, 820.0), 310.0, true, finale_entities, _director.get_actors())

	var world: Node3D = _cm._get_world()
	if world == null:
		_cm._finish_cutscene()
		return

	cleanup_finale_entities()
	_finale_root = Node3D.new()
	_finale_root.name = "FinaleBridgeStage"
	world.add_child(_finale_root)
	finale_entities.append(_finale_root)

	var car_2109_pk := load("res://scenes/entities/car_2109.tscn") as PackedScene
	var car_dps_pk := load("res://scenes/entities/car_dps.tscn") as PackedScene
	var npc_quest_pk := load("res://scenes/entities/npc_quest.tscn") as PackedScene
	if car_2109_pk == null or car_dps_pk == null or npc_quest_pk == null:
		_cm._finish_cutscene()
		return

	var hero_car := car_2109_pk.instantiate() as Node3D
	hero_car.name = "FinaleHeroVaz2109"
	hero_car.set("is_player_home_car", false)
	hero_car.set("default_paint_color", Color(0.90, 0.90, 0.88))
	_finale_root.add_child(hero_car)
	finale_entities.append(hero_car)
	if hero_car.has_method("_apply_paint_color"): hero_car.call("_apply_paint_color", Color(0.90, 0.90, 0.88))
	if hero_car.has_method("set_cutscene_controlled"): hero_car.call("set_cutscene_controlled", true)
	if hero_car.has_method("set_cutscene_clear_glass"): hero_car.call("set_cutscene_clear_glass", 0.16)
	if hero_car.has_method("set_cutscene_headlights"): hero_car.call("set_cutscene_headlights", true)
	if hero_car.has_method("set_cutscene_taillights"): hero_car.call("set_cutscene_taillights", false)

	var hero_z: float = 684.0
	hero_car.global_position = Vector3(BRIDGE_LANE_SOUTH_X, BRIDGE_DECK_Y, hero_z)
	hero_car.rotation = Vector3.ZERO
	_finale_debug_state["hero_start_pos"] = hero_car.global_position

	var kolya := npc_quest_pk.instantiate() as Node3D
	kolya.name = "FinalePassengerKolya"
	kolya.set("npc_id", "kolya")
	kolya.set("display_name", "Дядя Коля")
	_finale_root.add_child(kolya)
	finale_entities.append(kolya)
	kolya.set_physics_process(false)
	if kolya is CollisionObject3D:
		(kolya as CollisionObject3D).collision_layer = 0
		(kolya as CollisionObject3D).collision_mask = 0
	if kolya.has_method("play_anim"):
		kolya.call("play_anim", "Car_Passenger_Idle", 0.08, 1.0)
	_director.set_actor("kolya", kolya)

	var player := GameManager.player_node
	var oleg_mod: CutsceneGestureModScript = null
	var kolya_mod: CutsceneGestureModScript = null
	if is_instance_valid(player):
		oleg_mod = _director.attach_modifier_to_node("player", player) as CutsceneGestureModScript
		if is_instance_valid(oleg_mod):
			oleg_mod.configure("drive_driver", false, Vector3.ZERO, false, 1.0)
			oleg_mod.driver_glance_to_passenger = false
			_finale_debug_state["oleg_gesture_attached"] = true
		if player.has_method("cutscene_play_anim"):
			player.call("cutscene_play_anim", "Drive_Idle", 0.08, 1.0)
	kolya_mod = _director.attach_modifier_to_node("kolya", kolya) as CutsceneGestureModScript
	if is_instance_valid(kolya_mod):
		kolya_mod.configure("drive_passenger_listen", false, Vector3.ZERO, false, 1.0)
		_finale_debug_state["kolya_gesture_attached"] = true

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
		finale_entities.append(dps)
		if dps.has_method("set_cutscene_controlled"): dps.call("set_cutscene_controlled", true)
		if dps.has_method("set_cutscene_headlights"): dps.call("set_cutscene_headlights", true)
		if dps.has_method("set_cutscene_taillights"): dps.call("set_cutscene_taillights", false)
		if dps.has_method("set_siren"): dps.call("set_siren", true)
		if dps.has_method("set_siren_audio_volume_db"): dps.call("set_siren_audio_volume_db", float(cfg["siren_db"]))
		dps.global_position = Vector3(float(cfg["x"]), BRIDGE_DECK_Y, float(cfg["z"]))
		dps.rotation = Vector3.ZERO
		dps_cars.append(dps)
		dps_states.append({
			"phase": "chase", "x": float(cfg["x"]), "z": float(cfg["z"]), "yaw": 0.0,
			"speed": 11.4, "siren_on": true, "siren_off_t": float(cfg["siren_off_t"]),
			"phase_t": 0.0, "turn_anchor_z": 0.0, "turn_start_x": float(cfg["x"]),
		})
	_finale_debug_state["dps_sirens_started_on"] = true

	_spawn_finale_ambience("res://assets/audio/sfx/ambience_river_ob.ogg", -15.0)
	_spawn_finale_ambience("res://assets/audio/sfx/ambience_park_wind.ogg", -17.5)

	_cam_ctrl.activate_camera(false, 54.0)

	var vm := _cm.get_node_or_null("/root/VoiceManager")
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
		if not bool(_cm._is_playing) or int(_cm._play_token) != token or bool(_cm._skip_requested):
			break
		var dt := clampf(_cm.get_process_delta_time(), 0.002, 0.05) * maxf(0.1, float(_cm.debug_time_scale))

		if not kolya_line_started and elapsed >= t_kolya_start:
			kolya_line_started = true
			var txt1 := "Сделали мы их, Олежка! Новый мост за нами, Обь шумит, а в багажнике — на всю оставшуюся жизнь хватит!"
			if vm != null and vm.has_method("play_voice"):
				kolya_line_dur = maxf(6.8, float(vm.call("play_voice", "m8_kolya1", "Дядя Коля", txt1)))
			elif vm != null:
				vm.emit_signal("subtitle_changed", "Дядя Коля", txt1, true)
			if is_instance_valid(kolya_mod): kolya_mod.configure("drive_passenger_talk", true, Vector3.ZERO, false, 1.05)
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
			if is_instance_valid(kolya_mod): kolya_mod.configure("drive_passenger_listen", false, Vector3.ZERO, false, 1.0)
			if is_instance_valid(oleg_mod):
				oleg_mod.configure("drive_driver", true, Vector3.ZERO, false, 1.0)
				oleg_mod.driver_glance_to_passenger = true

		if oleg_line_started and elapsed > t_oleg_start + oleg_line_dur + 0.2 and is_instance_valid(oleg_mod):
			oleg_mod.is_speaking = false
			oleg_mod.driver_glance_to_passenger = false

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

		_sync_seated_character(player, hero_car.call("get_driver_seat_transform") as Transform3D)
		_sync_seated_character(kolya, hero_car.call("get_passenger_seat_transform") as Transform3D)
		if is_instance_valid(player): _finale_debug_state["oleg_seated"] = true
		if is_instance_valid(kolya): _finale_debug_state["kolya_seated"] = true

		var all_sirens_off := true
		var all_uturns_done := true
		for i in range(dps_cars.size()):
			var dps := dps_cars[i]
			var st: Dictionary = dps_states[i]
			_step_finale_dps_car(dps, st, elapsed, dt)
			if bool(st["siren_on"]): all_sirens_off = false
			if str(st["phase"]) != "retreat": all_uturns_done = false
			_finale_debug_state["dps_min_x"] = minf(float(_finale_debug_state["dps_min_x"]), dps.global_position.x)
			_finale_debug_state["dps_max_x"] = maxf(float(_finale_debug_state["dps_max_x"]), dps.global_position.x)
			if i == 0: _finale_debug_state["dps1_final_yaw"] = float(st["yaw"])
			elif i == 1: _finale_debug_state["dps2_final_yaw"] = float(st["yaw"])

		if all_sirens_off: _finale_debug_state["dps_sirens_turned_off"] = true
		if all_uturns_done: _finale_debug_state["dps_uturn_completed"] = true

		var shot := _compute_finale_camera_shot(elapsed, total_dur, hero_car.global_position, dps_cars, crane_anchor_z, crane_anchored)
		crane_anchor_z = float(shot["crane_z"])
		crane_anchored = bool(shot["crane_locked"])
		var shot_name := str(shot["name"])
		var is_cut := (shot_name != prev_shot_name)
		if is_cut:
			prev_shot_name = shot_name
			var visited: Array = _finale_debug_state["shots_visited"]
			if not (shot_name in visited): visited.append(shot_name)

		_cam_ctrl.apply_camera_pose(shot["cam"] as Vector3, shot["look"] as Vector3, float(shot["fov"]), float(shot["sway"]), is_cut, dt, false)
		await _cm.get_tree().process_frame
		elapsed += dt

	_finale_debug_state["completed"] = not bool(_cm._skip_requested)


func _compute_finale_camera_shot(elapsed: float, total_dur: float, car_pos: Vector3, dps_cars: Array[Node3D], crane_z: float, crane_locked: bool) -> Dictionary:
	var shot_name := ""
	var cam_pos := Vector3.ZERO; var look_pos := Vector3.ZERO; var fov_now := 48.0; var sway_amp := 0.012
	if elapsed < 2.35:
		shot_name = "bridge_flyby"
		var u := clampf(elapsed / 2.35, 0.0, 1.0); var su := u * u * (3.0 - 2.0 * u)
		cam_pos = car_pos + Vector3(3.6, 1.55, 7.6).lerp(Vector3(4.5, 2.35, -3.2), su)
		look_pos = car_pos + Vector3(0.0, 0.92, 0.8).lerp(Vector3(0.0, 0.95, -5.5), su)
		fov_now = lerpf(54.0, 50.0, su); sway_amp = 0.016
	elif elapsed < 6.25:
		shot_name = "hood_windshield"
		var u := clampf((elapsed - 2.35) / 3.90, 0.0, 1.0)
		cam_pos = car_pos + Vector3(0.08, 1.32, 2.05).lerp(Vector3(-0.22, 1.29, 1.88), u)
		look_pos = car_pos + Vector3(-0.04, 1.12, 0.04).lerp(Vector3(-0.14, 1.14, 0.04), u)
		fov_now = lerpf(44.0, 41.0, u); sway_amp = 0.008
	elif elapsed < 9.15:
		shot_name = "cabin_side_twoshot"
		var u := clampf((elapsed - 6.25) / 2.90, 0.0, 1.0)
		cam_pos = car_pos + Vector3(-2.05, 1.24, 0.56).lerp(Vector3(-1.85, 1.22, 0.16), u)
		look_pos = car_pos + Vector3(0.24, 1.16, 0.04)
		fov_now = lerpf(43.0, 40.0, u); sway_amp = 0.009
	elif elapsed < 13.75:
		shot_name = "rear_window_police_uturn"
		var u := clampf((elapsed - 9.15) / 4.60, 0.0, 1.0); var su := u * u * (3.0 - 2.0 * u)
		cam_pos = car_pos + Vector3(0.05, 1.56, -1.65).lerp(Vector3(0.85, 2.25, -3.50), su)
		var dps1_pos := dps_cars[0].global_position if not dps_cars.is_empty() else (car_pos + Vector3(0.0, 0.0, -24.0))
		var dps2_pos := dps_cars[1].global_position if dps_cars.size() > 1 else dps1_pos
		look_pos = (car_pos + Vector3(0.0, 1.05, -14.0)).lerp(dps1_pos.lerp(dps2_pos, 0.35) + Vector3(0.0, 0.95, 0.0), smoothstep(0.0, 0.25, u))
		fov_now = lerpf(50.0, 44.0, su); sway_amp = 0.014
	elif elapsed < 16.05:
		shot_name = "oleg_closeup"
		var u := clampf((elapsed - 13.75) / 2.30, 0.0, 1.0)
		cam_pos = car_pos + Vector3(-0.78, 1.25, 1.55).lerp(Vector3(-0.46, 1.23, 1.44), u)
		look_pos = car_pos + Vector3(0.32, 1.18, 0.06)
		fov_now = lerpf(39.0, 36.0, u); sway_amp = 0.007
	else:
		shot_name = "farewell_crane"
		if not crane_locked: crane_locked = true; crane_z = car_pos.z - 6.0
		var u := clampf((elapsed - 16.05) / maxf(0.5, total_dur - 16.05), 0.0, 1.0); var su := 1.0 - pow(1.0 - u, 2.0)
		cam_pos = Vector3(lerpf(318.8, 320.0, su), lerpf(10.6, 17.6, su), lerpf(crane_z, crane_z - 8.5, su))
		look_pos = car_pos + Vector3(0.0, 1.0, 4.0)
		fov_now = lerpf(50.0, 58.0, su); sway_amp = 0.012
	return {"name": shot_name, "cam": cam_pos, "look": look_pos, "fov": fov_now, "sway": sway_amp, "crane_z": crane_z, "crane_locked": crane_locked}


func _step_finale_dps_car(dps: Node3D, st: Dictionary, elapsed: float, dt: float) -> void:
	var phase := str(st["phase"]); var steer_vis := 0.0; var speed := float(st["speed"])
	if phase == "chase":
		if elapsed >= float(st["siren_off_t"]):
			st["phase"] = "brake"; st["phase_t"] = 0.0; st["siren_on"] = false
			if dps.has_method("set_siren"): dps.call("set_siren", false)
			if dps.has_method("set_cutscene_taillights"): dps.call("set_cutscene_taillights", true)
		else:
			st["z"] = float(st["z"]) + speed * dt; st["yaw"] = 0.0
	elif phase == "brake":
		var pt := float(st["phase_t"]) + dt; st["phase_t"] = pt
		var u := clampf(pt / 1.10, 0.0, 1.0)
		speed = lerpf(11.4, 4.2, 1.0 - pow(1.0 - u, 2.0)); st["speed"] = speed
		st["z"] = float(st["z"]) + speed * dt
		st["x"] = lerpf(float(st["turn_start_x"]), BRIDGE_TURN_CENTER_X - BRIDGE_TURN_RADIUS, u); st["yaw"] = 0.0
		if pt >= 1.10: st["phase"] = "uturn"; st["phase_t"] = 0.0; st["turn_anchor_z"] = float(st["z"])
	elif phase == "uturn":
		var pt := float(st["phase_t"]) + dt; st["phase_t"] = pt
		var u := clampf(pt / 2.45, 0.0, 1.0); var angle := (u * u * (3.0 - 2.0 * u)) * PI
		st["x"] = BRIDGE_TURN_CENTER_X - BRIDGE_TURN_RADIUS * cos(angle)
		st["z"] = float(st["turn_anchor_z"]) + BRIDGE_TURN_RADIUS * sin(angle)
		st["yaw"] = angle; speed = lerpf(4.4, 5.2, sin(u * PI)); st["speed"] = speed; steer_vis = 0.46 * sin(u * PI)
		if u > 0.55 and dps.has_method("set_cutscene_taillights"): dps.call("set_cutscene_taillights", false)
		if pt >= 2.45: st["phase"] = "retreat"; st["phase_t"] = 0.0; st["x"] = BRIDGE_TURN_CENTER_X + BRIDGE_TURN_RADIUS; st["yaw"] = PI
	else:
		var pt := float(st["phase_t"]) + dt; st["phase_t"] = pt
		speed = lerpf(5.0, 10.8, clampf(pt / 2.2, 0.0, 1.0)); st["speed"] = speed
		st["z"] = float(st["z"]) - speed * dt; st["yaw"] = PI

	var road_vib := sin(elapsed * 10.5 + float(st["siren_off_t"])) * 0.007
	dps.global_position = Vector3(float(st["x"]), BRIDGE_DECK_Y + road_vib, float(st["z"]))
	dps.rotation = Vector3(0.0, float(st["yaw"]), -steer_vis * 0.06)
	if dps.has_method("spin_cutscene_wheels"): dps.call("spin_cutscene_wheels", speed, steer_vis, dt)
	if dps.has_method("set_cutscene_engine_audio"): dps.call("set_cutscene_engine_audio", false, 0.0, 0.0, dt)


func _sync_seated_character(actor: Node3D, seat_xf: Transform3D) -> void:
	if not is_instance_valid(actor): return
	actor.global_transform = seat_xf
	var vr := actor.get_node_or_null("VisualRoot") as Node3D
	if is_instance_valid(vr):
		vr.position = Vector3(0.0, -0.52, 0.0); vr.rotation = Vector3(0.0, PI, 0.0)


func _spawn_finale_ambience(stream_path: String, volume_db: float) -> void:
	if not is_instance_valid(_finale_root) or not ResourceLoader.exists(stream_path): return
	var st := load(stream_path) as AudioStream
	if st == null: return
	var p := AudioStreamPlayer.new()
	p.stream = st; p.bus = "SFX"; p.volume_db = volume_db
	_finale_root.add_child(p); p.play()
