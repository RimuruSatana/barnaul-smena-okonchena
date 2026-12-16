class_name PoliceSpawner
extends Node3D
## Система диспетчеризации нарядов ДПС и ОМОНа из 5 районных отделений полиции,
## зоны поиска (без всезнающего ИИ), патрулирования и естественного разъезда (DISPERSE).

const CAR_DPS_SCENE := preload("res://scenes/entities/car_dps.tscn")
const CAR_OMON_SCENE := preload("res://scenes/entities/car_omon.tscn")
const NPC_POLICE_SCENE := preload("res://scenes/entities/npc_police.tscn")
const POLICE_HELI_SCENE := preload("res://scenes/entities/police_helicopter.tscn")

var _active_dps_cars: Array[CarBase] = []
var _active_omon_cars: Array[CarBase] = []
var _wrecked_cars: Array[CarBase] = []
var _active_officers: Array[NpcPolice] = []
var _active_heli: Node3D = null
var _heli_respawn_cd: float = 0.0
var _roadblocks: Array[Node3D] = []
var _roadblock_cars: Array[CarBase] = []
var _roadblock_data: Array[Dictionary] = []
var _sector_counter: int = 0
var _car_meta: Dictionary = {} # instance_id -> {"home_pos": Vector3, "patrol_wp": Vector3, "patrol_timer": float, "deployed": bool}

var _los_timer: float = 0.0
var _los_memory_timer: float = 0.0
var _last_seen_pos: Vector3 = Vector3.ZERO
var _last_seen_vel: Vector3 = Vector3.ZERO
var _prev_los_sample_pos: Vector3 = Vector3.ZERO
var _spawn_timer: float = 0.0
var _chatter_timer: float = 0.0
var _dispatch_counter: int = 0
var _roadblock_built_for_level: int = 0
var _pending_route_tasks: Dictionary = {}
var _completed_routes: Dictionary = {}
var _route_mutex := Mutex.new()


func _ready() -> void:
	if not is_in_group("police_spawner"):
		add_to_group("police_spawner")
	GameManager.wanted_level_changed.connect(_on_wanted_level_changed)


func _exit_tree() -> void:
	for cid_v in _pending_route_tasks.keys():
		var rec: Dictionary = _pending_route_tasks[cid_v]
		var tid := int(rec.get("task_id", -1))
		if tid != -1:
			WorkerThreadPool.wait_for_task_completion(tid)
	_pending_route_tasks.clear()
	_route_mutex.lock()
	_completed_routes.clear()
	_route_mutex.unlock()


func _process(delta: float) -> void:
	_prune_invalid()
	_poll_async_routes()
	if _heli_respawn_cd > 0.0:
		_heli_respawn_cd = maxf(0.0, _heli_respawn_cd - delta)
	if _active_heli != null and not is_instance_valid(_active_heli):
		_active_heli = null

	if GameManager.in_cutscene or GameManager.ui_modal_open:
		return

	if GameManager.wanted_level <= 0:
		GameManager.set_arrest_progress(false, 0.0)
		_update_dispersing_cars(delta)
		_cleanup_offscreen_dispersing_units()
		return

	_update_arrest_logic(delta)
	if GameManager.wanted_level <= 0:
		return

	_los_timer += delta
	if _los_timer >= 0.25:
		_los_timer = 0.0
		_update_police_los()

	if GameManager.mission_police_grace_timer > 0.0:
		return

	_spawn_timer += delta
	if _spawn_timer >= 1.35:
		_spawn_timer = 0.0
		_recycle_stale_chase_units()
		_maintain_police_forces()

	_update_police_car_ai(delta)

	_chatter_timer += delta
	if _chatter_timer >= 11.0:
		_chatter_timer = 0.0
		_trigger_police_chatter()


func _on_wanted_level_changed(new_level: int) -> void:
	if new_level <= 0:
		GameManager.police_seeing_player = false
		_clear_roadblocks()
		_roadblock_built_for_level = 0
		_begin_disperse_all()
		return

	_spawn_timer = 1.9
	_trigger_police_chatter()
	# Если наряды ещё разъезжались в зоне видимости, возвращаем их на вызов
	var call_center := _get_search_center()
	for car in _active_dps_cars + _active_omon_cars:
		if is_instance_valid(car) and not car.is_destroyed and not car.player_driving:
			if car.ai_mode == "DISPERSE" or car.ai_mode == "IDLE":
				car.ai_controlled = true
				car.ai_mode = "DRIVE_TO_CALL"
				car.ai_target = call_center
				car.set_siren(true)

	if GameManager.mission_police_grace_timer <= 0.0 and (new_level >= 3 or GameManager.police_armed_escalation) and _roadblock_built_for_level < 3:
		_roadblock_built_for_level = maxi(new_level, 3)
		_spawn_roadblock()


func _begin_disperse_all() -> void:
	_los_memory_timer = 0.0
	if is_instance_valid(_active_heli) and _active_heli.has_method("command_rtb"):
		_active_heli.call("command_rtb")
	var player := _get_player_target()
	var ppos := player.global_position if player != null else Vector3.ZERO
	for car in _active_dps_cars + _active_omon_cars:
		if not is_instance_valid(car) or car.is_destroyed or car.player_driving:
			continue
		car.set_siren(false)
		car.ai_ram_mode = false
		car.ai_controlled = true
		car.ai_mode = "DISPERSE"
		var meta: Dictionary = _car_meta.get(car.get_instance_id(), {})
		var home_pos: Vector3 = meta.get("home_pos", car.ai_home_station_pos)
		if home_pos == Vector3.ZERO or (player != null and home_pos.distance_to(ppos) < 175.0):
			home_pos = _pick_distant_road_point(ppos, 230.0)
		car.ai_target = home_pos


func _update_dispersing_cars(_delta: float) -> void:
	var player := _get_player_target()
	var ppos := player.global_position if player != null else Vector3.ZERO
	for car in _active_dps_cars + _active_omon_cars:
		if not is_instance_valid(car) or car.is_destroyed or car.player_driving:
			continue
		if car.ai_mode != "DISPERSE":
			car.set_siren(false)
			car.ai_ram_mode = false
			car.ai_controlled = true
			car.ai_mode = "DISPERSE"
		if car.ai_target == Vector3.ZERO or car.global_position.distance_to(car.ai_target) < 14.0:
			car.ai_target = _pick_distant_road_point(ppos, 230.0)


func _cleanup_offscreen_dispersing_units() -> void:
	var player := _get_player_target()
	if player == null:
		return
	var ppos := player.global_position
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null

	for i in range(_active_officers.size() - 1, -1, -1):
		var cop := _active_officers[i]
		if not is_instance_valid(cop):
			_active_officers.remove_at(i)
			continue
		var dist := cop.global_position.distance_to(ppos)
		var off_screen := (cam == null) or (not cam.is_position_in_frustum(cop.global_position + Vector3(0.0, 1.0, 0.0)))
		if (dist > 140.0 and off_screen) or dist > 260.0:
			cop.queue_free()
			_active_officers.remove_at(i)

	for arr in [_active_dps_cars, _active_omon_cars]:
		for i in range(arr.size() - 1, -1, -1):
			var car: CarBase = arr[i]
			if not is_instance_valid(car):
				arr.remove_at(i)
				continue
			if car.player_driving:
				_car_meta.erase(car.get_instance_id())
				arr.remove_at(i)
				continue
			var dist := car.global_position.distance_to(ppos)
			var off_screen := (cam == null) or (not cam.is_position_in_frustum(car.global_position + Vector3(0.0, 1.2, 0.0)))
			if (dist > 150.0 and off_screen) or dist > 260.0:
				_car_meta.erase(car.get_instance_id())
				car.queue_free()
				arr.remove_at(i)


func _get_stations() -> Array[Dictionary]:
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


func _get_search_center() -> Vector3:
	if GameManager.search_zone_active and GameManager.search_zone_center != Vector3.ZERO:
		return GameManager.search_zone_center
	if GameManager.last_known_crime_pos != Vector3.ZERO:
		return GameManager.last_known_crime_pos
	var player := _get_player_target()
	return player.global_position if player != null else Vector3.ZERO


func _recycle_stale_chase_units() -> void:
	## Удаляем отставшие или пустые (высадившие экипаж) машины ДПС/ОМОН вне экрана,
	## чтобы погоня НИКОГДА не замирала и свежие экипажи всегда догоняли игрока!
	var player := _get_player_target()
	if player == null:
		return
	var ppos := player.global_position
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	for arr in [_active_dps_cars, _active_omon_cars]:
		for i in range(arr.size() - 1, -1, -1):
			var car: CarBase = arr[i]
			if not is_instance_valid(car) or car.player_driving:
				if is_instance_valid(car):
					_car_meta.erase(car.get_instance_id())
				arr.remove_at(i)
				continue
			var meta: Dictionary = _car_meta.get(car.get_instance_id(), {})
			var is_dep := bool(meta.get("deployed", false))
			var dist := car.global_position.distance_to(ppos)
			var off_screen := (cam == null) or (not cam.is_position_in_frustum(car.global_position + Vector3(0.0, 1.3, 0.0)))
			var should_drop := (
				(is_dep and dist > 85.0 and off_screen)
				or (is_dep and dist > 155.0)
				or (dist > 195.0 and off_screen)
				or dist > 280.0
			)
			if should_drop:
				_car_meta.erase(car.get_instance_id())
				car.queue_free()
				arr.remove_at(i)

	for i in range(_active_officers.size() - 1, -1, -1):
		var cop := _active_officers[i]
		if not is_instance_valid(cop):
			_active_officers.remove_at(i)
			continue
		var dist := cop.global_position.distance_to(ppos)
		var off_screen := (cam == null) or (not cam.is_position_in_frustum(cop.global_position + Vector3(0.0, 1.0, 0.0)))
		if (dist > 110.0 and off_screen) or dist > 190.0:
			cop.queue_free()
			_active_officers.remove_at(i)


func _maintain_police_forces() -> void:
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

	var player := _get_player_target()
	if player == null:
		return

	# В режиме оцепления (LOCKDOWN_PATROL) разворачиваем полноценные кордоны на выездах из красной зоны (1..4 блокпоста)
	var want_cordons := clampi(lvl, 1, 4) if GameManager.wanted_phase == GameManager.WantedPhase.LOCKDOWN_PATROL else (clampi(lvl - 1, 1, 3) if lvl >= 3 else 0)
	if want_cordons > 0 and _roadblock_built_for_level < want_cordons:
		_roadblock_built_for_level = want_cordons
		_deploy_perimeter_cordons(want_cordons)

	var call_center := GameManager.lockdown_zone_center if GameManager.lockdown_zone_active else _get_search_center()
	var stations := _get_stations()
	stations.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: Vector3 = a.get("spawn_pos", Vector3.ZERO)
		var pb: Vector3 = b.get("spawn_pos", Vector3.ZERO)
		return pa.distance_squared_to(call_center) < pb.distance_squared_to(call_center)
	)
	if stations.is_empty():
		return

	# Считаем активные (мобильные, с экипажем внутри) машины — пустые высадившие экипаж не блокируют патрулирование!
	var mobile_dps := 0
	for c in _active_dps_cars:
		if is_instance_valid(c) and not c.is_destroyed and not c.player_driving:
			if not bool(_car_meta.get(c.get_instance_id(), {}).get("deployed", false)):
				mobile_dps += 1
	var mobile_omon := 0
	for c in _active_omon_cars:
		if is_instance_valid(c) and not c.is_destroyed and not c.player_driving:
			if not bool(_car_meta.get(c.get_instance_id(), {}).get("deployed", false)):
				mobile_omon += 1

	# Глобальный выезд полиции (GTA 6): если ближайший ОВД в пределах 95..235м и вне экрана — выезжаем оттуда,
	# иначе (включая окраины, Аэропорт, Правый берег, виллу) спавним патруль на дороге в 120–220м вне кадра
	# с честным подъездом по road_graph.gd!
	var dispatch_pool_size := mini(stations.size(), 2 if (want_dps_cars + want_omon_cars) >= 2 else 1)

	while mobile_dps < want_dps_cars and _active_dps_cars.size() < want_dps_cars + 2:
		var st := stations[_dispatch_counter % dispatch_pool_size]
		_dispatch_counter += 1
		var car := _dispatch_vehicle_global(CAR_DPS_SCENE, st, call_center, player.global_position)
		if car == null:
			break
		_active_dps_cars.append(car)
		mobile_dps += 1

	while mobile_omon < want_omon_cars and _active_omon_cars.size() < want_omon_cars + 1:
		var st := stations[_dispatch_counter % dispatch_pool_size]
		_dispatch_counter += 1
		var omon_car := _dispatch_vehicle_global(CAR_OMON_SCENE, st, call_center, player.global_position)
		if omon_car == null:
			break
		_active_omon_cars.append(omon_car)
		mobile_omon += 1

	# На 3–4 звёздах поднимаем в воздух полицейский вертолёт (с ближайшего ОВД или подлёт с 230м за кадром)
	if lvl >= 3 and not is_instance_valid(_active_heli) and _heli_respawn_cd <= 0.0 and not stations.is_empty():
		_dispatch_helicopter_from_station(stations[0], player.global_position)


func _dispatch_vehicle_global(scene: PackedScene, station: Dictionary, call_center: Vector3, player_pos: Vector3) -> CarBase:
	var st_spawn: Vector3 = station.get("spawn_pos", Vector3.ZERO)
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var st_dist := st_spawn.distance_to(player_pos) if st_spawn != Vector3.ZERO else 9999.0
	var st_offscreen := (cam == null) or (not cam.is_position_in_frustum(st_spawn + Vector3(0.0, 1.5, 0.0)))
	if st_spawn != Vector3.ZERO and st_dist >= 90.0 and st_dist <= 240.0 and st_offscreen:
		return _dispatch_vehicle_from_station(scene, station, call_center)

	# Глобальный дорожный спавн в кольце 120–220 м строго вне кадра на реальном ребре road_graph.gd
	var slot := _find_offscreen_road_dispatch_slot(player_pos, call_center)
	if slot.is_empty():
		return _dispatch_vehicle_from_station(scene, station, call_center)

	var spawn_pos: Vector3 = slot["pos"]
	var spawn_yaw_deg: float = float(slot["yaw_deg"])
	var car := scene.instantiate() as CarBase
	if car == null:
		return null
	var parent_node := get_parent() if get_parent() != null else get_tree().current_scene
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
	_car_meta[car.get_instance_id()] = {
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
	_assign_road_route(car, call_center, _car_meta[car.get_instance_id()])
	return car


func _find_offscreen_road_dispatch_slot(player_pos: Vector3, call_center: Vector3) -> Dictionary:
	var rg := _get_road_graph()
	if rg == null or rg.get_node_count() < 4:
		return {}
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var prefer_dir := _last_seen_vel.normalized() if _last_seen_vel.length_squared() > 4.0 else Vector3.ZERO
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
		# Выбираем соседа, который ведёт ближе к точке вызова (чтобы машина сразу смотрела по ходу движения!)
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
		if not _has_spawn_clearance(spawn_pt):
			continue
		best_slot = {
			"pos": spawn_pt,
			"yaw_deg": rad_to_deg(atan2(seg_dir.x, seg_dir.z)),
		}
		break
	return best_slot


func _dispatch_helicopter_from_station(station: Dictionary, player_pos: Vector3 = Vector3.ZERO) -> void:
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
	var parent_node := get_parent() if get_parent() != null else get_tree().current_scene
	parent_node.add_child(heli)
	heli.global_position = pad_pos
	heli.set("home_helipad_pos", pad_pos)
	_active_heli = heli
	_heli_respawn_cd = 45.0
	GameManager.notify("В воздух поднят полицейский вертолёт с прожектором!")


func _dispatch_vehicle_from_station(scene: PackedScene, station: Dictionary, call_center: Vector3) -> CarBase:
	var base_spawn: Vector3 = station.get("spawn_pos", Vector3.ZERO)
	var spawn_yaw_deg: float = float(station.get("spawn_yaw", 0.0))
	if base_spawn == Vector3.ZERO:
		return null

	var spawn_pos := _find_clear_station_slot(base_spawn, spawn_yaw_deg)
	var car := scene.instantiate() as CarBase
	if car == null:
		return null

	var parent_node := get_parent() if get_parent() != null else get_tree().current_scene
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
	_car_meta[car.get_instance_id()] = {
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
	_assign_road_route(car, call_center, _car_meta[car.get_instance_id()])
	return car


func _get_road_graph() -> RoadGraph:
	if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
		var rg: Variant = GameManager.world_node.call("get_road_graph")
		if rg is RoadGraph:
			return rg as RoadGraph
	return null


func _apply_route_to_car(car: CarBase, route: PackedVector3Array, goal: Vector3, meta: Dictionary) -> void:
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


func _assign_road_route(car: CarBase, goal: Vector3, meta: Dictionary) -> void:
	var rg := _get_road_graph()
	if rg == null:
		car.ai_target = goal
		car.set_ai_route(PackedVector3Array())
		return
	var route := rg.find_smoothed_path(car.global_position, goal, 3.2)
	_apply_route_to_car(car, route, goal, meta)


func _calc_road_route_worker(rg: RoadGraph, cid: int, start_pos: Vector3, goal: Vector3) -> void:
	var route := rg.find_smoothed_path(start_pos, goal, 3.2)
	_route_mutex.lock()
	_completed_routes[cid] = route
	_route_mutex.unlock()


func _assign_road_route_async(car: CarBase, goal: Vector3, meta: Dictionary) -> void:
	var rg := _get_road_graph()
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


func _poll_async_routes() -> void:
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
				_apply_route_to_car(car, route, rec.get("goal", Vector3.ZERO) as Vector3, rec.get("meta", {}) as Dictionary)


func _step_road_route(car: CarBase, goal: Vector3, meta: Dictionary, delta: float) -> void:
	var rg := _get_road_graph()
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
			_assign_road_route(car, goal, meta)
		else:
			_assign_road_route_async(car, goal, meta)
		return

	# Анти-застревание вдали от игрока: если машина не двигается >5.5 сек за >55м от игрока, возвращаем её на чистую дорогу
	var spd := car.linear_velocity.length() if car is RigidBody3D else 5.0
	if spd < 1.2:
		meta["stuck_sec"] = float(meta.get("stuck_sec", 0.0)) + delta
		if float(meta["stuck_sec"]) > 5.5:
			meta["stuck_sec"] = 0.0
			var tgt := _get_player_target()
			if tgt != null and car.global_position.distance_to(tgt.global_position) > 55.0:
				var snap_pt := rg.get_nearest_road_point(car.global_position)
				var yaw := rad_to_deg(atan2(goal.x - snap_pt.x, goal.z - snap_pt.z))
				if car.has_method("teleport_to"):
					car.call("teleport_to", Vector3(snap_pt.x, snap_pt.y + 0.65, snap_pt.z), yaw)
				_assign_road_route(car, goal, meta)
	else:
		meta["stuck_sec"] = 0.0


func _find_clear_station_slot(base_pos: Vector3, yaw_deg: float) -> Vector3:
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
		if _has_spawn_clearance(cand):
			return cand
	return base_pos + right_dir * randf_range(-5.0, 5.0)


func _update_police_los() -> void:
	var target := _get_player_target()
	if target == null:
		GameManager.police_seeing_player = false
		_los_memory_timer = 0.0
		GameManager.update_police_detection(false, 0.0, Vector3.ZERO, 0.25)
		return

	var ppos := target.global_position
	var est_vel := Vector3.ZERO
	if _prev_los_sample_pos != Vector3.ZERO:
		est_vel = (ppos - _prev_los_sample_pos) / 0.25
		est_vel.y = 0.0
	_prev_los_sample_pos = ppos

	var in_stealth_phase := (GameManager.wanted_phase == GameManager.WantedPhase.ACTIVE_SEARCH or GameManager.wanted_phase == GameManager.WantedPhase.LOCKDOWN_PATROL)
	var prof: Dictionary = GameManager.get_stealth_detection_profile()
	var high_profile := bool(prof.get("high_profile", false))
	var max_detect_dist := float(prof.get("max_dist", 26.0))
	var cone_dot := float(prof.get("cone_dot", 0.42))
	var near_360 := float(prof.get("near_360_dist", 6.0))
	var base_fill_rate := float(prof.get("fill_rate", 0.44))
	var is_clean_car := str(prof.get("tag", "")) == "CLEAN_CAR"

	var direct_seeing := false
	var saw_close := false
	var best_spotter_pos := Vector3.ZERO
	var best_spotter_rate := 0.0

	for cop in _active_officers:
		if not is_instance_valid(cop) or cop.is_dead:
			continue
		if cop.has_line_of_sight_to_player():
			var cdist := cop.global_position.distance_to(ppos)
			if not in_stealth_phase:
				direct_seeing = true
				if cdist <= 56.0:
					saw_close = true
				break
			else:
				var cop_fwd := -cop.global_transform.basis.z
				var vroot := cop.get_node_or_null("VisualRoot") as Node3D
				if is_instance_valid(vroot):
					cop_fwd = -vroot.global_transform.basis.z
				cop_fwd.y = 0.0
				cop_fwd = cop_fwd.normalized() if cop_fwd.length_squared() > 0.01 else Vector3.FORWARD
				var to_p := Vector3(ppos.x - cop.global_position.x, 0.0, ppos.z - cop.global_position.z)
				var to_p_dir := to_p.normalized() if to_p.length_squared() > 0.01 else Vector3.FORWARD
				if cdist <= max_detect_dist and (cop_fwd.dot(to_p_dir) >= cone_dot or cdist <= near_360):
					var dist_mult := lerpf(1.75, 0.48, clampf(cdist / maxf(max_detect_dist, 1.0), 0.0, 1.0))
					var rate := base_fill_rate * dist_mult
					if cdist <= 9.0 and high_profile:
						rate = 2.6
					if rate > best_spotter_rate:
						best_spotter_rate = rate
						best_spotter_pos = cop.global_position

	if not direct_seeing and is_instance_valid(_active_heli) and _active_heli.has_method("has_line_of_sight_to_player"):
		if bool(_active_heli.call("has_line_of_sight_to_player")):
			if not in_stealth_phase:
				direct_seeing = true
			elif not is_clean_car:
				# Вертолёт с воздуха НЕ палит водителя внутри чистой/сменённой машины!
				best_spotter_rate = maxf(best_spotter_rate, 1.05 if high_profile else 0.45)
				best_spotter_pos = _active_heli.global_position

	var space := get_world_3d().direct_space_state if (is_inside_tree() and get_world_3d() != null) else null
	if not direct_seeing and space != null:
		for car in _active_dps_cars + _active_omon_cars:
			if not is_instance_valid(car) or car.is_destroyed or car.player_driving:
				continue
			# Пустая припаркованная машина без экипажа внутри никого не видит!
			if bool(_car_meta.get(car.get_instance_id(), {}).get("deployed", false)):
				continue
			var cdist := car.global_position.distance_to(ppos)
			var check_r := 92.0 if not in_stealth_phase else max_detect_dist
			if cdist <= check_r:
				var car_fwd := car.global_transform.basis.z
				car_fwd.y = 0.0
				car_fwd = car_fwd.normalized() if car_fwd.length_squared() > 0.01 else Vector3.FORWARD
				var to_p := Vector3(ppos.x - car.global_position.x, 0.0, ppos.z - car.global_position.z)
				var to_p_dir := to_p.normalized() if to_p.length_squared() > 0.01 else Vector3.FORWARD
				if in_stealth_phase and car_fwd.dot(to_p_dir) < cone_dot and cdist > near_360:
					continue
				var from := car.global_position + Vector3(0.0, 1.65, 0.0)
				var to := ppos + Vector3(0.0, 1.25, 0.0)
				var q := PhysicsRayQueryParameters3D.create(from, to, 1)
				q.exclude = [car.get_rid()]
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					if not in_stealth_phase:
						direct_seeing = true
						if cdist <= 56.0:
							saw_close = true
						break
					else:
						var dist_mult := lerpf(1.85, 0.48, clampf(cdist / maxf(max_detect_dist, 1.0), 0.0, 1.0))
						var rate := base_fill_rate * dist_mult
						if cdist <= 11.0 and high_profile:
							rate = 2.8
						if rate > best_spotter_rate:
							best_spotter_rate = rate
							best_spotter_pos = car.global_position

	if in_stealth_phase:
		# В режиме поиска (30с) или оцепления (красная зона) заполняем шкалу опознания GTA 6!
		GameManager.police_seeing_player = false
		GameManager.update_police_detection(best_spotter_rate > 0.01, best_spotter_rate, best_spotter_pos, 0.25)
		return

	if direct_seeing:
		_last_seen_pos = ppos
		_last_seen_vel = est_vel.limit_length(14.0)
		_los_memory_timer = 4.0 if saw_close else 2.2
		GameManager.police_seeing_player = true
		GameManager.last_known_crime_pos = ppos
		GameManager.set_search_zone(true, ppos, 90.0 + float(GameManager.wanted_level) * 18.0)
	elif _los_memory_timer > 0.0:
		_los_memory_timer = maxf(0.0, _los_memory_timer - 0.25)
		var predicted := _last_seen_pos + _last_seen_vel * clampf(1.2, 0.0, 1.6)
		var still_hot := _los_memory_timer > 1.8
		GameManager.police_seeing_player = still_hot
		GameManager.last_known_crime_pos = predicted
		GameManager.set_search_zone(true, predicted, 90.0 + float(GameManager.wanted_level) * 18.0)
	else:
		GameManager.police_seeing_player = false


func get_nearby_police_positions(max_dist: float = 115.0) -> Array[Dictionary]:
	## Возвращает ближайшие патрули и офицеров для мигалок по граням экрана и конусов на миникарте.
	var res: Array[Dictionary] = []
	var target := _get_player_target()
	if target == null:
		return res
	var ppos := target.global_position
	var max_sq := max_dist * max_dist
	for car in _active_dps_cars + _active_omon_cars:
		if not is_instance_valid(car) or car.is_destroyed or car.player_driving:
			continue
		var d_sq := car.global_position.distance_squared_to(ppos)
		if d_sq <= max_sq:
			res.append({
				"pos": car.global_position,
				"fwd": car.global_transform.basis.z,
				"is_car": true,
				"siren": car.siren_on,
				"dist": sqrt(d_sq),
			})
	for cop in _active_officers:
		if not is_instance_valid(cop) or cop.is_dead:
			continue
		var d_sq := cop.global_position.distance_squared_to(ppos)
		if d_sq <= max_sq:
			var cfwd := -cop.global_transform.basis.z
			var vr := cop.get_node_or_null("VisualRoot") as Node3D
			if is_instance_valid(vr):
				cfwd = -vr.global_transform.basis.z
			res.append({
				"pos": cop.global_position,
				"fwd": cfwd,
				"is_car": false,
				"siren": false,
				"dist": sqrt(d_sq),
			})
	res.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) < float(b["dist"])
	)
	return res


func _update_police_car_ai(delta: float) -> void:
	var target := _get_player_target()
	if target == null:
		return

	var lvl := GameManager.wanted_level
	var ppos := target.global_position
	var seeing := GameManager.police_seeing_player
	var ram_mode := seeing and (lvl >= 3 or GameManager.police_armed_escalation)
	var zone_center := GameManager.lockdown_zone_center if GameManager.lockdown_zone_active else _get_search_center()
	var zone_radius := GameManager.lockdown_zone_radius if GameManager.lockdown_zone_active else (GameManager.search_zone_radius if GameManager.search_zone_active else 95.0)

	for is_omon in [false, true]:
		var arr: Array[CarBase] = _active_omon_cars if is_omon else _active_dps_cars
		var crew_type := "omon" if is_omon else "dps"
		var crew_count := 4 if is_omon else 2

		for car in arr:
			if not is_instance_valid(car) or car.is_destroyed or car.player_driving:
				continue
			var cid := car.get_instance_id()
			if not _car_meta.has(cid):
				_car_meta[cid] = {
					"home_pos": car.ai_home_station_pos,
					"patrol_wp": Vector3.ZERO,
					"patrol_timer": 0.0,
					"deployed": false,
					"route": PackedVector3Array(),
					"route_idx": 0,
					"route_goal": Vector3.ZERO,
					"route_recalc": 0.0,
				}
			var meta: Dictionary = _car_meta[cid]
			# Если экипаж уже высадился в бой — пустая машина СТОИТ на месте (никаких «машин-призраков»!)
			if bool(meta.get("deployed", false)):
				car.ai_mode = "IDLE"
				car.ai_target = Vector3.ZERO
				continue
			car.ai_controlled = true

			if seeing:
				# Активная погоня: предиктивный перехват по скорости игрока + PIT-манёвр на 2+ звёздах!
				car.ai_mode = "PURSUIT"
				car.ai_ram_mode = true if is_omon else ram_mode
				var target_vel := Vector3.ZERO
				var target_kmh := 0.0
				if target is RigidBody3D:
					target_vel = (target as RigidBody3D).linear_velocity
					target_kmh = target_vel.length() * 3.6
				elif target is CharacterBody3D:
					target_vel = (target as CharacterBody3D).velocity
					target_kmh = target_vel.length() * 3.6

				var intercept_goal := ppos
				var dist_to_p := car.global_position.distance_to(ppos)
				if target is CarBase and target_kmh > 32.0:
					var flat_vel := Vector3(target_vel.x, 0.0, target_vel.z)
					var vel_dir := flat_vel.normalized() if flat_vel.length_squared() > 1.0 else (target as Node3D).global_transform.basis.z
					var side_dir := Vector3(-vel_dir.z, 0.0, vel_dir.x)
					if dist_to_p < 26.0 and lvl >= 2:
						# PIT-манёвр: целимся в заднее боковое крыло авто игрока, чтобы развернуть его!
						var pit_side := 1.0 if (car.global_position - ppos).dot(side_dir) >= 0.0 else -1.0
						intercept_goal = ppos - vel_dir * 1.45 + side_dir * (pit_side * 1.35) + flat_vel * 0.25
						car.ai_ram_mode = true
						car.ai_target = intercept_goal
					else:
						# Предиктивный перехват с упреждением по дорожному графу
						var lead_t := clampf(dist_to_p / 28.0, 0.45, 2.1)
						intercept_goal = ppos + flat_vel * lead_t
						_step_road_route(car, intercept_goal, meta, delta)
				else:
					_step_road_route(car, ppos, meta, delta)
				car.set_siren(true)

				# Высаживаем экипаж ТОЛЬКО если игрок пешком или едет медленно (< 24 км/ч)!
				if not bool(meta["deployed"]) and dist_to_p <= 22.0 and target_kmh < 24.0:
					meta["deployed"] = true
					car.ai_mode = "IDLE"
					car.ai_target = Vector3.ZERO
					car.set_ai_crew_deployed(true)
					_deploy_crew_from_car(car, crew_type, crew_count)
			else:
				# Игрок НЕ виден — НЕ едем к реальной позиции игрока! Работаем только по зоне поиска по дорожному графу.
				car.ai_ram_mode = false
				if car.ai_mode == "PURSUIT" or car.ai_mode == "IDLE" or car.ai_mode == "DISPERSE":
					car.ai_mode = "DRIVE_TO_CALL"
					_assign_road_route(car, zone_center, meta)
					meta["patrol_wp"] = Vector3.ZERO
					meta["patrol_timer"] = 0.0

				var dist_to_zone := Vector2(car.global_position.x - zone_center.x, car.global_position.z - zone_center.z).length()
				var sec_idx: int = int(meta.get("sector", 0))
				if car.ai_mode == "DRIVE_TO_CALL":
					_step_road_route(car, zone_center, meta, delta)
					car.set_siren(true)
					# Доехали в красную зону — переходим в непрерывное секторное патрулирование улиц с мигалками!
					if dist_to_zone <= maxf(50.0, zone_radius * 0.85):
						car.ai_mode = "SEARCH_PATROL"
						meta["patrol_wp"] = _pick_sector_patrol_waypoint(zone_center, zone_radius, car.global_position, sec_idx)
						meta["patrol_timer"] = randf_range(12.0, 18.0)
						_assign_road_route(car, meta["patrol_wp"], meta)
				elif car.ai_mode == "SEARCH_PATROL":
					car.set_siren(true)
					meta["patrol_timer"] = float(meta["patrol_timer"]) - delta
					var wp: Vector3 = meta["patrol_wp"]
					if wp == Vector3.ZERO or car.global_position.distance_to(wp) <= 20.0 or float(meta["patrol_timer"]) <= 0.0 or dist_to_zone > zone_radius + 60.0:
						wp = _pick_sector_patrol_waypoint(zone_center, zone_radius, car.global_position, sec_idx)
						meta["patrol_wp"] = wp
						meta["patrol_timer"] = randf_range(12.0, 18.0)
						_assign_road_route(car, wp, meta)
					else:
						_step_road_route(car, wp, meta, delta)


func _pick_sector_patrol_waypoint(center: Vector3, radius: float, from_pos: Vector3, sector_idx: int) -> Vector3:
	## Умное прочёсывание кварталов и дворов в фазе Поиска/Оцепления:
	## - сдвигает фокус поиска по последнему курсу игрока (_last_seen_vel),
	## - периодически проверяет въезды во дворы рядом с зоной поиска,
	## - распределяет экипажи по разным секторам, чтобы они не кружились в одной точке!
	var r := maxf(radius, 80.0)
	var heading_shift := Vector3.ZERO
	if _last_seen_vel.length_squared() > 2.0:
		heading_shift = _last_seen_vel.normalized() * minf(r * 0.42, 65.0)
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

	var rg := _get_road_graph()
	var base_ang := atan2(_last_seen_vel.z, _last_seen_vel.x) if _last_seen_vel.length_squared() > 2.0 else 0.0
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
			var rel := (p2 - c2)
			if rel.length_squared() > 144.0 and rel.normalized().dot(sec_dir) >= 0.20:
				best_cands.append(p)
		if not best_cands.is_empty():
			return best_cands[randi() % best_cands.size()]
		if not any_cands.is_empty():
			return any_cands[randi() % any_cands.size()]
	return _pick_road_waypoint_in_zone(search_focus, radius, from_pos)


func _pick_road_waypoint_in_zone(center: Vector3, radius: float, from_pos: Vector3) -> Vector3:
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

	var rg := _get_road_graph()
	if rg != null:
		return rg.get_random_road_point_in_radius(center, r_max, from_pos, 22.0)

	var ang := randf() * TAU
	var dist := randf_range(24.0, r_max * 0.85)
	return Vector3(
		clampf(center.x + cos(ang) * dist, BarnaulMapLayout.WORLD_MIN_X + 60.0, BarnaulMapLayout.WORLD_MAX_X - 60.0),
		0.0,
		clampf(center.z + sin(ang) * dist, BarnaulMapLayout.WORLD_MIN_Z + 60.0, BarnaulMapLayout.WORLD_MAX_Z - 60.0)
	)


func _pick_distant_road_point(from_pos: Vector3, min_dist: float) -> Vector3:
	var best: Vector3 = BarnaulMapLayout.POIS["oktyabrya"]
	var best_d := 0.0
	for st in _get_stations():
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


func _deploy_crew_from_car(car: CarBase, unit_type: String, count: int) -> void:
	var limit := 10 if GameManager.wanted_level >= 4 else 6
	if _active_officers.size() >= limit:
		return
	var side := car.global_transform.basis.x
	for i in count:
		if _active_officers.size() >= limit:
			break
		var sign_x := -1.0 if (i % 2 == 0) else 1.0
		var offset := side * (2.4 * sign_x) + car.global_transform.basis.z * (float(i) * 1.1 - 0.6)
		var candidate := car.global_position + offset
		var g := _raycast_ground(candidate)
		if g != Vector3.ZERO:
			candidate = g + Vector3(0.0, 0.08, 0.0)
		_spawn_officer(unit_type, candidate)


func _spawn_officer(unit_type: String, pos: Vector3) -> NpcPolice:
	var officer := NPC_POLICE_SCENE.instantiate() as NpcPolice
	if officer == null:
		return null
	officer.unit_type = unit_type
	var parent_node := get_parent() if get_parent() != null else get_tree().current_scene
	parent_node.add_child(officer)
	officer.global_position = pos
	_active_officers.append(officer)
	return officer


func get_active_roadblocks() -> Array[Dictionary]:
	return _roadblock_data.duplicate(true)


func _deploy_perimeter_cordons(cordon_count: int) -> void:
	## Разворачивает 1-4 полноценных полицейских кордона на выездах из красной зоны оцепления:
	## барьеры + реальная патрульная машина ДПС/ОМОН под углом 28° с включёнными мигалками + 2 постовых офицера!
	var player := _get_player_target()
	var ppos := player.global_position if player != null else Vector3.ZERO
	var rg := _get_road_graph()
	if rg == null:
		_spawn_roadblock()
		return
	var center := GameManager.lockdown_zone_center if GameManager.lockdown_zone_active else _get_search_center()
	var radius := GameManager.lockdown_zone_radius if GameManager.lockdown_zone_active else 170.0
	var exits := rg.get_perimeter_exit_roads(center, radius, cordon_count, ppos, 58.0)
	if exits.is_empty():
		_spawn_roadblock()
		return

	var placed_any := 0
	for ex in exits:
		var ep: Vector3 = ex["pos"]
		var edir: Vector3 = ex["dir"]
		# Не дублируем кордон, если рядом (< 60м) уже стоит другой
		var dup := false
		for existing in _roadblock_data:
			if (existing["pos"] as Vector3).distance_squared_to(ep) < 60.0 * 60.0:
				dup = true
				break
		if dup:
			continue
		if _build_single_cordon(ep, edir):
			placed_any += 1

	_sync_blocked_zones_to_road_graph()
	if placed_any > 0:
		GameManager.notify("Полиция перекрыла %d выезд(а) из района оцепления!" % _roadblock_data.size())


func _build_single_cordon(anchor_pos: Vector3, road_dir: Vector3) -> bool:
	var rb_pos := _raycast_ground(anchor_pos)
	if rb_pos == Vector3.ZERO:
		rb_pos = anchor_pos
	var fwd := Vector3(road_dir.x, 0.0, road_dir.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
	var right := Vector3(-fwd.z, 0.0, fwd.x)

	var rb := Node3D.new()
	rb.name = "PoliceCordon_%d" % _roadblocks.size()
	var parent_node := get_parent() if get_parent() != null else get_tree().current_scene
	if parent_node == null:
		return false
	parent_node.add_child(rb)
	rb.global_position = rb_pos
	rb.look_at(rb_pos + fwd, Vector3.UP)

	# 1. Дорожные барьеры (оставляем узкий проезд на правой полосе для проверки / рискованного прорыва)
	for offset_x: float in [-3.4, -0.7, 3.8]:
		var block := StaticBody3D.new()
		block.collision_layer = 1
		block.collision_mask = 15
		block.position = Vector3(offset_x, 0.55, 0.0)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.4, 1.0, 0.7)
		col.shape = box
		block.add_child(col)

		var barrier_path := "res://assets/blender/prop_barrier.glb"
		var placed_glb := false
		if ResourceLoader.exists(barrier_path):
			var packed := load(barrier_path) as PackedScene
			if packed != null:
				var barrier := packed.instantiate() as Node3D
				if barrier != null:
					barrier.name = "BarrierModel"
					barrier.position = Vector3(0.0, -0.55, 0.0)
					block.add_child(barrier)
					placed_glb = true
		if not placed_glb:
			var mesh := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = box.size
			mesh.mesh = bm
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.88, 0.36, 0.10)
			mesh.material_override = mat
			block.add_child(mesh)
		rb.add_child(block)

	# 2. Реальная патрульная машина ДПС/ОМОН под углом 28° с включёнными мигалками!
	var use_omon := GameManager.wanted_level >= 4
	var car_scene := CAR_OMON_SCENE if use_omon else CAR_DPS_SCENE
	var cruiser := car_scene.instantiate() as CarBase
	if cruiser != null:
		parent_node.add_child(cruiser)
		var car_pos := rb_pos - right * 2.2 - fwd * 2.6 + Vector3(0.0, 0.55, 0.0)
		var base_yaw := atan2(fwd.x, fwd.z) + deg_to_rad(28.0)
		cruiser.global_position = car_pos
		cruiser.rotation = Vector3(0.0, base_yaw, 0.0)
		cruiser.ai_controlled = true
		cruiser.ai_mode = "ROADBLOCK"
		cruiser.set_ai_crew_deployed(true)
		cruiser.set_siren(true)
		_roadblock_cars.append(cruiser)

	# 3. Два постовых офицера на кордоне (оглядывают дорогу в сторону приближающихся машин!)
	var officer_cap := 14 if GameManager.wanted_level >= 4 else 10
	var unit_t := "omon" if use_omon else "dps"
	for side_sgn: float in [-1.0, 1.0]:
		if _active_officers.size() >= officer_cap:
			break
		var post_raw := rb_pos + right * (3.6 * side_sgn) - fwd * 1.4
		var g := _raycast_ground(post_raw)
		var post_pos := (g + Vector3(0.0, 0.08, 0.0)) if g != Vector3.ZERO else (post_raw + Vector3(0.0, 0.08, 0.0))
		var cop := _spawn_officer(unit_t, post_pos)
		if cop != null:
			cop.cordon_post_active = true
			cop.cordon_post_pos = post_pos
			cop.cordon_look_dir = -fwd

	_roadblocks.append(rb)
	_roadblock_data.append({
		"pos": rb_pos,
		"dir": fwd,
		"yaw": atan2(fwd.x, fwd.z),
		"radius": 14.0,
	})
	return true


func _sync_blocked_zones_to_road_graph() -> void:
	var rg := _get_road_graph()
	if rg != null:
		rg.set_blocked_zones(_roadblock_data)


func _spawn_roadblock() -> void:
	var player := _get_player_target()
	if player == null:
		return
	var fwd := -player.global_transform.basis.z
	if player is CarBase:
		fwd = player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var rb_anchor := player.global_position + fwd * 85.0
	var rg := _get_road_graph()
	if rg != null:
		rb_anchor = rg.get_nearest_road_point(rb_anchor)
	if rb_anchor.distance_to(player.global_position) < 42.0:
		return
	_build_single_cordon(rb_anchor, fwd)
	_sync_blocked_zones_to_road_graph()


func _clear_roadblocks() -> void:
	for rb in _roadblocks:
		if is_instance_valid(rb):
			rb.queue_free()
	_roadblocks.clear()
	for rc in _roadblock_cars:
		if is_instance_valid(rc) and not rc.player_driving:
			rc.queue_free()
	_roadblock_cars.clear()
	_roadblock_data.clear()
	_sync_blocked_zones_to_road_graph()


func _has_spawn_clearance(pos: Vector3) -> bool:
	for car in _active_dps_cars + _active_omon_cars:
		if is_instance_valid(car) and car.global_position.distance_to(pos) < 6.5:
			return false
	if not is_inside_tree() or get_world_3d() == null:
		return true
	var space := get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = 1.6
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = sphere
	sq.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 2.2, 0.0))
	sq.collision_mask = 1
	return space.intersect_shape(sq, 1).is_empty()


func _update_arrest_logic(delta: float) -> void:
	var lvl := GameManager.wanted_level
	if lvl not in [1, 2] or GameManager.police_armed_escalation:
		GameManager.set_arrest_progress(false, 0.0)
		return

	var cop_close := false
	var in_car := is_instance_valid(GameManager.current_car)
	var player := GameManager.player_node if is_instance_valid(GameManager.player_node) else (get_tree().get_first_node_in_group("player") as Node3D)

	if in_car:
		var car := GameManager.current_car
		var car_speed_kmh := 0.0
		if car is RigidBody3D:
			car_speed_kmh = (car as RigidBody3D).linear_velocity.length() * 3.6
		if car_speed_kmh < 3.5:
			for cop_var in get_tree().get_nodes_in_group("police"):
				if cop_var is NpcPolice:
					var cop := cop_var as NpcPolice
					if is_instance_valid(cop) and not cop.is_dead and cop.global_position.distance_to(car.global_position) <= 4.5:
						cop_close = true
						break
	elif is_instance_valid(player):
		for cop_var in get_tree().get_nodes_in_group("police"):
			if cop_var is NpcPolice:
				var cop := cop_var as NpcPolice
				if is_instance_valid(cop) and not cop.is_dead and cop.global_position.distance_to(player.global_position) <= 3.2:
					cop_close = true
					break

	if cop_close:
		var prog := GameManager.arrest_progress + 0.42 * delta
		GameManager.set_arrest_progress(true, prog, "ЗАДЕРЖАНИЕ (НЕ СОПРОТИВЛЯЙТЕСЬ!)")
		if GameManager.arrest_progress >= 1.0:
			_cleanup_all_chase_units()
			GameManager.arrest_player(500 * lvl)
	else:
		var prog := maxf(0.0, GameManager.arrest_progress - 0.25 * delta)
		if prog > 0.0:
			GameManager.set_arrest_progress(true, prog, "ЗАДЕРЖАНИЕ (НЕ СОПРОТИВЛЯЙТЕСЬ!)")
		else:
			GameManager.set_arrest_progress(false, 0.0)


func _cleanup_all_chase_units() -> void:
	_clear_roadblocks()
	_roadblock_built_for_level = 0
	_los_memory_timer = 0.0
	if is_instance_valid(_active_heli):
		_active_heli.queue_free()
	_active_heli = null
	_car_meta.clear()
	for i in range(_active_officers.size() - 1, -1, -1):
		var cop := _active_officers[i]
		if is_instance_valid(cop):
			cop.queue_free()
		_active_officers.remove_at(i)
	for arr in [_active_dps_cars, _active_omon_cars, _wrecked_cars]:
		for i in range(arr.size() - 1, -1, -1):
			var car: CarBase = arr[i]
			if is_instance_valid(car) and not car.player_driving:
				car.queue_free()
			arr.remove_at(i)


func _raycast_ground(pos: Vector3) -> Vector3:
	if not is_inside_tree() or get_world_3d() == null:
		return Vector3.ZERO
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 35.0, 0.0), pos + Vector3(0.0, -15.0, 0.0), 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return Vector3.ZERO
	var hit_pos: Vector3 = hit["position"]
	var hit_nrm: Vector3 = hit.get("normal", Vector3.UP)
	if hit_pos.y < -0.2 or hit_pos.y > 24.0 or hit_nrm.y < 0.7:
		return Vector3.ZERO
	var on_bridge := absf(hit_pos.x - 320.0) <= 10.0 and hit_pos.z >= 520.0 and hit_pos.z <= 965.0
	var on_far_shore := hit_pos.z >= 914.0
	var on_nagorny := hit_pos.x >= 440.0 and hit_pos.z >= 490.0
	if not on_bridge and not on_far_shore and not on_nagorny and hit_pos.y > 1.2:
		return Vector3.ZERO
	return hit_pos


func _prune_invalid() -> void:
	var active_ids: Dictionary = {}
	for arr in [_active_dps_cars, _active_omon_cars]:
		for i in range(arr.size() - 1, -1, -1):
			var c: CarBase = arr[i]
			if not is_instance_valid(c):
				arr.remove_at(i)
				continue
			if c.is_destroyed:
				_car_meta.erase(c.get_instance_id())
				if c not in _wrecked_cars:
					_wrecked_cars.append(c)
				arr.remove_at(i)
				continue
			if c.player_driving:
				_car_meta.erase(c.get_instance_id())
				arr.remove_at(i)
				continue
			active_ids[c.get_instance_id()] = true

	for cid in _car_meta.keys():
		if not active_ids.has(cid):
			_car_meta.erase(cid)

	if not _wrecked_cars.is_empty():
		var player := _get_player_target()
		var ppos := player.global_position if player != null else Vector3.ZERO
		var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
		for i in range(_wrecked_cars.size() - 1, -1, -1):
			var w: CarBase = _wrecked_cars[i]
			if not is_instance_valid(w):
				_wrecked_cars.remove_at(i)
				continue
			var dist := w.global_position.distance_to(ppos)
			var off_screen := (cam == null) or (not cam.is_position_in_frustum(w.global_position + Vector3(0.0, 1.2, 0.0)))
			if (dist > 110.0 and off_screen) or dist > 200.0 or _wrecked_cars.size() > 6:
				w.queue_free()
				_wrecked_cars.remove_at(i)

	_active_officers = _active_officers.filter(func(o: NpcPolice) -> bool: return is_instance_valid(o) and not o.is_dead)


func _get_player_target() -> Node3D:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car
	return get_tree().get_first_node_in_group("player") as Node3D


func _trigger_police_chatter() -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm == null:
		return
	for m in vm.get_method_list():
		if m["name"] == "play_bark":
			var argc: int = m["args"].size()
			if argc >= 2:
				vm.call("play_bark", "police_radio", global_position)
			elif argc == 1:
				vm.call("play_bark", "police_radio")
			return
