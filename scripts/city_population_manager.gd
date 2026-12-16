class_name CityPopulationManager
extends Node
## Менеджер динамического стриминга трафика (×4 с пробками) и пешеходов по всей карте,
## а также пространственного кэша машин для оптимизации CPU (60+ FPS).

const TRAFFIC_DESPAWN_DIST := 320.0
const TRAFFIC_SPAWN_MIN := 115.0
const TRAFFIC_SPAWN_MAX := 275.0

const PED_DESPAWN_DIST := 185.0
const PED_SPAWN_MIN := 72.0
const PED_SPAWN_MAX := 155.0

var _vehicle_cache: Array[Dictionary] = [] # {"pos": Vector3, "vel": Vector3, "fwd": Vector3}
var _cache_timer: float = 0.0
var _stream_traffic_timer: float = 0.0
var _stream_ped_timer: float = 0.0
var _traffic_cursor: int = 0
var _ped_cursor: int = 0

# Многопоточный пространственный решатель (WorkerThreadPool + пространственная хэш-сетка)
var _result_mutex := Mutex.new()
var _worker_task_id: int = -1
var _traffic_blocked_map: Dictionary = {} # int -> bool
var _traffic_siren_yield_map: Dictionary = {} # int -> bool
var _traffic_speed_factor_map: Dictionary = {} # int -> float
var _traffic_steer_bias_map: Dictionary = {} # int -> float
var _ped_threat_map: Dictionary = {} # int -> Dictionary
var _npc_sep_map: Dictionary = {} # int -> Vector3
var completed_mt_jobs: int = 0
var last_worker_thread_id: int = 0
var _native_engine: RefCounted = null
var using_rust_native: bool = false


func _ensure_native() -> void:
	if _native_engine == null and ClassDB.class_exists("BarnaulNativeEngine"):
		_native_engine = ClassDB.instantiate("BarnaulNativeEngine") as RefCounted
		using_rust_native = _native_engine != null


func is_using_rust_native() -> bool:
	_ensure_native()
	return using_rust_native


func _ready() -> void:
	_ensure_native()
	if not is_in_group("city_population"):
		add_to_group("city_population")


func _exit_tree() -> void:
	if _worker_task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_worker_task_id)
		_worker_task_id = -1


func _physics_process(delta: float) -> void:
	if GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	var focus := _get_focus_pos()

	if _worker_task_id != -1 and WorkerThreadPool.is_task_completed(_worker_task_id):
		WorkerThreadPool.wait_for_task_completion(_worker_task_id)
		_worker_task_id = -1

	_cache_timer -= delta
	if _cache_timer <= 0.0:
		_cache_timer = 0.08
		_rebuild_vehicle_cache(focus)
		_dispatch_spatial_worker(false)

	_stream_traffic_timer -= delta
	if _stream_traffic_timer <= 0.0:
		_stream_traffic_timer = 0.70
		_recycle_far_traffic(focus)

	_stream_ped_timer -= delta
	if _stream_ped_timer <= 0.0:
		_stream_ped_timer = 0.85
		_recycle_far_pedestrians(focus)


func _get_focus_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node.global_position
	return Vector3.ZERO


func _get_focus_fwd() -> Vector3:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null:
		var f := -cam.global_transform.basis.z
		f.y = 0.0
		if f.length_squared() > 0.001:
			return f.normalized()
	return Vector3.FORWARD


func _rebuild_vehicle_cache(focus: Vector3) -> void:
	_vehicle_cache.clear()
	var max_d_sq := 145.0 * 145.0
	for v in get_tree().get_nodes_in_group("vehicles"):
		if not is_instance_valid(v) or not (v is Node3D):
			continue
		var pos := (v as Node3D).global_position
		if pos.distance_squared_to(focus) > max_d_sq:
			continue
		var vel := Vector3.ZERO
		if v is RigidBody3D:
			vel = (v as RigidBody3D).linear_velocity
		var vfwd := (v as Node3D).global_transform.basis.z
		vfwd.y = 0.0
		vfwd = vfwd.normalized() if vfwd.length_squared() > 0.01 else Vector3.FORWARD
		_vehicle_cache.append({"pos": pos, "vel": vel, "fwd": vfwd})

	for t in get_tree().get_nodes_in_group("traffic"):
		if not is_instance_valid(t) or not (t is TrafficCar):
			continue
		var tc := t as TrafficCar
		var pos := tc.global_position
		if pos.distance_squared_to(focus) > max_d_sq:
			continue
		var tfwd := -tc.global_transform.basis.z
		tfwd.y = 0.0
		tfwd = tfwd.normalized() if tfwd.length_squared() > 0.01 else Vector3.FORWARD
		var vel := tc.linear_velocity if not tc.freeze else (tfwd * tc.current_speed)
		_vehicle_cache.append({"pos": pos, "vel": vel, "fwd": tfwd})


func run_sync_spatial_pass_for_test() -> void:
	_rebuild_vehicle_cache(_get_focus_pos())
	_dispatch_spatial_worker(true)


func _dispatch_spatial_worker(wait_sync: bool = false) -> void:
	if not is_inside_tree():
		return
	_ensure_native()
	if _worker_task_id != -1:
		if WorkerThreadPool.is_task_completed(_worker_task_id) or wait_sync:
			WorkerThreadPool.wait_for_task_completion(_worker_task_id)
			_worker_task_id = -1
		else:
			return

	var veh_pos := PackedVector3Array()
	var veh_vel := PackedVector3Array()
	var veh_fwd := PackedVector3Array()
	var veh_siren := PackedByteArray()

	var tc_ids := PackedInt64Array()
	var tc_pos := PackedVector3Array()
	var tc_fwd := PackedVector3Array()
	var tc_check_dist := PackedFloat32Array()
	var tc_target := PackedVector3Array()
	var tc_speed := PackedFloat32Array()

	for v in get_tree().get_nodes_in_group("vehicles"):
		if not is_instance_valid(v) or not (v is Node3D) or v is TrafficCar:
			continue
		var n3 := v as Node3D
		veh_pos.append(n3.global_position)
		veh_vel.append((v as RigidBody3D).linear_velocity if v is RigidBody3D else Vector3.ZERO)
		var vf := n3.global_transform.basis.z
		vf.y = 0.0
		vf = vf.normalized() if vf.length_squared() > 0.001 else Vector3.FORWARD
		veh_fwd.append(vf)
		var is_sir := 1 if (v.get("has_siren") == true and v.get("siren_on") == true) else 0
		veh_siren.append(is_sir)

	for t in get_tree().get_nodes_in_group("traffic"):
		if not is_instance_valid(t) or not (t is TrafficCar):
			continue
		var tc := t as TrafficCar
		var p := tc.global_position
		var tf := -tc.global_transform.basis.z
		tf.y = 0.0
		tf = tf.normalized() if tf.length_squared() > 0.001 else Vector3.FORWARD
		veh_pos.append(p)
		veh_vel.append(tc.linear_velocity if not tc.freeze else (tf * tc.current_speed))
		veh_fwd.append(tf)
		veh_siren.append(0)
		tc_ids.append(tc.get_instance_id())
		tc_pos.append(p)
		tc_fwd.append(tf)
		var st_v: Variant = tc.get("_state")
		var st: int = int(st_v) if st_v != null else 0
		tc_check_dist.append(7.8 if (st == TrafficCar.State.TURN or st == TrafficCar.State.ROUNDABOUT) else 10.5)
		tc_target.append(tc._compute_lane_lookahead(9.5))
		tc_speed.append(tc.current_speed)

	var ped_ids := PackedInt64Array()
	var ped_pos := PackedVector3Array()
	for pd in get_tree().get_nodes_in_group("pedestrians"):
		if not is_instance_valid(pd) or not (pd is Node3D):
			continue
		if pd.get("is_dead") == true:
			continue
		ped_ids.append(pd.get_instance_id())
		ped_pos.append((pd as Node3D).global_position)

	var npc_ids := PackedInt64Array()
	var npc_pos := PackedVector3Array()
	for n in get_tree().get_nodes_in_group("npc"):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		if n.get("is_dead") == true:
			continue
		npc_ids.append(n.get_instance_id())
		npc_pos.append((n as Node3D).global_position)

	var task_id := WorkerThreadPool.add_task(
		_run_spatial_worker_job.bind(veh_pos, veh_vel, veh_fwd, veh_siren, tc_ids, tc_pos, tc_fwd, tc_check_dist, tc_target, tc_speed, ped_ids, ped_pos, npc_ids, npc_pos)
	)
	_worker_task_id = task_id
	if wait_sync and _worker_task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_worker_task_id)
		_worker_task_id = -1


func _run_spatial_worker_job(
	veh_pos: PackedVector3Array,
	veh_vel: PackedVector3Array,
	veh_fwd: PackedVector3Array,
	veh_siren: PackedByteArray,
	tc_ids: PackedInt64Array,
	tc_pos: PackedVector3Array,
	tc_fwd: PackedVector3Array,
	tc_check_dist: PackedFloat32Array,
	tc_target: PackedVector3Array,
	tc_speed: PackedFloat32Array,
	ped_ids: PackedInt64Array,
	ped_pos: PackedVector3Array,
	npc_ids: PackedInt64Array,
	npc_pos: PackedVector3Array
) -> void:
	# Выполняется полностью в фоновом потоке WorkerThreadPool (без обращения к SceneTree!)
	var tid := OS.get_thread_caller_id()
	if _native_engine != null:
		var res_v: Variant = _native_engine.call(
			"solve_population_step",
			veh_pos,
			veh_vel,
			veh_fwd,
			veh_siren,
			tc_pos,
			tc_fwd,
			tc_check_dist,
			ped_pos,
			npc_pos
		)
		var steer_v: Variant = _native_engine.call(
			"solve_traffic_steering_batch",
			veh_pos,
			veh_vel,
			veh_fwd,
			veh_siren,
			tc_pos,
			tc_fwd,
			tc_target,
			tc_speed
		)
		if res_v is Dictionary:
			var res: Dictionary = res_v
			var blk_arr: PackedByteArray = res.get("tc_blocked", PackedByteArray())
			var sir_arr: PackedByteArray = res.get("tc_siren", PackedByteArray())
			var thr_valid: PackedByteArray = res.get("ped_threat_valid", PackedByteArray())
			var thr_pos: PackedVector3Array = res.get("ped_threat_pos", PackedVector3Array())
			var thr_vel: PackedVector3Array = res.get("ped_threat_vel", PackedVector3Array())
			var sep_arr: PackedVector3Array = res.get("npc_sep", PackedVector3Array())

			var spd_arr: PackedFloat32Array = PackedFloat32Array()
			var sb_arr: PackedFloat32Array = PackedFloat32Array()
			var eb_arr: PackedByteArray = PackedByteArray()
			if steer_v is Dictionary:
				var sd: Dictionary = steer_v
				spd_arr = sd.get("speed_factor", PackedFloat32Array())
				sb_arr = sd.get("steer_bias", PackedFloat32Array())
				eb_arr = sd.get("emergency_brake", PackedByteArray())

			var new_blocked_r: Dictionary = {}
			var new_siren_r: Dictionary = {}
			var new_spd_r: Dictionary = {}
			var new_sb_r: Dictionary = {}
			for ti in range(mini(tc_ids.size(), blk_arr.size())):
				var tc_id: int = tc_ids[ti]
				var emerg := (ti < eb_arr.size() and eb_arr[ti] != 0)
				new_blocked_r[tc_id] = (blk_arr[ti] != 0) or emerg
				new_siren_r[tc_id] = sir_arr[ti] != 0
				new_spd_r[tc_id] = spd_arr[ti] if ti < spd_arr.size() else 1.0
				new_sb_r[tc_id] = sb_arr[ti] if ti < sb_arr.size() else 0.0
			var new_ped_r: Dictionary = {}
			for pi in range(mini(ped_ids.size(), thr_valid.size())):
				if thr_valid[pi] != 0:
					new_ped_r[ped_ids[pi]] = {"pos": thr_pos[pi], "vel": thr_vel[pi]}
			var new_sep_r: Dictionary = {}
			for ni in range(mini(npc_ids.size(), sep_arr.size())):
				new_sep_r[npc_ids[ni]] = sep_arr[ni]
			_result_mutex.lock()
			_traffic_blocked_map = new_blocked_r
			_traffic_siren_yield_map = new_siren_r
			_traffic_speed_factor_map = new_spd_r
			_traffic_steer_bias_map = new_sb_r
			_ped_threat_map = new_ped_r
			_npc_sep_map = new_sep_r
			completed_mt_jobs += 1
			last_worker_thread_id = tid
			_result_mutex.unlock()
			return

	const VEH_CELL := 24.0
	const NPC_CELL := 4.0

	var veh_grid: Dictionary = {} # Vector2i -> Array[int]
	var siren_indices: Array[int] = []
	for vi in range(veh_pos.size()):
		var vp: Vector3 = veh_pos[vi]
		var ck := Vector2i(floori(vp.x / VEH_CELL), floori(vp.z / VEH_CELL))
		if not veh_grid.has(ck):
			veh_grid[ck] = [vi]
		else:
			(veh_grid[ck] as Array).append(vi)
		if veh_siren[vi] != 0:
			siren_indices.append(vi)

	var new_blocked: Dictionary = {}
	var new_siren: Dictionary = {}
	for ti in range(tc_ids.size()):
		var tid_car: int = tc_ids[ti]
		var tp: Vector3 = tc_pos[ti]
		var fwd: Vector3 = tc_fwd[ti]
		var right := Vector3(-fwd.z, 0.0, fwd.x)
		var chk_d: float = float(tc_check_dist[ti])
		var cx := floori(tp.x / VEH_CELL)
		var cz := floori(tp.z / VEH_CELL)
		var is_blk := false
		for gx in range(cx - 1, cx + 2):
			if is_blk:
				break
			for gz in range(cz - 1, cz + 2):
				var bucket_v: Variant = veh_grid.get(Vector2i(gx, gz))
				if bucket_v == null:
					continue
				for vi_v in (bucket_v as Array):
					var vi := int(vi_v)
					var diff: Vector3 = veh_pos[vi] - tp
					diff.y = 0.0
					if diff.length_squared() < 0.8:
						continue
					var f_dist := diff.dot(fwd)
					if f_dist < 1.6 or f_dist > chk_d:
						continue
					var lat_dist := absf(diff.dot(right))
					if lat_dist >= 2.15:
						continue
					var ofwd: Vector3 = veh_fwd[vi]
					if ofwd.dot(fwd) < -0.50 and lat_dist > 1.20:
						continue
					is_blk = true
					break
				if is_blk:
					break
		new_blocked[tid_car] = is_blk

		var yld := false
		for si in siren_indices:
			var sp: Vector3 = veh_pos[si]
			var sd := Vector2(tp.x - sp.x, tp.z - sp.z)
			if sd.length_squared() < 58.0 * 58.0:
				yld = true
				break
		new_siren[tid_car] = yld

	var new_ped_threat: Dictionary = {}
	for pi in range(ped_ids.size()):
		var pid: int = ped_ids[pi]
		var pp: Vector3 = ped_pos[pi]
		var cx := floori(pp.x / VEH_CELL)
		var cz := floori(pp.z / VEH_CELL)
		var best_d_sq := 7.0 * 7.0
		var best_entry: Dictionary = {}
		for gx in range(cx - 1, cx + 2):
			for gz in range(cz - 1, cz + 2):
				var bucket_v: Variant = veh_grid.get(Vector2i(gx, gz))
				if bucket_v == null:
					continue
				for vi_v in (bucket_v as Array):
					var vi := int(vi_v)
					var cpos: Vector3 = veh_pos[vi]
					var diff := pp - cpos
					diff.y = 0.0
					var d_sq := diff.length_squared()
					if d_sq >= best_d_sq or d_sq < 0.25:
						continue
					var vel: Vector3 = veh_vel[vi]
					vel.y = 0.0
					var spd := vel.length()
					if spd > 5.5:
						var vdir := vel / spd
						var fwd_d := diff.dot(vdir)
						if fwd_d > 0.8 and fwd_d < 7.0:
							var lat_d := absf(diff.dot(Vector3(-vdir.z, 0.0, vdir.x)))
							if lat_d < 2.0:
								best_d_sq = d_sq
								best_entry = {"pos": cpos, "vel": vel}
		if not best_entry.is_empty():
			new_ped_threat[pid] = best_entry

	var npc_grid: Dictionary = {} # Vector2i -> Array[int]
	for ni in range(npc_ids.size()):
		var np: Vector3 = npc_pos[ni]
		var ck := Vector2i(floori(np.x / NPC_CELL), floori(np.z / NPC_CELL))
		if not npc_grid.has(ck):
			npc_grid[ck] = [ni]
		else:
			(npc_grid[ck] as Array).append(ni)

	var new_npc_sep: Dictionary = {}
	for ni in range(npc_ids.size()):
		var nid: int = npc_ids[ni]
		var np: Vector3 = npc_pos[ni]
		var cx := floori(np.x / NPC_CELL)
		var cz := floori(np.z / NPC_CELL)
		var push := Vector3.ZERO
		var count := 0
		for gx in range(cx - 1, cx + 2):
			if count >= 4:
				break
			for gz in range(cz - 1, cz + 2):
				var bucket_v: Variant = npc_grid.get(Vector2i(gx, gz))
				if bucket_v == null:
					continue
				for oi_v in (bucket_v as Array):
					var oi := int(oi_v)
					if oi == ni:
						continue
					var diff := np - npc_pos[oi]
					diff.y = 0.0
					var d_sq := diff.length_squared()
					if d_sq > 0.001 and d_sq < 1.35 * 1.35:
						var d := sqrt(d_sq)
						push += (diff / d) * ((1.35 - d) / 1.35)
						count += 1
						if count >= 4:
							break
				if count >= 4:
					break
		new_npc_sep[nid] = push.limit_length(1.2)

	_result_mutex.lock()
	_traffic_blocked_map = new_blocked
	_traffic_siren_yield_map = new_siren
	_ped_threat_map = new_ped_threat
	_npc_sep_map = new_npc_sep
	completed_mt_jobs += 1
	last_worker_thread_id = tid
	_result_mutex.unlock()


func get_traffic_spatial_state(car_id: int) -> Dictionary:
	_result_mutex.lock()
	var has := _traffic_blocked_map.has(car_id)
	var blk := bool(_traffic_blocked_map.get(car_id, false))
	var sir := bool(_traffic_siren_yield_map.get(car_id, false))
	var spd := float(_traffic_speed_factor_map.get(car_id, 1.0))
	var sb := float(_traffic_steer_bias_map.get(car_id, 0.0))
	_result_mutex.unlock()
	return {"has_data": has, "blocked": blk, "siren_yield": sir, "speed_factor": spd, "steer_bias": sb}


func get_ped_threat_cached(ped_id: int) -> Dictionary:
	_result_mutex.lock()
	var res := (_ped_threat_map.get(ped_id, {}) as Dictionary)
	_result_mutex.unlock()
	return res


func get_npc_separation_cached(npc_id: int) -> Dictionary:
	_result_mutex.lock()
	var has := _npc_sep_map.has(npc_id)
	var vec: Vector3 = _npc_sep_map.get(npc_id, Vector3.ZERO) as Vector3
	_result_mutex.unlock()
	return {"has_data": has, "vec": vec}


func is_lane_blocked_ahead(car_pos: Vector3, car_fwd: Vector3, check_dist: float = 11.5) -> bool:
	var fwd := Vector3(car_fwd.x, 0.0, car_fwd.z)
	if fwd.length_squared() < 0.001:
		return false
	fwd = fwd.normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	for entry in _vehicle_cache:
		var opos: Vector3 = entry["pos"]
		var diff := opos - car_pos
		diff.y = 0.0
		if diff.length_squared() < 0.8:
			continue
		var f_dist := diff.dot(fwd)
		if f_dist < 1.6 or f_dist > check_dist:
			continue
		var lat_dist := absf(diff.dot(right))
		if lat_dist >= 2.15:
			continue
		# Игнорируем встречную полосу (чтобы встречные машины не стопорили друг друга на перекрёстках!)
		var ofwd: Vector3 = entry.get("fwd", Vector3.ZERO)
		if ofwd != Vector3.ZERO and ofwd.dot(fwd) < -0.50 and lat_dist > 1.20:
			continue
		return true
	return false


func is_side_lane_clear(car_pos: Vector3, car_fwd: Vector3, side_offset: float, fwd_range: float = 16.5, back_range: float = 7.5) -> bool:
	var fwd := Vector3(car_fwd.x, 0.0, car_fwd.z)
	if fwd.length_squared() < 0.001:
		return false
	fwd = fwd.normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var lane_center := car_pos + right * side_offset
	for entry in _vehicle_cache:
		var opos: Vector3 = entry["pos"]
		var diff_self := opos - car_pos
		diff_self.y = 0.0
		if diff_self.length_squared() < 0.8:
			continue
		var diff := opos - lane_center
		diff.y = 0.0
		var f_dist := diff.dot(fwd)
		if f_dist < -back_range or f_dist > fwd_range:
			continue
		if absf(diff.dot(right)) < 2.35:
			return false
	return true


func get_nearest_threat_vehicle(ped_pos: Vector3, max_dist: float = 7.0) -> Dictionary:
	var best_d_sq := max_dist * max_dist
	var best_entry: Dictionary = {}
	for entry in _vehicle_cache:
		var cpos: Vector3 = entry["pos"]
		var diff := ped_pos - cpos
		diff.y = 0.0
		var d_sq := diff.length_squared()
		if d_sq >= best_d_sq or d_sq < 0.25:
			continue
		var vel: Vector3 = entry["vel"]
		vel.y = 0.0
		var spd := vel.length()
		# Только если машина реально едет быстро (> 20 км/ч) и ПРЯМО НА пешехода (боковой зазор < 2.0м)!
		if spd > 5.5:
			var vdir := vel / spd
			var fwd_d := diff.dot(vdir)
			if fwd_d > 0.8 and fwd_d < max_dist:
				var lat_d := absf(diff.dot(Vector3(-vdir.z, 0.0, vdir.x)))
				if lat_d < 2.0:
					best_d_sq = d_sq
					best_entry = entry
	return best_entry


func _recycle_far_traffic(focus: Vector3) -> void:
	var all_t := get_tree().get_nodes_in_group("traffic")
	var cars: Array[TrafficCar] = []
	for n in all_t:
		if is_instance_valid(n) and n is TrafficCar:
			cars.append(n as TrafficCar)
	if cars.is_empty():
		return

	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	# Проверяем по 4 машины и переносим максимум 1 за тик вне камеры, без микрофризов
	var checked := 0
	var relocated := 0
	while checked < mini(4, cars.size()) and relocated < 1:
		_traffic_cursor = (_traffic_cursor + 1) % cars.size()
		var tc := cars[_traffic_cursor]
		checked += 1
		var dist := tc.global_position.distance_to(focus)
		if dist <= TRAFFIC_DESPAWN_DIST:
			continue
		if cam != null and dist < 310.0 and cam.is_position_in_frustum(tc.global_position + Vector3(0.0, 1.2, 0.0)):
			continue
		var rg: RoadGraph = null
		if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
			var r_var: Variant = GameManager.world_node.call("get_road_graph")
			if r_var is RoadGraph:
				rg = r_var as RoadGraph
		if rg != null and rg.get_node_count() >= 10:
			var gslot := _pick_road_graph_slot_near(rg, focus, cars, cam)
			if not gslot.is_empty():
				tc._reset_state_for_recycle()
				tc.setup_on_road_graph(rg, int(gslot["sid"]), int(gslot["tid"]), float(gslot["frac"]))
				relocated += 1


func _pick_road_graph_slot_near(rg: RoadGraph, focus: Vector3, existing_cars: Array[TrafficCar], cam: Camera3D = null) -> Dictionary:
	var all_ids := rg.get_all_node_ids()
	if all_ids.is_empty():
		return {}
	for _try in range(42):
		var anchor := rg.get_random_road_point_annulus(focus, TRAFFIC_SPAWN_MIN, TRAFFIC_SPAWN_MAX)
		var sid := rg.get_nearest_node_id(anchor)
		if sid == -1:
			continue
		var nbrs := rg.get_neighbors(sid)
		if nbrs.is_empty():
			continue
		var tid := int(nbrs[randi() % nbrs.size()])
		var pa := rg.get_node_pos(sid)
		var pb := rg.get_node_pos(tid)
		var frac := randf_range(0.15, 0.78)
		var cand := pa.lerp(pb, frac)
		var near_rb := false
		for rb in BarnaulMapLayout.ROUNDABOUTS:
			if Vector2(cand.x, cand.z).distance_to(rb["center"] as Vector2) < float(rb["radius"]) + 16.0:
				near_rb = true
				break
		if near_rb:
			continue
		if rg.is_point_blocked(cand, 12.0):
			continue
		var d := cand.distance_to(focus)
		if d < TRAFFIC_SPAWN_MIN or d > TRAFFIC_SPAWN_MAX:
			continue
		if cam != null and cam.is_position_in_frustum(cand + Vector3(0.0, 1.2, 0.0)) and d < 245.0:
			continue
		var crowded := false
		for c in existing_cars:
			if c.global_position.distance_squared_to(cand) < 28.0 * 28.0:
				crowded = true
				break
		if not crowded:
			return {"sid": sid, "tid": tid, "frac": frac}
	return {}


func _recycle_far_pedestrians(focus: Vector3) -> void:
	var peds := get_tree().get_nodes_in_group("pedestrians")
	if peds.is_empty():
		return
	var fwd := _get_focus_fwd()
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var checked := 0
	var relocated := 0
	while checked < mini(6, peds.size()) and relocated < 1:
		_ped_cursor = (_ped_cursor + 1) % peds.size()
		var pnode := peds[_ped_cursor]
		checked += 1
		if not is_instance_valid(pnode) or not (pnode is NpcPedestrian):
			continue
		var ped := pnode as NpcPedestrian
		if ped.is_dead:
			continue
		var dist := ped.global_position.distance_to(focus)
		if dist <= PED_DESPAWN_DIST:
			continue
		if cam != null and dist < 210.0 and cam.is_position_in_frustum(ped.global_position + Vector3(0.0, 1.0, 0.0)):
			continue
		var new_pos := _pick_sidewalk_spot_near(focus, fwd, cam)
		if new_pos != Vector3.ZERO:
			ped.global_position = new_pos
			ped.set("_home_pos", new_pos)
			ped.set("_state", NpcPedestrian.State.STROLL)
			if ped.has_method("_pick_new_wander_target"):
				ped.call("_pick_new_wander_target")
			relocated += 1


func _pick_sidewalk_spot_near(focus: Vector3, fwd: Vector3, cam: Camera3D = null) -> Vector3:
	var rg: RoadGraph = null
	if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
		var r_var: Variant = GameManager.world_node.call("get_road_graph")
		if r_var is RoadGraph:
			rg = r_var as RoadGraph
	if rg == null or rg.get_node_count() < 2:
		return Vector3.ZERO

	var peds := get_tree().get_nodes_in_group("pedestrians")
	for _try in range(20):
		var rp := rg.get_random_road_point_annulus(focus, PED_SPAWN_MIN, PED_SPAWN_MAX, fwd)
		if rp.y > 1.0:
			continue
		var rid := rg.get_nearest_node_id(rp)
		var nbrs := rg.get_neighbors(rid)
		if nbrs.is_empty():
			continue
		var nb_p := rg.get_node_pos(int(nbrs[0]))
		var seg := Vector2(nb_p.x - rp.x, nb_p.z - rp.z)
		if seg.length_squared() < 1.0:
			continue
		var seg_dir := seg.normalized()
		var right := Vector2(-seg_dir.y, seg_dir.x)
		var info := BarnaulMapLayout.get_nearest_road_edge_point(Vector2(rp.x, rp.z))
		var road_hw := float(info["road_width"]) * 0.5
		var side := -1.0 if randf() < 0.5 else 1.0
		var cand2 := Vector2(rp.x, rp.z) + right * (side * (road_hw + 1.65))
		if BarnaulMapLayout.is_in_ob_river(cand2) or BarnaulMapLayout.distance_to_nearest_road(cand2) < 1.1:
			continue
		if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("_is_point_in_any_building"):
			if bool(GameManager.world_node.call("_is_point_in_any_building", cand2, 1.2)):
				continue
		var cand := Vector3(cand2.x, 0.2, cand2.y)
		var d := cand.distance_to(focus)
		if d < PED_SPAWN_MIN or d > PED_SPAWN_MAX:
			continue
		if cam != null and cam.is_position_in_frustum(cand + Vector3(0.0, 1.0, 0.0)) and d < 160.0:
			continue
		if cam == null and fwd.dot((cand - focus).normalized()) > 0.25 and d < 145.0:
			continue
		var crowded := false
		for pnode in peds:
			if is_instance_valid(pnode) and pnode is Node3D:
				if (pnode as Node3D).global_position.distance_squared_to(cand) < 22.0 * 22.0:
					crowded = true
					break
		if not crowded:
			return cand
	return Vector3.ZERO
