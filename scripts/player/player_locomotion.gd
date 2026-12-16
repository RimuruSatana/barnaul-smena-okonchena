extends Node
## Движение пешком, спринт, инерция и синхронизация анимаций (укрытия и поверхность вынесены в PlayerCoverAndSurface).

const CoverSurfaceHelper := preload("res://scripts/player/player_cover_and_surface.gd")

const SLOW_WALK_SPEED := 2.35
const WALK_SPEED := 5.2
const SPRINT_SPEED := 8.6
const AIM_MOVE_SPEED := 3.3
const ACCEL_GROUND := 10.5
const ACCEL_SPRINT := 8.5
const ACCEL_AIR := 3.2
const DECEL_GROUND := 11.5
const DECEL_SKID := 7.0
const JUMP_VELOCITY := 6.2
const GRAVITY := 18.0

var in_cover: bool = false
var cover_normal: Vector3 = Vector3.FORWARD
var cover_peek_blend: float = 0.0
var cover_peek_side: float = 1.0
var is_sprinting_now: bool = false
var bank_roll: float = 0.0
var forward_lean: float = 0.0

var _stamina_regen_delay: float = 0.0
var _footstep_timer: float = 0.0
var _was_on_floor: bool = true
var _idle_timer: float = 0.0
var _idle_variant: String = "Idle"
var _idle_variant_idx: int = 0
var _land_anim_timer: float = 0.0
var _land_anim_name: String = "Land_Soft"
var _air_min_vel_y: float = 0.0
var _was_moving: bool = false
var _was_sprinting_fast: bool = false
var _skid_timer: float = 0.0
var _pivot_turn_timer: float = 0.0
var _walk_start_timer: float = 0.0
var _walk_stop_timer: float = 0.0

var _p: CharacterBody3D = null
var _visual_root: Node3D = null
var _rig: Node = null
var _cam: Node = null


func setup(player_node: CharacterBody3D, visual_root: Node3D, rig_mod: Node, cam_mod: Node) -> void:
	_p = player_node
	_visual_root = visual_root
	_rig = rig_mod
	_cam = cam_mod


func tick_timers(delta: float) -> void:
	if _land_anim_timer > 0.0:
		_land_anim_timer = maxf(0.0, _land_anim_timer - delta)
	if _skid_timer > 0.0:
		_skid_timer = maxf(0.0, _skid_timer - delta)
	if _pivot_turn_timer > 0.0:
		_pivot_turn_timer = maxf(0.0, _pivot_turn_timer - delta)
	if _walk_start_timer > 0.0:
		_walk_start_timer = maxf(0.0, _walk_start_timer - delta)
	if _walk_stop_timer > 0.0:
		_walk_stop_timer = maxf(0.0, _walk_stop_timer - delta)


func clear_cover() -> void:
	in_cover = false
	cover_peek_blend = 0.0
	GameManager.set_interaction_prompt("cover_hint", "", false, 3)


func reset_state(clear_cover_flag: bool = false) -> void:
	if clear_cover_flag:
		clear_cover()
	_land_anim_timer = 0.0
	_air_min_vel_y = 0.0
	_idle_timer = 0.0
	_idle_variant = "Idle"
	_footstep_timer = 0.0
	_was_on_floor = true
	_was_moving = false
	_was_sprinting_fast = false
	is_sprinting_now = false
	_skid_timer = 0.0
	_pivot_turn_timer = 0.0
	_walk_start_timer = 0.0
	_walk_stop_timer = 0.0
	bank_roll = 0.0
	forward_lean = 0.0


func relax_dead_tilt(delta: float) -> void:
	bank_roll = lerpf(bank_roll, 0.0, 10.0 * delta)
	forward_lean = lerpf(forward_lean, 0.0, 10.0 * delta)
	_visual_root.rotation.x = forward_lean
	_visual_root.rotation.z = bank_roll


func process_cutscene_or_modal(delta: float, st: Dictionary) -> void:
	_p.velocity.x = 0.0
	_p.velocity.z = 0.0
	_was_moving = false
	_was_sprinting_fast = false
	is_sprinting_now = false
	_skid_timer = 0.0
	_pivot_turn_timer = 0.0
	_walk_start_timer = 0.0
	_walk_stop_timer = 0.0
	bank_roll = lerpf(bank_roll, 0.0, 12.0 * delta)
	forward_lean = lerpf(forward_lean, 0.0, 12.0 * delta)
	_visual_root.rotation.x = forward_lean
	_visual_root.rotation.z = bank_roll
	if bool(st.get("cutscene_actor_driven", false)):
		return
	if not _p.is_on_floor():
		_p.velocity.y -= GRAVITY * delta
	_p.move_and_slide()
	update_animations(false, false, false, delta, st)


func process_movement(delta: float, yaw: float, st: Dictionary) -> void:
	var action_timer := float(st.get("action_anim_timer", 0.0))
	var shoot_timer := float(st.get("shoot_anim_timer", 0.0))
	var pitch := float(st.get("pitch", 0.0))
	var is_reloading := bool(st.get("is_reloading", false))

	var on_floor_before := _p.is_on_floor()
	if not on_floor_before:
		_p.velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump") and action_timer <= 0.0:
		_p.velocity.y = JUMP_VELOCITY
		_skid_timer = 0.0
		_pivot_turn_timer = 0.0
		_walk_start_timer = 0.0
		_walk_stop_timer = 0.0
		_p.call("_play_sfx", "jump", _p.global_position)

	var input_vec := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_forward", "move_backward")
	)
	var aiming := Input.is_action_pressed("aim") and GameManager.current_weapon_id != "fists"

	if in_cover:
		var cov_res: Dictionary = CoverSurfaceHelper.process_cover_step(_p, _visual_root, delta, yaw, input_vec, aiming, on_floor_before, shoot_timer, cover_normal, cover_peek_blend, cover_peek_side)
		if bool(cov_res.get("exit_cover", false)):
			clear_cover()
		else:
			cover_peek_blend = float(cov_res.get("peek_blend", 0.0))
			cover_peek_side = float(cov_res.get("peek_side", 1.0))
			_was_moving = bool(cov_res.get("moving", false))
			is_sprinting_now = false
			update_animations(_was_moving, false, aiming, delta, st)
			return
	else:
		_visual_root.position.y = lerpf(_visual_root.position.y, 0.0, minf(1.0, 14.0 * delta))

	var cam_basis := Basis(Vector3.UP, yaw)
	var move_dir := (cam_basis * Vector3(input_vec.x, 0.0, input_vec.y))
	move_dir.y = 0.0
	var moving := move_dir.length() > 0.08
	if moving:
		move_dir = move_dir.normalized()

	var wants_slow_walk := ((Input.is_action_pressed("walk_slow") if InputMap.has_action("walk_slow") else false) or Input.is_key_pressed(KEY_ALT)) and not aiming
	var wants_sprint := Input.is_action_pressed("sprint") and moving and not aiming and not is_reloading and not wants_slow_walk and GameManager.stamina > 1.0 and action_timer <= 0.0
	is_sprinting_now = wants_sprint

	if wants_sprint:
		_stamina_regen_delay = 0.55
		GameManager.set_stamina(GameManager.stamina - 18.0 * delta)
	else:
		if _stamina_regen_delay > 0.0:
			_stamina_regen_delay -= delta
		elif GameManager.stamina < GameManager.max_stamina:
			GameManager.set_stamina(GameManager.stamina + 14.0 * delta)

	var target_speed := WALK_SPEED
	if aiming:
		target_speed = AIM_MOVE_SPEED
	elif wants_sprint:
		target_speed = SPRINT_SPEED
	elif wants_slow_walk:
		target_speed = SLOW_WALK_SPEED
	if GameManager.speed_buff_timer > 0.0:
		target_speed *= 1.28
	if action_timer > 0.0:
		target_speed *= 0.15

	var horiz_vel := Vector2(_p.velocity.x, _p.velocity.z)
	var horiz_speed := horiz_vel.length()
	var desired_dir_2d := Vector2(move_dir.x, move_dir.z)

	if on_floor_before and not aiming and action_timer <= 0.0:
		if moving and not _was_moving:
			_skid_timer = 0.0
			_walk_stop_timer = 0.0
			if horiz_speed < 0.45 and not wants_sprint:
				_walk_start_timer = 0.22
		elif moving and horiz_speed >= WALK_SPEED * 0.72 and _pivot_turn_timer <= 0.0:
			var cur_dir_2d := horiz_vel / horiz_speed
			if cur_dir_2d.dot(desired_dir_2d) < -0.55:
				_pivot_turn_timer = 0.34
				_skid_timer = 0.0
				_walk_start_timer = 0.0
				_walk_stop_timer = 0.0
				_rig.current_anim = ""
				_cam.shake_strength = maxf(_cam.shake_strength, 0.022)
		elif not moving and _was_moving:
			_walk_start_timer = 0.0
			if _was_sprinting_fast or horiz_speed >= SPRINT_SPEED * 0.68:
				_skid_timer = 0.38
				_walk_stop_timer = 0.0
				_rig.current_anim = ""
				_cam.shake_strength = maxf(_cam.shake_strength, 0.028)
				_p.call("_play_sfx", get_footstep_sfx(), _p.global_position, -7.0, 0.85)
			elif horiz_speed >= SLOW_WALK_SPEED * 0.75:
				_walk_stop_timer = 0.22

	if moving:
		var target_vel := desired_dir_2d * target_speed
		if not on_floor_before:
			horiz_vel = horiz_vel.move_toward(target_vel, ACCEL_AIR * delta)
		elif _pivot_turn_timer > 0.0:
			horiz_vel = horiz_vel.move_toward(target_vel * 0.45, DECEL_SKID * 1.55 * delta)
		else:
			var accel := ACCEL_SPRINT if wants_sprint else ACCEL_GROUND
			if horiz_speed > 0.6 and not aiming:
				var cur_dir_2d := horiz_vel / horiz_speed
				var align := cur_dir_2d.dot(desired_dir_2d)
				if align < 0.5:
					accel *= lerpf(0.76, 1.0, clampf((align + 1.0) * 0.5, 0.0, 1.0))
			horiz_vel = horiz_vel.move_toward(target_vel, accel * delta)
	else:
		var decel := DECEL_GROUND
		if not on_floor_before:
			decel = ACCEL_AIR * 0.65
		elif _skid_timer > 0.0:
			decel = DECEL_SKID
		horiz_vel = horiz_vel.move_toward(Vector2.ZERO, decel * delta)

	_p.velocity.x = horiz_vel.x
	_p.velocity.z = horiz_vel.y
	if not _p.is_on_floor():
		_air_min_vel_y = minf(_air_min_vel_y, _p.velocity.y)
	_p.move_and_slide()

	var on_floor := _p.is_on_floor()
	if not _was_on_floor and on_floor:
		_p.call("_play_sfx", "land", _p.global_position)
		_footstep_timer = 0.15
		if _air_min_vel_y < -2.0:
			var heavy := _air_min_vel_y < -9.0
			_land_anim_timer = 0.30 if heavy else 0.22
			_land_anim_name = "Land_Heavy" if heavy else "Land_Soft"
			_cam.cam_land_dip_v = -2.2 if heavy else -1.05
			if heavy:
				_cam.shake_strength = maxf(_cam.shake_strength, 0.09)
			_rig.current_anim = ""
		_air_min_vel_y = 0.0
	elif on_floor:
		_air_min_vel_y = 0.0
	_was_on_floor = on_floor

	var post_horiz_vel := Vector2(_p.velocity.x, _p.velocity.z)
	var post_speed := post_horiz_vel.length()
	_was_moving = moving
	_was_sprinting_fast = wants_sprint and post_speed >= SPRINT_SPEED * 0.72

	if on_floor and post_speed > 0.65 and action_timer <= 0.0 and _skid_timer <= 0.0:
		_footstep_timer -= delta
		if _footstep_timer <= 0.0:
			if wants_sprint: _footstep_timer = 0.26
			elif aiming: _footstep_timer = 0.48
			elif wants_slow_walk or post_speed < SLOW_WALK_SPEED * 1.15: _footstep_timer = 0.56
			else: _footstep_timer = 0.38
			_p.call("_play_sfx", get_footstep_sfx(), _p.global_position, -10.0, randf_range(0.92, 1.08))
	else:
		_footstep_timer = 0.0

	var target_bank_roll := 0.0
	var target_forward_lean := 0.0
	if aiming or shoot_timer > 0.0:
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, yaw, minf(1.0, 16.0 * delta))
	elif moving or post_speed > 0.35:
		var face_vec := Vector2(move_dir.x, move_dir.z) if moving else post_horiz_vel
		if face_vec.length_squared() > 0.001:
			var target_yaw := atan2(-face_vec.x, -face_vec.y)
			var speed_ratio := clampf(post_speed / SPRINT_SPEED, 0.0, 1.0)
			var turn_rate := 12.5 if _pivot_turn_timer > 0.0 else lerpf(11.0, 5.8, speed_ratio)
			var yaw_diff := angle_difference(_visual_root.rotation.y, target_yaw)
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, minf(1.0, turn_rate * delta))
			target_bank_roll = clampf(-yaw_diff * speed_ratio * 0.24, -0.14, 0.14)
			if _skid_timer > 0.0:
				target_forward_lean = 0.065
			elif moving:
				target_forward_lean = -0.055 * clampf((post_speed - WALK_SPEED * 0.45) / maxf(0.1, SPRINT_SPEED - WALK_SPEED * 0.45), 0.0, 1.0)

	bank_roll = lerpf(bank_roll, target_bank_roll, minf(1.0, 9.0 * delta))
	forward_lean = lerpf(forward_lean, target_forward_lean, minf(1.0, 8.5 * delta))
	_visual_root.rotation.z = bank_roll
	_visual_root.rotation.x = forward_lean

	st["pitch"] = pitch
	update_animations(moving, wants_sprint, aiming, delta, st)


func update_animations(moving: bool, sprinting: bool, aiming: bool, delta: float, st: Dictionary) -> void:
	var wid := GameManager.current_weapon_id
	var has_firearm := (wid != "fists" and wid != "")
	var horiz_speed := Vector2(_p.velocity.x, _p.velocity.z).length()
	var cutscene_driven := bool(st.get("cutscene_actor_driven", false))
	var in_car := bool(st.get("is_in_car", false))
	var car_trans := bool(st.get("car_transitioning", false))
	var hide_wep := bool(st.get("cutscene_hide_weapon", false))
	var is_dead := bool(st.get("is_dead", false))
	var death_played := bool(st.get("death_anim_played", false))
	var action_timer := float(st.get("action_anim_timer", 0.0))
	var action_name := str(st.get("action_anim_name", ""))
	var hit_timer := float(st.get("hit_react_timer", 0.0))
	var shoot_timer := float(st.get("shoot_anim_timer", 0.0))
	var combat_ready_timer := float(st.get("combat_ready_timer", 0.0))
	var melee_combo_idx := int(st.get("melee_combo_index", 0))
	var pitch := float(st.get("pitch", 0.0))

	if _rig.anim_ctrl != null and _rig.anim_ctrl.is_ready():
		_rig.anim_ctrl.set_bypass(GameManager.in_cutscene or cutscene_driven)

	if is_instance_valid(_rig.weapon_pose_mod):
		var wmod: Variant = _rig.weapon_pose_mod
		var rig := _rig.weapon_nodes.get(wid) as Node3D
		wmod.pose_enabled = has_firearm and not in_car and not car_trans and not hide_wep and not is_dead and not GameManager.in_cutscene and action_timer <= 0.0
		wmod.weapon_id = wid
		wmod.weapon_rig = rig
		wmod.aiming = aiming
		wmod.firing_recent = shoot_timer > 0.0
		wmod.aim_pitch = pitch + _cam.cam_rec_pitch
		wmod.look_yaw_vel = _cam.cam_yaw_vel
		wmod.move_speed_norm = clampf(horiz_speed / WALK_SPEED, 0.0, 1.4)
		wmod.is_sprinting = sprinting
		wmod.in_cover = in_cover
		wmod.cover_peek_blend = cover_peek_blend
		wmod.cover_peek_side = cover_peek_side

	_rig.refresh_weapon_visibility((in_car and not bool(st.get("is_drive_by_passenger", false))) or hide_wep)

	if action_timer > 0.0 and action_name != "": _play_reset(action_name, 0.16, death_played, cutscene_driven); return
	if hit_timer > 0.0: _play_reset("Hit_React", 0.10, death_played, cutscene_driven); return
	if shoot_timer > 0.0 and not has_firearm: _play_reset("Punch_Combo_" + str(clampi(melee_combo_idx, 1, 3)), 0.10, death_played, cutscene_driven); return
	if not _p.is_on_floor(): _play_reset("Fall_Loop" if _p.velocity.y < -2.0 else "Jump", 0.18 if _p.velocity.y < -2.0 else 0.12, death_played, cutscene_driven); return
	if _land_anim_timer > 0.0 and not moving: _play_reset(_land_anim_name, 0.10, death_played, cutscene_driven); return
	if in_cover:
		var cov_anim := ("Cover_Move_R" if cover_peek_side >= 0.0 else "Cover_Move_L") if horiz_speed > 0.35 else ("Cover_Idle_R" if cover_peek_side >= 0.0 else "Cover_Idle_L")
		if _rig.anim_ctrl != null and _rig.anim_ctrl.has_state(cov_anim):
			_play_reset(cov_anim, 0.16, death_played, cutscene_driven)
			return
	if _skid_timer > 0.0 and not moving: _play_reset("Sprint_Stop_Skid", 0.12, death_played, cutscene_driven); return
	if _pivot_turn_timer > 0.0 and moving: _play_reset("Turn_180_Pivot", 0.12, death_played, cutscene_driven); return
	if _walk_stop_timer > 0.0 and not moving and horiz_speed > 0.15: _play_reset("Walk_Stop", 0.14, death_played, cutscene_driven); return

	if moving or horiz_speed > 0.35:
		_reset_idle()
		if _walk_start_timer > 0.0 and moving and horiz_speed < SLOW_WALK_SPEED * 1.1 and not aiming:
			_rig.play_anim("Walk_Start", death_played, cutscene_driven, 0.14)
			return
		if _rig.anim_ctrl != null and _rig.anim_ctrl.is_ready() and not GameManager.in_cutscene and not cutscene_driven:
			var speed_norm := clampf(horiz_speed / SPRINT_SPEED, 0.0, 1.0)
			var use_strafe := aiming or (shoot_timer > 0.0 and has_firearm)
			var local_vec := Vector2(0.0, speed_norm)
			if use_strafe and is_instance_valid(_visual_root):
				var v_fwd := -_visual_root.global_transform.basis.z
				var v_right := _visual_root.global_transform.basis.x
				v_fwd.y = 0.0
				v_right.y = 0.0
				v_fwd = v_fwd.normalized() if v_fwd.length_squared() > 0.001 else Vector3.FORWARD
				v_right = v_right.normalized() if v_right.length_squared() > 0.001 else Vector3.RIGHT
				var vel_flat := Vector3(_p.velocity.x, 0.0, _p.velocity.z)
				var ref_spd := maxf(AIM_MOVE_SPEED, 1.0)
				local_vec = Vector2(clampf(vel_flat.dot(v_right) / ref_spd, -1.0, 1.0), clampf(vel_flat.dot(v_fwd) / ref_spd, -1.0, 1.0))
			_rig.anim_ctrl.update_locomotion(speed_norm, local_vec, use_strafe, clampf(lerpf(0.85, 1.18, speed_norm), 0.78, 1.22), maxf(delta, 0.016))
			_rig.current_anim = "loco"
			return
		if sprinting and horiz_speed >= SPRINT_SPEED * 0.80:
			_rig.play_anim("Sprint", death_played, cutscene_driven, 0.18, clampf(horiz_speed / 8.2, 0.92, 1.18))
		elif sprinting or horiz_speed > WALK_SPEED * 1.12:
			_rig.play_anim("Run", death_played, cutscene_driven, 0.18, clampf(horiz_speed / 6.8, 0.88, 1.16))
		elif horiz_speed > SLOW_WALK_SPEED * 1.25:
			_rig.play_anim("Jog", death_played, cutscene_driven, 0.18, clampf(horiz_speed / 5.0, 0.80, 1.18))
		else:
			_rig.play_anim("Walk", death_played, cutscene_driven, 0.18, clampf(horiz_speed / 2.6, 0.68, 1.15))
		return

	if wid == "fists" and combat_ready_timer > 0.0:
		_reset_idle()
		_rig.play_anim("Idle_CombatReady", death_played, cutscene_driven, 0.18)
	elif wid == "fists" and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		_idle_timer += delta
		if _idle_timer >= 4.5:
			_idle_timer = 0.0
			var variants := ["Idle", "Idle_LookAround", "Idle_HandsInPockets"]
			_idle_variant_idx = (_idle_variant_idx + 1) % variants.size()
			_idle_variant = variants[_idle_variant_idx]
		if _idle_variant == "Idle" and _rig.anim_ctrl != null and _rig.anim_ctrl.is_ready():
			_rig.anim_ctrl.update_locomotion(0.0, Vector2.ZERO, false, 1.0, maxf(delta, 0.016))
			_rig.current_anim = "loco"
		else:
			_rig.play_anim(_idle_variant, death_played, cutscene_driven, 0.24)
	else:
		_reset_idle()
		if _rig.anim_ctrl != null and _rig.anim_ctrl.is_ready() and not GameManager.in_cutscene and not cutscene_driven:
			_rig.anim_ctrl.update_locomotion(0.0, Vector2.ZERO, aiming, 1.0, maxf(delta, 0.016))
			_rig.current_anim = "loco"
		else:
			_rig.play_anim("Idle", death_played, cutscene_driven, 0.20)


func _reset_idle() -> void:
	_idle_timer = 0.0
	_idle_variant = "Idle"


func _play_reset(anim_name: String, blend: float, death_played: bool, cutscene_driven: bool) -> void:
	_reset_idle()
	_rig.play_anim(anim_name, death_played, cutscene_driven, blend)


func toggle_cover(yaw: float, action_anim_timer: float) -> void:
	var res: Dictionary = CoverSurfaceHelper.toggle_cover(_p, yaw, action_anim_timer, in_cover)
	if not bool(res.get("changed", false)):
		return
	if not bool(res.get("in_cover", false)):
		clear_cover()
		return
	cover_normal = res.get("cover_normal", Vector3.FORWARD)
	in_cover = true
	cover_peek_blend = 0.0
	_skid_timer = 0.0
	_pivot_turn_timer = 0.0


func get_footstep_sfx() -> String:
	return CoverSurfaceHelper.get_footstep_sfx(_p)
