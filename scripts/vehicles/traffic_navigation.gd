extends Node
## Навигация трафика по RoadGraph и уличной сетке: сегменты, перекрёстки, повороты Безье и респавн.

const NS_STREETS: Array[float] = [-560.0, -240.0, 0.0, 320.0, 560.0]
const EW_STREETS: Array[float] = [-620.0, -420.0, -200.0, 60.0, 320.0, 520.0]
const LENIN_IX: int = 2
const OKTYABR_IZ: int = 2
const ROUNDABOUT_RADIUS: float = 38.0
const LANE_OFFSET_STD: float = 3.2
const LANE_OFFSET_LENIN: float = 10.0

const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

var cur_ix: int = 2
var cur_iz: int = 3
var tgt_ix: int = 2
var tgt_iz: int = 4
var dir_idx: int = 2
var next_dir_idx: int = 2
var next_ix: int = 2
var next_iz: int = 4

var seg_start: Vector3 = Vector3.ZERO
var seg_end: Vector3 = Vector3.ZERO
var seg_len: float = 100.0
var seg_progress: float = 0.0
var curb_offset: float = 0.0

var turn_p0: Vector3 = Vector3.ZERO
var turn_p1: Vector3 = Vector3.ZERO
var turn_p2: Vector3 = Vector3.ZERO
var turn_len: float = 18.0
var turn_t: float = 0.0

var rb_start_angle: float = 0.0
var rb_sweep: float = 0.0
var rb_arc_len: float = 60.0
var rb_t: float = 0.0
var rb_entry_radius: float = 38.0
var rb_exit_radius: float = 38.0

var road_graph: RoadGraph = null
var use_graph: bool = false
var rg_cur_id: int = -1
var rg_tgt_id: int = -1
var rg_next_id: int = -1
var rg_turn_steer: float = 0.0
var grid_initialized: bool = false

var _tc: RigidBody3D = null


func setup(tc: RigidBody3D) -> void:
	_tc = tc


static func is_valid_grid_node(ix: int, iz: int) -> bool:
	if ix < 0 or ix >= NS_STREETS.size() or iz < 0 or iz >= EW_STREETS.size():
		return false
	return not (iz == 5 and (ix == 0 or ix == 4))


func valid_dirs_from(ix: int, iz: int, incoming_dir: int) -> Array[int]:
	var opp := posmod(incoming_dir + 2, 4) if incoming_dir >= 0 else -1
	var out: Array[int] = []
	for di in range(4):
		if di == opp: continue
		var d := DIRS[di]
		if is_valid_grid_node(ix + d.x, iz + d.y): out.append(di)
	return out


func resolve_road_graph() -> RoadGraph:
	if road_graph != null: return road_graph
	if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
		var rg: Variant = GameManager.world_node.call("get_road_graph")
		if rg is RoadGraph: road_graph = rg as RoadGraph
	return road_graph


func setup_on_road_graph(rg: RoadGraph, start_id: int = -1, next_id: int = -1, initial_frac: float = 0.25) -> bool:
	if rg == null or rg.get_node_count() < 2: return false
	road_graph = rg
	var all_ids := rg.get_all_node_ids()
	if all_ids.is_empty(): return false
	var sid := start_id
	if sid == -1 or rg.get_neighbors(sid).is_empty():
		for _try in range(20):
			var cand := int(all_ids[randi() % all_ids.size()])
			if rg.get_neighbors(cand).is_empty(): continue
			var cp := rg.get_node_pos(cand)
			var near_rb := false
			for rb in BarnaulMapLayout.ROUNDABOUTS:
				if Vector2(cp.x, cp.z).distance_to(rb["center"] as Vector2) < float(rb["radius"]) + 16.0:
					near_rb = true; break
			if not near_rb: sid = cand; break
	if sid == -1: sid = int(all_ids[0])
	var nbrs := rg.get_neighbors(sid)
	if nbrs.is_empty(): return false
	var tid := next_id
	if tid == -1 or not (tid in nbrs): tid = int(nbrs[randi() % nbrs.size()])
	rg_cur_id = sid; rg_tgt_id = tid; rg_next_id = -1; use_graph = true
	rebuild_graph_segment()
	seg_progress = clampf(initial_frac, 0.12, 0.72) * seg_len
	_tc._state = 0 # CRUISE
	grid_initialized = true
	snap_pose_to_cruise()
	return true


func setup_on_grid(ix: int, iz: int, d_idx: int, initial_frac: float = 0.25) -> void:
	cur_ix = clampi(ix, 0, NS_STREETS.size() - 1)
	cur_iz = clampi(iz, 0, EW_STREETS.size() - 1)
	if not is_valid_grid_node(cur_ix, cur_iz):
		cur_ix = clampi(cur_ix, 1, NS_STREETS.size() - 2)
		if not is_valid_grid_node(cur_ix, cur_iz): cur_ix = LENIN_IX; cur_iz = 3
	dir_idx = posmod(d_idx, 4)
	var rg := resolve_road_graph()
	if rg != null and rg.get_node_count() >= 10:
		var sid := rg.get_nearest_node_id(Vector3(NS_STREETS[cur_ix], 0.05, EW_STREETS[cur_iz]))
		if sid != -1:
			var nbrs := rg.get_neighbors(sid)
			if not nbrs.is_empty():
				var d := DIRS[dir_idx]; var want := Vector2(float(d.x), float(d.y))
				var sp := rg.get_node_pos(sid); var best_tid := int(nbrs[randi() % nbrs.size()]); var best_dot := -2.0
				for nb in nbrs:
					var np := rg.get_node_pos(int(nb)); var v := Vector2(np.x - sp.x, np.z - sp.z)
					if v.length_squared() > 1.0:
						var dt := v.normalized().dot(want)
						if dt > best_dot: best_dot = dt; best_tid = int(nb)
				if setup_on_road_graph(rg, sid, best_tid, initial_frac): return
	use_graph = false
	var d := DIRS[dir_idx]; var nx := cur_ix + d.x; var nz := cur_iz + d.y
	if not is_valid_grid_node(nx, nz):
		var opts := valid_dirs_from(cur_ix, cur_iz, -1)
		if not opts.is_empty(): dir_idx = opts[0]; d = DIRS[dir_idx]; nx = cur_ix + d.x; nz = cur_iz + d.y
	tgt_ix = clampi(nx, 0, NS_STREETS.size() - 1); tgt_iz = clampi(nz, 0, EW_STREETS.size() - 1)
	rebuild_straight_segment()
	seg_progress = clampf(initial_frac, 0.15, 0.72) * seg_len
	_tc._state = 0; grid_initialized = true
	snap_pose_to_cruise()


func rebuild_straight_segment() -> void:
	var sx := NS_STREETS[cur_ix]; var sz := EW_STREETS[cur_iz]
	var tx := NS_STREETS[tgt_ix]; var tz := EW_STREETS[tgt_iz]
	var d := DIRS[dir_idx]
	if d.x == 0:
		var lane_x := sx + ((LANE_OFFSET_LENIN if cur_ix == LENIN_IX else LANE_OFFSET_STD) * (1.0 if d.y < 0 else -1.0))
		seg_start = Vector3(lane_x, 0.05, sz); seg_end = Vector3(lane_x, 0.05, tz)
	else:
		var lane_z := sz + (LANE_OFFSET_STD if d.x > 0 else -LANE_OFFSET_STD)
		seg_start = Vector3(sx, 0.05, lane_z); seg_end = Vector3(tx, 0.05, lane_z)
	seg_len = maxf(seg_start.distance_to(seg_end), 10.0)


func rebuild_graph_segment() -> void:
	var a := road_graph.get_node_pos(rg_cur_id); var b := road_graph.get_node_pos(rg_tgt_id)
	var seg := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var d := seg.normalized() if seg.length_squared() > 0.01 else Vector3.FORWARD
	var right := Vector3(-d.z, 0.0, d.x)
	var off := road_graph.get_lane_offset_for_segment(a, b, LANE_OFFSET_STD)
	seg_start = Vector3(a.x + right.x * off, a.y, a.z + right.z * off)
	seg_end = Vector3(b.x + right.x * off, b.y, b.z + right.z * off)
	seg_len = maxf(Vector2(seg_end.x - seg_start.x, seg_end.z - seg_start.z).length(), 8.0)


func lane_point_leaving(ix: int, iz: int, d_idx: int, dist_out: float) -> Vector3:
	var sx := NS_STREETS[ix]; var sz := EW_STREETS[iz]; var d := DIRS[d_idx]
	if d.x == 0:
		var lane_x := sx + ((LANE_OFFSET_LENIN if ix == LENIN_IX else LANE_OFFSET_STD) * (1.0 if d.y < 0 else -1.0))
		return Vector3(lane_x, 0.05, sz + float(d.y) * dist_out)
	return Vector3(sx + float(d.x) * dist_out, 0.05, sz + (LANE_OFFSET_STD if d.x > 0 else -LANE_OFFSET_STD))


func snap_pose_to_cruise() -> void:
	var seg_v := seg_end - seg_start
	var flat_seg := Vector3(seg_v.x, 0.0, seg_v.z)
	var seg_dir := flat_seg.normalized() if flat_seg.length_squared() > 0.001 else Vector3.FORWARD
	var right := Vector3(-seg_dir.z, 0.0, seg_dir.x)
	var frac := clampf(seg_progress / maxf(seg_len, 1.0), 0.0, 1.0)
	var pos := seg_start + seg_dir * seg_progress + right * (curb_offset + float(_tc._overtake_offset))
	_tc.global_position = Vector3(pos.x, lerpf(seg_start.y, seg_end.y, frac), pos.z)
	_tc.rotation = Vector3(0.0, atan2(-seg_dir.x, -seg_dir.z), 0.0)


func advance_progress_from_physics() -> void:
	var flat_seg := Vector3(seg_end.x - seg_start.x, 0.0, seg_end.z - seg_start.z)
	if flat_seg.length_squared() > 0.1:
		seg_progress = maxf(seg_progress, (_tc.global_position - seg_start).dot(flat_seg.normalized()))


func compute_lane_lookahead(look_m: float = 9.0) -> Vector3:
	var flat_seg := Vector3(seg_end.x - seg_start.x, 0.0, seg_end.z - seg_start.z)
	var seg_dir := flat_seg.normalized() if flat_seg.length_squared() > 0.001 else Vector3.FORWARD
	var right := Vector3(-seg_dir.z, 0.0, seg_dir.x)
	var lat := curb_offset + float(_tc._overtake_offset)
	var st: int = _tc._state
	if st == 0 or st == 6 or st == 3 or st == 5 or st == 7:
		return seg_start + seg_dir * clampf(seg_progress + look_m, 0.0, seg_len + 4.0) + right * lat
	return (seg_start + seg_dir * clampf(seg_progress, 0.0, seg_len) + right * lat) + seg_dir * look_m


func begin_intersection_transition() -> void:
	if use_graph and road_graph != null:
		_begin_graph_intersection(); return
	var vdirs := valid_dirs_from(tgt_ix, tgt_iz, dir_idx)
	if vdirs.is_empty(): vdirs = valid_dirs_from(tgt_ix, tgt_iz, -1)
	if vdirs.is_empty(): recycle_on_grid(); return

	var chosen_dir: int = vdirs[0]
	var straight := dir_idx; var right_d := posmod(dir_idx + 1, 4); var left_d := posmod(dir_idx + 3, 4); var roll := randf()
	if straight in vdirs and roll < 0.50: chosen_dir = straight
	elif right_d in vdirs and roll < 0.78: chosen_dir = right_d
	elif left_d in vdirs: chosen_dir = left_d
	else: chosen_dir = vdirs[randi() % vdirs.size()]

	var nd := DIRS[chosen_dir]
	next_dir_idx = chosen_dir; next_ix = tgt_ix + nd.x; next_iz = tgt_iz + nd.y
	if tgt_ix == LENIN_IX and tgt_iz == OKTYABR_IZ:
		var center := Vector3(0.0, 0.05, -200.0)
		var entry_vec := Vector3(_tc.global_position.x - center.x, 0.0, _tc.global_position.z - center.z)
		rb_entry_radius = clampf(entry_vec.length(), 30.0, 48.0); rb_start_angle = atan2(entry_vec.z, entry_vec.x)
		var exit_pt := lane_point_leaving(tgt_ix, tgt_iz, chosen_dir, ROUNDABOUT_RADIUS + 4.0)
		var exit_vec := Vector3(exit_pt.x - center.x, 0.0, exit_pt.z - center.z)
		rb_exit_radius = clampf(exit_vec.length(), 30.0, 48.0)
		var sweep := fposmod(rb_start_angle - atan2(exit_vec.z, exit_vec.x), TAU)
		if sweep < 0.35: sweep += TAU
		rb_sweep = -sweep; rb_arc_len = maxf(absf(rb_sweep) * ROUNDABOUT_RADIUS, 18.0); rb_t = 0.0
		_tc._state = 2 # ROUNDABOUT
		return

	if chosen_dir == dir_idx:
		cur_ix = tgt_ix; cur_iz = tgt_iz; tgt_ix = next_ix; tgt_iz = next_iz
		var cur_pos := _tc.global_position; rebuild_straight_segment()
		var seg_dir := (seg_end - seg_start).normalized(); var right := Vector3(-seg_dir.z, 0.0, seg_dir.x); var rel := cur_pos - seg_start
		seg_progress = clampf(rel.dot(seg_dir), -32.0, seg_len * 0.5)
		_tc._overtake_offset = clampf(rel.dot(right) - curb_offset, -12.0, 12.0)
		_tc._state = 0; return

	var exit_dist := 18.5 if tgt_ix == LENIN_IX else 13.5
	turn_p0 = _tc.global_position; turn_p2 = lane_point_leaving(tgt_ix, tgt_iz, chosen_dir, exit_dist)
	var in_d := DIRS[dir_idx]; var out_d := DIRS[chosen_dir]
	if in_d == -out_d: turn_p1 = (turn_p0 + turn_p2) * 0.5 + Vector3(float(in_d.x), 0.0, float(in_d.y)) * 12.0; turn_p1.y = 0.05
	elif in_d.x == 0: turn_p1 = Vector3(turn_p0.x, 0.05, turn_p2.z)
	else: turn_p1 = Vector3(turn_p2.x, 0.05, turn_p0.z)
	turn_len = maxf((turn_p0.distance_to(turn_p1) + turn_p1.distance_to(turn_p2)) * 0.85, 8.0); turn_t = 0.0
	_tc._state = 1 # TURN


func _begin_graph_intersection() -> void:
	var nbrs := road_graph.get_neighbors(rg_tgt_id)
	if nbrs.is_empty(): recycle_on_grid(); return
	var tgt_pos := road_graph.get_node_pos(rg_tgt_id)
	var in_dir := Vector3(seg_end.x - seg_start.x, 0.0, seg_end.z - seg_start.z)
	in_dir = in_dir.normalized() if in_dir.length_squared() > 0.01 else Vector3.FORWARD

	var fwd_opts: Array[int] = []; var turn_opts: Array[int] = []; var fb_opts: Array[int] = []
	for nb_v in nbrs:
		var nb := int(nb_v); var np := road_graph.get_node_pos(nb)
		if road_graph.is_point_blocked(tgt_pos.lerp(np, 0.5), 4.0): continue
		if nb == rg_cur_id: fb_opts.append(nb); continue
		var out_v := Vector3(np.x - tgt_pos.x, 0.0, np.z - tgt_pos.z)
		if out_v.length_squared() < 1.0: continue
		if in_dir.dot(out_v.normalized()) > 0.65: fwd_opts.append(nb)
		else: turn_opts.append(nb)

	var chosen := -1
	if not fwd_opts.is_empty() and (turn_opts.is_empty() or randf() < 0.56): chosen = fwd_opts[randi() % fwd_opts.size()]
	elif not turn_opts.is_empty(): chosen = turn_opts[randi() % turn_opts.size()]
	elif not fwd_opts.is_empty(): chosen = fwd_opts[randi() % fwd_opts.size()]
	elif not fb_opts.is_empty(): chosen = fb_opts[0]
	else: recycle_on_grid(); return

	rg_next_id = chosen
	var next_pos := road_graph.get_node_pos(chosen)
	var out_vec := Vector3(next_pos.x - tgt_pos.x, 0.0, next_pos.z - tgt_pos.z)
	var out_dir := out_vec.normalized() if out_vec.length_squared() > 0.1 else in_dir
	var dot_turn := in_dir.dot(out_dir)

	if dot_turn > 0.84:
		var cur_pos := _tc.global_position; rg_cur_id = rg_tgt_id; rg_tgt_id = rg_next_id
		rebuild_graph_segment()
		var seg_dir := (seg_end - seg_start).normalized(); var right := Vector3(-seg_dir.z, 0.0, seg_dir.x); var rel := cur_pos - seg_start
		seg_progress = clampf(rel.dot(seg_dir), -18.0, seg_len * 0.45)
		_tc._overtake_offset = clampf(rel.dot(right) - curb_offset, -10.0, 10.0)
		_tc._state = 0; return

	var out_right := Vector3(-out_dir.z, 0.0, out_dir.x)
	var out_lane_off := road_graph.get_lane_offset_for_segment(tgt_pos, next_pos, LANE_OFFSET_STD)
	turn_p0 = _tc.global_position
	turn_p2 = tgt_pos + out_dir * minf(12.0, out_vec.length() * 0.35) + out_right * out_lane_off
	turn_p2.y = next_pos.y if absf(next_pos.y - tgt_pos.y) < 0.2 else lerpf(tgt_pos.y, next_pos.y, 0.25)
	var cross_y := in_dir.cross(out_dir).y
	rg_turn_steer = 1.0 if cross_y > 0.0 else -1.0
	_tc._turn_signal_dir = -1 if cross_y > 0.0 else 1
	turn_p1 = ((turn_p0 + turn_p2) * 0.5 + in_dir * 10.0) if dot_turn < -0.5 else (tgt_pos + (in_dir * 2.5) + (Vector3(-in_dir.z, 0.0, in_dir.x) * out_lane_off * 0.5))
	turn_p1.y = (turn_p0.y + turn_p2.y) * 0.5
	turn_len = maxf((turn_p0.distance_to(turn_p1) + turn_p1.distance_to(turn_p2)) * 0.85, 6.5); turn_t = 0.0
	_tc._state = 1


func finish_turn_into_cruise() -> void:
	var cur_pos := _tc.global_position
	if use_graph and road_graph != null: rg_cur_id = rg_tgt_id; rg_tgt_id = rg_next_id; rebuild_graph_segment()
	else: cur_ix = tgt_ix; cur_iz = tgt_iz; dir_idx = next_dir_idx; tgt_ix = next_ix; tgt_iz = next_iz; rebuild_straight_segment()
	var seg_dir := (seg_end - seg_start).normalized(); var right := Vector3(-seg_dir.z, 0.0, seg_dir.x); var rel := cur_pos - seg_start
	seg_progress = clampf(rel.dot(seg_dir), -24.0, seg_len * 0.5)
	_tc._overtake_offset = clampf(rel.dot(right) - curb_offset, -12.0, 12.0)
	_tc._turn_signal_dir = 0; _tc._state = 0


func reacquire_nearest_road_segment() -> void:
	var rg := resolve_road_graph()
	if rg != null and rg.get_node_count() >= 4:
		var sid := rg.get_nearest_node_id(_tc.global_position)
		if sid != -1:
			var nbrs := rg.get_neighbors(sid)
			if not nbrs.is_empty():
				var my_fwd := Vector2(-_tc.global_transform.basis.z.x, -_tc.global_transform.basis.z.z).normalized()
				var sp := rg.get_node_pos(sid); var best_nb := int(nbrs[0]); var best_dot := -2.0
				for nb_v in nbrs:
					var nb := int(nb_v); var np := rg.get_node_pos(nb); var dv := Vector2(np.x - sp.x, np.z - sp.z)
					if dv.length_squared() > 0.5 and dv.normalized().dot(my_fwd) > best_dot:
						best_dot = dv.normalized().dot(my_fwd); best_nb = nb
				rg_cur_id = sid; rg_tgt_id = best_nb; rg_next_id = -1; use_graph = true
				rebuild_graph_segment()
				seg_progress = clampf((_tc.global_position - seg_start).dot((seg_end - seg_start).normalized()), 0.0, seg_len * 0.85)
				_tc._overtake_offset = 0.0; curb_offset = 0.0; _tc._state = 0
				return
	recycle_on_grid()


func recycle_on_grid() -> void:
	_tc.call("_reset_state_for_recycle")
	var focus: Vector3 = _tc.call("_get_focus_pos")
	var cam := _tc.get_viewport().get_camera_3d() if _tc.get_viewport() != null else null
	var rg := resolve_road_graph()
	if rg != null and rg.get_node_count() >= 10:
		var best_nid := -1; var best_score := -1.0
		for _attempt in range(30):
			var cand := rg.get_nearest_node_id(rg.get_random_road_point_annulus(focus, 95.0, 245.0))
			if cand == -1 or rg.get_neighbors(cand).is_empty(): continue
			var p := rg.get_node_pos(cand); var near_rb := false
			for rb in BarnaulMapLayout.ROUNDABOUTS:
				if Vector2(p.x, p.z).distance_to(rb["center"] as Vector2) < float(rb["radius"]) + 16.0: near_rb = true; break
			if near_rb: continue
			var d_sq := p.distance_squared_to(focus)
			if d_sq < 95.0 * 95.0 or d_sq > 265.0 * 265.0: continue
			var off := (cam == null) or (not cam.is_position_in_frustum(p + Vector3(0, 1.2, 0)))
			var sc := (80000.0 if off else 0.0) - absf(sqrt(d_sq) - 165.0) * 150.0
			if sc > best_score: best_score = sc; best_nid = cand
		if best_nid != -1:
			_tc.call("_reroll_paint_for_recycle")
			setup_on_road_graph(rg, best_nid, -1, randf_range(0.15, 0.65))
			return
	var best_ix := 1; var best_iz := 1; var best_score := -1.0
	for _attempt in range(16):
		var cix := randi() % NS_STREETS.size(); var ciz := randi() % EW_STREETS.size()
		if not is_valid_grid_node(cix, ciz) or (cix == LENIN_IX and ciz == OKTYABR_IZ): continue
		var p := Vector3(NS_STREETS[cix], 1.2, EW_STREETS[ciz]); var d_sq := p.distance_squared_to(focus)
		var off := (cam == null) or (not cam.is_position_in_frustum(p))
		if not off and d_sq < 200.0 * 200.0: continue
		var sc := d_sq + (50000.0 if off else 0.0)
		if sc > best_score: best_score = sc; best_ix = cix; best_iz = ciz
	var opts := valid_dirs_from(best_ix, best_iz, -1)
	_tc.call("_reroll_paint_for_recycle")
	setup_on_grid(best_ix, best_iz, opts[randi() % opts.size()] if not opts.is_empty() else 2, randf_range(0.2, 0.6))
