extends Node
## Стейт-машина ИИ-трафика: круиз по полосам, светофоры, перестроение/обгон, кольцо, парковка, паника и откат.

enum St { CRUISE, TURN, ROUNDABOUT, PULL_OVER, PARKED, PULL_OUT, OVERTAKE, PANIC_FLEE, CRASHED_RECOVERY }

var broken_timer: float = 0.0
var jam_timer: float = 0.0
var deadlock_creep_timer: float = 0.0
var turn_jam_timer: float = 0.0
var flash_timer: float = 0.0
var overtake_target_offset: float = 0.0
var overtake_timer: float = 0.0
var overtake_phase: int = 0
var panic_timer: float = 0.0
var crash_recovery_timer: float = 0.0
var park_cooldown: float = 35.0
var park_timer: float = 0.0
var park_duration: float = 12.0
var ray_frame_counter: int = 0
var cached_blocked: bool = false

var _traffic_lights: Node = null
var _tc: RigidBody3D = null
var _front_ray: RayCast3D = null
var _vis: Node = null
var _nav: Node = null
var _phys: Node = null


func setup(tc: RigidBody3D, front_ray: RayCast3D, vis: Node, nav: Node, phys: Node) -> void:
	_tc = tc; _front_ray = front_ray; _vis = vis; _nav = nav; _phys = phys
	ray_frame_counter = int(tc.get_instance_id() % 3)
	park_cooldown = randf_range(28.0, 62.0)


func reset_for_recycle() -> void:
	broken_timer = 0.0; crash_recovery_timer = 0.0; overtake_target_offset = 0.0; overtake_timer = 0.0
	overtake_phase = 0; panic_timer = 0.0; jam_timer = 0.0; deadlock_creep_timer = 0.0
	turn_jam_timer = 0.0; flash_timer = 0.0; park_timer = 0.0
	park_cooldown = randf_range(25.0, 55.0); cached_blocked = false


func _get_traffic_lights() -> Node:
	if not is_instance_valid(_traffic_lights):
		_traffic_lights = _tc.get_tree().get_first_node_in_group("traffic_lights")
	return _traffic_lights


func step_traffic(delta: float, is_far: bool) -> void:
	if bool(_tc.is_stopped_broken):
		_tc.current_speed = move_toward(float(_tc.current_speed), 0.0, float(_tc.brake_rate) * delta)
		_vis.set_brake_lights(false)
		broken_timer -= delta
		if broken_timer <= 0.0: _nav.recycle_on_grid()
		return

	var cur_st: int = int(_tc._state)
	if cur_st == St.CRASHED_RECOVERY:
		_tick_crashed_recovery(delta)
		if not is_far: _vis.update_visual_suspension_and_signals(delta, int(_tc._state), int(_tc._turn_signal_dir), int(_nav.next_dir_idx), int(_nav.dir_idx))
		return

	if deadlock_creep_timer > 0.0: deadlock_creep_timer = maxf(0.0, deadlock_creep_timer - delta)

	var blocked: bool = false
	var siren_yield: bool = false
	var steer_bias: float = 0.0
	var spd_factor: float = 1.0

	if cur_st != St.PARKED and deadlock_creep_timer <= 0.0:
		if not is_far and is_instance_valid(_front_ray) and _front_ray.enabled:
			ray_frame_counter += 1
			if ray_frame_counter >= 2:
				ray_frame_counter = 0
				_front_ray.force_raycast_update()
				if _front_ray.is_colliding():
					var hit_col := _front_ray.get_collider()
					if hit_col is RigidBody3D and hit_col.is_in_group("traffic"):
						var ot := hit_col as Node3D
						cached_blocked = ((-_tc.global_transform.basis.z).dot(-ot.global_transform.basis.z) > -0.45) or (_tc.global_position.distance_squared_to(ot.global_position) < 28.0)
					else:
						cached_blocked = true
				else:
					cached_blocked = false
			blocked = cached_blocked

		var pop_mgr := _tc.get_tree().get_first_node_in_group("city_population")
		if pop_mgr != null and pop_mgr.has_method("get_traffic_spatial_state"):
			var mt_st: Dictionary = pop_mgr.call("get_traffic_spatial_state", _tc.get_instance_id())
			if bool(mt_st.get("has_data", false)):
				if not blocked: blocked = bool(mt_st.get("blocked", false))
				siren_yield = bool(mt_st.get("siren_yield", false))
				spd_factor = float(mt_st.get("speed_factor", 1.0))
				steer_bias = float(mt_st.get("steer_bias", 0.0))
		elif not blocked and pop_mgr != null and pop_mgr.has_method("is_lane_blocked_ahead"):
			var chk_d := 7.8 if (cur_st == St.TURN or cur_st == St.ROUNDABOUT) else 10.5
			blocked = bool(pop_mgr.call("is_lane_blocked_ahead", _tc.global_position, -_tc.global_transform.basis.z, chk_d))
	else:
		cached_blocked = false

	match cur_st:
		St.CRUISE: _tick_cruise(delta, blocked, siren_yield, spd_factor, steer_bias, is_far)
		St.TURN: _tick_turn(delta, blocked, is_far)
		St.ROUNDABOUT: _tick_roundabout(delta, blocked, is_far)
		St.PULL_OVER: _tick_pull_over(delta, blocked, is_far)
		St.PARKED: _tick_parked(delta, is_far)
		St.PULL_OUT: _tick_pull_out(delta, blocked, is_far)
		St.OVERTAKE: _tick_overtake(delta, blocked, is_far)
		St.PANIC_FLEE: _tick_panic_flee(delta, blocked, is_far)

	if not is_far:
		_vis.update_visual_suspension_and_signals(delta, int(_tc._state), int(_tc._turn_signal_dir), int(_nav.next_dir_idx), int(_nav.dir_idx))
		_phys.spin_wheels(delta)


func _tick_crashed_recovery(delta: float) -> void:
	crash_recovery_timer -= delta
	_tc._turn_signal_dir = 2
	_vis.set_brake_lights(crash_recovery_timer > 0.85)
	if int(_tc._grounded_wheels) > 0 and not _tc.freeze:
		var fwd := Vector3(-_tc.global_transform.basis.z.x, 0.0, -_tc.global_transform.basis.z.z)
		fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
		if crash_recovery_timer <= 0.85 and crash_recovery_timer > 0.15:
			var mval: float = float(_tc.mass)
			if _tc.linear_velocity.dot(-fwd) < 4.0: _tc.apply_central_force(-fwd * mval * 7.5)
			var sdir := 1.0 if (_tc.get_instance_id() % 2 == 0) else -1.0
			_tc.apply_torque(Vector3.UP * sdir * mval * 2.2)
			_phys.set_front_steer(sdir * 0.40, delta)
		else:
			_tc.linear_velocity.x = move_toward(_tc.linear_velocity.x, 0.0, 8.5 * delta)
			_tc.linear_velocity.z = move_toward(_tc.linear_velocity.z, 0.0, 8.5 * delta)
	_tc.current_speed = Vector2(_tc.linear_velocity.x, _tc.linear_velocity.z).length()
	if crash_recovery_timer <= 0.0:
		_tc._turn_signal_dir = 0
		_nav.reacquire_nearest_road_segment()


func _tick_cruise(delta: float, blocked: bool, siren_yield: bool, spd_factor: float, steer_bias: float, is_far: bool) -> void:
	var seg_len: float = float(_nav.seg_len); var seg_prog: float = float(_nav.seg_progress)
	var dist_to_inter: float = seg_len - seg_prog
	var use_g: bool = bool(_nav.use_graph); var t_ix: int = int(_nav.tgt_ix); var t_iz: int = int(_nav.tgt_iz)
	var is_rb_target: bool = (not use_g) and (t_ix == 2 and t_iz == 2)
	var stop_dist: float = minf(12.5, seg_len * 0.25) if use_g else (42.0 if is_rb_target else (18.5 if t_ix == 2 else 13.5))

	var red_stop: bool = false
	var s_start: Vector3 = _nav.seg_start; var s_end: Vector3 = _nav.seg_end
	var rg: RoadGraph = _nav.road_graph
	if not is_rb_target and dist_to_inter <= stop_dist + 6.0 and dist_to_inter >= stop_dist - 1.5:
		var tlc := _get_traffic_lights()
		if is_instance_valid(tlc) and tlc.has_method("is_red_for_direction"):
			var check_dir := Vector2(s_end.x - s_start.x, s_end.z - s_start.z)
			if check_dir.length_squared() > 0.1:
				var major_inter := true
				var rg_tgt: int = int(_nav.rg_tgt_id)
				if use_g and rg != null and rg_tgt != -1:
					major_inter = rg.get_neighbors(rg_tgt).size() >= 4
				if major_inter and bool(tlc.call("is_red_for_direction", check_dir.normalized())):
					red_stop = true

	var cordon_ahead: bool = (rg != null) and rg.is_point_blocked(_tc.global_position + (-_tc.global_transform.basis.z) * 16.0, 4.0)
	var must_stop: bool = blocked or red_stop or cordon_ahead
	var cspd: float = float(_tc.cruise_speed)
	var corner_cap := lerpf(minf(cspd, 7.2), cspd, clampf((dist_to_inter - stop_dist) / 22.0, 0.0, 1.0)) if dist_to_inter < stop_dist + 22.0 else cspd
	var desired := 0.0 if (must_stop or siren_yield) else (minf(corner_cap, 6.2) if deadlock_creep_timer > 0.0 else minf(corner_cap, cspd * spd_factor))
	_vis.set_brake_lights(must_stop or siren_yield or desired < 0.8 or float(_tc.current_speed) > desired + 2.5)

	if siren_yield:
		_nav.curb_offset = move_toward(float(_nav.curb_offset), 3.45, 4.4 * delta)
	elif absf(float(_tc._overtake_offset)) > 0.01 or absf(float(_nav.curb_offset)) > 0.01:
		_tc._overtake_offset = move_toward(float(_tc._overtake_offset), 0.0, 2.0 * delta)
		_nav.curb_offset = move_toward(float(_nav.curb_offset), 0.0, 2.0 * delta)

	if blocked and not red_stop and not cordon_ahead:
		jam_timer += delta
		if not is_far and jam_timer >= 1.8 and float(_tc._horn_cooldown) <= 0.0:
			_tc._horn_cooldown = randf_range(4.5, 7.5); flash_timer = 0.55; _tc.call("_play_sfx", "car_horn", _tc.global_position)
		if not is_far and jam_timer >= float(_tc._overtake_patience) and dist_to_inter > stop_dist + 20.0 and seg_prog > 14.0:
			var pop_mgr := _tc.get_tree().get_first_node_in_group("city_population")
			if pop_mgr != null and pop_mgr.has_method("is_side_lane_clear"):
				var cfwd := -_tc.global_transform.basis.z; var sch := 0.0
				if bool(pop_mgr.call("is_side_lane_clear", _tc.global_position, cfwd, -3.2, 16.0, 6.5)): sch = -3.2
				elif bool(pop_mgr.call("is_side_lane_clear", _tc.global_position, cfwd, 2.8, 15.0, 6.0)): sch = 2.8
				if absf(sch) > 0.5:
					overtake_target_offset = sch; overtake_phase = 0; overtake_timer = 0.0; jam_timer = 0.0
					_tc._turn_signal_dir = -1 if sch < 0.0 else 1; _tc._state = St.OVERTAKE; return
		if jam_timer >= 4.2:
			jam_timer = 0.0
			if dist_to_inter <= stop_dist + 24.0:
				deadlock_creep_timer = 2.6
			else:
				var focus: Vector3 = _tc.call("_get_focus_pos")
				var d_sq := _tc.global_position.distance_squared_to(focus)
				var cam := _tc.get_viewport().get_camera_3d() if _tc.get_viewport() != null else null
				var off := (cam == null) or (not cam.is_position_in_frustum(_tc.global_position + Vector3(0.0, 1.2, 0.0)))
				if (d_sq > 75.0 * 75.0 and off) or d_sq > 195.0 * 195.0:
					_nav.recycle_on_grid(); return
				deadlock_creep_timer = 1.8
	else:
		jam_timer = maxf(0.0, jam_timer - delta * 2.0)

	if flash_timer > 0.0:
		flash_timer -= delta
		_vis.set_headlights((fmod(flash_timer, 0.22) > 0.11) or flash_timer <= 0.0)

	if is_far or _tc.freeze:
		var rate: float = float(_tc.brake_rate) if (must_stop or siren_yield) else float(_tc.accel_rate)
		_tc.current_speed = move_toward(float(_tc.current_speed), desired, rate * delta)
		_nav.seg_progress += float(_tc.current_speed) * delta
		_nav.snap_pose_to_cruise()
	else:
		_nav.advance_progress_from_physics()
		_phys.drive_physics_toward(_nav.compute_lane_lookahead(9.5), desired, steer_bias, delta)

	if not is_far and not must_stop:
		park_cooldown -= delta
		if park_cooldown <= 0.0:
			var away_ends := seg_prog > 48.0 and dist_to_inter > 52.0
			var away_rb := true
			var gp2 := Vector2(_tc.global_position.x, _tc.global_position.z)
			for rb in BarnaulMapLayout.ROUNDABOUTS:
				if gp2.distance_to(rb["center"] as Vector2) <= float(rb["radius"]) + 32.0: away_rb = false; break
			if away_ends and away_rb: _tc._state = St.PULL_OVER; return
			park_cooldown = 6.0

	if dist_to_inter <= stop_dist and not red_stop:
		_nav.begin_intersection_transition()


func _tick_turn(delta: float, blocked: bool, is_far: bool) -> void:
	if blocked:
		turn_jam_timer += delta
		if turn_jam_timer >= 2.2: turn_jam_timer = 0.0; deadlock_creep_timer = 2.4; blocked = false
	else:
		turn_jam_timer = 0.0
	var target_spd := 0.0 if blocked else minf(float(_tc.cruise_speed), 6.8)
	_vis.set_brake_lights(blocked)
	var p0: Vector3 = _nav.turn_p0; var p1: Vector3 = _nav.turn_p1; var p2: Vector3 = _nav.turn_p2; var tlen: float = float(_nav.turn_len)

	if is_far or _tc.freeze:
		var rate: float = float(_tc.brake_rate) if blocked else float(_tc.accel_rate)
		_tc.current_speed = move_toward(float(_tc.current_speed), target_spd, rate * delta)
		_nav.turn_t += (float(_tc.current_speed) * delta) / tlen
		var t := clampf(float(_nav.turn_t), 0.0, 1.0); var omt := 1.0 - t
		var pos := omt * omt * p0 + 2.0 * omt * t * p1 + t * t * p2
		var tan_v := 2.0 * omt * (p1 - p0) + 2.0 * t * (p2 - p1); tan_v.y = 0.0
		_tc.global_position = Vector3(pos.x, lerpf(p0.y, p2.y, t), pos.z)
		if tan_v.length_squared() > 0.001:
			var fwd := tan_v.normalized()
			_tc.rotation.y = lerp_angle(_tc.rotation.y, atan2(-fwd.x, -fwd.z), minf(1.0, 12.0 * delta))
		var ss: float = float(_nav.rg_turn_steer) if bool(_nav.use_graph) else (1.0 if posmod(int(_nav.next_dir_idx) - int(_nav.dir_idx), 4) == 3 else -1.0)
		_phys.set_front_steer(ss * 0.32, delta)
	else:
		var lt := clampf(float(_nav.turn_t) + minf(0.45, 7.5 / maxf(tlen, 4.0)), 0.0, 1.0); var omt := 1.0 - lt
		_phys.drive_physics_toward(omt * omt * p0 + 2.0 * omt * lt * p1 + lt * lt * p2, target_spd, 0.0, delta)
		_nav.turn_t += (maxf(0.5, float(_tc.current_speed)) * delta) / maxf(tlen, 4.0)
		if _tc.global_position.distance_squared_to(p2) < 3.5 * 3.5: _nav.turn_t = 1.0

	if float(_nav.turn_t) >= 1.0: _nav.finish_turn_into_cruise()


func _tick_roundabout(delta: float, blocked: bool, is_far: bool) -> void:
	var target_spd := 0.0 if blocked else minf(float(_tc.cruise_speed), 9.2)
	_vis.set_brake_lights(blocked)
	var arc_len: float = float(_nav.rb_arc_len); var start_ang: float = float(_nav.rb_start_angle); var sweep: float = float(_nav.rb_sweep)
	if is_far or _tc.freeze:
		var rate: float = float(_tc.brake_rate) if blocked else float(_tc.accel_rate)
		_tc.current_speed = move_toward(float(_tc.current_speed), target_spd, rate * delta)
		_nav.rb_t += (float(_tc.current_speed) * delta) / arc_len
		var t := clampf(float(_nav.rb_t), 0.0, 1.0); var ang := start_ang + sweep * t
		var r := 38.0
		if t < 0.25: r = lerpf(float(_nav.rb_entry_radius), 38.0, smoothstep(0.0, 0.25, t))
		elif t > 0.75: r = lerpf(38.0, float(_nav.rb_exit_radius), smoothstep(0.75, 1.0, t))
		_tc.global_position = Vector3(cos(ang) * r, 0.05, -200.0 + sin(ang) * r)
		_tc.rotation.y = lerp_angle(_tc.rotation.y, atan2(sin(ang) * signf(sweep), -cos(ang) * signf(sweep)), minf(1.0, 10.0 * delta))
		_phys.set_front_steer(0.20, delta)
	else:
		var ang := start_ang + sweep * clampf(float(_nav.rb_t) + 0.16, 0.0, 1.0)
		_phys.drive_physics_toward(Vector3(cos(ang) * 38.0, 0.05, -200.0 + sin(ang) * 38.0), target_spd, 0.0, delta)
		_nav.rb_t += (maxf(0.5, float(_tc.current_speed)) * delta) / arc_len
	if float(_nav.rb_t) >= 1.0: _nav.finish_turn_into_cruise()


func _tick_pull_over(delta: float, blocked: bool, is_far: bool) -> void:
	var target_spd := 0.0 if (blocked or float(_nav.curb_offset) > 1.85) else 4.2
	_nav.curb_offset = move_toward(float(_nav.curb_offset), 2.2, 1.35 * delta)
	_vis.set_brake_lights(true)
	if is_far or _tc.freeze:
		_tc.current_speed = move_toward(float(_tc.current_speed), target_spd, float(_tc.brake_rate) * 0.65 * delta)
		_nav.seg_progress += float(_tc.current_speed) * delta; _nav.snap_pose_to_cruise()
		_phys.set_front_steer(-0.18 if float(_nav.curb_offset) < 1.9 else 0.0, delta)
	else:
		_nav.advance_progress_from_physics(); _phys.drive_physics_toward(_nav.compute_lane_lookahead(7.5), target_spd, 0.0, delta)
	if float(_nav.curb_offset) >= 2.15 and float(_tc.current_speed) <= 0.35:
		_tc.current_speed = 0.0
		if not _tc.freeze: _tc.linear_velocity = Vector3.ZERO; _tc.angular_velocity = Vector3.ZERO
		_tc._state = St.PARKED; park_duration = randf_range(10.0, 16.0); park_timer = 0.0
		_vis.set_headlights(false); _vis.set_brake_lights(false, true); _vis.spawn_sidewalk_driver()


func _tick_parked(delta: float, is_far: bool) -> void:
	park_timer += delta
	if not _tc.freeze and int(_tc._grounded_wheels) > 0:
		_tc.linear_velocity.x = move_toward(_tc.linear_velocity.x, 0.0, 16.0 * delta)
		_tc.linear_velocity.z = move_toward(_tc.linear_velocity.z, 0.0, 16.0 * delta)
		_tc.current_speed = 0.0
	var walker: Node3D = _vis.driver_walker
	if is_instance_valid(walker):
		var half := park_duration * 0.5
		var pp := clampf(park_timer / maxf(half - 0.8, 1.0), 0.0, 1.0) if park_timer < half else clampf(1.0 - (park_timer - half) / maxf(half - 0.8, 1.0), 0.0, 1.0)
		var wdir: Vector3 = _vis.driver_walk_dir
		walker.global_position = (_vis.driver_walk_anchor as Vector3) + wdir * (pp * 9.0)
		var fdir := wdir if park_timer < half else -wdir
		walker.rotation.y = atan2(fdir.x, fdir.z); walker.visible = not is_far
	if park_timer >= park_duration:
		_vis.despawn_sidewalk_driver(bool(_tc._far_mode), _tc.call("_get_focus_pos"))
		_vis.set_headlights(true); park_cooldown = randf_range(30.0, 58.0); _tc._state = St.PULL_OUT


func _tick_pull_out(delta: float, blocked: bool, is_far: bool) -> void:
	var target_spd := 0.0 if blocked else 5.5
	_nav.curb_offset = move_toward(float(_nav.curb_offset), 0.0, 1.45 * delta)
	_vis.set_brake_lights(blocked)
	if is_far or _tc.freeze:
		_tc.current_speed = move_toward(float(_tc.current_speed), target_spd, float(_tc.accel_rate) * delta)
		_nav.seg_progress += float(_tc.current_speed) * delta; _nav.snap_pose_to_cruise()
		_phys.set_front_steer(0.18 if float(_nav.curb_offset) > 0.25 else 0.0, delta)
	else:
		_nav.advance_progress_from_physics(); _phys.drive_physics_toward(_nav.compute_lane_lookahead(8.5), target_spd, 0.0, delta)
	if float(_nav.curb_offset) <= 0.05: _nav.curb_offset = 0.0; _tc._state = St.CRUISE


func _tick_overtake(delta: float, blocked: bool, is_far: bool) -> void:
	var dist_to_inter: float = float(_nav.seg_len) - float(_nav.seg_progress)
	var stop_dist := 18.5 if int(_nav.tgt_ix) == 2 else 13.5
	if dist_to_inter <= stop_dist + 8.0: overtake_phase = 2
	var target_spd := minf(float(_tc.cruise_speed) * 0.95, 12.0)
	if blocked and overtake_phase == 1: target_spd = 0.0
	_vis.set_brake_lights(target_spd <= 0.1)

	if overtake_phase == 0:
		_tc._turn_signal_dir = -1 if overtake_target_offset < 0.0 else 1
		_tc._overtake_offset = move_toward(float(_tc._overtake_offset), overtake_target_offset, 2.8 * delta)
		if absf(float(_tc._overtake_offset) - overtake_target_offset) < 0.12:
			overtake_phase = 1; overtake_timer = 0.0; _tc._turn_signal_dir = 0
	elif overtake_phase == 1:
		overtake_timer += maxf(1.0, float(_tc.current_speed)) * delta
		if overtake_timer >= 17.5: overtake_phase = 2
	else:
		_tc._turn_signal_dir = 1 if float(_tc._overtake_offset) < 0.0 else -1
		_tc._overtake_offset = move_toward(float(_tc._overtake_offset), 0.0, 2.6 * delta)
		if absf(float(_tc._overtake_offset)) < 0.10:
			_tc._overtake_offset = 0.0; _tc._turn_signal_dir = 0; _tc._state = St.CRUISE

	if is_far or _tc.freeze:
		var rate: float = float(_tc.brake_rate) if target_spd <= 0.1 else float(_tc.accel_rate)
		_tc.current_speed = move_toward(float(_tc.current_speed), target_spd, rate * delta)
		_nav.seg_progress += float(_tc.current_speed) * delta; _nav.snap_pose_to_cruise()
	else:
		_nav.advance_progress_from_physics(); _phys.drive_physics_toward(_nav.compute_lane_lookahead(9.5), target_spd, 0.0, delta)
	if dist_to_inter <= stop_dist:
		_tc._overtake_offset = 0.0; _tc._turn_signal_dir = 0; _nav.begin_intersection_transition()


func _tick_panic_flee(delta: float, blocked: bool, is_far: bool) -> void:
	panic_timer -= delta
	var dist_to_inter: float = float(_nav.seg_len) - float(_nav.seg_progress)
	var t_ix: int = int(_nav.tgt_ix); var t_iz: int = int(_nav.tgt_iz)
	var stop_dist := 42.0 if (t_ix == 2 and t_iz == 2) else (18.5 if t_ix == 2 else 13.5)
	var panic_spd := 0.0 if blocked else float(_tc.cruise_speed) * 1.52
	_vis.set_brake_lights(blocked)
	_tc._overtake_offset = move_toward(float(_tc._overtake_offset), 0.0, 3.0 * delta)
	_nav.curb_offset = move_toward(float(_nav.curb_offset), 0.0, 3.0 * delta)
	if is_far or _tc.freeze:
		var rate: float = float(_tc.brake_rate) if blocked else float(_tc.accel_rate) * 1.75
		_tc.current_speed = move_toward(float(_tc.current_speed), panic_spd, rate * delta)
		_nav.seg_progress += float(_tc.current_speed) * delta; _nav.snap_pose_to_cruise()
	else:
		_nav.advance_progress_from_physics(); _phys.drive_physics_toward(_nav.compute_lane_lookahead(10.5), panic_spd, 0.0, delta)
	if panic_timer <= 0.0: _tc._state = St.CRUISE; return
	if dist_to_inter <= stop_dist: _nav.begin_intersection_transition()
