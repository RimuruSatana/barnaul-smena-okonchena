extends Node
## Pure Pursuit навигация ИИ-транспорта по RoadGraph, Drive-By маршрут напарника и 7-лучевой обход препятствий.

var _ai_stuck_timer: float = 0.0
var _ai_reverse_timer: float = 0.0
var _ai_stuck_recoveries: int = 0
var _ai_pursuit_reroute_timer: float = 0.0
var _ai_pursuit_stuck_t: float = 0.0
var _car: VehicleBody3D = null


func setup(car: VehicleBody3D) -> void:
	_car = car


func reset_stuck() -> void:
	_ai_stuck_recoveries = 0


func sample_pure_pursuit_target(speed_mps: float) -> Dictionary:
	var pts: PackedVector3Array = _car.ai_route_points
	if pts.is_empty():
		var d := Vector2(_car.ai_target.x - _car.global_position.x, _car.ai_target.z - _car.global_position.z).length()
		return {"target": _car.ai_target, "turn_sharpness": 0.0, "final_dist": d}

	var my_pos := _car.global_position
	var n := pts.size()
	var r_idx: int = clampi(_car.ai_route_idx, 0, n - 1)

	while r_idx < n - 1:
		var wp := pts[r_idx]
		var d_wp := Vector2(wp.x - my_pos.x, wp.z - my_pos.z).length()
		if d_wp < 10.5:
			r_idx += 1
		else:
			var nxt := pts[r_idx + 1]
			var seg := Vector2(nxt.x - wp.x, nxt.z - wp.z)
			var seg_len_sq := seg.length_squared()
			if seg_len_sq > 1.0:
				var rel := Vector2(my_pos.x - wp.x, my_pos.z - wp.z)
				if (rel.dot(seg) / seg_len_sq) > 0.85 and d_wp < 24.0:
					r_idx += 1
					continue
			break
	_car.ai_route_idx = r_idx

	var lookahead := clampf(speed_mps * 0.85, 8.0, 22.0)
	var chosen := pts[r_idx]
	var accum := Vector2(chosen.x - my_pos.x, chosen.z - my_pos.z).length()
	var idx := r_idx
	while idx < n - 1 and accum < lookahead:
		var a := pts[idx]
		var b := pts[idx + 1]
		var seg_len := Vector2(b.x - a.x, b.z - a.z).length()
		if accum + seg_len >= lookahead and seg_len > 0.5:
			chosen = a.lerp(b, clampf((lookahead - accum) / seg_len, 0.0, 1.0))
			break
		accum += seg_len
		idx += 1
		chosen = b

	var max_turn := 0.0
	var scan_dist := 0.0
	var s_idx := r_idx
	while s_idx < n - 2 and scan_dist < 36.0:
		var p0 := pts[s_idx]
		var p1 := pts[s_idx + 1]
		var p2 := pts[s_idx + 2]
		var v1 := Vector2(p1.x - p0.x, p1.z - p0.z)
		var v2 := Vector2(p2.x - p1.x, p2.z - p1.z)
		if v1.length_squared() > 1.0 and v2.length_squared() > 1.0:
			var dot_t := clampf(v1.normalized().dot(v2.normalized()), -1.0, 1.0)
			max_turn = maxf(max_turn, clampf((1.0 - dot_t) * 0.5, 0.0, 1.0))
		scan_dist += v1.length()
		s_idx += 1

	var last_pt := pts[n - 1]
	_car.ai_target = chosen
	return {"target": chosen, "turn_sharpness": max_turn, "final_dist": Vector2(last_pt.x - my_pos.x, last_pt.z - my_pos.z).length()}


func compute_ai_controls(delta: float, speed_kmh: float) -> Vector3:
	var mode: String = _car.ai_mode
	if mode == "IDLE" or mode == "ROADBLOCK":
		return Vector3(0.0, 0.0, 0.9)
	if _car.ai_route_points.is_empty() and _car.ai_target == Vector3.ZERO:
		return Vector3.ZERO

	var pp := sample_pure_pursuit_target(speed_kmh / 3.6)
	var target_pt: Vector3 = pp["target"]
	var turn_sharpness: float = float(pp["turn_sharpness"])
	var final_dist: float = float(pp["final_dist"])

	if mode == "DRIVE_BY_ESCORT":
		if _car.ai_drive_by_dest != Vector3.ZERO and (_car.ai_needs_reroute or _car.ai_route_points.is_empty()):
			_rebuild_drive_by_route_to_dest()
			_car.ai_needs_reroute = false
		elif _car.ai_drive_by_continuous and (_car.ai_route_points.is_empty() or final_dist < 42.0):
			_extend_drive_by_road_route()
		pp = sample_pure_pursuit_target(speed_kmh / 3.6)
		target_pt = pp["target"]; turn_sharpness = float(pp["turn_sharpness"]); final_dist = float(pp["final_dist"])
	elif mode == "PURSUIT" and _car.ai_target != Vector3.ZERO:
		_update_pursuit_reroute(delta, speed_kmh)
		pp = sample_pure_pursuit_target(speed_kmh / 3.6)
		target_pt = pp["target"]; turn_sharpness = float(pp["turn_sharpness"]); final_dist = float(pp["final_dist"])

	var to_target := Vector3(target_pt.x - _car.global_position.x, 0.0, target_pt.z - _car.global_position.z)
	var dist := to_target.length()
	var is_cruising := (mode == "SEARCH_PATROL" or mode == "DISPERSE" or mode == "DRIVE_BY_ESCORT")
	var stop_dist := 2.0 if (_car.ai_ram_mode and mode == "PURSUIT") else (4.0 if is_cruising else float(_car.ai_stop_distance))
	if not (mode == "DRIVE_BY_ESCORT" and _car.ai_drive_by_continuous):
		if final_dist <= stop_dist and (_car.ai_route_points.is_empty() or _car.ai_route_idx >= _car.ai_route_points.size() - 1):
			return Vector3(0.0, 0.0, 0.55)

	var fwd := Vector3(_car.global_transform.basis.z.x, 0.0, _car.global_transform.basis.z.z)
	fwd = fwd.normalized() if fwd.length_squared() >= 0.0001 else Vector3.FORWARD
	var desired := to_target.normalized() if dist > 0.1 else fwd
	var cross_y := fwd.cross(desired).y
	var dot_f := fwd.dot(desired)

	var scan := _scan_obstacles(fwd, speed_kmh)
	var wall_front := float(scan["wall_front"])
	var wall_left_open := float(scan["wall_left_open"])
	var wall_right_open := float(scan["wall_right_open"])
	var left_open := float(scan["left_open"])
	var right_open := float(scan["right_open"])
	var rear_clear := float(scan["rear_clear"])

	if _ai_reverse_timer > 0.0:
		_ai_reverse_timer -= delta
		if rear_clear < 0.26:
			_ai_reverse_timer = 0.0
			return Vector3(0.68, 1.0 if left_open > right_open else -1.0, 0.0)
		return Vector3(-0.78, 1.0 if left_open < right_open else -1.0, 0.0)

	if (speed_kmh < 4.8 and final_dist > stop_dist + 3.0) or (wall_front < 0.20 and speed_kmh < 14.0):
		_ai_stuck_timer += delta
		if _ai_stuck_timer > 0.72:
			_ai_stuck_timer = 0.0
			_ai_stuck_recoveries += 1
			if rear_clear >= 0.28:
				_ai_reverse_timer = 0.88
			if _ai_stuck_recoveries >= 2:
				_car.ai_needs_reroute = true
				_ai_stuck_recoveries = 0
				if mode == "DRIVE_BY_ESCORT":
					_realign_drive_by_onto_road()
	else:
		_ai_stuck_timer = maxf(0.0, _ai_stuck_timer - delta * 2.4)

	var local_tgt := _car.global_transform.affine_inverse() * target_pt
	var look_dist_sq := maxf(local_tgt.x * local_tgt.x + local_tgt.z * local_tgt.z, 18.0)
	var steer := clampf(((2.0 * local_tgt.x) / look_dist_sq) * (2.35 if mode == "DRIVE_BY_ESCORT" else 3.1), -1.0, 1.0)
	if dot_f < -0.15:
		steer = 1.0 if cross_y >= 0.0 else -1.0

	if not _car.ai_route_points.is_empty():
		var off_road := BarnaulMapLayout.distance_to_nearest_road(Vector2(_car.global_position.x, _car.global_position.z))
		if off_road > 0.8:
			steer = clampf(steer + clampf(local_tgt.x * 0.14, -0.55, 0.55), -1.0, 1.0)

	var target_speed_kmh := 52.0
	var throttle := 0.62
	match mode:
		"DRIVE_BY_ESCORT": target_speed_kmh = clampf(_car.ai_drive_by_speed_kmh, 38.0, 82.0); throttle = 0.76
		"SEARCH_PATROL": target_speed_kmh = 44.0; throttle = 0.56
		"DISPERSE": target_speed_kmh = 46.0; throttle = 0.58
		"DRIVE_TO_CALL": target_speed_kmh = 64.0; throttle = 0.82 if final_dist > 24.0 else 0.54
		"PURSUIT": target_speed_kmh = minf(float(_car.call("get_effective_top_speed_kmh")), 92.0); throttle = 0.92 if _car.ai_ram_mode else (0.86 if final_dist > 18.0 else 0.58)

	if turn_sharpness > 0.14:
		var corner_min := 22.0 if mode == "DRIVE_BY_ESCORT" else 25.0
		target_speed_kmh = minf(target_speed_kmh, lerpf(50.0, corner_min, clampf((turn_sharpness - 0.14) / 0.52, 0.0, 1.0)))

	var brake_val := 0.0
	if dot_f < 0.68 and speed_kmh > 24.0:
		throttle = 0.0; brake_val = 0.70
	elif absf(steer) > 0.48 and speed_kmh > 32.0:
		throttle *= 0.28; brake_val = 0.40
	if speed_kmh > target_speed_kmh:
		throttle = 0.0
		if speed_kmh > target_speed_kmh + 8.0: brake_val = maxf(brake_val, 0.48)
	elif speed_kmh > target_speed_kmh * 0.88:
		throttle *= 0.44

	var wall_l25 := float(scan["wall_l25"]); var wall_r25 := float(scan["wall_r25"])
	var wall_l52 := float(scan["wall_l52"]); var wall_r52 := float(scan["wall_r52"])
	if wall_front < 0.88 or wall_l25 < 0.68 or wall_r25 < 0.68 or wall_l52 < 0.42 or wall_r52 < 0.42:
		var avoid_dir := 1.0 if wall_left_open > wall_right_open else -1.0
		var closest_w := minf(wall_front, minf(minf(wall_l25, wall_r25), minf(wall_l52, wall_r52) + 0.15))
		steer = clampf(lerpf(steer, avoid_dir, clampf((1.0 - closest_w) * 1.65, 0.0, 1.0)), -1.0, 1.0)
		if wall_front < 0.34:
			throttle = 0.0; brake_val = maxf(brake_val, 0.85)
		elif wall_front < 0.68:
			throttle *= 0.42

	var veh_front := float(scan["veh_front"])
	if veh_front < 0.88 and not (_car.ai_ram_mode and mode == "PURSUIT"):
		var pass_dir := 1.0 if left_open >= right_open else -1.0
		steer = clampf(lerpf(steer, pass_dir, clampf((1.0 - veh_front) * 1.45, 0.25, 0.95)), -1.0, 1.0)
		if (left_open > 0.48 or right_open > 0.48) and wall_front > 0.45:
			throttle = maxf(throttle * 0.68, 0.40); brake_val = minf(brake_val, 0.12)
		elif veh_front < 0.30:
			throttle = 0.0; brake_val = maxf(brake_val, 0.74)

	return Vector3(throttle, steer, brake_val)


func _update_pursuit_reroute(delta: float, speed_kmh: float) -> void:
	_ai_pursuit_reroute_timer -= delta
	var direct_dist := Vector2(_car.ai_target.x - _car.global_position.x, _car.ai_target.z - _car.global_position.z).length()
	if direct_dist > 24.0:
		if _car.ai_route_points.is_empty() or _car.ai_needs_reroute or _ai_pursuit_reroute_timer <= 0.0:
			_ai_pursuit_reroute_timer = 1.25
			_car.ai_needs_reroute = false
			var rg_p := _get_road_graph()
			if rg_p != null:
				var route_p := rg_p.find_smoothed_path(rg_p.get_nearest_road_point(_car.global_position), rg_p.get_nearest_road_point(_car.ai_target), 3.2)
				if route_p.size() >= 2:
					_car.call("set_ai_route", route_p)
		if speed_kmh < 4.5:
			_ai_pursuit_stuck_t += delta
			if _ai_pursuit_stuck_t > 3.0:
				_ai_pursuit_stuck_t = 0.0
				var rg_s := _get_road_graph()
				if rg_s != null:
					var rp_s := rg_s.get_nearest_road_point(_car.global_position)
					var dir_s: Vector3 = _car.ai_target - rp_s
					var yaw_s: float = rad_to_deg(atan2(dir_s.x, dir_s.z)) if dir_s.length_squared() > 0.1 else rad_to_deg(_car.global_rotation.y)
					_car.call("teleport_to", Vector3(rp_s.x, rp_s.y + 0.36, rp_s.z), yaw_s)
					_ai_pursuit_reroute_timer = 0.0
		else:
			_ai_pursuit_stuck_t = maxf(0.0, _ai_pursuit_stuck_t - delta * 2.0)
	elif not _car.ai_route_points.is_empty():
		_car.ai_route_points.clear()
		_car.ai_route_idx = 0


func _scan_obstacles(fwd: Vector3, speed_kmh: float) -> Dictionary:
	var res := {
		"wall_front": 1.0, "wall_left_open": 1.0, "wall_right_open": 1.0,
		"wall_l25": 1.0, "wall_r25": 1.0, "wall_l52": 1.0, "wall_r52": 1.0,
		"veh_front": 1.0, "left_open": 1.0, "right_open": 1.0, "rear_clear": 1.0,
	}
	if not _car.is_inside_tree() or _car.get_world_3d() == null:
		return res
	var space := _car.get_world_3d().direct_space_state
	var right_axis := Vector3(_car.global_transform.basis.x.x, 0.0, _car.global_transform.basis.x.z)
	right_axis = right_axis.normalized() if right_axis.length_squared() > 0.001 else Vector3.RIGHT
	var ray_origin := _car.global_position + Vector3(0.0, 0.82, 0.0) + fwd * 1.55
	var wall_len := lerpf(12.0, 25.0, clampf(speed_kmh / 70.0, 0.0, 1.0))
	var veh_len := lerpf(14.0, 26.0, clampf(speed_kmh / 70.0, 0.0, 1.0))
	var srid := _car.get_rid()

	var wc := _cast_ray(space, ray_origin, fwd, wall_len, srid, 1)
	var wl := _cast_ray(space, ray_origin - right_axis * 0.92, fwd.rotated(Vector3.UP, deg_to_rad(10.0)), wall_len * 0.92, srid, 1)
	var wr := _cast_ray(space, ray_origin + right_axis * 0.92, fwd.rotated(Vector3.UP, deg_to_rad(-10.0)), wall_len * 0.92, srid, 1)
	var wl25 := _cast_ray(space, ray_origin - right_axis * 0.55, fwd.rotated(Vector3.UP, deg_to_rad(28.0)), wall_len * 0.85, srid, 1)
	var wr25 := _cast_ray(space, ray_origin + right_axis * 0.55, fwd.rotated(Vector3.UP, deg_to_rad(-28.0)), wall_len * 0.85, srid, 1)
	var wl52 := _cast_ray(space, ray_origin - right_axis * 0.75, fwd.rotated(Vector3.UP, deg_to_rad(52.0)), wall_len * 0.52, srid, 1)
	var wr52 := _cast_ray(space, ray_origin + right_axis * 0.75, fwd.rotated(Vector3.UP, deg_to_rad(-52.0)), wall_len * 0.52, srid, 1)

	var vc := _cast_ray(space, ray_origin, fwd, veh_len, srid, 4)
	var vl := _cast_ray(space, ray_origin - right_axis * 1.20, fwd.rotated(Vector3.UP, deg_to_rad(16.0)), veh_len * 0.92, srid, 4)
	var vr := _cast_ray(space, ray_origin + right_axis * 1.20, fwd.rotated(Vector3.UP, deg_to_rad(-16.0)), veh_len * 0.92, srid, 4)
	var rear := _cast_ray(space, _car.global_position + Vector3(0.0, 0.82, 0.0) - fwd * 1.85, -fwd, 6.8, srid, 1 | 4)

	var wlo := wl * 0.35 + wl25 * 0.40 + wl52 * 0.25
	var wro := wr * 0.35 + wr25 * 0.40 + wr52 * 0.25
	return {
		"wall_front": minf(wc, minf(wl, wr)), "wall_left_open": wlo, "wall_right_open": wro,
		"wall_l25": wl25, "wall_r25": wr25, "wall_l52": wl52, "wall_r52": wr52,
		"veh_front": vc, "left_open": minf(wlo, vl), "right_open": minf(wro, vr), "rear_clear": rear,
	}


func _get_road_graph() -> RoadGraph:
	if not is_instance_valid(GameManager.world_node) or not GameManager.world_node.has_method("get_road_graph"):
		return null
	var rg_v: Variant = GameManager.world_node.call("get_road_graph")
	return rg_v as RoadGraph if rg_v is RoadGraph else null


func _rebuild_drive_by_route_to_dest() -> void:
	if _car.ai_drive_by_dest == Vector3.ZERO:
		return
	var rg := _get_road_graph()
	if rg == null:
		return
	var route := rg.find_smoothed_path(rg.get_nearest_road_point(_car.global_position), _car.ai_drive_by_dest, 3.2)
	if route.size() >= 2:
		_car.call("set_ai_route", route)


func _realign_drive_by_onto_road() -> void:
	var rg := _get_road_graph()
	if rg == null:
		return
	var rp := rg.get_nearest_road_point(_car.global_position)
	if _car.global_position.distance_to(rp) > 3.5:
		var look_pt: Vector3 = _car.ai_route_points[mini(_car.ai_route_idx + 1, _car.ai_route_points.size() - 1)] if not _car.ai_route_points.is_empty() else rp + Vector3(0.0, 0.0, -10.0)
		var dir := look_pt - rp
		var yaw_deg := rad_to_deg(atan2(dir.x, dir.z)) if dir.length_squared() > 0.1 else rad_to_deg(_car.global_rotation.y)
		_car.call("teleport_to", Vector3(rp.x, rp.y + 0.58, rp.z), yaw_deg)


func _extend_drive_by_road_route() -> void:
	var rg := _get_road_graph()
	if rg == null:
		return
	var fwd := Vector3(_car.global_transform.basis.z.x, 0.0, _car.global_transform.basis.z.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
	var goal := rg.get_random_road_point_annulus(_car.global_position, 190.0, 420.0, fwd)
	if goal == Vector3.ZERO:
		return
	var route := rg.find_smoothed_path(_car.global_position, goal, 3.2)
	if route.size() >= 2:
		_car.call("set_ai_route", route)


func _cast_ray(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3, max_len: float, exclude_rid: RID, mask: int = 5) -> float:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_len, mask)
	q.exclude = [exclude_rid]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 1.0
	return clampf(origin.distance_to(hit["position"]) / maxf(max_len, 0.01), 0.0, 1.0)
