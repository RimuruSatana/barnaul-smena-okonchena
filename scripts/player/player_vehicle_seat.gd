extends Node
## Посадка/выход из транспорта, угон трафика, режим водителя и пассажира Drive-By.

const ENTER_CAR_RADIUS := 3.8

var car_transitioning: bool = false
var _car_prompt_shown: bool = false

var _p: CharacterBody3D = null
var _col_shape: CollisionShape3D = null
var _visual_root: Node3D = null
var _camera: Camera3D = null
var _rig: Node = null
var _cam: Node = null
var _loco: Node = null
var _combat: Node = null


func setup(player_node: CharacterBody3D, col_shape: CollisionShape3D, visual_root: Node3D, camera: Camera3D, rig_mod: Node, cam_mod: Node, loco_mod: Node, combat_mod: Node) -> void:
	_p = player_node
	_col_shape = col_shape
	_visual_root = visual_root
	_camera = camera
	_rig = rig_mod
	_cam = cam_mod
	_loco = loco_mod
	_combat = combat_mod


func _get_cur_car() -> CarBase:
	if not is_instance_valid(_p):
		return null
	var raw: Variant = _p.get("current_car")
	return (raw as CarBase) if is_instance_valid(raw) else null


func process_in_car(delta: float, cutscene_driven: bool, death_played: bool) -> void:
	var car := _get_cur_car()
	if not is_instance_valid(car):
		force_exit_car()
		return
	if GameManager.stamina < GameManager.max_stamina:
		_loco.set("_stamina_regen_delay", 0.0)
		GameManager.set_stamina(minf(GameManager.max_stamina, GameManager.stamina + 24.0 * delta))
	_p.global_transform = car.get_driver_seat_transform()
	_visual_root.position = Vector3(0.0, -0.06, -0.04)
	_visual_root.rotation = Vector3(0.0, PI, 0.0)
	_visual_root.scale = Vector3.ONE * 0.92
	_rig.play_anim("Drive_Idle", death_played, cutscene_driven)
	if is_instance_valid(_rig.weapon_pose_mod):
		_rig.weapon_pose_mod.pose_enabled = false
	_rig.refresh_weapon_visibility(true)


func enter_drive_by_passenger(car: CarBase, seat_mode: String = "window") -> void:
	if not is_instance_valid(car) or car.is_destroyed:
		return
	clear_car_prompt()
	_combat.cancel_active_reload()
	_loco.clear_cover()
	car_transitioning = false
	_p.set("_action_anim_timer", 0.0)
	_p.set("_action_anim_name", "")

	_p.collision_layer = 0
	_p.collision_mask = 0
	if is_instance_valid(_col_shape):
		_col_shape.disabled = true
	_p.velocity = Vector3.ZERO
	_p.set("is_in_car", true)
	_p.set("is_drive_by_passenger", true)
	_p.set("drive_by_seat_mode", seat_mode)
	_p.set("current_car", car)
	_p.process_physics_priority = 12
	GameManager.current_car = car
	GameManager.is_drive_by_active = true
	GameManager.drive_by_state_changed.emit(true, seat_mode)

	if GameManager.current_weapon_id == "fists":
		for candidate_w in ["aksu", "shotgun", "pm"]:
			if GameManager.owned_weapons.has(candidate_w):
				GameManager.select_weapon(candidate_w)
				break

	var car_fwd := car.global_transform.basis.z
	if seat_mode == "truck_back":
		car_fwd = -car_fwd
	_p.set("_yaw", atan2(-car_fwd.x, -car_fwd.z))
	_p.set("_pitch", -0.08)
	if is_instance_valid(_camera):
		_camera.current = true
	if GameManager.game_started and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_rig.refresh_weapon_visibility(bool(_p.get("_cutscene_hide_weapon")))


func exit_drive_by_passenger(returning_to_driver: bool = false) -> void:
	var old_car := _get_cur_car()
	_p.set("is_drive_by_passenger", false)
	_p.set("drive_by_seat_mode", "window")
	GameManager.is_drive_by_active = false
	GameManager.drive_by_state_changed.emit(false, "")
	if returning_to_driver:
		_p.set("is_in_car", false)
		_p.set("current_car", null)
		_p.process_physics_priority = 0
		return
	var exit_pos := find_safe_car_exit(old_car) if is_instance_valid(old_car) else _p.global_position
	if is_instance_valid(old_car):
		old_car.ai_controlled = false
		old_car.ai_mode = "IDLE"
	_p.set("is_in_car", false)
	_p.set("current_car", null)
	reset_after_car_exit(exit_pos)
	GameManager.current_car = null
	if is_instance_valid(old_car):
		GameManager.player_exited_car.emit(old_car)
	_rig.refresh_weapon_visibility(bool(_p.get("_cutscene_hide_weapon")))


func process_drive_by_passenger(delta: float, cutscene_driven: bool, death_played: bool) -> void:
	var car := _get_cur_car()
	if not is_instance_valid(car) or car.is_destroyed:
		exit_drive_by_passenger(false)
		return

	var wid := GameManager.current_weapon_id
	var aiming: bool = Input.is_action_pressed("aim") and wid != "fists" and not bool(_combat.is_reloading)
	var firing: bool = (float(_combat.shoot_anim_timer) > 0.0 or Input.is_action_pressed("fire")) and wid != "fists" and not bool(_combat.is_reloading)
	var leaning_out: bool = aiming or firing
	var yaw := float(_p.get("_yaw"))
	var pitch := float(_p.get("_pitch"))
	var seat_mode := str(_p.get("drive_by_seat_mode"))

	if seat_mode == "truck_back":
		var bed_xf := car.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.88, -1.85))
		_p.global_transform = Transform3D(Basis.IDENTITY, bed_xf.origin)
		_visual_root.position = Vector3(0.0, -0.06, 0.0)
		_visual_root.rotation = Vector3(0.0, yaw, 0.0)
		_visual_root.scale = Vector3.ONE * 0.94
	else:
		var seat_xf := car.get_passenger_seat_transform()
		var out_offset := car.global_transform.basis.x * (-0.30 if leaning_out else 0.0) + Vector3(0.0, 0.14 if leaning_out else 0.0, 0.0)
		_p.global_transform = Transform3D(Basis.IDENTITY, seat_xf.origin + out_offset)
		_visual_root.position = Vector3(0.0, -0.06 if not leaning_out else 0.04, 0.0)
		_visual_root.rotation = Vector3(0.0, yaw, 0.0)
		_visual_root.scale = Vector3.ONE * 0.92

	_cam.process_drive_by_camera(delta, yaw, pitch, aiming, seat_mode)

	if _rig.anim_ctrl != null and _rig.anim_ctrl.is_ready():
		_rig.anim_ctrl.set_bypass(true)
	if _combat.is_reloading:
		_rig.play_anim("Car_Passenger_Duck", death_played, cutscene_driven, 0.12)
	elif seat_mode == "truck_back":
		_rig.play_anim("Truck_Back_Aim_Fire" if leaning_out else "Crouch_Aim_Rifle", death_played, cutscene_driven, 0.12)
	elif firing:
		_rig.play_anim("Car_Passenger_LeanOut_Fire", death_played, cutscene_driven, 0.10)
	elif aiming:
		_rig.play_anim("Car_Passenger_LeanOut_Aim", death_played, cutscene_driven, 0.12)
	else:
		_rig.play_anim("Car_Passenger_Idle", death_played, cutscene_driven, 0.16)

	if is_instance_valid(_rig.weapon_pose_mod):
		var has_gun: bool = wid != "fists" and not bool(_combat.is_reloading) and leaning_out
		_rig.weapon_pose_mod.pose_enabled = has_gun
		if has_gun:
			_rig.weapon_pose_mod.weapon_type = wid
			_rig.weapon_pose_mod.aim_pitch = clampf(pitch, deg_to_rad(-35.0), deg_to_rad(45.0))
			_rig.weapon_pose_mod.is_aiming = true
	_rig.refresh_weapon_visibility(bool(_p.get("_cutscene_hide_weapon")))


func try_enter_nearest_car() -> void:
	var best_car: CarBase = null
	var best_dist := ENTER_CAR_RADIUS
	for node in _p.get_tree().get_nodes_in_group("vehicles"):
		if not (node is CarBase):
			continue
		var car := node as CarBase
		if car.is_destroyed:
			continue
		var d := _p.global_position.distance_to(car.global_position)
		if d < best_dist:
			best_dist = d
			best_car = car

	if best_car != null:
		enter_car(best_car)
		return

	var best_traffic: TrafficCar = null
	var best_t_dist := ENTER_CAR_RADIUS + 0.4
	for node in _p.get_tree().get_nodes_in_group("traffic"):
		if not (node is TrafficCar):
			continue
		var tc := node as TrafficCar
		if not tc.can_be_hijacked():
			continue
		var d := _p.global_position.distance_to(tc.global_position)
		if d < best_t_dist:
			best_t_dist = d
			best_traffic = tc

	if best_traffic != null:
		var hijacked: CarBase = best_traffic.convert_to_drivable_car()
		if is_instance_valid(hijacked):
			enter_car(hijacked)


func enter_car(best_car: CarBase, instant: bool = false) -> void:
	if not is_instance_valid(best_car) or best_car.is_destroyed or car_transitioning:
		return
	clear_car_prompt()
	_combat.cancel_active_reload()
	_loco.clear_cover()
	_p.set("_action_anim_timer", 0.0)
	_p.set("_action_anim_name", "")
	_combat.shoot_anim_timer = 0.0
	_combat.recoil_bloom = 0.0
	if is_instance_valid(_rig.weapon_pose_mod):
		_rig.weapon_pose_mod.pose_enabled = false

	var cutscene_driven := bool(_p.get("cutscene_actor_driven"))
	var death_played := bool(_p.get("_death_anim_played"))

	if not instant and not GameManager.in_cutscene and _rig.anim_ctrl != null and _rig.anim_ctrl.has_state("Car_Enter_L"):
		car_transitioning = true
		_p.collision_layer = 0
		_p.collision_mask = 0
		_col_shape.disabled = true
		_p.velocity = Vector3.ZERO
		_rig.refresh_weapon_visibility(true)
		var init_seat := best_car.get_driver_seat_transform()
		var start_pos := _p.global_position
		var car_left := best_car.global_transform.basis.x
		car_left.y = 0.0
		car_left = car_left.normalized() if car_left.length_squared() > 0.001 else Vector3.RIGHT
		var door_pos := Vector3(init_seat.origin.x, best_car.global_position.y, init_seat.origin.z) + car_left * 1.12
		var start_vr_yaw := _visual_root.rotation.y
		var start_vr_pos := _visual_root.position
		var start_q := Quaternion(_p.global_transform.basis.orthonormalized())

		if start_pos.distance_to(door_pos) > 0.35 and start_pos.distance_to(door_pos) < 5.5:
			_rig.play_anim("Walk", death_played, cutscene_driven, 0.08)
			var to_door := door_pos - start_pos
			to_door.y = 0.0
			var approach_yaw := atan2(-to_door.x, -to_door.z) if to_door.length_squared() > 0.01 else start_vr_yaw
			var tw_step := create_tween().set_parallel(true)
			tw_step.tween_property(_p, "global_position", door_pos, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw_step.tween_method(func(a: float) -> void:
				if is_instance_valid(_visual_root):
					_visual_root.rotation.y = lerp_angle(start_vr_yaw, approach_yaw, a)
			, 0.0, 1.0, 0.14)
			await tw_step.finished
			if not is_instance_valid(best_car) or best_car.is_destroyed or bool(_p.get("_is_dead")):
				car_transitioning = false
				if is_instance_valid(_col_shape):
					_col_shape.disabled = false
				return
			start_pos = _p.global_position
			start_vr_yaw = _visual_root.rotation.y
			start_q = Quaternion(_p.global_transform.basis.orthonormalized())

		best_car.open_driver_door(true)
		_rig.play_anim("Car_Enter_L", death_played, cutscene_driven, 0.08)
		var tw := create_tween()
		tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(best_car) or not is_instance_valid(_visual_root):
				return
			var live_seat := best_car.get_driver_seat_transform()
			var smooth_t := t * t * (3.0 - 2.0 * t)
			var seat_q := Quaternion(live_seat.basis.orthonormalized())
			var cur_q := start_q.slerp(seat_q, smooth_t)
			_p.global_transform = Transform3D(Basis(cur_q), start_pos.lerp(live_seat.origin, smooth_t))
			_visual_root.position = start_vr_pos.lerp(Vector3(0.0, -0.06, -0.04), smooth_t)
			_visual_root.rotation = Vector3(0.0, lerp_angle(start_vr_yaw, PI, smooth_t), 0.0)
			_visual_root.scale = Vector3.ONE.lerp(Vector3.ONE * 0.92, smooth_t)
		, 0.0, 1.0, 0.42)
		await tw.finished
		car_transitioning = false
		if not is_instance_valid(best_car) or best_car.is_destroyed or bool(_p.get("_is_dead")):
			_p.collision_layer = 2
			_p.collision_mask = 13
			if is_instance_valid(_col_shape):
				_col_shape.disabled = false
			_visual_root.position = Vector3.ZERO
			_visual_root.scale = Vector3.ONE
			_p.global_position = start_pos
			return
	else:
		_p.collision_layer = 0
		_p.collision_mask = 0
		_col_shape.disabled = true
		_p.velocity = Vector3.ZERO
		best_car.open_driver_door(true)
		_p.global_transform = best_car.get_driver_seat_transform()
		_visual_root.position = Vector3(0.0, -0.06, -0.04)
		_visual_root.rotation = Vector3(0.0, PI, 0.0)
		_visual_root.scale = Vector3.ONE * 0.92

	_p.set("is_in_car", true)
	_p.set("current_car", best_car)
	_p.process_physics_priority = 10
	best_car.set_player_driving(true)
	_rig.play_anim("Drive_Idle", death_played, cutscene_driven, 0.14)
	_camera.current = false
	GameManager.current_car = best_car
	GameManager.player_entered_car.emit(best_car)
	_rig.refresh_weapon_visibility(true)


func exit_current_car() -> void:
	var car := _get_cur_car()
	if not is_instance_valid(car):
		force_exit_car()
		return
	var car_cam_yaw: Variant = car.get("_cam_yaw")
	if typeof(car_cam_yaw) == TYPE_FLOAT:
		_p.set("_yaw", float(car_cam_yaw))
	car.open_driver_door(true)
	car.set_player_driving(false)

	var exit_pos := find_safe_car_exit(car)
	_p.set("is_in_car", false)
	_p.set("current_car", null)
	reset_after_car_exit(exit_pos)
	if not GameManager.in_cutscene and _rig.anim_ctrl != null and _rig.anim_ctrl.has_state("Car_Exit_L"):
		_p.set("_action_anim_name", "Car_Exit_L")
		_p.set("_action_anim_timer", 0.36)
		_rig.play_anim("Car_Exit_L", bool(_p.get("_death_anim_played")), bool(_p.get("cutscene_actor_driven")), 0.08)
	GameManager.current_car = null
	GameManager.player_exited_car.emit(car)
	_rig.refresh_weapon_visibility(bool(_p.get("_cutscene_hide_weapon")))


func force_exit_car() -> void:
	var old_car := _get_cur_car()
	var exit_pos := _p.global_position
	if is_instance_valid(old_car):
		var car_cam_yaw: Variant = old_car.get("_cam_yaw")
		if typeof(car_cam_yaw) == TYPE_FLOAT:
			_p.set("_yaw", float(car_cam_yaw))
		old_car.set_player_driving(false)
		exit_pos = find_safe_car_exit(old_car)
	_p.set("is_in_car", false)
	_p.set("current_car", null)
	reset_after_car_exit(exit_pos)
	GameManager.current_car = null
	if is_instance_valid(old_car):
		GameManager.player_exited_car.emit(old_car)
	_rig.refresh_weapon_visibility(bool(_p.get("_cutscene_hide_weapon")))


func reset_after_car_exit(exit_pos: Vector3) -> void:
	_p.process_physics_priority = 0
	_p.global_transform = Transform3D(Basis.IDENTITY, exit_pos)
	_p.velocity = Vector3.ZERO
	var pitch := float(_p.get("_pitch"))
	if is_nan(pitch):
		pitch = -0.18
	pitch = clampf(pitch, deg_to_rad(-35.0), deg_to_rad(35.0))
	_p.set("_pitch", pitch)
	var yaw := float(_p.get("_yaw"))
	_visual_root.position = Vector3.ZERO
	_visual_root.rotation = Vector3(0.0, yaw, 0.0)
	_visual_root.scale = Vector3.ONE
	_p.set("_action_anim_timer", 0.0)
	_p.set("_action_anim_name", "")
	_p.collision_layer = 2
	_p.collision_mask = 13
	_col_shape.disabled = false
	car_transitioning = false
	_combat.reset_state()
	_loco.reset_state(false)
	_cam.reset_camera(yaw, pitch, true)
	if GameManager.game_started and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func find_safe_car_exit(car: CarBase) -> Vector3:
	var space := _p.get_world_3d().direct_space_state
	var excl: Array[RID] = [_p.get_rid(), car.get_rid()]
	var left_dir := car.global_transform.basis.x
	left_dir.y = 0.0
	left_dir = left_dir.normalized() if left_dir.length_squared() >= 0.001 else Vector3.RIGHT
	var fwd_dir := -car.global_transform.basis.z
	fwd_dir.y = 0.0
	fwd_dir = fwd_dir.normalized() if fwd_dir.length_squared() >= 0.001 else Vector3.FORWARD

	for off in [left_dir * 2.55, -left_dir * 2.55, -fwd_dir * 3.0, fwd_dir * 3.0, Vector3.UP * 2.4]:
		var blocked := false
		for h in [0.4, 1.15]:
			var from_pt := car.global_position + Vector3(0.0, h, 0.0)
			var q := PhysicsRayQueryParameters3D.create(from_pt, from_pt + (off as Vector3), 1 | 4)
			q.exclude = excl
			if not space.intersect_ray(q).is_empty():
				blocked = true
				break
		if not blocked:
			var cand_top := car.global_position + (off as Vector3) + Vector3(0.0, 1.15, 0.0)
			var down_q := PhysicsRayQueryParameters3D.create(cand_top, cand_top + Vector3.DOWN * 3.5, 1)
			down_q.exclude = excl
			var down_hit := space.intersect_ray(down_q)
			if not down_hit.is_empty():
				return (down_hit["position"] as Vector3) + Vector3(0.0, 0.08, 0.0)
			return car.global_position + (off as Vector3) + Vector3(0.0, 0.15, 0.0)
	return car.global_position + Vector3(0.0, 2.2, 0.0)


func update_car_prompt() -> void:
	var prompt_text := ""
	for node in _p.get_tree().get_nodes_in_group("vehicles"):
		if node is CarBase and not (node as CarBase).is_destroyed:
			if _p.global_position.distance_to((node as CarBase).global_position) <= ENTER_CAR_RADIUS:
				prompt_text = "[E] Сесть в машину"
				break
	if prompt_text == "":
		for node in _p.get_tree().get_nodes_in_group("traffic"):
			if node is TrafficCar and (node as TrafficCar).can_be_hijacked():
				if _p.global_position.distance_to((node as TrafficCar).global_position) <= ENTER_CAR_RADIUS + 0.4:
					prompt_text = "[E] Угнать автомобиль"
					break
	if prompt_text != "":
		_car_prompt_shown = true
		GameManager.set_interaction_prompt("player_car", prompt_text, true, 5)
	elif _car_prompt_shown:
		clear_car_prompt()


func clear_car_prompt() -> void:
	if _car_prompt_shown:
		_car_prompt_shown = false
		GameManager.set_interaction_prompt("player_car", "", false, 5)
