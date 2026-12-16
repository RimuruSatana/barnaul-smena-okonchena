extends Node
## Сервис маршрутизации нарядов полиции по RoadGraph (синхронной, асинхронной и патрульной).

var _sp: Node3D
var _detect: Node
var _pending_route_tasks: Dictionary = {}
var _completed_routes: Dictionary = {}
var _route_mutex := Mutex.new()


func setup(spawner: Node3D, detect: Node) -> void:
	_sp = spawner
	_detect = detect


func wait_and_cleanup_threads() -> void:
	for cid_v in _pending_route_tasks.keys():
		var rec: Dictionary = _pending_route_tasks[cid_v]
		var tid := int(rec.get("task_id", -1))
		if tid != -1:
			WorkerThreadPool.wait_for_task_completion(tid)
	_pending_route_tasks.clear()
	_route_mutex.lock()
	_completed_routes.clear()
	_route_mutex.unlock()


func get_road_graph() -> RoadGraph:
	if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
		var rg: Variant = GameManager.world_node.call("get_road_graph")
		if rg is RoadGraph:
			return rg as RoadGraph
	return null


func apply_route_to_car(car: CarBase, route: PackedVector3Array, goal: Vector3, meta: Dictionary) -> void:
	meta["route"] = route
	meta["route_idx"] = 0
	meta["route_goal"] = goal
	meta["route_recalc"] = 5.5
	if not route.is_empty():
		var fwd := car.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
		var idx := 0
		# Пропускаем начальные узлы, которые слишком близко (<14м) или остались позади машины!
		while idx < route.size() - 1:
			var to_wp := Vector3(route[idx].x - car.global_position.x, 0.0, route[idx].z - car.global_position.z)
			var d := to_wp.length()
			if d < 14.0 or (d < 34.0 and fwd.dot(to_wp.normalized()) < -0.15):
				idx += 1
			else:
				break
		var trimmed := PackedVector3Array()
		for k in range(idx, route.size()):
			trimmed.append(route[k])
		meta["route_idx"] = idx
		car.set_ai_route(trimmed)
	else:
		car.set_ai_route(PackedVector3Array())
		car.ai_target = goal


func assign_road_route(car: CarBase, goal: Vector3, meta: Dictionary) -> void:
	var rg := get_road_graph()
	if rg == null:
		car.ai_target = goal
		car.set_ai_route(PackedVector3Array())
		return
	var route := rg.find_smoothed_path(car.global_position, goal, 3.2)
	apply_route_to_car(car, route, goal, meta)


func _calc_road_route_worker(rg: RoadGraph, cid: int, start_pos: Vector3, goal: Vector3) -> void:
	var route := rg.find_smoothed_path(start_pos, goal, 3.2)
	_route_mutex.lock()
	_completed_routes[cid] = route
	_route_mutex.unlock()


func assign_road_route_async(car: CarBase, goal: Vector3, meta: Dictionary) -> void:
	var rg := get_road_graph()
	if rg == null:
		car.ai_target = goal
		car.set_ai_route(PackedVector3Array())
		return
	var cid := car.get_instance_id()
	if _pending_route_tasks.has(cid):
		return
	meta["route_goal"] = goal
	meta["route_recalc"] = 5.5
	var tid := WorkerThreadPool.add_task(_calc_road_route_worker.bind(rg, cid, car.global_position, goal), false, "PoliceRoute")
	_pending_route_tasks[cid] = {
		"task_id": tid,
		"car": car,
		"meta": meta,
		"goal": goal,
	}


func poll_async_routes() -> void:
	if _pending_route_tasks.is_empty():
		return
	var finished_ids: Array[int] = []
	for cid_v in _pending_route_tasks.keys():
		var cid := int(cid_v)
		var rec: Dictionary = _pending_route_tasks[cid]
		var tid := int(rec.get("task_id", -1))
		if tid == -1 or WorkerThreadPool.is_task_completed(tid):
			if tid != -1:
				WorkerThreadPool.wait_for_task_completion(tid)
			finished_ids.append(cid)
	for cid in finished_ids:
		var rec: Dictionary = _pending_route_tasks[cid]
		_pending_route_tasks.erase(cid)
		var route := PackedVector3Array()
		_route_mutex.lock()
		if _completed_routes.has(cid):
			route = _completed_routes[cid]
			_completed_routes.erase(cid)
		_route_mutex.unlock()
		var car_v: Variant = rec.get("car", null)
		if car_v != null and is_instance_valid(car_v):
			var car := car_v as CarBase
			if car != null and not car.is_destroyed and not car.player_driving:
				apply_route_to_car(car, route, rec.get("goal", Vector3.ZERO) as Vector3, rec.get("meta", {}) as Dictionary)


func step_road_route(car: CarBase, goal: Vector3, meta: Dictionary, delta: float) -> void:
	var rg := get_road_graph()
	if rg == null:
		car.ai_target = goal
		return
	# В ближнем бою (< 18 м) едем напрямую к цели, иначе держимся сглаженного дорожного графа Pure Pursuit
	if car.ai_mode == "PURSUIT" and car.global_position.distance_to(goal) <= 18.0:
		car.set_ai_route(PackedVector3Array())
		car.ai_target = goal
		return
	meta["route_recalc"] = float(meta.get("route_recalc", 0.0)) - delta
	var prev_goal: Vector3 = meta.get("route_goal", Vector3.ZERO)
	var route: PackedVector3Array = meta.get("route", PackedVector3Array())
	if car.ai_needs_reroute or route.is_empty() or prev_goal.distance_to(goal) > 36.0 or float(meta["route_recalc"]) <= 0.0:
		car.ai_needs_reroute = false
		if route.is_empty():
			assign_road_route(car, goal, meta)
		else:
			assign_road_route_async(car, goal, meta)
		return

	# Анти-застревание вдали от игрока: если машина не двигается >5.5 сек за >55м от игрока, возвращаем её на чистую дорогу
	var spd := car.linear_velocity.length() if car is RigidBody3D else 5.0
	if spd < 1.2:
		meta["stuck_sec"] = float(meta.get("stuck_sec", 0.0)) + delta
		if float(meta["stuck_sec"]) > 5.5:
			meta["stuck_sec"] = 0.0
			var tgt: Node3D = _sp.get_player_target()
			if tgt != null and car.global_position.distance_to(tgt.global_position) > 55.0:
				var snap_pt := rg.get_nearest_road_point(car.global_position)
				var yaw := rad_to_deg(atan2(goal.x - snap_pt.x, goal.z - snap_pt.z))
				if car.has_method("teleport_to"):
					car.call("teleport_to", Vector3(snap_pt.x, snap_pt.y + 0.65, snap_pt.z), yaw)
				assign_road_route(car, goal, meta)
	else:
		meta["stuck_sec"] = 0.0


func pick_sector_patrol_waypoint(center: Vector3, radius: float, from_pos: Vector3, sector_idx: int) -> Vector3:
	var r := maxf(radius, 80.0)
	var last_vel: Vector3 = _detect.last_seen_vel if _detect != null else Vector3.ZERO
	var heading_shift := Vector3.ZERO
	if last_vel.length_squared() > 2.0:
		heading_shift = last_vel.normalized() * minf(r * 0.42, 65.0)
	var search_focus := center + heading_shift

	# С вероятностью 30% проверяем заезд в ближайший двор внутри зоны поиска
	if randf() < 0.30 and is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_courtyard_records"):
		var cys: Variant = GameManager.world_node.call("get_courtyard_records")
		if cys is Array and not (cys as Array).is_empty():
			var cy_cands: Array[Vector3] = []
			var c2 := Vector2(search_focus.x, search_focus.z)
			var f2 := Vector2(from_pos.x, from_pos.z)
			for cy_v in (cys as Array):
				var cy: Dictionary = cy_v
				var entry2: Vector2 = cy.get("drive_end", cy.get("arch_pos", Vector2.ZERO))
				if entry2 != Vector2.ZERO and entry2.distance_to(c2) <= r * 1.1 and entry2.distance_to(f2) >= 28.0:
					cy_cands.append(Vector3(entry2.x, BarnaulMapLayout.estimate_road_y(entry2.x, entry2.y), entry2.y))
			if not cy_cands.is_empty():
				return cy_cands[randi() % cy_cands.size()]

	var rg := get_road_graph()
	var base_ang := atan2(last_vel.z, last_vel.x) if last_vel.length_squared() > 2.0 else 0.0
	var sec_ang := base_ang + float(sector_idx % 4) * (PI * 0.5)
	var sec_dir := Vector2(cos(sec_ang), sin(sec_ang))
	if rg != null and rg.get_node_count() > 4:
		var c2 := Vector2(search_focus.x, search_focus.z)
		var f2 := Vector2(from_pos.x, from_pos.z)
		var best_cands: Array[Vector3] = []
		var any_cands: Array[Vector3] = []
		for nid_v in rg.get_all_node_ids():
			var p := rg.get_node_pos(int(nid_v))
			var p2 := Vector2(p.x, p.z)
			if p2.distance_to(c2) > r * 1.15 or p2.distance_to(f2) < 35.0:
				continue
			if rg.is_point_blocked(p, 10.0):
				continue
			any_cands.append(p)
			var rel := p2 - c2
			if rel.length_squared() > 144.0 and rel.normalized().dot(sec_dir) >= 0.20:
				best_cands.append(p)
		if not best_cands.is_empty():
			return best_cands[randi() % best_cands.size()]
		if not any_cands.is_empty():
			return any_cands[randi() % any_cands.size()]
	return pick_road_waypoint_in_zone(search_focus, radius, from_pos)


func pick_road_waypoint_in_zone(center: Vector3, radius: float, from_pos: Vector3) -> Vector3:
	var candidates: Array[Vector3] = []
	var r_max := maxf(30.0, radius)
	var c2 := Vector2(center.x, center.z)

	for r in BarnaulMapLayout.get_all_roads():
		var pts: Array = r["points"]
		for i in range(pts.size() - 1):
			var p0: Vector2 = pts[i]
			var p1: Vector2 = pts[i + 1]
			var pt2 := p0.lerp(p1, randf())
			if pt2.distance_to(c2) <= r_max:
				var pt := Vector3(pt2.x, BarnaulMapLayout.estimate_road_y(pt2.x, pt2.y), pt2.y)
				if pt.distance_to(from_pos) >= 22.0:
					candidates.append(pt)

	if not candidates.is_empty():
		return candidates[randi() % candidates.size()]

	var rg := get_road_graph()
	if rg != null:
		return rg.get_random_road_point_in_radius(center, r_max, from_pos, 22.0)

	var ang := randf() * TAU
	var dist := randf_range(24.0, r_max * 0.85)
	return Vector3(
		clampf(center.x + cos(ang) * dist, BarnaulMapLayout.WORLD_MIN_X + 60.0, BarnaulMapLayout.WORLD_MAX_X - 60.0),
		0.0,
		clampf(center.z + sin(ang) * dist, BarnaulMapLayout.WORLD_MIN_Z + 60.0, BarnaulMapLayout.WORLD_MAX_Z - 60.0)
	)


func pick_distant_road_point(from_pos: Vector3, min_dist: float, stations: Array[Dictionary]) -> Vector3:
	var best: Vector3 = BarnaulMapLayout.POIS["oktyabrya"]
	var best_d := 0.0
	for st in stations:
		var sp: Vector3 = st.get("spawn_pos", Vector3.ZERO)
		var d := sp.distance_to(from_pos)
		if d > best_d:
			best_d = d
			best = sp
	if best_d >= min_dist:
		return best
	var ang := randf() * TAU
	return Vector3(
		clampf(from_pos.x + cos(ang) * min_dist, BarnaulMapLayout.WORLD_MIN_X + 60.0, BarnaulMapLayout.WORLD_MAX_X - 60.0),
		0.0,
		clampf(from_pos.z + sin(ang) * min_dist, BarnaulMapLayout.WORLD_MIN_Z + 60.0, BarnaulMapLayout.WORLD_MAX_Z - 60.0)
	)
