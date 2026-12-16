class_name NpcEnemy
extends NpcBase
## Вооружённый противник: гопники, охрана или босс Силикон.

@export var enemy_type: String = "bandit"
@export var boss_silikon: bool = false
@export var aggro_range: float = 26.0
@export var drop_cash_min: int = 150
@export var drop_cash_max: int = 400
@export var patrol_radius: float = 8.0

var _home_pos: Vector3 = Vector3.ZERO
var _patrol_target: Vector3 = Vector3.ZERO
var _aggro: bool = false
var _fire_timer: float = 0.8
var _strafe_dir: float = 1.0
var _strafe_timer: float = 2.0
var _patrol_wait: float = 0.0
var _bark_cooldown: float = 0.0
var _hold_fire_timer: float = 0.0
var _lateral_check_timer: float = 0.0
var _strafe_speed_mult: float = 0.85
var _melee_cooldown: float = 0.45
var _melee_anim_timer: float = 0.0
var _clip_ammo: int = 8
var _reload_timer: float = 0.0
var _cover_hide_timer: float = 0.0
var _cover_pos: Vector3 = Vector3.ZERO
var _has_cover_pos: bool = false
var _in_tactical_cover: bool = false
var _cover_search_cd: float = 0.0
var _cover_peek_timer: float = 0.0
var _cover_peeking: bool = true
var _last_known_player_pos: Vector3 = Vector3.ZERO
var _lkp_memory_timer: float = 0.0


func _resolve_character_model_id() -> String:
	if character_model_id != "":
		return character_model_id
	if boss_silikon or enemy_type == "boss_silikon" or enemy_type == "silikon":
		return "silikon"
	if enemy_type == "khrom" or enemy_type == "boss_khrom":
		return "khrom"
	if enemy_type == "shchukin_suit":
		return "shchukin_suit"
	if enemy_type == "shchukin_uniform":
		return "shchukin_uniform"
	if enemy_type in ["guard", "security", "elite"]:
		return "guard"
	return "bandit"


func _on_npc_ready() -> void:
	if not is_in_group("enemies"):
		add_to_group("enemies")
	_home_pos = global_position
	_patrol_target = _home_pos

	var has_custom_hp := not is_equal_approx(max_hp, 100.0) and max_hp > 0.0
	if boss_silikon or enemy_type == "boss_silikon":
		boss_silikon = true
		if not has_custom_hp:
			max_hp = 420.0
		hp = max_hp
		equipped_weapon = "aksu"
		jacket_color = Color(0.08, 0.08, 0.10)
		pants_color = Color(0.09, 0.09, 0.10)
		accessory_style = "glasses"
		aggro_range = 34.0
		drop_cash_min = 1200
		drop_cash_max = 1800
	elif enemy_type == "elite":
		# 4. Элитная охрана Силикона (тёмное пальто/разгрузка + очки + АКС-74У)
		if not has_custom_hp:
			max_hp = 165.0
		hp = max_hp
		if equipped_weapon == "pm" or equipped_weapon == "none":
			equipped_weapon = "aksu"
		jacket_color = Color(0.10, 0.11, 0.13)
		pants_color = Color(0.08, 0.08, 0.10)
		accessory_style = "glasses"
	elif enemy_type == "guard" or enemy_type == "security":
		# 3. Охрана магазинов / ЧОП (форма охранника + кепка)
		if not has_custom_hp:
			max_hp = 135.0
		hp = max_hp
		jacket_color = Color(0.14, 0.19, 0.28)
		pants_color = Color(0.10, 0.12, 0.16)
		hat_style = "cap"
	elif enemy_type == "collector":
		# 1. Коллекторы / Шпана (спортивный костюм / олимпийка + шапка/кепка)
		if not has_custom_hp:
			max_hp = 95.0
		hp = max_hp
		jacket_color = Color(0.18, 0.24, 0.38)
		pants_color = Color(0.11, 0.12, 0.15)
		hat_style = "ushanka" if randf() < 0.4 else "cap"
	else:
		# 2. Бойцы Силикона (кожаные куртки / тёмные пуховики + очки)
		if not has_custom_hp:
			max_hp = 115.0
		hp = max_hp
		jacket_color = Color(0.12, 0.11, 0.12)
		pants_color = Color(0.10, 0.10, 0.12)
		accessory_style = "glasses" if randf() < 0.6 else "none"
		hat_style = "cap" if randf() < 0.35 else "none"

	_clip_ammo = 24 if equipped_weapon == "aksu" else (2 if equipped_weapon == "shotgun" else 8)

	if not _using_blender_character_glb:
		for child in _get_all_descendants(_visual_root):
			if child is MeshInstance3D:
				apply_appearance_to_mesh(child as MeshInstance3D)
		_attach_hat()
		_attach_accessory()
	_attach_weapon(equipped_weapon)


func _combat_bark(line: String, sfx_id: String = "enemy_taunt") -> void:
	if _bark_cooldown > 0.0:
		return
	_bark_cooldown = randf_range(4.2, 6.5)
	_play_bark(sfx_id, global_position)
	if is_instance_valid(GameManager.player_node) and global_position.distance_to(GameManager.player_node.global_position) <= 26.0:
		var vm := get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_signal("subtitle_requested"):
			vm.emit_signal("subtitle_requested", "Боец", line, 2.2)


func _on_damaged(_from_pos: Vector3) -> void:
	_aggro = true
	_cover_hide_timer = 1.4
	_combat_bark("Ай, задел гад!", "combat_hurt")


func _npc_physics(delta: float) -> void:
	if GameManager.in_cutscene or GameManager.ui_modal_open:
		stop_moving(delta)
		return
	if _bark_cooldown > 0.0:
		_bark_cooldown -= delta
	if _melee_cooldown > 0.0:
		_melee_cooldown = maxf(0.0, _melee_cooldown - delta)
	if _melee_anim_timer > 0.0:
		_melee_anim_timer = maxf(0.0, _melee_anim_timer - delta)

	if _hit_react_timer > 0.0:
		stop_moving(delta)
		play_anim("Hit_React")
		return

	var target := _get_target_player_node()
	if target == null:
		_process_idle_patrol(delta)
		return

	var dist := global_position.distance_to(target.global_position)
	var coord := TacticalAICoordinator.get_or_create(get_tree())
	if not _aggro:
		var shared_e := coord.get_shared_intel("enemies") if coord != null else {}
		var alert_by_squad := (not shared_e.is_empty()) and global_position.distance_to(shared_e["pos"] as Vector3) <= aggro_range * 1.1
		if (dist <= aggro_range and _has_los(target)) or alert_by_squad:
			_aggro = true
			if coord != null:
				coord.report_sighting("enemies", target.global_position)
			if _bark_cooldown <= 0.0:
				_bark_cooldown = 5.0
				_play_bark("enemy_taunt", global_position)
		else:
			_process_idle_patrol(delta)
			return
	elif coord != null and _has_los(target):
		coord.report_sighting("enemies", target.global_position)

	var to_target := (target.global_position - global_position)

	# Рукопашный бой (коллекторы / без огнестрельного оружия): спринт к игроку и удары вблизи
	if equipped_weapon == "none" or equipped_weapon == "fists" or equipped_weapon == "":
		if dist > 1.85:
			steer_towards(target.global_position, run_speed, delta)
			if _melee_anim_timer > 0.0:
				play_anim("Melee_Swing")
			else:
				play_anim("Run")
		else:
			stop_moving(delta)
			face_direction(to_target, delta)
			if _melee_anim_timer > 0.0:
				play_anim("Melee_Swing")
			else:
				play_anim("Idle")

		if dist <= 2.2 and _melee_cooldown <= 0.0:
			face_direction(to_target, delta)
			_melee_cooldown = 1.15
			_melee_anim_timer = 0.45
			if _current_anim == "Melee_Swing":
				_current_anim = ""
			play_anim("Melee_Swing")
			_play_sfx("punch", global_position)
			if target.has_method("take_damage"):
				var hit_dir := Vector3(to_target.x, 0.0, to_target.z)
				if hit_dir.length_squared() > 0.001:
					hit_dir = hit_dir.normalized()
				else:
					hit_dir = Vector3.FORWARD
				target.call("take_damage", 8.0, global_position, hit_dir)
		return

	if _reload_timer > 0.0:
		_reload_timer -= delta
		_npc_aiming = false
		_npc_in_cover = true
		stop_moving(delta)
		var r_anim := "Rifle_Reload" if equipped_weapon == "aksu" else ("Shotgun_Reload" if equipped_weapon == "shotgun" else "Pistol_Reload")
		if _anim_player != null and _anim_player.has_animation(r_anim):
			play_anim(r_anim)
		elif _anim_player != null and _anim_player.has_animation("Crouch_Idle"):
			play_anim("Crouch_Idle")
		else:
			play_anim("Idle")
		if _reload_timer <= 0.0:
			_clip_ammo = 24 if equipped_weapon == "aksu" else (2 if equipped_weapon == "shotgun" else 8)
		return

	# Реакция на недавний взрыв рядом: отскок/разрыв укрытия и паника на мгновение
	if coord != null and coord.has_method("get_nearby_explosion"):
		var blast_pos: Vector3 = coord.call("get_nearby_explosion", global_position, 2.0)
		if blast_pos != Vector3.ZERO:
			_has_cover_pos = false
			_in_tactical_cover = false
			_cover_hide_timer = 0.0
			var away_blast := global_position - blast_pos
			away_blast.y = 0.0
			if away_blast.length_squared() < 0.01:
				away_blast = Vector3.BACK
			steer_towards(global_position + away_blast.normalized() * 8.0, run_speed * 1.15, delta)
			play_anim("Run")
			return

	if _cover_hide_timer > 0.0:
		_cover_hide_timer -= delta
	if _cover_search_cd > 0.0:
		_cover_search_cd -= delta

	# Тактический поиск и занятие позиции/укрытия (за стеной, машиной или сбоку на фланге)
	if not _has_cover_pos and _cover_search_cd <= 0.0 and dist <= 32.0:
		_cover_search_cd = randf_range(3.5, 5.5)
		var found := _find_tactical_cover_spot(target.global_position)
		if found != Vector3.ZERO:
			_cover_pos = found
			_has_cover_pos = true
			_in_tactical_cover = false
			if _strafe_dir > 0.0:
				_combat_bark("Обхожу справа, занимаю точку!", "combat_flank_r")
			else:
				_combat_bark("Захожу слева в укрытие!", "combat_flank_l")

	if _has_cover_pos:
		var d_cover := global_position.distance_to(_cover_pos)
		if d_cover > 1.35:
			_in_tactical_cover = false
			if is_instance_valid(_visual_root):
				_visual_root.position.y = 0.0
				_visual_root.rotation.x = lerpf(_visual_root.rotation.x, 0.0, minf(1.0, 10.0 * delta))
			steer_towards(_cover_pos, run_speed, delta)
			play_anim("Run")
			if dist > 36.0:
				_has_cover_pos = false
			return
		else:
			_in_tactical_cover = true
			_cover_peek_timer -= delta
			if _cover_peek_timer <= 0.0:
				_cover_peeking = not _cover_peeking
				_cover_peek_timer = randf_range(1.6, 2.8) if _cover_peeking else randf_range(0.9, 1.6)
				if randf() < 0.25:
					_has_cover_pos = false # Периодически меняем позицию
			if _cover_hide_timer > 0.0:
				_cover_peeking = false
			stop_moving(delta)
			face_direction(to_target, delta)
			_npc_in_cover = true
			_npc_aiming = _cover_peeking
			if _cover_peeking:
				var peek_anim := "Cover_Peek_Fire_R" if _strafe_dir >= 0.0 else "Cover_Peek_Fire_L"
				play_anim(peek_anim if (_anim_player != null and _anim_player.has_animation(peek_anim)) else "Idle")
			else:
				var hide_anim := "Cover_Idle_R" if _strafe_dir >= 0.0 else "Cover_Idle_L"
				play_anim(hide_anim if (_anim_player != null and _anim_player.has_animation(hide_anim)) else "Crouch_Idle")
				return
	else:
		_npc_in_cover = false
		if is_instance_valid(_visual_root):
			_visual_root.position.y = 0.0
			_visual_root.rotation.x = lerpf(_visual_root.rotation.x, 0.0, minf(1.0, 10.0 * delta))

	# Огнестрельный бой (тактическое смещение к укрытию, память последней позиции LKP и фланги)
	var has_sight := _has_los(target)
	if has_sight:
		_last_known_player_pos = target.global_position
		_lkp_memory_timer = 8.0
	elif _lkp_memory_timer > 0.0:
		_lkp_memory_timer -= delta
	var my_role := coord.get_unit_role(get_instance_id(), "enemies") if coord != null else "SUPPRESSOR"
	var preferred_dist := 16.0
	var min_dist := 7.0
	if my_role == "ASSAULT_SHOTGUN" or equipped_weapon == "shotgun":
		preferred_dist = 8.5
		min_dist = 4.2
	elif my_role == "SUPPRESSOR_RIFLE":
		preferred_dist = 20.0
		min_dist = 10.0
	elif my_role == "PUSHER":
		preferred_dist = 11.5
		min_dist = 5.5
	var right := Vector3(-to_target.z, 0.0, to_target.x)
	right.y = 0.0
	if right.length_squared() > 0.001:
		right = right.normalized()
	else:
		right = Vector3.RIGHT

	if _hold_fire_timer > 0.0:
		_hold_fire_timer -= delta

	if not has_sight or dist > preferred_dist:
		if has_sight and _hold_fire_timer > 0.0 and dist <= preferred_dist + 4.5:
			_npc_aiming = true
			stop_moving(delta)
			face_direction(to_target, delta)
			play_anim("Idle")
		else:
			_npc_aiming = false
			var move_pt := target.global_position if has_sight else (_last_known_player_pos if _lkp_memory_timer > 0.0 and _last_known_player_pos != Vector3.ZERO else target.global_position)
			if has_sight and dist <= preferred_dist + 6.0:
				move_pt += right * _strafe_dir * 3.0
			steer_towards(move_pt, run_speed, delta)
			play_anim("Run")
	else:
		_npc_aiming = true
		if _hold_fire_timer > 0.0:
			stop_moving(delta)
			face_direction(to_target, delta)
			play_anim("Idle")
		else:
			_strafe_timer -= delta
			_lateral_check_timer -= delta
			if _strafe_timer <= 0.0:
				_strafe_timer = randf_range(1.1, 2.5)
				var new_dir := _pick_tactical_strafe_dir(right)
				if new_dir != _strafe_dir:
					_strafe_dir = new_dir
					if _strafe_dir > 0.0:
						_combat_bark("Обхожу справа!", "combat_flank_r")
					else:
						_combat_bark("Захожу слева!", "combat_flank_l")
				_strafe_speed_mult = randf_range(0.80, 1.08)
			elif _lateral_check_timer <= 0.0:
				_lateral_check_timer = 0.35
				if _ray_side_dist(right * _strafe_dir, 2.0) < 1.8:
					_strafe_dir = -_strafe_dir

			var strafe_pos := global_position + right * _strafe_dir * 3.6
			if dist < min_dist or _cover_hide_timer > 0.0:
				var away_xz := Vector3(-to_target.x, 0.0, -to_target.z)
				if away_xz.length_squared() > 0.001:
					strafe_pos += away_xz.normalized() * 2.8
			steer_towards(strafe_pos, walk_speed * _strafe_speed_mult, delta)
			face_direction(to_target, delta)
			play_anim("Walk")

	_fire_timer -= delta
	if _fire_timer <= 0.0 and has_sight and dist <= 32.0:
		if _clip_ammo <= 0:
			_reload_timer = 1.85 if equipped_weapon == "aksu" else (1.90 if equipped_weapon == "shotgun" else 1.50)
			_cover_hide_timer = _reload_timer + 0.15
			play_npc_reload_vfx(_reload_timer)
			_combat_bark("Пустой, перезаряжаюсь — прикройте!", "combat_reload")
			return
		_clip_ammo -= 1
		face_direction(to_target, delta)
		_hold_fire_timer = 0.26 if equipped_weapon == "aksu" else 0.36
		var dmg := 10.0
		var spread := 0.065
		if equipped_weapon == "aksu":
			dmg = 9.0 if not boss_silikon else 12.0
			spread = 0.055
			_fire_timer = randf_range(0.24, 0.42)
		elif equipped_weapon == "shotgun":
			dmg = 14.0
			spread = 0.09
			_fire_timer = randf_range(1.1, 1.6)
		else:
			_fire_timer = randf_range(0.65, 1.15)
		var aim_pt := target.global_position + Vector3(0.0, 1.25, 0.0)
		shoot_at(aim_pt, spread, dmg)


func _ray_side_dist(dir: Vector3, max_dist: float) -> float:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 1.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * max_dist, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return max_dist
	return from.distance_to(hit["position"] as Vector3)


func _pick_tactical_strafe_dir(right: Vector3) -> float:
	var d_right := _ray_side_dist(right, 6.5)
	var d_left := _ray_side_dist(-right, 6.5)
	if d_right < 2.2 and d_left >= 2.2:
		return -1.0
	if d_left < 2.2 and d_right >= 2.2:
		return 1.0
	# Предпочитаем сторону рядом с твёрдым укрытием (2.5..6.0м), если она свободна для маневра
	var right_cover := d_right >= 2.5 and d_right < 6.0
	var left_cover := d_left >= 2.5 and d_left < 6.0
	if right_cover and not left_cover and randf() < 0.7:
		return 1.0
	if left_cover and not right_cover and randf() < 0.7:
		return -1.0
	return -_strafe_dir if randf() < 0.65 else _strafe_dir


func _process_idle_patrol(delta: float) -> void:
	if _patrol_wait > 0.0:
		_patrol_wait -= delta
		stop_moving(delta)
		play_anim("Idle")
		return
	if global_position.distance_to(_patrol_target) < 1.2:
		_patrol_wait = randf_range(2.0, 4.5)
		var ang := randf() * TAU
		var d := randf_range(3.0, patrol_radius)
		_patrol_target = _home_pos + Vector3(cos(ang) * d, 0.0, sin(ang) * d)
	else:
		steer_towards(_patrol_target, walk_speed * 0.8, delta)
		play_anim("Walk")


func _get_target_player_node() -> Node3D:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	var prt := GameManager.partner_node as Node3D
	if is_instance_valid(prt) and int(prt.get("mode")) == 0 and not bool(prt.get("is_downed")):
		var dp := global_position.distance_to(prt.global_position)
		if dp <= 22.0 and (pl == null or dp < global_position.distance_to(pl.global_position) * 0.72):
			return prt
	return pl


func _find_tactical_cover_spot(target_pos: Vector3) -> Vector3:
	var coord := TacticalAICoordinator.get_or_create(get_tree())
	var role := coord.get_unit_role(get_instance_id(), "enemies") if coord != null else "SUPPRESSOR"
	var bias := coord.get_flank_bias_for_role(role) if coord != null else _strafe_dir
	var shared_spot := find_tactical_cover_spot(target_pos, "enemies", bias, 14.5)
	if shared_spot != Vector3.ZERO:
		return shared_spot
	var space := get_world_3d().direct_space_state
	if space == null:
		return Vector3.ZERO
	var to_t := target_pos - global_position
	to_t.y = 0.0
	if to_t.length_squared() < 1.0:
		return Vector3.ZERO
	var fwd := to_t.normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var origin := global_position + Vector3(0.0, 0.9, 0.0)
	var best_spot := Vector3.ZERO
	var best_score := -999.0
	# Ищем ближайшие стены/машины сбоку и чуть позади линии огня
	var scan_dirs: Array[Vector3] = [
		(right * 0.9 + fwd * 0.35).normalized(),
		(-right * 0.9 + fwd * 0.35).normalized(),
		right,
		-right,
		(right * 0.7 - fwd * 0.7).normalized(),
		(-right * 0.7 - fwd * 0.7).normalized(),
	]
	for d in scan_dirs:
		# Проверяем высоту груди (1.15м), чтобы гарантированно находить вертикальную стену или машину, а не землю/бордюр
		var chest_origin := global_position + Vector3(0.0, 1.15, 0.0)
		var q := PhysicsRayQueryParameters3D.create(chest_origin, chest_origin + d * 12.0, 1 | 4)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var raw_n: Vector3 = hit["normal"]
		if absf(raw_n.y) > 0.25:
			continue # Игнорируем землю, склоны и крыши!
		var n := Vector3(raw_n.x, 0.0, raw_n.z)
		if n.length_squared() < 0.05:
			continue
		var hit_pt: Vector3 = hit["position"]
		var cand := Vector3(hit_pt.x + n.normalized().x * 1.45, global_position.y, hit_pt.z + n.normalized().z * 1.45)
		var d_to_t := cand.distance_to(target_pos)
		if d_to_t < 6.0 or d_to_t > 26.0:
			continue
		var score := 20.0 - global_position.distance_to(cand)
		if score > best_score:
			best_score = score
			best_spot = cand
	if best_spot != Vector3.ZERO:
		return best_spot
	# Если рядом нет стены — занимаем фланговую огневую позицию на 5–8м сбоку (с проверкой, что путь свободен)
	var side := 1.0 if randf() < 0.5 else -1.0
	_strafe_dir = side
	var flank_dir := right * side
	var flank_dist := randf_range(5.0, 8.0)
	var fq := PhysicsRayQueryParameters3D.create(origin, origin + flank_dir * flank_dist, 1 | 4)
	fq.exclude = [get_rid()]
	var fhit := space.intersect_ray(fq)
	if not fhit.is_empty():
		var hit_d := origin.distance_to(fhit["position"] as Vector3)
		if hit_d < 2.2:
			return Vector3.ZERO
		flank_dist = hit_d - 1.4
	return global_position + flank_dir * flank_dist


func _has_los(target: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 1.45, 0)
	var to := target.global_position + Vector3(0, 1.1, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 4 | 8)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var col: Object = hit["collider"]
	return col == target or (col is Node and ((col as Node).is_in_group("player") or (col as Node).is_in_group("partner_hero")))


func _on_died() -> void:
	if boss_silikon:
		GameManager.trigger_kill_slowmo(1.35, 0.30)
	_drop_cash_pickup()


func _drop_cash_pickup() -> void:
	var amount := randi_range(drop_cash_min, drop_cash_max)
	var pickup := _CashPickup.new()
	pickup.amount = amount
	var parent_node := get_parent() if get_parent() != null else get_tree().current_scene
	parent_node.add_child(pickup)
	pickup.global_position = global_position + Vector3(0.0, 0.5, 0.0)


class _CashPickup extends Area3D:
	var amount: int = 200
	var _time: float = 0.0

	func _ready() -> void:
		collision_layer = 16
		collision_mask = 2
		monitoring = true

		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 1.4
		col.shape = sph
		add_child(col)

		var cash_path := "res://assets/blender/prop_cash_bundle.glb"
		var placed_glb := false
		if ResourceLoader.exists(cash_path):
			var packed := load(cash_path) as PackedScene
			if packed != null:
				var inst := packed.instantiate() as Node3D
				if inst != null:
					inst.name = "CashBundleModel"
					inst.position = Vector3(0.0, -0.07, 0.0)
					add_child(inst)
					placed_glb = true

		if not placed_glb:
			var mesh := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.36, 0.14, 0.20)
			mesh.mesh = box
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.18, 0.72, 0.25)
			mat.emission_enabled = true
			mat.emission = Color(0.15, 0.85, 0.25)
			mat.emission_energy_multiplier = 1.6
			mesh.material_override = mat
			add_child(mesh)

		body_entered.connect(_on_body_entered)

	func _process(delta: float) -> void:
		_time += delta
		rotation.y += 2.4 * delta
		position.y += sin(_time * 4.0) * 0.12 * delta

	func _on_body_entered(body: Node) -> void:
		if body.is_in_group("player"):
			GameManager.add_money(amount)
			var vm := get_node_or_null("/root/VoiceManager")
			if vm != null and vm.has_method("play_sfx"):
				vm.call("play_sfx", "pickup_cash", -3.0)
			GameManager.notify("Подобрано +%d ₽" % amount)
			queue_free()
