extends Node
## Камерные перелёты меню/мира (flyover, entry swoop, exit ascent), спавн игрока, возрождение и спасатель на воде.

const PLAYER_SCENE := preload("res://scenes/entities/player.tscn")
const CAR_2109_SCENE := preload("res://scenes/entities/car_2109.tscn")

var _w: Node3D
var _water_rescue_cooldown_ms: int = 0
var _saved_canvas_states: Dictionary = {}


func setup(world: Node3D) -> void:
	_w = world


func hide_canvases_for_flyover() -> void:
	for child in _w.get_children():
		if child is CanvasLayer:
			var cl := child as CanvasLayer
			_saved_canvas_states[cl.get_instance_id()] = {
				"mode": cl.process_mode,
				"vis": cl.visible,
			}
			cl.visible = false
			cl.process_mode = Node.PROCESS_MODE_DISABLED


func restore_canvases_after_flyover() -> void:
	for child in _w.get_children():
		if child is CanvasLayer:
			var cl := child as CanvasLayer
			var st: Dictionary = _saved_canvas_states.get(cl.get_instance_id(), {})
			cl.process_mode = int(st.get("mode", Node.PROCESS_MODE_PAUSABLE))
			if cl.name == "BigMap":
				cl.visible = false
			else:
				cl.visible = bool(st.get("vis", true))
	_saved_canvas_states.clear()


func deferred_start_mode() -> void:
	var resumed_save := false
	if GameManager.has_pending_save_load:
		GameManager.apply_saved_state()
		resumed_save = GameManager.loaded_from_save

	var entry_data: Dictionary = GameManager.pending_entry_cam_data.duplicate(true)
	GameManager.pending_entry_cam_data.clear()
	if bool(entry_data.get("active", false)) and DisplayServer.get_name() != "headless":
		_play_gta_entry_swoop(entry_data, resumed_save)
		return
	_finish_start_mode(resumed_save)


func _play_gta_entry_swoop(entry_data: Dictionary, resumed_save: bool) -> void:
	var player := GameManager.player_node
	var target_cam: Camera3D = null
	if is_instance_valid(player):
		target_cam = player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if target_cam == null:
		_finish_start_mode(resumed_save)
		return

	var ppos := player.global_position
	var start_pos: Vector3 = entry_data.get("cam_pos", ppos + Vector3(0.0, 145.0, 62.0))
	var start_look: Vector3 = entry_data.get("look_pos", ppos + Vector3(0.0, 1.4, 0.0))
	var start_fov: float = float(entry_data.get("fov", 52.0))

	var swoop_cam := Camera3D.new()
	swoop_cam.name = "EntrySwoopCamera"
	swoop_cam.fov = start_fov
	swoop_cam.near = 0.2
	swoop_cam.far = 1800.0
	_w.add_child(swoop_cam)
	swoop_cam.look_at_from_position(start_pos, start_look, Vector3.UP)
	swoop_cam.current = true

	var start_quat := swoop_cam.global_transform.basis.get_rotation_quaternion()
	var hud_layer := _w.get_node_or_null("HUD") as CanvasLayer
	if is_instance_valid(hud_layer):
		hud_layer.visible = false
	GameManager.in_cutscene = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	var vm := _w.get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", "ui_map_close", -5.0)

	var end_xf := target_cam.global_transform
	var end_pos := end_xf.origin
	var end_quat := end_xf.basis.get_rotation_quaternion()
	var end_fov := target_cam.fov
	var mid_pos := start_pos.lerp(end_pos, 0.55) + Vector3(0.0, 18.0, 0.0)

	var tw := _w.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(swoop_cam):
			return
		var cur_end_pos := target_cam.global_transform.origin if is_instance_valid(target_cam) else end_pos
		var cur_end_quat := target_cam.global_transform.basis.get_rotation_quaternion() if is_instance_valid(target_cam) else end_quat
		var omt := 1.0 - t
		var pos := omt * omt * start_pos + 2.0 * omt * t * mid_pos + t * t * cur_end_pos
		var q := start_quat.slerp(cur_end_quat, smoothstep(0.10, 1.0, t))
		swoop_cam.global_transform = Transform3D(Basis(q), pos)
		swoop_cam.fov = lerpf(start_fov, end_fov, t)
	, 0.0, 1.0, 2.05)

	tw.tween_callback(func() -> void:
		if is_instance_valid(target_cam):
			target_cam.current = true
		if is_instance_valid(swoop_cam):
			swoop_cam.queue_free()
		if is_instance_valid(hud_layer):
			hud_layer.visible = true
		GameManager.in_cutscene = false
		var wm := _w.get_node_or_null("/root/WeatherManager")
		if wm != null and wm.has_method("apply_graphics_quality"):
			wm.call("apply_graphics_quality")
		_finish_start_mode(resumed_save)
	)


func exit_to_main_menu_smooth() -> void:
	_w.get_tree().paused = false
	Engine.time_scale = 1.0
	GameManager.set_ui_modal(false)

	if DisplayServer.get_name() == "headless":
		GameManager.game_started = false
		GameManager.pending_menu_cam_data.clear()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_w.get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
		return

	var focus_pos: Vector3 = _w.get_player_or_car_pos()
	var vp := _w.get_viewport()
	var active_cam: Camera3D = vp.get_camera_3d() if vp != null else null
	var start_pos := active_cam.global_position if is_instance_valid(active_cam) else (focus_pos + Vector3(0.0, 2.2, 4.5))
	var start_quat := active_cam.global_transform.basis.get_rotation_quaternion() if is_instance_valid(active_cam) else Quaternion.IDENTITY
	var start_fov := active_cam.fov if is_instance_valid(active_cam) else 70.0

	var end_pos := focus_pos + Vector3(0.0, 175.0, 85.0)
	var end_look := focus_pos + Vector3(0.0, 2.0, 0.0)

	var ascend_cam := Camera3D.new()
	ascend_cam.name = "ExitAscentCamera"
	ascend_cam.fov = start_fov
	ascend_cam.near = 0.25
	ascend_cam.far = 1800.0
	_w.add_child(ascend_cam)
	ascend_cam.global_transform = Transform3D(Basis(start_quat), start_pos)
	ascend_cam.current = true

	var end_ref_xf := Transform3D().looking_at((end_look - end_pos).normalized(), Vector3.UP)
	var end_quat := end_ref_xf.basis.get_rotation_quaternion()
	var mid_pos := start_pos.lerp(end_pos, 0.45) + Vector3(0.0, 32.0, 14.0)

	var hud_layer := _w.get_node_or_null("HUD") as CanvasLayer
	if is_instance_valid(hud_layer):
		hud_layer.visible = false
	GameManager.in_cutscene = true
	GameManager.set_map_menu_audio_isolation(true, 1.15)
	var vm := _w.get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", "ui_map_open", -5.0)

	var tw := _w.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(ascend_cam):
			return
		var omt := 1.0 - t
		var pos := omt * omt * start_pos + 2.0 * omt * t * mid_pos + t * t * end_pos
		var q := start_quat.slerp(end_quat, smoothstep(0.0, 0.92, t))
		ascend_cam.global_transform = Transform3D(Basis(q), pos)
		ascend_cam.fov = lerpf(start_fov, 52.0, t)
	, 0.0, 1.0, 1.45)

	tw.tween_callback(func() -> void:
		GameManager.game_started = false
		GameManager.in_cutscene = false
		GameManager.pending_menu_cam_data = {
			"active": true,
			"cam_pos": end_pos,
			"look_pos": end_look,
			"fov": 52.0,
		}
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_w.get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
	)


func _finish_start_mode(resumed_save: bool) -> void:
	var mm := _w.get_node_or_null("/root/MissionManager")
	if mm == null:
		return
	if GameManager.free_roam_mode:
		if not GameManager.ui_modal_open and not GameManager.in_cutscene:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		mm.call("start_free_roam")
	elif resumed_save and GameManager.loaded_mission_id >= 1:
		if not GameManager.ui_modal_open and not GameManager.in_cutscene:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		mm.call("resume_from_checkpoint", GameManager.loaded_mission_id)
	else:
		mm.call("start_campaign")


func respawn_player_at_hospital() -> void:
	GameManager.reset_time_scale()
	var hosp: Vector3 = BarnaulMapLayout.POIS["hospital"]
	var respawn_pos := hosp + Vector3(0.0, 0.5, 19.0)
	if is_instance_valid(GameManager.player_node):
		var p := GameManager.player_node
		if p.has_method("force_exit_car"):
			p.call("force_exit_car")
		if p.has_method("revive_at"):
			p.call("revive_at", respawn_pos)
		else:
			p.set("_is_dead", false)
			p.global_position = respawn_pos
	GameManager.set_hp(GameManager.max_hp)
	GameManager.set_stamina(GameManager.max_stamina)
	GameManager.clear_wanted()

	if is_instance_valid(GameManager.player_home_car):
		var c := GameManager.player_home_car
		if bool(c.get("is_destroyed")):
			c.set("is_destroyed", false)
		c.set("hp", float(c.get("max_hp")))
		var car_p: Vector3 = BarnaulMapLayout.POIS["oleg_yard"] + Vector3(9.0, 0.65, 2.0)
		if c.has_method("teleport_to"):
			c.call("teleport_to", car_p, 180.0)
		else:
			c.global_position = car_p
			c.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		c.call("apply_tuning", GameManager.car_tuning)


func respawn_player_arrested(fine: int) -> void:
	var respawn_pos: Vector3 = BarnaulMapLayout.POIS["dom_shpil"] + Vector3(-16.0, 0.5, 16.0)
	if is_instance_valid(GameManager.player_node):
		var p := GameManager.player_node
		if p.has_method("force_exit_car"):
			p.call("force_exit_car")
		if p.has_method("revive_at"):
			p.call("revive_at", respawn_pos)
		else:
			p.set("_is_dead", false)
			p.global_position = respawn_pos
	GameManager.clear_wanted()
	GameManager.notify("Вас доставили в отделение. Штраф: %d ₽" % fine)


func on_ob_water_rescue_entered(body: Node3D) -> void:
	if not is_instance_valid(body):
		return
	var is_player_car: bool = (body == GameManager.current_car) or (body.get("player_driving") == true)
	var is_player_foot: bool = (body == GameManager.player_node or body.is_in_group("player")) and not is_instance_valid(GameManager.current_car)
	if not is_player_car and not is_player_foot:
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _water_rescue_cooldown_ms < 1200:
		return
	_water_rescue_cooldown_ms = now_ms

	var rescue_pos := BarnaulMapLayout.get_water_rescue_point(body.global_position)
	if is_player_car:
		if body.has_method("teleport_to"):
			body.call("teleport_to", rescue_pos, 90.0)
		else:
			body.global_position = rescue_pos
			if body is RigidBody3D:
				(body as RigidBody3D).linear_velocity = Vector3.ZERO
				(body as RigidBody3D).angular_velocity = Vector3.ZERO
	else:
		body.global_position = rescue_pos
		if body is CharacterBody3D:
			(body as CharacterBody3D).velocity = Vector3.ZERO
	GameManager.notify("Выбрались из Оби на берег")


func spawn_player_and_home_car() -> void:
	var player := PLAYER_SCENE.instantiate() as Node3D
	player.name = "OlegPlayer"
	_w.add_child(player)
	player.global_position = BarnaulMapLayout.POIS["oleg_spawn"]

	var car := CAR_2109_SCENE.instantiate() as Node3D
	car.name = "OlegVaz2109"
	car.set("is_player_home_car", true)
	_w.add_child(car)
	car.global_position = BarnaulMapLayout.POIS["home_car_spawn"]
	car.rotation_degrees.y = 90.0
