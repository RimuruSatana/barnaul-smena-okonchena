class_name NpcPedestrian
extends NpcBase
## Мирный прохожий: прогуливается, ждёт на остановках, общается, уворачивается от машин и убегает от опасности.

enum State { STROLL, PAUSE, BENCH_OR_STOP, CHAT, PHONE_CALL, DODGE, PANIC, GAWK_ACCIDENT, CALL_POLICE, FIGHT_BACK }

@export var behavior_role: String = "stroll" # "stroll", "park_bench", "chat_pair", "phone_call"
@export var street_face_dir: Vector3 = Vector3.ZERO

var _state: State = State.STROLL
var _home_pos: Vector3 = Vector3.ZERO
var _wander_target: Vector3 = Vector3.ZERO
var _state_timer: float = 0.0
var _danger_pos: Vector3 = Vector3.ZERO
var _dodge_dir: Vector3 = Vector3.RIGHT
var _flinch_timer: float = 0.0
var _bark_cooldown: float = 0.0
var _calm_face_dir: Vector3 = Vector3.FORWARD
var _env_check_timer: float = 0.0
var _temperament: String = "CAUTIOUS" # "CAUTIOUS", "WITNESS", "BRAVE"
var _witness_call_timer: float = 0.0
var _witness_reported: bool = false
var _fight_melee_cd: float = 0.0
var _fight_anim_timer: float = 0.0

const LOD_ANIM_DIST_SQ: float = 55.0 * 55.0
const LOD_SHADOW_DIST_SQ: float = 40.0 * 40.0
const LOD_MID_DIST_SQ: float = 80.0 * 80.0
const LOD_CULL_DIST_SQ: float = 115.0 * 115.0
var _lod_check_timer: float = 0.0
var _lod_tier: int = 0 # 0 = near (60Hz), 1 = mid (4Hz, no shadows), 2 = culled (hidden, 2Hz check)
var _mid_accum_delta: float = 0.0
var _ped_meshes: Array[MeshInstance3D] = []
var _ped_shadows_on: bool = true


func _resolve_character_model_id() -> String:
	if character_model_id != "":
		return character_model_id
	return "civilian_f" if randf() < 0.48 else "civilian_m"


func _on_npc_ready() -> void:
	if not is_in_group("pedestrians"):
		add_to_group("pedestrians")
	_home_pos = global_position
	_calm_face_dir = _compute_calm_face_dir()
	_lod_check_timer = randf_range(0.0, 0.35)

	# Распределяем живые темпераменты (на Потоке и в Промзоне больше «смелых» местных!)
	var brave_chance := 0.24 if (_home_pos.z < -300.0) else 0.13
	var roll_t := randf()
	if roll_t < brave_chance:
		_temperament = "BRAVE"
	elif roll_t < brave_chance + 0.22:
		_temperament = "WITNESS"
	else:
		_temperament = "CAUTIOUS"

	var jacket_palette := [
		Color(0.24, 0.30, 0.38), Color(0.45, 0.20, 0.18),
		Color(0.28, 0.35, 0.24), Color(0.55, 0.44, 0.26),
		Color(0.22, 0.22, 0.25), Color(0.38, 0.25, 0.36),
	]
	var pants_palette := [
		Color(0.14, 0.16, 0.22), Color(0.18, 0.18, 0.18), Color(0.22, 0.20, 0.17)
	]
	jacket_color = jacket_palette[randi() % jacket_palette.size()]
	pants_color = pants_palette[randi() % pants_palette.size()]
	if randf() < 0.45:
		hat_style = "ushanka" if randf() < 0.5 else "cap"

	_ped_meshes.clear()
	for child in _get_all_descendants(_visual_root):
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			apply_appearance_to_mesh(mi)
			_ped_meshes.append(mi)

	GameManager.crime_committed.connect(_on_crime_committed)
	_enter_role_default_state()


func _get_focus_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node.global_position
	return Vector3.ZERO


func _set_ped_shadows(enabled: bool) -> void:
	if _ped_shadows_on == enabled:
		return
	_ped_shadows_on = enabled
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi in _ped_meshes:
		if is_instance_valid(mi):
			mi.cast_shadow = mode


func _physics_process(delta: float) -> void:
	if GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	_lod_check_timer -= delta
	if _lod_check_timer <= 0.0:
		var dist_sq := global_position.distance_squared_to(_get_focus_pos())
		var anim_on := dist_sq <= LOD_ANIM_DIST_SQ
		if dist_sq > LOD_CULL_DIST_SQ:
			_lod_tier = 2
			_lod_check_timer = 0.55
			if visible:
				visible = false
			anim_on = false
		elif dist_sq > LOD_MID_DIST_SQ:
			_lod_tier = 1
			_lod_check_timer = 0.30
			if not visible:
				visible = true
			_set_ped_shadows(false)
		else:
			_lod_tier = 0
			_lod_check_timer = 0.25
			if not visible:
				visible = true
			_set_ped_shadows(dist_sq <= LOD_SHADOW_DIST_SQ)

		if _anim_ctrl != null and is_instance_valid(_anim_ctrl.anim_tree):
			if _anim_ctrl.anim_tree.active != anim_on:
				_anim_ctrl.anim_tree.active = anim_on
		if is_instance_valid(_anim_player) and _anim_player.active != anim_on:
			_anim_player.active = anim_on

	if _lod_tier == 2:
		return

	if _lod_tier == 1:
		_mid_accum_delta += delta
		if _mid_accum_delta < 0.06:
			return
		var step_delta := _mid_accum_delta
		_mid_accum_delta = 0.0
		super._physics_process(step_delta)
		return

	super._physics_process(delta)


func _compute_calm_face_dir() -> Vector3:
	if street_face_dir.length_squared() > 0.01:
		var flat := Vector3(street_face_dir.x, 0.0, street_face_dir.z)
		if flat.length_squared() > 0.01:
			return flat.normalized()
	var road_ang := deg_to_rad(BarnaulMapLayout.get_nearest_road_direction(Vector2(_home_pos.x, _home_pos.z)))
	return Vector3(-cos(road_ang), 0.0, sin(road_ang)).normalized()


func _enter_role_default_state() -> void:
	match behavior_role:
		"park_bench":
			_state = State.BENCH_OR_STOP
			_state_timer = randf_range(7.0, 14.0)
		"phone_call":
			_state = State.PHONE_CALL
			_state_timer = randf_range(8.0, 15.0)
		"chat_pair":
			if _find_nearby_pedestrian(3.5) != null:
				_state = State.CHAT
				_state_timer = randf_range(6.0, 11.0)
			else:
				_state = State.STROLL
				_pick_new_wander_target()
		_:
			_state = State.STROLL
			_pick_new_wander_target()


func _pick_new_wander_target() -> void:
	var max_r := 4.5 if behavior_role in ["park_bench", "chat_pair"] else 9.0
	var min_r := 1.8 if behavior_role in ["park_bench", "chat_pair"] else 3.5
	# Выбираем точку строго на безопасном тротуаре вдали от проезжей части и перекрёстков
	for _attempt in range(8):
		var angle := randf() * TAU
		var dist := randf_range(min_r, max_r)
		var cand := _home_pos + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		var mid := (_home_pos + cand) * 0.5
		if not _is_on_roadway(cand) and not _is_on_roadway(mid):
			_wander_target = cand
			_state_timer = randf_range(5.0, 10.0)
			return
	_wander_target = _home_pos
	_state_timer = randf_range(5.0, 9.0)


func _is_on_roadway(pt: Vector3) -> bool:
	var p2 := Vector2(pt.x, pt.z)
	if BarnaulMapLayout.is_on_roadway(p2, 1.8):
		return true
	if BarnaulMapLayout.is_in_ob_river(p2):
		return true
	return false


func _on_crime_committed(sev: int, pos: Vector3, _desc: String) -> void:
	# Реагируем паникой только на серьёзные преступления (выстрелы/взрывы/убийства) вблизи и в зоне видимости
	if sev >= 2 and global_position.distance_squared_to(pos) <= 24.0 * 24.0:
		notify_danger(pos)


func notify_danger(pos: Vector3) -> void:
	if is_dead:
		return
	if global_position.distance_to(pos) <= 24.0:
		if _temperament == "WITNESS" and not _witness_reported and global_position.distance_to(pos) > 8.5:
			_danger_pos = pos
			_state = State.CALL_POLICE
			_witness_call_timer = 4.2
			_state_timer = 5.5
			if _bark_cooldown <= 0.0:
				_bark_cooldown = 7.0
				_play_bark("pedestrian_panic", global_position)
			return
		if _state != State.PANIC and _flinch_timer <= 0.0:
			_flinch_timer = 0.45
		_danger_pos = pos
		_state = State.PANIC
		_state_timer = 8.5
		if _bark_cooldown <= 0.0:
			_bark_cooldown = 7.0
			_play_bark("pedestrian_panic", global_position)


func _has_los_to_point(target_pt: Vector3) -> bool:
	var space := get_world_3d().direct_space_state if (is_inside_tree() and get_world_3d() != null) else null
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0.0, 1.5, 0.0), target_pt + Vector3(0.0, 1.2, 0.0), 1)
	q.exclude = [get_rid()]
	return space.intersect_ray(q).is_empty()


func notify_accident(pos: Vector3) -> void:
	if is_dead or _state == State.PANIC:
		return
	if global_position.distance_to(pos) <= 14.0:
		_danger_pos = pos
		_state = State.GAWK_ACCIDENT
		_state_timer = randf_range(3.0, 5.0)


func _check_weapon_and_siren_reactions(delta: float) -> void:
	_env_check_timer -= delta
	if _env_check_timer > 0.0 or _state == State.PANIC:
		return
	_env_check_timer = 0.45

	# 1. Адекватная реакция на оружие игрока:
	# - Если игрок в трамвае или машине — прохожие вообще не паникуют!
	# - Если игрок просто держит ствол опущенным — прохожий НЕ орёт «Полиция!», а лишь настораживается.
	# - Паника ТОЛЬКО если игрок реально целится в пределах 14м и в прямой видимости (LOS)!
	var player := GameManager.player_node
	if is_instance_valid(player) and not GameManager.in_cutscene and GameManager.current_weapon_id != "fists":
		if not bool(player.get("is_in_car")):
			var ppos: Vector3 = (player as Node3D).global_position
			var dist := global_position.distance_to(ppos)
			var aiming := Input.is_action_pressed("aim")
			if aiming and dist <= 14.0 and _has_los_to_point(ppos):
				_flinch_timer = 0.65
				_danger_pos = ppos
				_state = State.PANIC
				_state_timer = 7.5
				if _bark_cooldown <= 0.0:
					_bark_cooldown = 7.5
					_play_bark("pedestrian_panic", global_position)
				return
			elif dist <= 6.0 and _state == State.STROLL and _has_los_to_point(ppos):
				# Насторожился, но не орёт и не бежит сломя голову
				_danger_pos = ppos
				_state = State.GAWK_ACCIDENT
				_state_timer = 2.0
				return

	# 2. Реакция на приближающийся транспорт (O(1) из многопоточного кэша CityPopulationManager!)
	if _state != State.DODGE:
		var pop_mgr := get_tree().get_first_node_in_group("city_population")
		if pop_mgr != null:
			var threat: Dictionary = {}
			if pop_mgr.has_method("get_ped_threat_cached") and int(pop_mgr.get("completed_mt_jobs")) > 0:
				threat = pop_mgr.call("get_ped_threat_cached", get_instance_id())
			elif pop_mgr.has_method("get_nearest_threat_vehicle"):
				threat = pop_mgr.call("get_nearest_threat_vehicle", global_position, 7.0)
			if not threat.is_empty():
				_trigger_dodge(threat["pos"] as Vector3, threat["vel"] as Vector3, 0.5)
				return


func _is_raining() -> bool:
	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null:
		if wm.has_method("is_raining"):
			return bool(wm.call("is_raining"))
		var r_var: Variant = wm.get("rain_intensity")
		if typeof(r_var) == TYPE_FLOAT:
			return float(r_var) > 0.25
	return false


func _get_vehicle_velocity(node: Node3D) -> Vector3:
	if node is RigidBody3D:
		return (node as RigidBody3D).linear_velocity
	if node is TrafficCar:
		var tc := node as TrafficCar
		return -tc.global_transform.basis.z * tc.current_speed
	var parent := node.get_parent()
	if parent is TrafficCar:
		var tc := parent as TrafficCar
		return -tc.global_transform.basis.z * tc.current_speed
	return Vector3.ZERO


func on_car_nearby_or_horn(source_pos: Vector3, urgency: float = 1.0) -> void:
	if is_dead or _state == State.PANIC:
		return
	var car_vel := Vector3.ZERO
	var best_d_sq := 16.0
	for group_name: String in ["vehicles", "traffic"]:
		for v in get_tree().get_nodes_in_group(group_name):
			if is_instance_valid(v) and v is Node3D:
				var n3 := v as Node3D
				var d_sq := n3.global_position.distance_squared_to(source_pos)
				if d_sq < best_d_sq:
					var vel := _get_vehicle_velocity(n3)
					if vel.length_squared() > 0.01 or best_d_sq == 16.0:
						best_d_sq = d_sq
						car_vel = vel
	_trigger_dodge(source_pos, car_vel, urgency)


func _trigger_dodge(source_pos: Vector3, vehicle_vel: Vector3, urgency: float) -> void:
	var away := global_position - source_pos
	away.y = 0.0
	if away.length_squared() < 0.001:
		away = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	var away_dir := away.normalized()

	var vel_flat := Vector3(vehicle_vel.x, 0.0, vehicle_vel.z)
	if vel_flat.length_squared() > 0.25:
		var vel_dir := vel_flat.normalized()
		var perp := Vector3(-vel_dir.z, 0.0, vel_dir.x)
		if perp.dot(away_dir) < 0.0:
			perp = -perp
		_dodge_dir = (perp + away_dir * 0.35).normalized()
	else:
		var perp := Vector3(-away_dir.z, 0.0, away_dir.x)
		if randf() < 0.5:
			perp = -perp
		_dodge_dir = (perp * 0.75 + away_dir * 0.65).normalized()

	_state = State.DODGE
	_state_timer = 1.15
	# При обычном уклонении от машины НЕ орём «Помогите, стреляют!» — просто спокойно отходим в сторону


func _check_incoming_vehicles() -> void:
	if _state == State.DODGE or _state == State.PANIC or _flinch_timer > 0.0:
		return
	for group_name: String in ["vehicles", "traffic"]:
		for v in get_tree().get_nodes_in_group(group_name):
			if not is_instance_valid(v) or not (v is Node3D):
				continue
			var car := v as Node3D
			var max_d := 6.8
			var to_ped := global_position - car.global_position
			to_ped.y = 0.0
			var d_sq := to_ped.length_squared()
			if d_sq > max_d * max_d or d_sq < 0.16:
				continue
			var vel := _get_vehicle_velocity(car)
			vel.y = 0.0
			var spd := vel.length()
			if spd > 5.5:
				var vdir := vel / spd
				var fwd_d := to_ped.dot(vdir)
				var lat_d := absf(to_ped.dot(Vector3(-vdir.z, 0.0, vdir.x)))
				# Отпрыгиваем ТОЛЬКО если транспорт реально едет прямо на нас (боковой зазор < 2.0м)!
				if fwd_d > 0.8 and fwd_d < max_d and lat_d < 2.0:
					_trigger_dodge(car.global_position, vel, 0.5)
					return


func _find_nearby_pedestrian(max_dist: float) -> Node3D:
	var best: Node3D = null
	var best_d_sq := max_dist * max_dist
	for p in get_tree().get_nodes_in_group("pedestrians"):
		if p == self or not is_instance_valid(p) or not (p is Node3D):
			continue
		if bool(p.get("is_dead")):
			continue
		var d_sq := global_position.distance_squared_to((p as Node3D).global_position)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best = p as Node3D
	return best


func _on_damaged(from_pos: Vector3) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var hit_by_melee_player := is_instance_valid(player) and from_pos.distance_to(player.global_position) < 4.5 and GameManager.current_weapon_id == "fists" and not is_instance_valid(GameManager.current_car)
	if _temperament == "BRAVE" and hit_by_melee_player and hp > max_hp * 0.28:
		_danger_pos = from_pos
		_state = State.FIGHT_BACK
		_state_timer = 14.0
		if _bark_cooldown <= 0.0:
			_bark_cooldown = 5.0
			_play_bark("enemy_taunt", global_position)
	else:
		notify_danger(from_pos)
	if is_instance_valid(player) and from_pos.distance_to(player.global_position) < 4.5:
		GameManager.add_wanted_heat(30.0, 2, global_position, "Нападение на прохожего")


func _on_died() -> void:
	if is_instance_valid(GameManager.player_node) and global_position.distance_to(GameManager.player_node.global_position) < 55.0:
		GameManager.mark_lethal_crime()
		GameManager.add_wanted_heat(55.0, 3, global_position, "Убийство гражданина")


func _pick_safe_flee_dir(away_raw: Vector3) -> Vector3:
	var base := Vector3(away_raw.x, 0.0, away_raw.z)
	if base.length_squared() < 0.01:
		base = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	base = base.normalized()
	var space := get_world_3d().direct_space_state if (is_inside_tree() and get_world_3d() != null) else null
	if space == null:
		return base
	var orig := global_position + Vector3(0.0, 1.0, 0.0)
	for ang in [0.0, 0.65, -0.65, 1.25, -1.25]:
		var cand := base.rotated(Vector3.UP, ang)
		var q := PhysicsRayQueryParameters3D.create(orig, orig + cand * 7.5, 1)
		q.exclude = [get_rid()]
		if space.intersect_ray(q).is_empty():
			return cand
	return base


func _npc_physics(delta: float) -> void:
	if _bark_cooldown > 0.0:
		_bark_cooldown -= delta
	if _fight_melee_cd > 0.0:
		_fight_melee_cd = maxf(0.0, _fight_melee_cd - delta)
	if _fight_anim_timer > 0.0:
		_fight_anim_timer = maxf(0.0, _fight_anim_timer - delta)

	if _hit_react_timer > 0.0:
		stop_moving(delta)
		play_anim("Hit_React")
		return

	_check_incoming_vehicles()
	_check_weapon_and_siren_reactions(delta)
	_state_timer -= delta

	match _state:
		State.PANIC:
			if _flinch_timer > 0.0:
				_flinch_timer -= delta
				stop_moving(delta)
				face_direction(_danger_pos - global_position, delta)
				play_anim("Hands_Up")
				return
			var safe_dir := _pick_safe_flee_dir(global_position - _danger_pos)
			var flee_target := global_position + safe_dir * 16.0
			steer_towards(flee_target, run_speed, delta)
			play_anim("Panic_Flee")
			if _state_timer <= 0.0:
				_enter_role_default_state()
		State.CALL_POLICE:
			var dist_d := global_position.distance_to(_danger_pos)
			if dist_d < 11.5:
				var safe_dir := _pick_safe_flee_dir(global_position - _danger_pos)
				steer_towards(global_position + safe_dir * 12.0, run_speed * 0.9, delta)
				play_anim("Run")
			else:
				stop_moving(delta)
				face_direction(_danger_pos - global_position, delta)
				play_anim("Phone_Call")
				_witness_call_timer -= delta
				if _witness_call_timer <= 0.0 and not _witness_reported:
					_witness_reported = true
					GameManager.add_wanted_heat(25.0, 2, _danger_pos, "Свидетель вызвал полицию (112)!")
					_state = State.PANIC
					_state_timer = 7.0
			if _state_timer <= 0.0:
				_enter_role_default_state()
		State.FIGHT_BACK:
			var player := get_tree().get_first_node_in_group("player") as Node3D
			if not is_instance_valid(player) or is_instance_valid(GameManager.current_car) or GameManager.current_weapon_id != "fists" or _state_timer <= 0.0:
				_state = State.PANIC
				_state_timer = 7.0
				return
			var to_p := player.global_position - global_position
			var dist_p := to_p.length()
			if dist_p > 18.0:
				_enter_role_default_state()
				return
			if dist_p > 1.85:
				steer_towards(player.global_position, run_speed * 0.88, delta)
				play_anim("Melee_Swing" if _fight_anim_timer > 0.0 else "Run")
			else:
				stop_moving(delta)
				face_direction(to_p, delta)
				play_anim("Melee_Swing" if _fight_anim_timer > 0.0 else "Idle_CombatReady")
				if _fight_melee_cd <= 0.0:
					_fight_melee_cd = 1.25
					_fight_anim_timer = 0.42
					_play_sfx("punch", global_position)
					if player.has_method("take_damage"):
						var hd := Vector3(to_p.x, 0.0, to_p.z).normalized() if to_p.length_squared() > 0.01 else Vector3.FORWARD
						player.call("take_damage", 6.0, global_position, hd)
		State.GAWK_ACCIDENT:
			stop_moving(delta)
			face_direction(_danger_pos - global_position, delta)
			play_anim("Talk_Gesture")
			if _state_timer <= 0.0:
				_enter_role_default_state()
		State.PHONE_CALL:
			stop_moving(delta)
			face_direction(_calm_face_dir, delta)
			play_anim("Phone_Call")
			if _state_timer <= 0.0:
				if randf() < 0.65:
					_state_timer = randf_range(6.0, 12.0)
				else:
					_state = State.STROLL
					_pick_new_wander_target()
		State.DODGE:
			var dodge_target := global_position + _dodge_dir * 6.0
			steer_towards(dodge_target, run_speed, delta)
			play_anim("Panic_Flee")
			if _state_timer <= 0.0:
				_enter_role_default_state()
		State.BENCH_OR_STOP:
			stop_moving(delta)
			face_direction(_calm_face_dir, delta)
			play_anim("Idle")
			if _state_timer <= 0.0:
				if randf() < 0.7:
					_state_timer = randf_range(6.0, 12.0)
				else:
					_state = State.STROLL
					_pick_new_wander_target()
		State.CHAT:
			stop_moving(delta)
			var partner := _find_nearby_pedestrian(3.5)
			if partner != null:
				face_direction(partner.global_position - global_position, delta)
				play_anim("Talk_Gesture")
			else:
				play_anim("Idle")
			if _state_timer <= 0.0:
				_state = State.STROLL
				_pick_new_wander_target()
		State.PAUSE:
			stop_moving(delta)
			play_anim("Idle")
			if _state_timer <= 0.0:
				if behavior_role == "chat_pair" and _find_nearby_pedestrian(3.5) != null:
					_state = State.CHAT
					_state_timer = randf_range(6.0, 10.0)
				elif behavior_role == "park_bench" and global_position.distance_to(_home_pos) < 4.0:
					_state = State.BENCH_OR_STOP
					_state_timer = randf_range(7.0, 13.0)
				else:
					_state = State.STROLL
					_pick_new_wander_target()
		State.STROLL:
			var dist := global_position.distance_to(_wander_target)
			if dist < 1.3 or _state_timer <= 0.0:
				if behavior_role == "chat_pair" and _find_nearby_pedestrian(3.5) != null:
					_state = State.CHAT
					_state_timer = randf_range(6.0, 11.0)
				elif behavior_role == "park_bench" and global_position.distance_to(_home_pos) < 5.0:
					_state = State.BENCH_OR_STOP
					_state_timer = randf_range(7.0, 14.0)
				else:
					_state = State.PAUSE
					_state_timer = randf_range(1.5, 4.0)
			else:
				var raining := _is_raining()
				steer_towards(_wander_target, walk_speed * (1.45 if raining else 1.0), delta)
				play_anim("Jog" if raining else "Walk")
