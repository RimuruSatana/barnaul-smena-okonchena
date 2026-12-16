extends Node
## Контроллер светофоров и покадровый бюджет спавна трафика и пешеходов без лагов.

const TRAFFIC_CAR_SCENE := preload("res://scenes/entities/traffic_car.tscn")
const PEDESTRIAN_SCENE := preload("res://scenes/entities/npc_pedestrian.tscn")

var _w: Node3D
var _spawn_frame_skip: int = 0
var _flyover_traffic_count: int = 0
var _pending_traffic_spawns: Array[Dictionary] = []
var _pending_ped_spawns: Array[Dictionary] = []


class TrafficLightController extends Node3D:
	const PHASE_DURATIONS: Array[float] = [9.5, 2.0, 9.5, 2.0]
	var phase: int = 0
	var _timer: float = 0.0

	func _ready() -> void:
		add_to_group("traffic_lights")

	func _process(delta: float) -> void:
		if GameManager.in_cutscene or GameManager.ui_modal_open:
			return
		_timer += delta
		if _timer >= PHASE_DURATIONS[phase]:
			_timer -= PHASE_DURATIONS[phase]
			phase = (phase + 1) % 4

	func is_red_for_direction(dir_xz: Vector2) -> bool:
		var moving_ns: bool = absf(dir_xz.y) >= absf(dir_xz.x)
		if moving_ns:
			return phase != 0
		return phase != 2


func setup(world: Node3D) -> void:
	_w = world


func has_pending() -> bool:
	return not _pending_traffic_spawns.is_empty() or not _pending_ped_spawns.is_empty()


func step_spawn_queues(focus: Vector3) -> void:
	if not has_pending():
		_w.set_process(false)
		return
	_spawn_frame_skip = (_spawn_frame_skip + 1) % 3
	if _spawn_frame_skip != 0:
		return
	var cam := _w.get_viewport().get_camera_3d() if _w.get_viewport() != null else null
	var rg: RoadGraph = _w.road_graph
	if not _pending_traffic_spawns.is_empty():
		var sp: Dictionary = _pending_traffic_spawns.pop_front()
		var sp_pos: Vector3 = sp.get("pos", Vector3.ZERO)
		var d := sp_pos.distance_to(focus)
		var in_view := cam != null and d < 160.0 and cam.is_position_in_frustum(sp_pos + Vector3(0.0, 1.2, 0.0))
		if d >= 55.0 and not in_view:
			spawn_single_traffic_car(sp)
		elif rg != null:
			var alt := rg.get_random_road_point_annulus(focus, 130.0, 260.0)
			if alt != Vector3.ZERO and (cam == null or not cam.is_position_in_frustum(alt + Vector3(0.0, 1.2, 0.0))):
				sp["nid"] = rg.get_nearest_node_id(alt)
				sp["frac"] = randf_range(0.2, 0.7)
				spawn_single_traffic_car(sp)
		if not has_pending():
			_w.set_process(false)
		return
	if not _pending_ped_spawns.is_empty():
		var pdef: Dictionary = _pending_ped_spawns.pop_front()
		var ppos: Vector3 = pdef["pos"]
		var dp := ppos.distance_to(focus)
		var ped_in_view := cam != null and dp < 120.0 and cam.is_position_in_frustum(ppos + Vector3(0.0, 1.0, 0.0))
		if dp >= 50.0 and not ped_in_view:
			spawn_single_pedestrian(pdef, int(pdef.get("idx", 0)))
		if not has_pending():
			_w.set_process(false)


func spawn_single_traffic_car(sp: Dictionary) -> void:
	var rg: RoadGraph = _w.road_graph
	var traffic_root: Node3D = _w._traffic_root
	var tc := TRAFFIC_CAR_SCENE.instantiate() as Node3D
	tc.name = "TrafficCar_%d" % int(sp["idx"])
	tc.set("_road_graph", rg)
	traffic_root.add_child(tc)
	if tc.has_method("setup_on_road_graph"):
		tc.call("setup_on_road_graph", rg, int(sp["nid"]), -1, float(sp["frac"]))


func setup_ambient_traffic(start_idx: int = 0, limit_count: int = -1) -> void:
	var rg: RoadGraph = _w.road_graph
	var traffic_root: Node3D = _w._traffic_root
	if start_idx == 0 and traffic_root.get_node_or_null("TrafficLightController") == null:
		var tlc := TrafficLightController.new()
		tlc.name = "TrafficLightController"
		traffic_root.add_child(tlc)

	var all_ids := rg.get_all_node_ids()
	if all_ids.size() < 4:
		return
	var target_total := 26
	if limit_count > 0:
		target_total = mini(target_total, start_idx + limit_count)

	var center_seed: Vector3 = BarnaulMapLayout.POIS["oktyabrya"] if bool(_w.menu_flyover_mode) else BarnaulMapLayout.POIS["oleg_spawn"]
	var home_car_pos: Vector3 = BarnaulMapLayout.POIS["home_car_spawn"]
	var candidate_nodes: Array[int] = []
	for nid_v in all_ids:
		var nid := int(nid_v)
		var np := rg.get_node_pos(nid)
		var d_seed := np.distance_to(center_seed)
		if d_seed >= 55.0 and d_seed <= 640.0 and np.distance_to(home_car_pos) >= 45.0:
			var near_rb := false
			for rb in BarnaulMapLayout.ROUNDABOUTS:
				if Vector2(np.x, np.z).distance_to(rb["center"] as Vector2) < float(rb["radius"]) + 18.0:
					near_rb = true
					break
			if not near_rb:
				candidate_nodes.append(nid)
	if candidate_nodes.is_empty():
		for nid_v in all_ids:
			candidate_nodes.append(int(nid_v))

	var is_headless := DisplayServer.get_name() == "headless"
	var immediate_cap := target_total if is_headless else mini(target_total, start_idx + (12 if bool(_w.menu_flyover_mode) else 10))
	var spawned_positions: Array[Vector3] = []
	var stride := maxi(1, candidate_nodes.size() / maxi(1, target_total))
	var idx_cursor := 0
	for i in range(start_idx, target_total):
		var chosen_nid := -1
		var chosen_pos := Vector3.ZERO
		for attempt in range(candidate_nodes.size()):
			var test_nid := candidate_nodes[(idx_cursor + attempt * stride + i * 3) % candidate_nodes.size()]
			var test_pos := rg.get_node_pos(test_nid)
			var too_close := false
			for sp_p in spawned_positions:
				if sp_p.distance_squared_to(test_pos) < 34.0 * 34.0:
					too_close = true
					break
			if not too_close:
				chosen_nid = test_nid
				chosen_pos = test_pos
				break
		if chosen_nid == -1:
			chosen_nid = candidate_nodes[(i * 7) % candidate_nodes.size()]
			chosen_pos = rg.get_node_pos(chosen_nid)
		idx_cursor = (idx_cursor + stride) % candidate_nodes.size()
		spawned_positions.append(chosen_pos)
		var sp := {"nid": chosen_nid, "frac": fmod(0.22 + float(i) * 0.19, 0.68), "idx": i, "pos": chosen_pos}
		if i < immediate_cap:
			spawn_single_traffic_car(sp)
		else:
			_pending_traffic_spawns.append(sp)
	_flyover_traffic_count = maxi(_flyover_traffic_count, target_total)
	if has_pending():
		_w.set_process(true)


func get_flyover_traffic_count() -> int:
	return _flyover_traffic_count


func spawn_single_pedestrian(def: Dictionary, idx: int) -> void:
	var peds_root: Node3D = _w._peds_root
	var pos: Vector3 = def["pos"]
	var ped := PEDESTRIAN_SCENE.instantiate() as Node3D
	ped.name = "Pedestrian_%d" % idx
	ped.set("behavior_role", str(def["role"]))
	ped.position = pos
	peds_root.add_child(ped)
	ped.global_position = pos


func spawn_pedestrians() -> void:
	var ped_pts: Array[Vector3] = _w._ped_spawn_points
	if ped_pts.is_empty():
		return
	var roles := ["stroll", "phone_call", "chat_pair", "park_bench"]
	var start_pos: Vector3 = BarnaulMapLayout.POIS["oleg_spawn"]
	var sorted_pts := ped_pts.duplicate()
	sorted_pts.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(start_pos) < b.distance_squared_to(start_pos)
	)
	var chosen_pts: Array[Vector3] = []
	for pt in sorted_pts:
		if pt.distance_to(start_pos) < 45.0:
			continue
		var p2 := Vector2(pt.x, pt.z)
		if BarnaulMapLayout.distance_to_nearest_road(p2) < 1.2 or bool(_w._is_point_in_any_building(p2, 1.4)):
			continue
		var too_close := false
		for c in chosen_pts:
			if c.distance_squared_to(pt) < 28.0 * 28.0:
				too_close = true
				break
		if not too_close:
			chosen_pts.append(pt)
			if chosen_pts.size() >= 28:
				break

	var is_headless := DisplayServer.get_name() == "headless"
	var immediate_peds := chosen_pts.size() if is_headless else mini(chosen_pts.size(), 8)
	for i in range(chosen_pts.size()):
		var def := {"pos": chosen_pts[i], "role": roles[i % roles.size()], "idx": i}
		if i < immediate_peds:
			spawn_single_pedestrian(def, i)
		else:
			_pending_ped_spawns.append(def)
	if has_pending():
		_w.set_process(true)
