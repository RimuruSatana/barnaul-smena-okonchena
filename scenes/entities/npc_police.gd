class_name NpcPolice
extends NpcBase
## Сотрудник полиции (ДПС) или боец ОМОНа — преследование игрока при розыске.

@export var unit_type: String = "dps" # "dps" или "omon"

var _fire_timer: float = 0.9
var _baton_timer: float = 0.2
var _baton_anim_timer: float = 0.0
var _bark_cooldown: float = 0.0
var _disperse_target: Vector3 = Vector3.ZERO
var _search_patrol_target: Vector3 = Vector3.ZERO
var _search_patrol_timer: float = 0.0
var _clip_ammo: int = 8
var _reload_timer: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_timer: float = 1.8
var _personal_los_memory: float = 0.0
var _last_seen_target_pos: Vector3 = Vector3.ZERO
var _last_seen_target_vel: Vector3 = Vector3.ZERO
var _prev_seen_sample: Vector3 = Vector3.ZERO
var _cover_pos: Vector3 = Vector3.ZERO
var _has_cover_pos: bool = false
var _in_tactical_cover: bool = false
var _cover_search_cd: float = 0.0
var _cover_peek_timer: float = 0.0
var _cover_peeking: bool = true
var _cover_hide_timer: float = 0.0
var _burst_shots_left: int = 0
var cordon_post_active: bool = false
var cordon_post_pos: Vector3 = Vector3.ZERO
var cordon_look_dir: Vector3 = Vector3.FORWARD


func _resolve_character_model_id() -> String:
	if character_model_id != "":
		return character_model_id
	return "omon" if unit_type == "omon" else "dps"


func _on_npc_ready() -> void:
	if not is_in_group("police"):
		add_to_group("police")

	if unit_type == "omon":
		max_hp = 420.0
		hp = 420.0
		equipped_weapon = "aksu"
		jacket_color = Color(0.08, 0.09, 0.12)
		pants_color = Color(0.07, 0.08, 0.10)
		shirt_color = Color(0.11, 0.12, 0.14)
		shoes_color = Color(0.05, 0.05, 0.06)
		hat_style = "helmet"
		accessory_style = "none"
		run_speed = 5.9
		if is_instance_valid(_visual_root):
			_visual_root.scale = Vector3(1.08, 1.07, 1.08)
	else:
		max_hp = 115.0
		hp = 115.0
		equipped_weapon = "pm"
		jacket_color = Color(0.11, 0.18, 0.36)
		pants_color = Color(0.09, 0.13, 0.25)
		shirt_color = Color(0.92, 0.93, 0.95)
		shoes_color = Color(0.08, 0.08, 0.09)
		hat_style = "cap"
		accessory_style = "dps_vest"
		run_speed = 5.6

	if not _using_blender_character_glb:
		for child in _get_all_descendants(_visual_root):
			if child is MeshInstance3D:
				apply_appearance_to_mesh(child as MeshInstance3D)
		_attach_hat()
		_attach_accessory()
	_attach_weapon(equipped_weapon)
	_clip_ammo = 24 if unit_type == "omon" else 8
	if is_instance_valid(_weapon_holder):
		_weapon_holder.visible = GameManager.wanted_level >= 3 or GameManager.police_armed_escalation


func _on_damaged(_from_pos: Vector3) -> void:
	GameManager.notify_armed_resistance(global_position, "Нападение на сотрудника полиции")
	_cover_hide_timer = 1.35
	if _bark_cooldown <= 0.0:
		_bark_cooldown = 4.5
		_play_bark("dps_wounded", global_position)


func _on_died() -> void:
	GameManager.mark_lethal_crime()
	var heat_gain := 85.0 if unit_type == "omon" else 68.0
	GameManager.add_wanted_heat(heat_gain, 4, global_position, "Убийство сотрудника полиции!")


func _npc_physics(delta: float) -> void:
	if GameManager.in_cutscene or GameManager.ui_modal_open:
		stop_moving(delta)
		return
	if _bark_cooldown > 0.0:
		_bark_cooldown -= delta
	if _baton_anim_timer > 0.0:
		_baton_anim_timer = maxf(0.0, _baton_anim_timer - delta)

	var lethal_mode := GameManager.wanted_level >= 3 or GameManager.police_armed_escalation
	if is_instance_valid(_weapon_holder):
		_weapon_holder.visible = lethal_mode

	if _hit_react_timer > 0.0:
		stop_moving(delta)
		play_anim("Hit_React")
		return

	if GameManager.wanted_level <= 0:
		if is_instance_valid(_weapon_holder):
			_weapon_holder.visible = false
		_update_disperse(delta)
		return

	_disperse_target = Vector3.ZERO
	var target := _get_target_node()
	if target == null:
		stop_moving(delta)
		play_anim("Idle")
		return

	var in_stealth_phase := (GameManager.wanted_phase == GameManager.WantedPhase.ACTIVE_SEARCH or GameManager.wanted_phase == GameManager.WantedPhase.LOCKDOWN_PATROL)
	var raw_los := has_line_of_sight_to_player()
	var sees := raw_los and not in_stealth_phase
	var coord := TacticalAICoordinator.get_or_create(get_tree())
	var squad_role := coord.get_unit_role(get_instance_id(), "police") if coord != null else "PUSHER"
	var flank_bias := coord.get_flank_bias_for_role(squad_role) if coord != null else 0.0

	var pursuit_pos: Vector3
	var pushing_corner := false
	if sees:
		if _prev_seen_sample != Vector3.ZERO and delta > 0.0001:
			var v := (target.global_position - _prev_seen_sample) / delta
			v.y = 0.0
			_last_seen_target_vel = _last_seen_target_vel.lerp(v.limit_length(10.0), clampf(delta * 5.0, 0.0, 1.0))
		_prev_seen_sample = target.global_position
		_last_seen_target_pos = target.global_position
		_personal_los_memory = 5.2
		pursuit_pos = target.global_position
		_search_patrol_target = Vector3.ZERO
		if coord != null:
			coord.report_sighting("police", target.global_position, _last_seen_target_vel)
	elif in_stealth_phase and raw_los and GameManager.detection_active and global_position.distance_to(target.global_position) < 34.0:
		# Офицер заметил подозрительного человека — поворачивается и подходит проверить (пока заполняется шкала опознания!)
		pursuit_pos = target.global_position
		pushing_corner = false
		face_direction(target.global_position - global_position, delta)
	elif in_stealth_phase and cordon_post_active:
		# Постовой на кордоне/блокпосте: стоит на посту и осматривает подъезжающий транспорт (не разбегается!)
		var d_post := global_position.distance_to(cordon_post_pos)
		if d_post > 2.2:
			steer_towards(cordon_post_pos, walk_speed, delta)
			play_anim("Walk")
		else:
			stop_moving(delta)
			face_direction(cordon_look_dir, delta)
			play_anim("Idle")
		return
	elif _personal_los_memory > 0.0 and not in_stealth_phase:
		_personal_los_memory = maxf(0.0, _personal_los_memory - delta)
		pursuit_pos = _last_seen_target_pos + _last_seen_target_vel * 1.15
		pushing_corner = true
		if global_position.distance_to(pursuit_pos) < 2.6:
			_personal_los_memory = 0.0
			pushing_corner = false
	else:
		_prev_seen_sample = Vector3.ZERO
		var shared := (coord.get_shared_intel("police") if (coord != null and not in_stealth_phase) else {})
		if not shared.is_empty():
			pursuit_pos = (shared["pos"] as Vector3) + (shared["vel"] as Vector3) * 0.9
			pushing_corner = true
		else:
			var zone_center := GameManager.lockdown_zone_center if GameManager.lockdown_zone_active else (GameManager.search_zone_center if GameManager.search_zone_active else GameManager.last_known_crime_pos)
			if zone_center == Vector3.ZERO:
				stop_moving(delta)
				play_anim("Idle")
				return
			var zone_r := GameManager.lockdown_zone_radius if GameManager.lockdown_zone_active else (GameManager.search_zone_radius if GameManager.search_zone_active else 75.0)
			_search_patrol_timer -= delta
			if _search_patrol_target == Vector3.ZERO or global_position.distance_to(_search_patrol_target) < 4.5 or _search_patrol_timer <= 0.0:
				var ang := randf() * TAU
				var rad := randf_range(12.0, minf(zone_r * 0.78, 95.0))
				_search_patrol_target = zone_center + Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
				_search_patrol_timer = randf_range(6.0, 11.0)
			pursuit_pos = _search_patrol_target

	var dist := global_position.distance_to(target.global_position)

	if not lethal_mode:
		_npc_in_cover = false
		var close_dist := 3.6 if target == GameManager.current_car else 2.2
		if not sees or dist > close_dist:
			# Окружаем игрока с флангов по командной роли (не бежим толпой гуськом!)
			var approach_pt := pursuit_pos
			if sees and dist > 4.5 and dist < 24.0 and absf(flank_bias) > 0.1:
				var to_p_flat := Vector3(pursuit_pos.x - global_position.x, 0.0, pursuit_pos.z - global_position.z)
				if to_p_flat.length_squared() > 0.25:
					var right_p := Vector3(-to_p_flat.z, 0.0, to_p_flat.x).normalized()
					approach_pt = pursuit_pos + right_p * flank_bias * minf(dist * 0.42, 4.5)
			var move_spd := run_speed if (sees or pushing_corner) else (walk_speed * 1.35)
			steer_towards(approach_pt, move_spd, delta)
			play_anim("Run" if (sees or pushing_corner) else "Walk")
		else:
			stop_moving(delta)
			face_direction(target.global_position - global_position, delta)
			if _bark_cooldown <= 0.0:
				_bark_cooldown = 5.0
				_play_bark("police_shout", global_position)
			_baton_timer -= delta
			if _baton_timer <= 0.0:
				_baton_timer = 1.2
				_baton_anim_timer = 0.45
				_play_sfx("baton_hit", global_position)
				if GameManager.hp > 10.0:
					GameManager.damage_player(minf(4.5, GameManager.hp - 10.0), global_position)
				GameManager.set_stamina(maxf(0.0, GameManager.stamina - 8.0))
			if _baton_anim_timer > 0.0:
				play_anim("Melee_Swing")
			else:
				play_anim("Idle_CombatReady")
		return

	if _cover_hide_timer > 0.0:
		_cover_hide_timer -= delta
	if _cover_search_cd > 0.0:
		_cover_search_cd -= delta

	if _reload_timer > 0.0:
		_reload_timer -= delta
		_npc_aiming = false
		_npc_in_cover = _in_tactical_cover
		stop_moving(delta)
		play_anim("Cover_Idle_R" if _in_tactical_cover else "Idle")
		if _reload_timer <= 0.0:
			_clip_ammo = 24 if unit_type == "omon" else 8
		return

	# Тактический поиск укрытия для ДПС / ОМОНа (стены, углы, собственные патрульные машины!)
	if not _has_cover_pos and _cover_search_cd <= 0.0 and dist <= 34.0 and (squad_role != "PUSHER" or hp < max_hp * 0.55):
		_cover_search_cd = randf_range(3.0, 5.2)
		var pref_d := 13.0 if unit_type == "omon" else 17.5
		var found := find_tactical_cover_spot(target.global_position, "police", flank_bias, pref_d)
		if found != Vector3.ZERO:
			_cover_pos = found
			_has_cover_pos = true
			_in_tactical_cover = false

	if _has_cover_pos:
		var d_cover := global_position.distance_to(_cover_pos)
		if dist > 38.0 or (sees and dist < 5.5):
			_has_cover_pos = false
			_in_tactical_cover = false
			_npc_in_cover = false
			if coord != null:
				coord.release_cover(get_instance_id())
		elif d_cover > 1.35:
			_in_tactical_cover = false
			_npc_in_cover = false
			_npc_aiming = false
			steer_towards(_cover_pos, run_speed, delta)
			play_anim("Run")
			return
		else:
			_in_tactical_cover = true
			_npc_in_cover = true
			_cover_peek_timer -= delta
			if _cover_peek_timer <= 0.0:
				_cover_peeking = not _cover_peeking
				_cover_peek_timer = randf_range(1.6, 2.7) if _cover_peeking else randf_range(0.85, 1.45)
				if randf() < 0.24:
					_has_cover_pos = false
					_in_tactical_cover = false
					if coord != null:
						coord.release_cover(get_instance_id())
			if _cover_hide_timer > 0.0:
				_cover_peeking = false
			stop_moving(delta)
			var to_p_cov := target.global_position - global_position
			face_direction(to_p_cov, delta)
			_npc_aiming = _cover_peeking
			play_anim("Cover_Idle_R" if flank_bias >= 0.0 else "Cover_Idle_L")
			if not _cover_peeking:
				return
	else:
		_npc_in_cover = false
		var engage_dist := 18.0 if unit_type == "omon" else 15.5
		if not sees or dist > engage_dist:
			_npc_aiming = false
			var move_pt := pursuit_pos
			if sees and absf(flank_bias) > 0.1 and dist < 28.0:
				var to_f := Vector3(pursuit_pos.x - global_position.x, 0.0, pursuit_pos.z - global_position.z)
				if to_f.length_squared() > 0.25:
					move_pt = pursuit_pos + Vector3(-to_f.z, 0.0, to_f.x).normalized() * flank_bias * 6.5
			var move_spd := run_speed if (sees or pushing_corner) else (walk_speed * 1.45)
			steer_towards(move_pt, move_spd, delta)
			play_anim("Run" if (sees or pushing_corner) else "Walk")
		else:
			_npc_aiming = true
			var to_p := target.global_position - global_position
			var right := Vector3(-to_p.z, 0.0, to_p.x)
			right.y = 0.0
			right = right.normalized() if right.length_squared() > 0.001 else Vector3.RIGHT
			_strafe_timer -= delta
			if _strafe_timer <= 0.0:
				_strafe_timer = randf_range(1.4, 2.5)
				_strafe_dir = flank_bias if absf(flank_bias) > 0.1 else -_strafe_dir
			if _shoot_anim_timer > 0.0:
				stop_moving(delta)
				play_anim("Idle")
			else:
				steer_towards(global_position + right * _strafe_dir * 3.2, walk_speed * 0.90, delta)
				play_anim("Walk")
			face_direction(to_p, delta)

	_fire_timer -= delta
	var max_fire_dist := 40.0 if unit_type == "omon" else 34.0
	if sees and dist <= max_fire_dist and _fire_timer <= 0.0:
		if _clip_ammo <= 0:
			_reload_timer = 1.85 if unit_type == "omon" else 1.50
			_cover_peeking = false
			play_npc_reload_vfx(_reload_timer)
			if _bark_cooldown <= 0.0:
				_bark_cooldown = 5.0
				_play_bark("dps_reload", global_position)
			return
		_clip_ammo -= 1
		var to_p := target.global_position - global_position
		face_direction(to_p, delta)
		if _bark_cooldown <= 0.0:
			_bark_cooldown = 6.0
			_play_bark("police_shout", global_position)
		if unit_type == "omon":
			# ОМОН ведёт кинематографичный подавляющий огонь короткими очередями по 3 патрона!
			if _burst_shots_left <= 0:
				_burst_shots_left = 3
			_burst_shots_left -= 1
			_fire_timer = 0.14 if _burst_shots_left > 0 else randf_range(0.55, 0.95)
			shoot_at(target.global_position + Vector3(0, 1.2, 0), 0.068, 7.5)
		else:
			_fire_timer = randf_range(0.62, 1.05)
			shoot_at(target.global_position + Vector3(0, 1.2, 0), 0.075, 6.5)


func _update_disperse(delta: float) -> void:
	var target := _get_target_node()
	if _disperse_target == Vector3.ZERO or global_position.distance_to(_disperse_target) < 6.0:
		var away_dir := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
		if target != null:
			var from_p := global_position - target.global_position
			from_p.y = 0.0
			if from_p.length_squared() > 0.25:
				away_dir = from_p.normalized().rotated(Vector3.UP, randf_range(-0.45, 0.45))
		if away_dir.length_squared() < 0.01:
			away_dir = Vector3.FORWARD
		_disperse_target = global_position + away_dir.normalized() * 190.0
		_disperse_target.x = clampf(_disperse_target.x, -760.0, 760.0)
		_disperse_target.z = clampf(_disperse_target.z, -760.0, 620.0)

	steer_towards(_disperse_target, walk_speed, delta)
	play_anim("Walk")

	if target != null:
		var dist := global_position.distance_to(target.global_position)
		if dist > 140.0:
			var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
			var off_screen := (cam == null) or (not cam.is_position_in_frustum(global_position + Vector3(0.0, 1.0, 0.0)))
			if off_screen or dist > 260.0:
				queue_free()


func has_line_of_sight_to_player() -> bool:
	if is_dead:
		return false
	var target := _get_target_node()
	if target == null:
		return false
	var dist := global_position.distance_to(target.global_position)
	if dist > 84.0:
		return false
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 1.65, 0)
	var to := target.global_position + Vector3(0, 1.25, 0)
	# Проверяем только геометрию мира (маска 1 — стены/дома), чтобы другие NPC/машины не слепили офицера
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	return hit.is_empty()


func _get_target_node() -> Node3D:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car
	return get_tree().get_first_node_in_group("player") as Node3D
