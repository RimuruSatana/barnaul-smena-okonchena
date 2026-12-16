extends Node
## Сервис диспетчеризации экипажей ДПС/ОМОН, вертолёта и высадки офицеров из отделений и с дорожной сети.

const CAR_DPS_SCENE := preload("res://scenes/entities/car_dps.tscn")
const CAR_OMON_SCENE := preload("res://scenes/entities/car_omon.tscn")
const NPC_POLICE_SCENE := preload("res://scenes/entities/npc_police.tscn")
const POLICE_HELI_SCENE := preload("res://scenes/entities/police_helicopter.tscn")

var _sp: Node3D
var _route: Node
var _cordon: Node
var _detect: Node
var _sector_counter: int = 0
var _dispatch_counter: int = 0


func setup(spawner: Node3D, route: Node, cordon: Node, detect: Node) -> void:
	_sp = spawner
	_route = route
	_cordon = cordon
	_detect = detect


func get_stations() -> Array[Dictionary]:
	if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_police_stations"):
		var st_var: Variant = GameManager.world_node.call("get_police_stations")
		if st_var is Array and not (st_var as Array).is_empty():
			var out: Array[Dictionary] = []
			for item in st_var:
				if item is Dictionary:
					out.append(item)
			if not out.is_empty():
				return out
	return BarnaulMapLayout.POLICE_STATIONS.duplicate(true)


func maintain_police_forces() -> void:
	var lvl := GameManager.wanted_level
	var want_dps_cars := 0
	var want_omon_cars := 0

	match lvl:
		1:
			want_dps_cars = 1
		2:
			want_dps_cars = 2
		3:
			want_dps_cars = 3
		4:
			want_dps_cars = 2
			want_omon_cars = 2

	# В режиме оцепления (LOCKDOWN_PATROL) дополнительно патрулируют экипажи по всей красной зоне
	if GameManager.wanted_phase == GameManager.WantedPhase.LOCKDOWN_PATROL:
		want_dps_cars = clampi(want_dps_cars + 1, 2, 4)

	var player: Node3D = _sp.get_player_target()
	if player == null:
		return

	# В режиме оцепления (LOCKDOWN_PATROL) разворачиваем кордоны на выездах из красной зоны (1..4 блокпоста)
	var want_cordons := clampi(lvl, 1, 4) if GameManager.wanted_phase == GameManager.WantedPhase.LOCKDOWN_PATROL else (clampi(lvl - 1, 1, 3) if lvl >= 3 else 0)
	if want_cordons > 0 and int(_sp._roadblock_built_for_level) < want_cordons:
		_sp._roadblock_built_for_level = want_cordons
		_cordon.deploy_perimeter_cordons(want_cordons)

	var call_center: Vector3 = GameManager.lockdown_zone_center if GameManager.lockdown_zone_active else _sp.get_search_center()
	var stations := get_stations()
	stations.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: Vector3 = a.get("spawn_pos", Vector3.ZERO)
		var pb: Vector3 = b.get("spawn_pos", Vector3.ZERO)
		return pa.distance_squared_to(call_center) < pb.distance_squared_to(call_center)
	)
	if stations.is_empty():
		return

	var dps_cars: Array[CarBase] = _sp._active_dps_cars
	var omon_cars: Array[CarBase] = _sp._active_omon_cars
	var car_meta: Dictionary = _sp._car_meta

	var mobile_dps := 0
	for c in dps_cars:
		if is_instance_valid(c) and not c.is_destroyed and not c.player_driving:
			if not bool(car_meta.get(c.get_instance_id(), {}).get("deployed", false)):
				mobile_dps += 1
	var mobile_omon := 0
	for c in omon_cars:
		if is_instance_valid(c) and not c.is_destroyed and not c.player_driving:
			if not bool(car_meta.get(c.get_instance_id(), {}).get("deployed", false)):
				mobile_omon += 1

	var dispatch_pool_size := mini(stations.size(), 2 if (want_dps_cars + want_omon_cars) >= 2 else 1)

	while mobile_dps < want_dps_cars and dps_cars.size() < want_dps_cars + 2:
		var st := stations[_dispatch_counter % dispatch_pool_size]
		_dispatch_counter += 1
		var car := dispatch_vehicle_global(CAR_DPS_SCENE, st, call_center, player.global_position)
		if car == null:
			break
		dps_cars.append(car)
		mobile_dps += 1

	while mobile_omon < want_omon_cars and omon_cars.size() < want_omon_cars + 1:
		var st := stations[_dispatch_counter % dispatch_pool_size]
		_dispatch_counter += 1
		var omon_car := dispatch_vehicle_global(CAR_OMON_SCENE, st, call_center, player.global_position)
		if omon_car == null:
			break
		omon_cars.append(omon_car)
		mobile_omon += 1

	# На 3-4 звёздах поднимаем в воздух полицейский вертолёт
	if lvl >= 3 and not is_instance_valid(_sp._active_heli) and float(_sp._heli_respawn_cd) <= 0.0 and not stations.is_empty():
		dispatch_helicopter_from_station(stations[0], player.global_position)


func dispatch_vehicle_global(scene: PackedScene, station: Dictionary, call_center: Vector3, player_pos: Vector3) -> CarBase:
	var st_spawn: Vector3 = station.get("spawn_pos", Vector3.ZERO)
	var cam := _sp.get_viewport().get_camera_3d() if _sp.get_viewport() != null else null
	var st_dist := st_spawn.distance_to(player_pos) if st_spawn != Vector3.ZERO else 9999.0
	var st_offscreen := (cam == null) or (not cam.is_position_in_frustum(st_spawn + Vector3(0.0, 1.5, 0.0)))
	if st_spawn != Vector3.ZERO and st_dist >= 90.0 and st_dist <= 240.0 and st_offscreen:
		return dispatch_vehicle_from_station(scene, station, call_center)

	# Глобальный дорожный спавн в кольце 120-220 м строго вне кадра на реальном ребре road_graph.gd
	var slot := find_offscreen_road_dispatch_slot(player_pos, call_center)
	if slot.is_empty():
		return dispatch_vehicle_from_station(scene, station, call_center)

	var spawn_pos: Vector3 = slot["pos"]
	var spawn_yaw_deg := float(slot["yaw_deg"])
	var car := scene.instantiate() as CarBase
	if car == null:
		return null
	var parent_node := _sp.get_parent() if _sp.get_parent() != null else _sp.get_tree().current_scene
	parent_node.add_child(car)
	car.global_position = spawn_pos
	car.rotation = Vector3(0.0, deg_to_rad(spawn_yaw_deg), 0.0)

	car.ai_controlled = true
	car.ai_mode = "DRIVE_TO_CALL"
	car.ai_ram_mode = false
	car.ai_home_station_pos = st_spawn if st_spawn != Vector3.ZERO else spawn_pos
	car.ai_target = call_center
	car.set_siren(true)

	var sector_id := _sector_counter % 4
	_sector_counter += 1
	var car_meta: Dictionary = _sp._car_meta
	car_meta[car.get_instance_id()] = {
		"home_pos": car.ai_home_station_pos,
		"patrol_wp": Vector3.ZERO,
		"patrol_timer": 0.0,
		"sector": sector_id,
		"deployed": false,
		"route": PackedVector3Array(),
		"route_idx": 0,
		"route_goal": Vector3.ZERO,
		"route_recalc": 0.0,
		"courtyard_checks": 0,
	}
	_route.assign_road_route(car, call_center, car_meta[car.get_instance_id()])
	return car


func find_offscreen_road_dispatch_slot(player_pos: Vector3, call_center: Vector3) -> Dictionary:
	var rg: RoadGraph = _route.get_road_graph()
	if rg == null or rg.get_node_count() < 4:
		return {}
	var cam := _sp.get_viewport().get_camera_3d() if _sp.get_viewport() != null else null
	var last_vel: Vector3 = _detect.last_seen_vel if _detect != null else Vector3.ZERO
	var prefer_dir := last_vel.normalized() if last_vel.length_squared() > 4.0 else Vector3.ZERO
	var best_slot := {}
	for attempt in range(36):
		var min_r := 120.0 if attempt < 26 else 85.0
		var max_r := 220.0 if attempt < 26 else 260.0
		var anchor := rg.get_random_road_point_annulus(player_pos, min_r, max_r, prefer_dir if attempt < 18 else Vector3.ZERO)
		if anchor == Vector3.ZERO:
			continue
		if rg.is_point_blocked(anchor, 10.0):
			continue
		var d_pl := anchor.distance_to(player_pos)
		if d_pl < min_r * 0.9 or d_pl > max_r * 1.1:
			continue
		if cam != null and attempt < 28 and cam.is_position_in_frustum(anchor + Vector3(0.0, 1.5, 0.0)):
			continue
		var nid := rg.get_nearest_node_id(anchor)
		var nbrs := rg.get_neighbors(nid)
		if nbrs.is_empty():
			continue
		var pa := rg.get_node_pos(nid)
		var best_nb := int(nbrs[0])
		var best_nb_d := INF
		for nb_v in nbrs:
			var np := rg.get_node_pos(int(nb_v))
			var nd := np.distance_squared_to(call_center)
			if nd < best_nb_d:
				best_nb_d = nd
				best_nb = int(nb_v)
		var pb := rg.get_node_pos(best_nb)
		var seg_dir := Vector3(pb.x - pa.x, 0.0, pb.z - pa.z)
		if seg_dir.length_squared() < 1.0:
			continue
		seg_dir = seg_dir.normalized()
		var right := Vector3(-seg_dir.z, 0.0, seg_dir.x)
		var lane_off := rg.get_lane_offset_for_segment(pa, pb, 3.2)
		var spawn_pt := pa.lerp(pb, 0.25) + right * lane_off
		spawn_pt.y = BarnaulMapLayout.estimate_road_y(spawn_pt.x, spawn_pt.z) + 0.65
		if not _cordon.has_spawn_clearance(spawn_pt):
			continue
		best_slot = {
			"pos": spawn_pt,
			"yaw_deg": rad_to_deg(atan2(seg_dir.x, seg_dir.z)),
		}
		break
	return best_slot


func dispatch_helicopter_from_station(station: Dictionary, player_pos: Vector3 = Vector3.ZERO) -> void:
	var pad_pos: Vector3 = station.get("helipad_pos", Vector3.ZERO)
	if pad_pos == Vector3.ZERO:
		var st_pos: Vector3 = station.get("pos", Vector3.ZERO)
		pad_pos = st_pos + Vector3(0.0, 9.52, 0.0)
	if player_pos != Vector3.ZERO and pad_pos.distance_to(player_pos) > 520.0:
		var ang := randf() * TAU
		pad_pos = Vector3(
			clampf(player_pos.x + cos(ang) * 240.0, BarnaulMapLayout.WORLD_MIN_X + 80.0, BarnaulMapLayout.WORLD_MAX_X - 80.0),
			44.0,
			clampf(player_pos.z + sin(ang) * 240.0, BarnaulMapLayout.WORLD_MIN_Z + 80.0, BarnaulMapLayout.WORLD_MAX_Z - 80.0)
		)
	var heli := POLICE_HELI_SCENE.instantiate() as Node3D
	if heli == null:
		return
	var parent_node := _sp.get_parent() if _sp.get_parent() != null else _sp.get_tree().current_scene
	parent_node.add_child(heli)
	heli.global_position = pad_pos
	heli.set("home_helipad_pos", pad_pos)
	_sp._active_heli = heli
	_sp._heli_respawn_cd = 45.0
	GameManager.notify("В воздух поднят полицейский вертолёт с прожектором!")


func dispatch_vehicle_from_station(scene: PackedScene, station: Dictionary, call_center: Vector3) -> CarBase:
	var base_spawn: Vector3 = station.get("spawn_pos", Vector3.ZERO)
	var spawn_yaw_deg := float(station.get("spawn_yaw", 0.0))
	if base_spawn == Vector3.ZERO:
		return null

	var spawn_pos := find_clear_station_slot(base_spawn, spawn_yaw_deg)
	var car := scene.instantiate() as CarBase
	if car == null:
		return null

	var parent_node := _sp.get_parent() if _sp.get_parent() != null else _sp.get_tree().current_scene
	parent_node.add_child(car)
	car.global_position = spawn_pos
	car.rotation = Vector3(0.0, deg_to_rad(spawn_yaw_deg), 0.0)

	car.ai_controlled = true
	car.ai_mode = "DRIVE_TO_CALL"
	car.ai_ram_mode = false
	car.ai_home_station_pos = base_spawn
	car.ai_target = call_center
	car.set_siren(true)

	var sector_id := _sector_counter % 4
	_sector_counter += 1
	var car_meta: Dictionary = _sp._car_meta
	car_meta[car.get_instance_id()] = {
		"home_pos": base_spawn,
		"patrol_wp": Vector3.ZERO,
		"patrol_timer": 0.0,
		"sector": sector_id,
		"deployed": false,
		"route": PackedVector3Array(),
		"route_idx": 0,
		"route_goal": Vector3.ZERO,
		"route_recalc": 0.0,
	}
	_route.assign_road_route(car, call_center, car_meta[car.get_instance_id()])
	return car


func find_clear_station_slot(base_pos: Vector3, yaw_deg: float) -> Vector3:
	var right_dir := Vector3(cos(deg_to_rad(yaw_deg)), 0.0, -sin(deg_to_rad(yaw_deg))).normalized()
	var fwd_dir := Vector3(sin(deg_to_rad(yaw_deg)), 0.0, cos(deg_to_rad(yaw_deg))).normalized()
	var offsets := [
		Vector3.ZERO,
		right_dir * 4.2,
		-right_dir * 4.2,
		fwd_dir * 6.0,
		right_dir * 4.2 + fwd_dir * 6.0,
		-right_dir * 4.2 + fwd_dir * 6.0,
	]
	for off in offsets:
		var cand: Vector3 = base_pos + off
		if bool(_cordon.has_spawn_clearance(cand)):
			return cand
	return base_pos + right_dir * randf_range(-5.0, 5.0)


func deploy_crew_from_car(car: CarBase, unit_type: String, count: int) -> void:
	var limit := 10 if GameManager.wanted_level >= 4 else 6
	var officers: Array[NpcPolice] = _sp._active_officers
	if officers.size() >= limit:
		return
	var side := car.global_transform.basis.x
	for i in count:
		if officers.size() >= limit:
			break
		var sign_x := -1.0 if (i % 2 == 0) else 1.0
		var offset := side * (2.4 * sign_x) + car.global_transform.basis.z * (float(i) * 1.1 - 0.6)
		var candidate := car.global_position + offset
		var g: Vector3 = _cordon.raycast_ground(candidate)
		if g != Vector3.ZERO:
			candidate = g + Vector3(0.0, 0.08, 0.0)
		spawn_officer(unit_type, candidate)


func spawn_officer(unit_type: String, pos: Vector3) -> NpcPolice:
	var officer := NPC_POLICE_SCENE.instantiate() as NpcPolice
	if officer == null:
		return null
	officer.unit_type = unit_type
	var parent_node := _sp.get_parent() if _sp.get_parent() != null else _sp.get_tree().current_scene
	parent_node.add_child(officer)
	officer.global_position = pos
	(_sp._active_officers as Array[NpcPolice]).append(officer)
	return officer
