class_name PoliceSpawner
extends Node3D
## Координатор диспетчеризации нарядов ДПС и ОМОН, зоны поиска, патрулирования и разъезда (DISPERSE).

const RoutePlannerScript := preload("res://scripts/police/police_route_planner.gd")
const CordonServiceScript := preload("res://scripts/police/police_cordon_service.gd")
const DispatchServiceScript := preload("res://scripts/police/police_dispatch_service.gd")
const DetectionServiceScript := preload("res://scripts/police/police_detection_service.gd")

var _active_dps_cars: Array[CarBase] = []
var _active_omon_cars: Array[CarBase] = []
var _wrecked_cars: Array[CarBase] = []
var _active_officers: Array[NpcPolice] = []
var _active_heli: Node3D = null
var _heli_respawn_cd: float = 0.0
var _roadblocks: Array[Node3D] = []
var _roadblock_cars: Array[CarBase] = []
var _roadblock_data: Array[Dictionary] = []
var _car_meta: Dictionary = {} # instance_id -> {"home_pos": Vector3, "patrol_wp": Vector3, "patrol_timer": float, "deployed": bool}

var _los_timer: float = 0.0
var _spawn_timer: float = 0.0
var _chatter_timer: float = 0.0
var _roadblock_built_for_level: int = 0

var _route: RoutePlannerScript
var _cordon: CordonServiceScript
var _dispatch: DispatchServiceScript
var _detect: DetectionServiceScript


func _ready() -> void:
	if not is_in_group("police_spawner"):
		add_to_group("police_spawner")
	_ensure_services()
	if not GameManager.wanted_level_changed.is_connected(_on_wanted_level_changed):
		GameManager.wanted_level_changed.connect(_on_wanted_level_changed)


func _ensure_services() -> void:
	if _route != null:
		return
	_detect = DetectionServiceScript.new()
	_route = RoutePlannerScript.new()
	_dispatch = DispatchServiceScript.new()
	_cordon = CordonServiceScript.new()
	for svc in [_detect, _route, _dispatch, _cordon]:
		add_child(svc)
	_detect.setup(self)
	_route.setup(self, _detect)
	_dispatch.setup(self, _route, _cordon, _detect)
	_cordon.setup(self, _route, _dispatch)


func _exit_tree() -> void:
	if GameManager != null and GameManager.wanted_level_changed.is_connected(_on_wanted_level_changed):
		GameManager.wanted_level_changed.disconnect(_on_wanted_level_changed)
	if _route != null:
		_route.wait_and_cleanup_threads()


func _process(delta: float) -> void:
	_prune_invalid()
	_route.poll_async_routes()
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

	_detect.update_arrest_logic(delta)
	if GameManager.wanted_level <= 0:
		return

	_los_timer += delta
	if _los_timer >= 0.25:
		_los_timer = 0.0
		_detect.update_police_los()

	if GameManager.mission_police_grace_timer > 0.0:
		return

	_spawn_timer += delta
	if _spawn_timer >= 1.35:
		_spawn_timer = 0.0
		_recycle_stale_chase_units()
		_dispatch.maintain_police_forces()

	_update_police_car_ai(delta)

	_chatter_timer += delta
	if _chatter_timer >= 11.0:
		_chatter_timer = 0.0
		_trigger_police_chatter()


func _on_wanted_level_changed(new_level: int) -> void:
	if new_level <= 0:
		GameManager.police_seeing_player = false
		_cordon.clear_roadblocks()
		_roadblock_built_for_level = 0
		_begin_disperse_all()
		return

	_spawn_timer = 1.9
	_trigger_police_chatter()
	var call_center := get_search_center()
	for car in _active_dps_cars + _active_omon_cars:
		if is_instance_valid(car) and not car.is_destroyed and not car.player_driving:
			if car.ai_mode == "DISPERSE" or car.ai_mode == "IDLE":
				car.ai_controlled = true
				car.ai_mode = "DRIVE_TO_CALL"
				car.ai_target = call_center
				car.set_siren(true)

	if GameManager.mission_police_grace_timer <= 0.0 and (new_level >= 3 or GameManager.police_armed_escalation) and _roadblock_built_for_level < 3:
		_roadblock_built_for_level = maxi(new_level, 3)
		_cordon.spawn_roadblock()


func _begin_disperse_all() -> void:
	_detect.reset_los_memory()
	if is_instance_valid(_active_heli) and _active_heli.has_method("command_rtb"):
		_active_heli.call("command_rtb")
	var player := get_player_target()
	var ppos := player.global_position if player != null else Vector3.ZERO
	var stations: Array[Dictionary] = _dispatch.get_stations()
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
			home_pos = _route.pick_distant_road_point(ppos, 230.0, stations)
		car.ai_target = home_pos


func _update_dispersing_cars(_delta: float) -> void:
	var player := get_player_target()
	var ppos := player.global_position if player != null else Vector3.ZERO
	var stations: Array[Dictionary] = _dispatch.get_stations()
	for car in _active_dps_cars + _active_omon_cars:
		if not is_instance_valid(car) or car.is_destroyed or car.player_driving:
			continue
		if car.ai_mode != "DISPERSE":
			car.set_siren(false)
			car.ai_ram_mode = false
			car.ai_controlled = true
			car.ai_mode = "DISPERSE"
		if car.ai_target == Vector3.ZERO or car.global_position.distance_to(car.ai_target) < 14.0:
			car.ai_target = _route.pick_distant_road_point(ppos, 230.0, stations)


func _cleanup_offscreen_dispersing_units() -> void:
	var player := get_player_target()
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


func _recycle_stale_chase_units() -> void:
	var player := get_player_target()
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


func _update_police_car_ai(delta: float) -> void:
	var target := get_player_target()
	if target == null:
		return

	var lvl := GameManager.wanted_level
	var ppos := target.global_position
	var seeing := GameManager.police_seeing_player
	var ram_mode := seeing and (lvl >= 3 or GameManager.police_armed_escalation)
	var zone_center := GameManager.lockdown_zone_center if GameManager.lockdown_zone_active else get_search_center()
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
					"home_pos": car.ai_home_station_pos, "patrol_wp": Vector3.ZERO,
					"patrol_timer": 0.0, "deployed": false, "route": PackedVector3Array(),
					"route_idx": 0, "route_goal": Vector3.ZERO, "route_recalc": 0.0,
				}
			var meta: Dictionary = _car_meta[cid]
			if bool(meta.get("deployed", false)):
				car.ai_mode = "IDLE"
				car.ai_target = Vector3.ZERO
				continue
			car.ai_controlled = true

			if seeing:
				_step_pursuit_car(car, target, ppos, lvl, is_omon, ram_mode, crew_type, crew_count, meta, delta)
			else:
				_step_search_car(car, zone_center, zone_radius, meta, delta)


func _step_pursuit_car(car: CarBase, target: Node3D, ppos: Vector3, lvl: int, is_omon: bool, ram_mode: bool, crew_type: String, crew_count: int, meta: Dictionary, delta: float) -> void:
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

	var dist_to_p := car.global_position.distance_to(ppos)
	if target is CarBase and target_kmh > 32.0:
		var flat_vel := Vector3(target_vel.x, 0.0, target_vel.z)
		var vel_dir := flat_vel.normalized() if flat_vel.length_squared() > 1.0 else target.global_transform.basis.z
		var side_dir := Vector3(-vel_dir.z, 0.0, vel_dir.x)
		if dist_to_p < 26.0 and lvl >= 2:
			var pit_side := 1.0 if (car.global_position - ppos).dot(side_dir) >= 0.0 else -1.0
			car.ai_ram_mode = true
			car.ai_target = ppos - vel_dir * 1.45 + side_dir * (pit_side * 1.35) + flat_vel * 0.25
		else:
			var lead_t := clampf(dist_to_p / 28.0, 0.45, 2.1)
			_route.step_road_route(car, ppos + flat_vel * lead_t, meta, delta)
	else:
		_route.step_road_route(car, ppos, meta, delta)
	car.set_siren(true)

	if not bool(meta["deployed"]) and dist_to_p <= 22.0 and target_kmh < 24.0:
		meta["deployed"] = true
		car.ai_mode = "IDLE"
		car.ai_target = Vector3.ZERO
		car.set_ai_crew_deployed(true)
		_dispatch.deploy_crew_from_car(car, crew_type, crew_count)


func _step_search_car(car: CarBase, zone_center: Vector3, zone_radius: float, meta: Dictionary, delta: float) -> void:
	car.ai_ram_mode = false
	if car.ai_mode == "PURSUIT" or car.ai_mode == "IDLE" or car.ai_mode == "DISPERSE":
		car.ai_mode = "DRIVE_TO_CALL"
		_route.assign_road_route(car, zone_center, meta)
		meta["patrol_wp"] = Vector3.ZERO
		meta["patrol_timer"] = 0.0

	var dist_to_zone := Vector2(car.global_position.x - zone_center.x, car.global_position.z - zone_center.z).length()
	var sec_idx := int(meta.get("sector", 0))
	if car.ai_mode == "DRIVE_TO_CALL":
		_route.step_road_route(car, zone_center, meta, delta)
		car.set_siren(true)
		if dist_to_zone <= maxf(50.0, zone_radius * 0.85):
			car.ai_mode = "SEARCH_PATROL"
			meta["patrol_wp"] = _route.pick_sector_patrol_waypoint(zone_center, zone_radius, car.global_position, sec_idx)
			meta["patrol_timer"] = randf_range(12.0, 18.0)
			_route.assign_road_route(car, meta["patrol_wp"], meta)
	elif car.ai_mode == "SEARCH_PATROL":
		car.set_siren(true)
		meta["patrol_timer"] = float(meta["patrol_timer"]) - delta
		var wp: Vector3 = meta["patrol_wp"]
		if wp == Vector3.ZERO or car.global_position.distance_to(wp) <= 20.0 or float(meta["patrol_timer"]) <= 0.0 or dist_to_zone > zone_radius + 60.0:
			wp = _route.pick_sector_patrol_waypoint(zone_center, zone_radius, car.global_position, sec_idx)
			meta["patrol_wp"] = wp
			meta["patrol_timer"] = randf_range(12.0, 18.0)
			_route.assign_road_route(car, wp, meta)
		else:
			_route.step_road_route(car, wp, meta, delta)


func get_nearby_police_positions(max_dist: float = 115.0) -> Array[Dictionary]:
	_ensure_services()
	return _detect.get_nearby_police_positions(max_dist)


func get_active_roadblocks() -> Array[Dictionary]:
	_ensure_services()
	return _cordon.get_active_roadblocks()


func cleanup_all_chase_units() -> void:
	_cordon.clear_roadblocks()
	_roadblock_built_for_level = 0
	_detect.reset_los_memory()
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
		var player := get_player_target()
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


func get_search_center() -> Vector3:
	if GameManager.search_zone_active and GameManager.search_zone_center != Vector3.ZERO:
		return GameManager.search_zone_center
	if GameManager.last_known_crime_pos != Vector3.ZERO:
		return GameManager.last_known_crime_pos
	var player := get_player_target()
	return player.global_position if player != null else Vector3.ZERO


func get_player_target() -> Node3D:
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
