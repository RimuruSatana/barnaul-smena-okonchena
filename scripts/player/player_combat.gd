extends Node
## Боевая система игрока: стрельба, отдача, ближний бой (комбо 1-3), перезарядка, слоты и live-crosshair.

var fire_cooldown: float = 0.0
var recoil_bloom: float = 0.0
var shoot_anim_timer: float = 0.0
var hit_react_timer: float = 0.0
var gunshot_wanted_cooldown: float = 0.0
var melee_combo_index: int = 0
var melee_combo_reset_timer: float = 0.0
var combat_ready_timer: float = 0.0

var is_reloading: bool = false
var _reload_timer: float = 0.0
var _reload_total_dur: float = 1.35
var _recoil_kick_pitch: float = 0.0
var _recoil_kick_yaw: float = 0.0
var _slide_kick: float = 0.0

var _p: CharacterBody3D = null
var _visual_root: Node3D = null
var _camera: Camera3D = null
var _rig: Node = null
var _cam: Node = null


func setup(player_node: CharacterBody3D, visual_root: Node3D, camera: Camera3D, rig_mod: Node, cam_mod: Node) -> void:
	_p = player_node
	_visual_root = visual_root
	_camera = camera
	_rig = rig_mod
	_cam = cam_mod


func tick_timers(delta: float) -> void:
	if fire_cooldown > 0.0: fire_cooldown = maxf(0.0, fire_cooldown - delta)
	if gunshot_wanted_cooldown > 0.0: gunshot_wanted_cooldown = maxf(0.0, gunshot_wanted_cooldown - delta)
	if shoot_anim_timer > 0.0: shoot_anim_timer = maxf(0.0, shoot_anim_timer - delta)
	if hit_react_timer > 0.0: hit_react_timer = maxf(0.0, hit_react_timer - delta)
	if combat_ready_timer > 0.0: combat_ready_timer = maxf(0.0, combat_ready_timer - delta)
	if melee_combo_reset_timer > 0.0:
		melee_combo_reset_timer = maxf(0.0, melee_combo_reset_timer - delta)
		if melee_combo_reset_timer <= 0.0:
			melee_combo_index = 0
	recoil_bloom = maxf(0.0, recoil_bloom - delta * 0.085)
	_recoil_kick_pitch = _cam.cam_rec_pitch
	_recoil_kick_yaw = _cam.cam_rec_yaw
	_slide_kick = move_toward(_slide_kick, 0.0, delta * 9.5)
	if is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			finish_reload()


func reset_state() -> void:
	shoot_anim_timer = 0.0
	hit_react_timer = 0.0
	combat_ready_timer = 0.0
	melee_combo_index = 0
	melee_combo_reset_timer = 0.0
	is_reloading = false
	recoil_bloom = 0.0


func process_combat(is_drive_by: bool, current_car: CarBase, action_anim_timer: float) -> void:
	if is_reloading or action_anim_timer > 0.0:
		return
	var wid := GameManager.current_weapon_id
	var data: Dictionary = GameManager.WEAPON_DATA.get(wid, GameManager.WEAPON_DATA["fists"])
	var is_auto: bool = bool(data.get("auto", false))
	var wants_fire := Input.is_action_pressed("fire") if is_auto else Input.is_action_just_pressed("fire")
	if not wants_fire or fire_cooldown > 0.0:
		return

	if wid == "fists":
		_perform_melee(data)
		return

	var wstate: Dictionary = GameManager.owned_weapons.get(wid, {"clip": 0, "reserve": 0})
	var clip: int = int(wstate.get("clip", 0))
	if clip <= 0:
		if int(wstate.get("reserve", 0)) > 0:
			start_reload(false)
		else:
			_p.call("_play_sfx", "empty_click", _p.global_position)
			fire_cooldown = 0.25
		return

	wstate["clip"] = clip - 1
	GameManager.ammo_changed.emit(wid, wstate["clip"], wstate["reserve"])
	fire_cooldown = float(data["fire_rate"])
	shoot_anim_timer = maxf(0.42, fire_cooldown + 0.22)
	var cur_yaw := float(_p.get("_yaw"))
	var cur_pitch := float(_p.get("_pitch"))
	_visual_root.rotation.y = cur_yaw

	var rig := _rig.weapon_nodes.get(wid) as Node3D
	var muzzle_pos: Vector3 = _rig.get_muzzle_pos(wid, _p.global_position)
	var cam_origin := _camera.global_position
	var cam_fwd := -_camera.global_transform.basis.z
	var cam_right := _camera.global_transform.basis.x
	var cam_up := _camera.global_transform.basis.y
	var max_range := float(data["range"])
	var pellets := int(data["pellets"])
	var hero_prof := GameManager.get_hero_profile()
	var spread_mult := float(hero_prof.get("drive_by_spread_mult", 1.0)) if is_drive_by else 1.0
	var base_spread := (float(data["spread"]) + recoil_bloom) * spread_mult
	var dmg := float(data["damage"])

	if is_instance_valid(rig) and rig.has_method("trigger_fire"):
		rig.call("trigger_fire", int(wstate["clip"]), true)

	var vfx: VfxManager = VfxManager.get_or_create(_p.get_tree())
	_p.call("_play_sfx", "shot_" + wid, muzzle_pos)
	_p.call("_notify_nearby_danger", _p.global_position)

	if wid in ["pm", "shotgun", "aksu"] and GameManager.wanted_level >= 1 and not GameManager.police_armed_escalation:
		GameManager.notify_armed_resistance(_p.global_position, "Применение огнестрельного оружия")
	elif gunshot_wanted_cooldown <= 0.0:
		gunshot_wanted_cooldown = 4.2
		GameManager.add_wanted_heat(24.0, 2, _p.global_position, "Стрельба в городе")

	var space := _p.get_world_3d().direct_space_state
	var ray_exclude: Array[RID] = [_p.get_rid()]
	if is_drive_by and is_instance_valid(current_car):
		ray_exclude.append(current_car.get_rid())
	var hit_any_kill := false
	var hit_any_target := false

	for i in pellets:
		var spread_x := randf_range(-base_spread, base_spread)
		var spread_y := randf_range(-base_spread, base_spread)
		var ray_dir := (cam_fwd + cam_right * spread_x + cam_up * spread_y).normalized()
		var cam_query := PhysicsRayQueryParameters3D.create(cam_origin, cam_origin + ray_dir * max_range, 1 | 4 | 8)
		cam_query.exclude = ray_exclude
		var cam_hit := space.intersect_ray(cam_query)
		var target_pt := cam_origin + ray_dir * max_range
		if not cam_hit.is_empty():
			target_pt = cam_hit["position"]

		var muzzle_dir := (target_pt - muzzle_pos).normalized()
		var muzzle_query := PhysicsRayQueryParameters3D.create(muzzle_pos, target_pt + muzzle_dir * 0.2, 1 | 4 | 8)
		muzzle_query.exclude = ray_exclude
		var hit := space.intersect_ray(muzzle_query)

		var final_pt := target_pt
		if not hit.is_empty():
			final_pt = hit["position"]
			var hit_normal: Vector3 = hit["normal"]
			var collider: Object = hit["collider"]
			if vfx != null:
				vfx.spawn_impact(final_pt, hit_normal, _classify_surface(collider))
			if collider != null:
				var dmg_target := _resolve_damage_target(collider)
				if dmg_target != null and dmg_target.has_method("take_damage"):
					hit_any_target = true
					if bool(dmg_target.call("take_damage", dmg, _p.global_position, muzzle_dir)):
						hit_any_kill = true
		if vfx != null:
			vfx.spawn_tracer(muzzle_pos, final_pt)

	if hit_any_target:
		GameManager.hitmarker_triggered.emit(hit_any_kill)

	_slide_kick = 1.0
	var recoil_mult := float(hero_prof.get("recoil_mult", 1.0))
	var recoil := float(data["recoil"]) * recoil_mult
	if is_instance_valid(_rig.weapon_pose_mod):
		_rig.weapon_pose_mod.add_recoil_impulse(wid)

	if wid == "pm":
		_cam.apply_recoil_impulse(0.42, randf_range(-0.18, 0.18), randf_range(-0.14, 0.14), 11.0)
		cur_pitch = clampf(cur_pitch + recoil * 0.32, deg_to_rad(-45.0), deg_to_rad(65.0))
	elif wid == "shotgun":
		_cam.apply_recoil_impulse(1.45, randf_range(-0.42, 0.42), randf_range(-0.48, 0.48), 38.0)
		cur_pitch = clampf(cur_pitch + recoil * 0.55, deg_to_rad(-45.0), deg_to_rad(65.0))
	else:
		_cam.apply_recoil_impulse(0.36, randf_range(-0.24, 0.24), randf_range(-0.22, 0.22), 14.0)
		cur_pitch = clampf(cur_pitch + recoil * 0.40, deg_to_rad(-45.0), deg_to_rad(65.0))
		cur_yaw += randf_range(-recoil * 0.18, recoil * 0.18)

	_p.set("_pitch", cur_pitch)
	_p.set("_yaw", cur_yaw)
	recoil_bloom = minf(0.085, recoil_bloom + recoil * 0.42)
	_cam.shake_strength = maxf(_cam.shake_strength, recoil * 1.95)

	if wid == "shotgun":
		var flat_fwd := Vector3(cam_fwd.x, 0.0, cam_fwd.z)
		if flat_fwd.length_squared() > 0.001:
			_p.velocity -= flat_fwd.normalized() * 1.85


func get_live_crosshair_pos(is_in_car: bool, is_drive_by: bool) -> Vector2:
	if not is_instance_valid(_camera) or _p.get_viewport() == null:
		return Vector2.ZERO
	var vp_center := _p.get_viewport().get_visible_rect().size * 0.5
	var wid := GameManager.current_weapon_id
	if wid == "fists" or (is_in_car and not is_drive_by):
		return vp_center

	var cam_origin := _camera.global_position
	var cam_fwd := -_camera.global_transform.basis.z
	var space := _p.get_world_3d().direct_space_state
	var target_pt := cam_origin + cam_fwd * 60.0
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(cam_origin, cam_origin + cam_fwd * 60.0, 1 | 4 | 8)
		q.exclude = [_p.get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			target_pt = hit["position"]

	if _camera.is_position_behind(target_pt):
		return vp_center
	var proj := _camera.unproject_position(target_pt)
	var off := proj - vp_center
	if off.length() > 96.0:
		off = off.normalized() * 96.0
	return vp_center + off


func _perform_melee(data: Dictionary) -> void:
	fire_cooldown = float(data["fire_rate"])
	shoot_anim_timer = 0.42
	melee_combo_index = (melee_combo_index % 3) + 1
	melee_combo_reset_timer = 1.1
	combat_ready_timer = 3.2
	_rig.current_anim = ""
	_visual_root.rotation.y = float(_p.get("_yaw"))
	_rig.refresh_weapon_visibility(false)
	_p.call("_play_sfx", "melee_swing", _p.global_position)

	var fwd := -_visual_root.global_transform.basis.z
	var center := _p.global_position + Vector3(0.0, 1.15, 0.0) + fwd * 1.15
	var space := _p.get_world_3d().direct_space_state
	var shape_q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.35
	shape_q.shape = sphere
	shape_q.transform = Transform3D(Basis.IDENTITY, center)
	shape_q.collision_mask = 4 | 8
	shape_q.exclude = [_p.get_rid()]

	var results := space.intersect_shape(shape_q, 12)
	var seen_ids: Dictionary = {}
	var candidates: Array[Dictionary] = []
	for res in results:
		var col: Object = res.get("collider")
		var target := _resolve_damage_target(col)
		if target == null or not target.has_method("take_damage"):
			continue
		if target is NpcQuest or target.is_in_group("quest_npc") or target.is_in_group("quest_npcs"):
			continue
		if bool(target.get("is_dead")):
			continue
		var tid := target.get_instance_id()
		if seen_ids.has(tid):
			continue
		seen_ids[tid] = true
		var prio := 2
		if target.is_in_group("enemies") or target.is_in_group("police"): prio = 0
		elif target.is_in_group("npc"): prio = 1
		elif target.is_in_group("vehicles"): prio = 3
		var d2 := _p.global_position.distance_squared_to((target as Node3D).global_position) if target is Node3D else 999.0
		candidates.append({"target": target, "col": col, "prio": prio, "d2": d2})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := int(a["prio"])
		var pb := int(b["prio"])
		return pa < pb if pa != pb else float(a["d2"]) < float(b["d2"])
	)

	var hit_any := false
	var any_kill := false
	var hit_count := 0
	var max_hits := 2 if (not candidates.is_empty() and int(candidates[0]["prio"]) == 0) else 1
	var vfx: VfxManager = VfxManager.get_or_create(_p.get_tree())
	for cand in candidates:
		if max_hits == 2 and int(cand["prio"]) != 0 and hit_count > 0:
			break
		var target: Node = cand["target"]
		var col: Object = cand["col"]
		hit_any = true
		hit_count += 1
		var melee_mult := float(GameManager.get_hero_profile().get("melee_damage_mult", 1.0))
		if bool(target.call("take_damage", float(data["damage"]) * melee_mult, _p.global_position, fwd)):
			any_kill = true
		if vfx != null and target is Node3D:
			vfx.spawn_impact((target as Node3D).global_position + Vector3(0.0, 1.1, 0.0), -fwd, _classify_surface(col))
		if hit_count >= max_hits:
			break

	if hit_any:
		GameManager.hitmarker_triggered.emit(any_kill)
		_cam.shake_strength = 0.08
		_p.call("_play_sfx", "melee_hit", center)


func start_reload(is_in_car: bool) -> void:
	if is_reloading or is_in_car:
		return
	var wid := GameManager.current_weapon_id
	if wid == "fists":
		return
	var data: Dictionary = GameManager.WEAPON_DATA.get(wid, {})
	var clip_size: int = int(data.get("clip_size", 0))
	var wstate: Dictionary = GameManager.owned_weapons.get(wid, {})
	var clip: int = int(wstate.get("clip", 0))
	var reserve: int = int(wstate.get("reserve", 0))
	if clip >= clip_size or reserve <= 0:
		return
	var was_empty := (clip <= 0)
	var needed := mini(clip_size - clip, reserve)
	is_reloading = true
	var rig := _rig.weapon_nodes.get(wid) as Node3D
	if is_instance_valid(rig) and rig.has_method("start_reload"):
		_reload_total_dur = float(rig.call("start_reload", was_empty, needed))
	else:
		_reload_total_dur = float(data.get("reload_empty_time" if was_empty else "reload_time", 1.35))
		_p.call("_play_sfx", "reload", _p.global_position)
	_reload_timer = _reload_total_dur


func cancel_active_reload() -> void:
	if is_reloading:
		is_reloading = false
		_reload_timer = 0.0
	for wid in _rig.weapon_nodes.keys():
		if wid == "_hand_anchor":
			continue
		var rig := _rig.weapon_nodes[wid] as Node3D
		if is_instance_valid(rig) and rig.has_method("cancel_reload"):
			rig.call("cancel_reload")


func finish_reload() -> void:
	is_reloading = false
	var wid := GameManager.current_weapon_id
	var data: Dictionary = GameManager.WEAPON_DATA.get(wid, {})
	var clip_size: int = int(data.get("clip_size", 0))
	var wstate: Dictionary = GameManager.owned_weapons.get(wid, {})
	var clip: int = int(wstate.get("clip", 0))
	var reserve: int = int(wstate.get("reserve", 0))
	var needed := mini(clip_size - clip, reserve)
	wstate["clip"] = clip + needed
	wstate["reserve"] = reserve - needed
	var rig := _rig.weapon_nodes.get(wid) as Node3D
	if is_instance_valid(rig) and rig.has_method("set_slide_locked"):
		rig.call("set_slide_locked", false)
	GameManager.ammo_changed.emit(wid, wstate["clip"], wstate["reserve"])


func switch_weapon_slot(slot: int) -> void:
	var prev_wid := GameManager.current_weapon_id
	cancel_active_reload()
	if GameManager.select_weapon_by_slot(slot) and GameManager.current_weapon_id != prev_wid:
		_p.call("_play_sfx", "weapon_switch", _p.global_position)


func cycle_weapon(dir: int) -> void:
	var slots: Array[int] = []
	for wid in GameManager.WEAPON_DATA.keys():
		if GameManager.owned_weapons.get(wid, {}).get("owned", false):
			slots.append(int(GameManager.WEAPON_DATA[wid]["slot"]))
	slots.sort()
	if slots.size() <= 1:
		return
	var cur_slot := int(GameManager.WEAPON_DATA[GameManager.current_weapon_id]["slot"])
	switch_weapon_slot(slots[wrapi(slots.find(cur_slot) + dir, 0, slots.size())])


func on_weapon_changed(wid: String, clip: int, hide_weapon: bool) -> void:
	cancel_active_reload()
	var rig := _rig.weapon_nodes.get(wid) as Node3D
	if is_instance_valid(rig) and rig.has_method("set_slide_locked"):
		rig.call("set_slide_locked", clip <= 0)
	if is_instance_valid(_rig.weapon_pose_mod) and wid != "fists" and wid != "":
		_rig.weapon_pose_mod.trigger_equip()
	_rig.refresh_weapon_visibility(hide_weapon)


func _classify_surface(collider: Object) -> String:
	if collider is Node:
		var n := collider as Node
		if n.is_in_group("npc") or (n.get_parent() != null and n.get_parent().is_in_group("npc")):
			return "blood"
		if n.is_in_group("vehicles") or n is VehicleBody3D or n.is_in_group("traffic"):
			return "metal"
	return "concrete"


func _resolve_damage_target(collider: Object) -> Node:
	if not (collider is Node):
		return null
	var curr := collider as Node
	while curr != null:
		if curr.has_method("take_damage"):
			return curr
		curr = curr.get_parent()
	return null
