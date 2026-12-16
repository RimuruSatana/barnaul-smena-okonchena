extends Node
## Сервис полицейского обзора (LOS / стелс-опознание), радара ближайших экипажей и логики ареста.

var _sp: Node3D
var los_memory_timer: float = 0.0
var last_seen_pos: Vector3 = Vector3.ZERO
var last_seen_vel: Vector3 = Vector3.ZERO
var _prev_los_sample_pos: Vector3 = Vector3.ZERO


func setup(spawner: Node3D) -> void:
	_sp = spawner


func reset_los_memory() -> void:
	los_memory_timer = 0.0


func update_police_los() -> void:
	var target: Node3D = _sp.get_player_target()
	if target == null:
		GameManager.police_seeing_player = false
		los_memory_timer = 0.0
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

	var officers: Array[NpcPolice] = _sp._active_officers
	for cop in officers:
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

	var heli_v: Variant = _sp._active_heli
	var heli: Node3D = (heli_v as Node3D) if is_instance_valid(heli_v) else null
	if not direct_seeing and heli != null and heli.has_method("has_line_of_sight_to_player"):
		if bool(heli.call("has_line_of_sight_to_player")):
			if not in_stealth_phase:
				direct_seeing = true
			elif not is_clean_car:
				best_spotter_rate = maxf(best_spotter_rate, 1.05 if high_profile else 0.45)
				best_spotter_pos = heli.global_position

	var space := _sp.get_world_3d().direct_space_state if (_sp.is_inside_tree() and _sp.get_world_3d() != null) else null
	var dps: Array[CarBase] = _sp._active_dps_cars
	var omon: Array[CarBase] = _sp._active_omon_cars
	var car_meta: Dictionary = _sp._car_meta
	if not direct_seeing and space != null:
		for car in dps + omon:
			if not is_instance_valid(car) or car.is_destroyed or car.player_driving:
				continue
			if bool(car_meta.get(car.get_instance_id(), {}).get("deployed", false)):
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
		GameManager.police_seeing_player = false
		GameManager.update_police_detection(best_spotter_rate > 0.01, best_spotter_rate, best_spotter_pos, 0.25)
		return

	if direct_seeing:
		last_seen_pos = ppos
		last_seen_vel = est_vel.limit_length(14.0)
		los_memory_timer = 4.0 if saw_close else 2.2
		GameManager.police_seeing_player = true
		GameManager.last_known_crime_pos = ppos
		GameManager.set_search_zone(true, ppos, 90.0 + float(GameManager.wanted_level) * 18.0)
	elif los_memory_timer > 0.0:
		los_memory_timer = maxf(0.0, los_memory_timer - 0.25)
		var predicted := last_seen_pos + last_seen_vel * clampf(1.2, 0.0, 1.6)
		var still_hot := los_memory_timer > 1.8
		GameManager.police_seeing_player = still_hot
		GameManager.last_known_crime_pos = predicted
		GameManager.set_search_zone(true, predicted, 90.0 + float(GameManager.wanted_level) * 18.0)
	else:
		GameManager.police_seeing_player = false


func get_nearby_police_positions(max_dist: float = 115.0) -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	var target: Node3D = _sp.get_player_target()
	if target == null:
		return res
	var ppos := target.global_position
	var max_sq := max_dist * max_dist
	var dps: Array[CarBase] = _sp._active_dps_cars
	var omon: Array[CarBase] = _sp._active_omon_cars
	for car in dps + omon:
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
	var officers: Array[NpcPolice] = _sp._active_officers
	for cop in officers:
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


func update_arrest_logic(delta: float) -> void:
	var lvl := GameManager.wanted_level
	if lvl not in [1, 2] or GameManager.police_armed_escalation:
		GameManager.set_arrest_progress(false, 0.0)
		return

	var cop_close := false
	var in_car := is_instance_valid(GameManager.current_car)
	var player: Node3D = GameManager.player_node if is_instance_valid(GameManager.player_node) else (_sp.get_tree().get_first_node_in_group("player") as Node3D)

	if in_car:
		var car := GameManager.current_car
		var car_speed_kmh := 0.0
		if car is RigidBody3D:
			car_speed_kmh = (car as RigidBody3D).linear_velocity.length() * 3.6
		if car_speed_kmh < 3.5:
			for cop_var in _sp.get_tree().get_nodes_in_group("police"):
				if cop_var is NpcPolice:
					var cop := cop_var as NpcPolice
					if is_instance_valid(cop) and not cop.is_dead and cop.global_position.distance_to(car.global_position) <= 4.5:
						cop_close = true
						break
	elif is_instance_valid(player):
		for cop_var in _sp.get_tree().get_nodes_in_group("police"):
			if cop_var is NpcPolice:
				var cop := cop_var as NpcPolice
				if is_instance_valid(cop) and not cop.is_dead and cop.global_position.distance_to(player.global_position) <= 3.2:
					cop_close = true
					break

	if cop_close:
		var prog := GameManager.arrest_progress + 0.42 * delta
		GameManager.set_arrest_progress(true, prog, "ЗАДЕРЖАНИЕ (НЕ СОПРОТИВЛЯЙТЕСЬ!)")
		if GameManager.arrest_progress >= 1.0:
			_sp.cleanup_all_chase_units()
			GameManager.arrest_player(500 * lvl)
	else:
		var prog := maxf(0.0, GameManager.arrest_progress - 0.25 * delta)
		if prog > 0.0:
			GameManager.set_arrest_progress(true, prog, "ЗАДЕРЖАНИЕ (НЕ СОПРОТИВЛЯЙТЕСЬ!)")
		else:
			GameManager.set_arrest_progress(false, 0.0)
