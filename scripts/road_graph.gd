class_name RoadGraph
extends RefCounted
## Единый дорожный граф Барнаула 3.0 (AStar2D + BarnaulRoadGraphNative)
## Строится напрямую из полилиний и кольцевых развязок BarnaulMapLayout.
## Поддерживает диагональные магистрали, кольца, Змеиногорский тракт и Новый мост через Обь.

var _astar := AStar2D.new()
var _next_id: int = 1
var _node_positions: Dictionary = {} # int -> Vector2
var _node_lane_offsets: Dictionary = {} # int -> float
var _blocked_zones: Array[Dictionary] = [] # [{"pos": Vector3, "radius": float}]
var _mutex := Mutex.new()
var _native_rg: RefCounted = null
var using_rust_native: bool = false


func _init() -> void:
	build_graph()


func build_graph() -> void:
	_astar.clear()
	_node_positions.clear()
	_node_lane_offsets.clear()
	_next_id = 1

	var all_roads := BarnaulMapLayout.get_all_roads()
	# Собираем плоский список всех дорожных отрезков для вычисления точных пересечений
	var segments: Array[Dictionary] = []
	for r in all_roads:
		var pts: Array = r["points"]
		var lane_off := float(r.get("lane_offset", 3.2))
		for i in range(pts.size() - 1):
			var a := pts[i] as Vector2
			var b := pts[i + 1] as Vector2
			if a.distance_squared_to(b) > 1.0:
				segments.append({"a": a, "b": b, "lane": lane_off})

	# Для каждого отрезка находим все точки пересечения с другими отрезками и с узлами сетки
	for si in range(segments.size()):
		var seg_i: Dictionary = segments[si]
		var a: Vector2 = seg_i["a"]
		var b: Vector2 = seg_i["b"]
		var lane_off: float = float(seg_i["lane"])
		var dir := b - a
		var total_len := dir.length()
		var t_vals: Array[float] = [0.0, 1.0]

		for sj in range(segments.size()):
			if si == sj:
				continue
			var seg_j: Dictionary = segments[sj]
			var c: Vector2 = seg_j["a"]
			var d: Vector2 = seg_j["b"]
			var hit: Variant = Geometry2D.segment_intersects_segment(a, b, c, d)
			if hit is Vector2:
				var hp := hit as Vector2
				var t := clampf((hp - a).dot(dir) / maxf(total_len * total_len, 0.001), 0.0, 1.0)
				t_vals.append(t)
			else:
				# Проверка примыкания конца другого отрезка близко к (a, b) (Т-образный перекрёсток)
				for ep: Vector2 in [c, d]:
					if BarnaulMapLayout.dist_point_to_segment_2d(ep, a, b) <= 4.5:
						var t := clampf((ep - a).dot(dir) / maxf(total_len * total_len, 0.001), 0.0, 1.0)
						t_vals.append(t)

		# Промежуточные узлы каждые ~75 м для точного get_closest_point и стриминга трафика
		var sub_steps := int(floor(total_len / 75.0))
		for k in range(1, sub_steps + 1):
			t_vals.append(float(k) / float(sub_steps + 1))

		t_vals.sort()
		var prev_id := -1
		var last_t := -1.0
		for t in t_vals:
			if last_t >= 0.0 and absf(t - last_t) * total_len < 3.0 and t < 0.999:
				continue
			last_t = t
			var pt := a.lerp(b, t)
			var nid := _get_or_add_node(pt, 4.2, lane_off)
			if prev_id != -1 and prev_id != nid:
				_connect_nodes(prev_id, nid)
			prev_id = nid

	# Строим кольцевые развязки (12 узлов по окружности + подвязка всех подходящих дорог)
	for rb in BarnaulMapLayout.ROUNDABOUTS:
		var center: Vector2 = rb["center"]
		var radius: float = float(rb["radius"])
		var rb_ids: Array[int] = []
		var ring_pts: Array[Vector2] = []
		var count := 12
		for i in range(count):
			var ang := float(i) * (TAU / float(count))
			var pt := center + Vector2(cos(ang) * radius, sin(ang) * radius)
			ring_pts.append(pt)
			rb_ids.append(_get_or_add_node(pt, 3.0, 3.2))
		for i in range(count):
			_connect_nodes(rb_ids[i], rb_ids[(i + 1) % count])

		# Подключаем любые дорожные узлы в радиусе подхода к ближайшему узлу кольца
		var max_ap_sq := (radius + 28.0) * (radius + 28.0)
		var min_ap_sq := (radius * 0.45) * (radius * 0.45)
		for nid_v in _node_positions.keys():
			var nid := int(nid_v)
			if nid in rb_ids:
				continue
			var np: Vector2 = _node_positions[nid]
			var d_center_sq := np.distance_squared_to(center)
			if d_center_sq <= max_ap_sq and d_center_sq >= min_ap_sq:
				var best_rb := -1
				var best_sq := 38.0 * 38.0
				for i in range(count):
					var dsq := np.distance_squared_to(ring_pts[i])
					if dsq < best_sq:
						best_sq = dsq
						best_rb = rb_ids[i]
				if best_rb != -1:
					_connect_nodes(nid, best_rb)

	# Гарантия единой связной компоненты графа (склейка случайных висячих стыков)
	_ensure_single_component()
	_sync_native_graph()


func _ensure_single_component() -> void:
	var all_ids := _astar.get_point_ids()
	if all_ids.size() <= 1:
		return
	var guard_iter := 0
	while guard_iter < 64:
		guard_iter += 1
		var visited: Dictionary = {}
		var queue: Array[int] = [int(all_ids[0])]
		visited[int(all_ids[0])] = true
		var head := 0
		while head < queue.size():
			var cur := queue[head]
			head += 1
			for nb_v in _astar.get_point_connections(cur):
				var nb := int(nb_v)
				if not visited.has(nb):
					visited[nb] = true
					queue.append(nb)
		if visited.size() >= all_ids.size():
			break
		var best_a := -1
		var best_b := -1
		var best_sq := INF
		for v_id in visited.keys():
			var pa: Vector2 = _node_positions[int(v_id)]
			for o_id_v in all_ids:
				var o_id := int(o_id_v)
				if visited.has(o_id):
					continue
				var pb: Vector2 = _node_positions[o_id]
				var dsq := pa.distance_squared_to(pb)
				if dsq < best_sq:
					best_sq = dsq
					best_a = int(v_id)
					best_b = o_id
		if best_a != -1 and best_b != -1:
			_connect_nodes(best_a, best_b)
		else:
			break


func _sync_native_graph() -> void:
	if _native_rg == null and ClassDB.class_exists("BarnaulRoadGraphNative"):
		_native_rg = ClassDB.instantiate("BarnaulRoadGraphNative") as RefCounted
	if _native_rg == null:
		using_rust_native = false
		return
	var id_to_idx: Dictionary = {}
	var pos_arr := PackedVector3Array()
	var lane_arr := PackedFloat32Array()
	var ids := _astar.get_point_ids()
	pos_arr.resize(ids.size())
	lane_arr.resize(ids.size())
	for i in range(ids.size()):
		var nid := int(ids[i])
		id_to_idx[nid] = i
		var p2 := _astar.get_point_position(nid)
		pos_arr[i] = Vector3(p2.x, _estimate_road_y(p2), p2.y)
		lane_arr[i] = float(_node_lane_offsets.get(nid, 3.2))
	var edge_from := PackedInt32Array()
	var edge_to := PackedInt32Array()
	for i in range(ids.size()):
		var nid := int(ids[i])
		for nb_id_v in _astar.get_point_connections(nid):
			var nb_id := int(nb_id_v)
			if nb_id > nid and id_to_idx.has(nb_id):
				edge_from.append(i)
				edge_to.append(int(id_to_idx[nb_id]))
	if _native_rg.has_method("build_from_arrays_3d"):
		_native_rg.call("build_from_arrays_3d", pos_arr, lane_arr, edge_from, edge_to)
		using_rust_native = true
	else:
		var pos2 := PackedVector2Array()
		pos2.resize(ids.size())
		for i in range(ids.size()):
			var p3 := pos_arr[i]
			pos2[i] = Vector2(p3.x, p3.z)
		_native_rg.call("build_from_arrays", pos2, edge_from, edge_to)
		using_rust_native = true


func _get_or_add_node(pt: Vector2, merge_dist: float = 4.0, lane_off: float = 3.2) -> int:
	var merge_sq := merge_dist * merge_dist
	for nid in _node_positions.keys():
		var existing: Vector2 = _node_positions[nid]
		if existing.distance_squared_to(pt) <= merge_sq:
			var nid_i := int(nid)
			_node_lane_offsets[nid_i] = maxf(float(_node_lane_offsets.get(nid_i, 3.2)), lane_off)
			return nid_i
	var new_id := _next_id
	_next_id += 1
	_astar.add_point(new_id, pt)
	_node_positions[new_id] = pt
	_node_lane_offsets[new_id] = lane_off
	return new_id


func _connect_nodes(a: int, b: int) -> void:
	if a == b or not _astar.has_point(a) or not _astar.has_point(b):
		return
	if not _astar.are_points_connected(a, b):
		_astar.connect_points(a, b, true)


func get_node_count() -> int:
	return _astar.get_point_count()


func get_all_node_ids() -> PackedInt64Array:
	return _astar.get_point_ids()


func get_node_pos(nid: int) -> Vector3:
	if not _astar.has_point(nid):
		return Vector3.ZERO
	var p2 := _astar.get_point_position(nid)
	return Vector3(p2.x, _estimate_road_y(p2), p2.y)


func get_neighbors(nid: int) -> PackedInt64Array:
	if not _astar.has_point(nid):
		return PackedInt64Array()
	return _astar.get_point_connections(nid)


func get_nearest_node_id(pos: Vector3) -> int:
	if _astar.get_point_count() == 0:
		return -1
	return _astar.get_closest_point(Vector2(pos.x, pos.z))


func set_blocked_zones(zones: Array[Dictionary]) -> void:
	_mutex.lock()
	_blocked_zones.clear()
	var packed_z := PackedVector3Array()
	for z in zones:
		_blocked_zones.append(z)
		var zp: Vector3 = z.get("pos", Vector3.ZERO)
		packed_z.append(Vector3(zp.x, zp.z, float(z.get("radius", 14.0))))
	_mutex.unlock()
	if _native_rg != null:
		_native_rg.call("set_blocked_zones", packed_z)


func clear_blocked_zones() -> void:
	_mutex.lock()
	_blocked_zones.clear()
	_mutex.unlock()
	if _native_rg != null:
		_native_rg.call("clear_blocked_zones")


func is_point_blocked(pos: Vector3, margin: float = 0.0) -> bool:
	if _native_rg != null:
		return bool(_native_rg.call("is_point_blocked", pos, margin))
	_mutex.lock()
	var blocked := false
	for z in _blocked_zones:
		var zp: Vector3 = z.get("pos", Vector3.ZERO)
		var r: float = float(z.get("radius", 14.0)) + margin
		var dx := pos.x - zp.x
		var dz := pos.z - zp.z
		if dx * dx + dz * dz <= r * r:
			blocked = true
			break
	_mutex.unlock()
	return blocked


func get_lane_offset_for_segment(a: Vector3, b: Vector3, default_offset: float = 3.2) -> float:
	return get_lane_offset_for_pos((a + b) * 0.5, default_offset)


func get_lane_offset_for_pos(p: Vector3, default_offset: float = 3.2) -> float:
	if _astar.get_point_count() == 0:
		return default_offset
	var nid := _astar.get_closest_point(Vector2(p.x, p.z))
	if nid != -1 and _node_lane_offsets.has(nid):
		return maxf(default_offset, float(_node_lane_offsets[nid]))
	return default_offset


func build_lane_smoothed_path(world_pts: PackedVector3Array, default_lane_offset: float = 3.2) -> PackedVector3Array:
	if _native_rg != null:
		return _native_rg.call("build_lane_smoothed_path", world_pts, default_lane_offset) as PackedVector3Array
	if world_pts.size() <= 1:
		return world_pts
	var shifted: Array[Vector3] = []
	for i in range(world_pts.size()):
		var p := world_pts[i]
		var prev_p := world_pts[maxi(i - 1, 0)]
		var next_p := world_pts[mini(i + 1, world_pts.size() - 1)]
		var dir_in := Vector3(p.x - prev_p.x, 0.0, p.z - prev_p.z)
		var dir_out := Vector3(next_p.x - p.x, 0.0, next_p.z - p.z)
		var d_in_ok := dir_in.length_squared() > 0.25
		var d_out_ok := dir_out.length_squared() > 0.25
		var avg_dir := Vector3.ZERO
		if d_in_ok:
			avg_dir += dir_in.normalized()
		if d_out_ok:
			avg_dir += dir_out.normalized()
		if avg_dir.length_squared() < 0.01:
			avg_dir = dir_out.normalized() if d_out_ok else (dir_in.normalized() if d_in_ok else Vector3.FORWARD)
		else:
			avg_dir = avg_dir.normalized()
		var right := Vector3(-avg_dir.z, 0.0, avg_dir.x)
		var off := get_lane_offset_for_pos(p, default_offset_safe(default_lane_offset))
		var sp := p + right * off
		sp.y = _estimate_road_y(Vector2(sp.x, sp.z))
		shifted.append(sp)

	var out := PackedVector3Array()
	out.append(shifted[0])
	for i in range(1, shifted.size() - 1):
		var a := shifted[i - 1]
		var b := shifted[i]
		var c := shifted[i + 1]
		var v1 := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var v2 := Vector3(c.x - b.x, 0.0, c.z - b.z)
		var l1 := v1.length()
		var l2 := v2.length()
		if l1 < 2.0 or l2 < 2.0:
			out.append(b)
			continue
		var d1 := v1 / l1
		var d2 := v2 / l2
		var dot_turn := clampf(d1.dot(d2), -1.0, 1.0)
		if dot_turn < 0.88:
			var r := minf(11.0, minf(l1, l2) * 0.42)
			var p0 := b - d1 * r
			var p2 := b + d2 * r
			for step_idx: int in [0, 1, 2]:
				var t := float(step_idx) * 0.5
				var omt := 1.0 - t
				var bp := omt * omt * p0 + 2.0 * omt * t * b + t * t * p2
				bp.y = _estimate_road_y(Vector2(bp.x, bp.z))
				out.append(bp)
		else:
			out.append(b)
	out.append(shifted[shifted.size() - 1])
	return out


func default_offset_safe(v: float) -> float:
	return v if v > 0.1 else 3.2


func get_perimeter_exit_roads(center: Vector3, radius: float, max_count: int = 4, avoid_pos: Vector3 = Vector3.ZERO, min_avoid_dist: float = 55.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_mutex.lock()
	if _astar.get_point_count() == 0 or max_count <= 0:
		_mutex.unlock()
		return out

	var c2 := Vector2(center.x, center.z)
	var a2 := Vector2(avoid_pos.x, avoid_pos.z)
	var r := maxf(radius, 70.0)
	var candidates: Array[Dictionary] = []
	var seen_edges: Dictionary = {}

	for nid_v in _node_positions.keys():
		var a_id := int(nid_v)
		var pa: Vector2 = _node_positions[a_id]
		var da := pa.distance_to(c2)
		if da > r * 1.45:
			continue
		for b_id in _astar.get_point_connections(a_id):
			var lo := mini(a_id, b_id)
			var hi := maxi(a_id, b_id)
			var ek := "%d_%d" % [lo, hi]
			if seen_edges.has(ek):
				continue
			seen_edges[ek] = true
			var pb: Vector2 = _node_positions[b_id]
			var db := pb.distance_to(c2)
			var seg_len := pa.distance_to(pb)
			if seg_len < 16.0:
				continue
			var d_min := minf(da, db)
			var d_max := maxf(da, db)
			if not (d_min <= r * 1.05 and d_max >= r * 0.62):
				continue
			var inner_p := pa if da <= db else pb
			var outer_p := pb if da <= db else pa
			var seg_dir2 := (outer_p - inner_p).normalized()
			var t_place := clampf((r * 0.86 - minf(da, db)) / maxf(absf(db - da), 12.0), 0.22, 0.78)
			var place2 := inner_p.lerp(outer_p, t_place)
			var near_ring := false
			for rb in BarnaulMapLayout.ROUNDABOUTS:
				if place2.distance_to(rb["center"] as Vector2) < float(rb["radius"]) + 18.0:
					near_ring = true
					break
			if near_ring:
				continue
			if avoid_pos != Vector3.ZERO and place2.distance_to(a2) < min_avoid_dist:
				continue
			var radial_dir := (place2 - c2).normalized()
			var radial_align := absf(seg_dir2.dot(radial_dir))
			var dist_err := absf(place2.distance_to(c2) - r * 0.88) / r
			var score := radial_align * 2.0 - dist_err + minf(seg_len, 90.0) / 180.0
			var pos3 := Vector3(place2.x, _estimate_road_y(place2), place2.y)
			var dir3 := Vector3(seg_dir2.x, 0.0, seg_dir2.y).normalized()
			candidates.append({
				"pos": pos3,
				"dir": dir3,
				"yaw": atan2(dir3.x, dir3.z),
				"angle": atan2(place2.y - c2.y, place2.x - c2.x),
				"score": score,
				"edge_a": a_id,
				"edge_b": b_id,
			})

	candidates.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return float(x["score"]) > float(y["score"])
	)

	var min_ang := deg_to_rad(52.0)
	var min_sep_sq := 82.0 * 82.0
	for cand in candidates:
		if out.size() >= max_count:
			break
		var cp: Vector3 = cand["pos"]
		var ca: float = float(cand["angle"])
		var too_close := false
		for chosen in out:
			var ep: Vector3 = chosen["pos"]
			if cp.distance_squared_to(ep) < min_sep_sq:
				too_close = true
				break
			var ang_diff := absf(wrapf(ca - float(chosen["angle"]), -PI, PI))
			if ang_diff < min_ang:
				too_close = true
				break
		if not too_close:
			out.append(cand)
	_mutex.unlock()
	return out


func _get_nearest_road_point_unlocked(pos: Vector3) -> Vector3:
	if _astar.get_point_count() == 0:
		return pos
	var p2 := Vector2(pos.x, pos.z)
	var closest_id := _astar.get_closest_point(p2)
	var cp := _astar.get_point_position(closest_id)
	return Vector3(cp.x, _estimate_road_y(cp), cp.y)


func get_nearest_road_point(pos: Vector3) -> Vector3:
	if _native_rg != null:
		return _native_rg.call("get_nearest_road_point", pos) as Vector3
	_mutex.lock()
	var res := _get_nearest_road_point_unlocked(pos)
	_mutex.unlock()
	return res


func find_path(from_pos: Vector3, to_pos: Vector3) -> PackedVector3Array:
	if _native_rg != null:
		return _native_rg.call("find_path", from_pos, to_pos) as PackedVector3Array
	var result := PackedVector3Array()
	_mutex.lock()
	if _astar.get_point_count() == 0:
		_mutex.unlock()
		result.append(to_pos)
		return result
	var start_id := _astar.get_closest_point(Vector2(from_pos.x, from_pos.z))
	var end_id := _astar.get_closest_point(Vector2(to_pos.x, to_pos.z))
	if start_id == -1 or end_id == -1:
		_mutex.unlock()
		result.append(to_pos)
		return result
	var pts2 := _astar.get_point_path(start_id, end_id)
	_mutex.unlock()
	if pts2.is_empty():
		result.append(to_pos)
		return result
	for p2 in pts2:
		result.append(Vector3(p2.x, _estimate_road_y(p2), p2.y))
	if result.is_empty() or Vector2(result[result.size() - 1].x - to_pos.x, result[result.size() - 1].z - to_pos.z).length() > 6.0:
		result.append(Vector3(to_pos.x, _estimate_road_y(Vector2(to_pos.x, to_pos.z)), to_pos.z))
	return result


func find_smoothed_path(from_pos: Vector3, to_pos: Vector3, default_lane_offset: float = 3.2) -> PackedVector3Array:
	if _native_rg != null:
		return _native_rg.call("find_smoothed_path", from_pos, to_pos, default_lane_offset) as PackedVector3Array
	var raw_route := find_path(from_pos, to_pos)
	if raw_route.size() >= 2:
		return build_lane_smoothed_path(raw_route, default_lane_offset)
	return raw_route


func get_random_road_point_in_radius(center: Vector3, radius: float, avoid_pos: Vector3 = Vector3.ZERO, min_dist: float = 22.0) -> Vector3:
	var c2 := Vector2(center.x, center.z)
	var a2 := Vector2(avoid_pos.x, avoid_pos.z)
	var r_sq := maxf(30.0, radius) * maxf(30.0, radius)
	var min_sq := min_dist * min_dist
	var candidates: Array[Vector2] = []
	_mutex.lock()
	for nid in _node_positions.keys():
		var p2: Vector2 = _node_positions[nid]
		if p2.distance_squared_to(c2) <= r_sq:
			if avoid_pos == Vector3.ZERO or p2.distance_squared_to(a2) >= min_sq:
				candidates.append(p2)
	var res := Vector3.ZERO
	if not candidates.is_empty():
		var chosen: Vector2 = candidates[randi() % candidates.size()]
		res = Vector3(chosen.x, _estimate_road_y(chosen), chosen.y)
	else:
		res = _get_nearest_road_point_unlocked(center)
	_mutex.unlock()
	return res


func get_random_road_point_annulus(center: Vector3, min_r: float, max_r: float, prefer_dir: Vector3 = Vector3.ZERO) -> Vector3:
	var c2 := Vector2(center.x, center.z)
	var min_sq := min_r * min_r
	var max_sq := max_r * max_r
	var fwd2 := Vector2(prefer_dir.x, prefer_dir.z)
	var has_fwd := fwd2.length_squared() > 0.05
	if has_fwd:
		fwd2 = fwd2.normalized()
	var front_cands: Array[Vector2] = []
	var all_cands: Array[Vector2] = []
	_mutex.lock()
	for nid in _node_positions.keys():
		var p2: Vector2 = _node_positions[nid]
		var dsq := p2.distance_squared_to(c2)
		if dsq >= min_sq and dsq <= max_sq:
			all_cands.append(p2)
			if has_fwd and (p2 - c2).normalized().dot(fwd2) > 0.15:
				front_cands.append(p2)
	var res := Vector3.ZERO
	var pool := front_cands if not front_cands.is_empty() else all_cands
	if not pool.is_empty():
		var chosen: Vector2 = pool[randi() % pool.size()]
		res = Vector3(chosen.x, _estimate_road_y(chosen), chosen.y)
	else:
		res = _get_nearest_road_point_unlocked(center)
	_mutex.unlock()
	return res


func _estimate_road_y(p2: Vector2) -> float:
	return BarnaulMapLayout.estimate_road_y(p2.x, p2.y)
