extends Node
## Плечевая камера Over-the-Shoulder (GTA 6), пружинная инерция, отдача, head-bob, обход стен и камера Drive-By.

const CAM_PIVOT_HEIGHT := 1.62
const CAM_SHOULDER_EXPLORE := 0.58
const CAM_SHOULDER_SPRINT := 0.42
const CAM_SHOULDER_AIM := 0.50
const CAM_LEN_EXPLORE := 3.30
const CAM_LEN_SPRINT := 3.02
const CAM_LEN_SPRINT_BURST := 2.82
const CAM_LEN_AIM := 1.65
const CAM_FOV_EXPLORE := 70.0
const CAM_FOV_SPRINT := 84.0
const CAM_FOV_AIM := 55.0
const CAM_SPRING_MARGIN := 0.22
const CAM_LAG_MAX := 0.36

var shake_strength: float = 0.0
var sprint_cam_intensity: float = 0.0
var cam_yaw_vel: float = 0.0
var cam_land_dip_v: float = 0.0

var cam_rec_pitch: float = 0.0
var _cam_rec_pitch_v: float = 0.0
var cam_rec_yaw: float = 0.0
var _cam_rec_yaw_v: float = 0.0
var _cam_rec_roll: float = 0.0
var _cam_rec_roll_v: float = 0.0
var _cam_rec_fov: float = 0.0
var _cam_rec_fov_v: float = 0.0

var _cam_lag_offset: Vector3 = Vector3.ZERO
var _cam_lag_vel: Vector3 = Vector3.ZERO
var _cam_bob_phase: float = 0.0
var _cam_bob_weight: float = 0.0
var _cam_idle_breath_phase: float = 0.0
var _cam_handheld_t: float = 0.0
var _cam_land_dip: float = 0.0
var _cam_roll: float = 0.0
var _cam_shoulder_smooth: float = CAM_SHOULDER_EXPLORE
var _cam_prev_yaw: float = 0.0
var _cam_sprint_blend: float = 0.0
var _cam_sprint_burst: float = 0.0
var _was_sprint_cam_active: bool = false

var _p: CharacterBody3D = null
var _cam_pivot: Node3D = null
var _spring_arm: SpringArm3D = null
var _camera: Camera3D = null


func setup(player_node: CharacterBody3D, cam_pivot: Node3D, spring_arm: SpringArm3D, camera: Camera3D) -> void:
	_p = player_node
	_cam_pivot = cam_pivot
	_spring_arm = spring_arm
	_camera = camera


func init_ready() -> void:
	_cam_pivot.position = Vector3(0.0, CAM_PIVOT_HEIGHT, 0.0)
	_spring_arm.collision_mask = 1
	_spring_arm.margin = CAM_SPRING_MARGIN
	_spring_arm.spring_length = CAM_LEN_EXPLORE
	_spring_arm.position = Vector3(CAM_SHOULDER_EXPLORE, 0.0, 0.0)
	_cam_shoulder_smooth = CAM_SHOULDER_EXPLORE
	_camera.current = true
	_camera.fov = CAM_FOV_EXPLORE


func apply_recoil_impulse(pitch_v: float, yaw_v: float, roll_v: float, fov_v: float) -> void:
	_cam_rec_pitch_v += pitch_v
	_cam_rec_yaw_v += yaw_v
	_cam_rec_roll_v += roll_v
	_cam_rec_fov_v += fov_v


func _tick_recoil_springs(dt: float) -> void:
	const CAM_K := 165.0
	const CAM_D := 18.5
	_cam_rec_pitch_v += (-CAM_K * cam_rec_pitch - CAM_D * _cam_rec_pitch_v) * dt
	cam_rec_pitch = clampf(cam_rec_pitch + _cam_rec_pitch_v * dt, -0.05, 0.22)
	_cam_rec_yaw_v += (-CAM_K * cam_rec_yaw - CAM_D * _cam_rec_yaw_v) * dt
	cam_rec_yaw = clampf(cam_rec_yaw + _cam_rec_yaw_v * dt, -0.12, 0.12)
	_cam_rec_roll_v += (-190.0 * _cam_rec_roll - 20.0 * _cam_rec_roll_v) * dt
	_cam_rec_roll = clampf(_cam_rec_roll + _cam_rec_roll_v * dt, -0.045, 0.045)
	_cam_rec_fov_v += (-150.0 * _cam_rec_fov - 17.0 * _cam_rec_fov_v) * dt
	_cam_rec_fov = clampf(_cam_rec_fov + _cam_rec_fov_v * dt, -1.5, 4.5)


func process_drive_by_camera(delta: float, yaw: float, pitch: float, aiming: bool, seat_mode: String) -> void:
	var dt := clampf(delta, 0.001, 0.05)
	_tick_recoil_springs(dt)

	var pivot_y := 1.42 if seat_mode == "truck_back" else 1.24
	_cam_pivot.position = Vector3(0.0, pivot_y, 0.0)
	_cam_pivot.rotation = Vector3(
		clampf(pitch + cam_rec_pitch, deg_to_rad(-38.0), deg_to_rad(52.0)),
		yaw + cam_rec_yaw,
		_cam_rec_roll
	)
	var target_len := 1.75 if aiming else 2.65
	var target_shoulder := 0.56 if aiming else 0.68
	_spring_arm.spring_length = lerpf(_spring_arm.spring_length, target_len, minf(1.0, 12.0 * dt))
	_spring_arm.position = Vector3(lerpf(_spring_arm.position.x, target_shoulder, minf(1.0, 12.0 * dt)), 0.12, 0.0)
	_camera.fov = lerpf(_camera.fov, (56.0 if aiming else 72.0) + _cam_rec_fov, minf(1.0, 12.0 * dt))
	if shake_strength > 0.001:
		_camera.h_offset = randf_range(-shake_strength, shake_strength) * 0.3
		_camera.v_offset = randf_range(-shake_strength, shake_strength) * 0.3
		shake_strength = move_toward(shake_strength, 0.0, delta * 2.2)
	else:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0


func process_camera(delta: float, walk_speed: float, sprint_speed: float, yaw: float, pitch: float, is_sprinting_now: bool, bank_roll: float, in_cover: bool, cover_peek_blend: float, cover_peek_side: float) -> void:
	var dt := clampf(delta, 0.001, 0.05)
	_tick_recoil_springs(dt)

	var aiming := Input.is_action_pressed("aim") and GameManager.current_weapon_id != "fists"
	var horiz_speed := Vector2(_p.velocity.x, _p.velocity.z).length()
	var on_floor := _p.is_on_floor()
	var raw_sprint_blend := clampf((horiz_speed - walk_speed * 0.88) / maxf(0.1, sprint_speed - walk_speed * 0.88), 0.0, 1.0) if (is_sprinting_now and not aiming and on_floor and GameManager.sprint_camera_fx) else 0.0
	var sprint_rate := 7.5 if raw_sprint_blend > _cam_sprint_blend else 5.2
	_cam_sprint_blend = lerpf(_cam_sprint_blend, raw_sprint_blend, minf(1.0, sprint_rate * dt))

	var sprint_active_now := is_sprinting_now and not aiming and GameManager.sprint_camera_fx and horiz_speed > walk_speed * 0.82
	if sprint_active_now and not _was_sprint_cam_active:
		_cam_sprint_burst = 1.0
	_was_sprint_cam_active = sprint_active_now
	_cam_sprint_burst = maxf(0.0, _cam_sprint_burst - dt * 2.2)
	var burst_curve := sin(_cam_sprint_burst * PI) if _cam_sprint_burst > 0.0 else 0.0
	sprint_cam_intensity = clampf(_cam_sprint_blend * 0.88 + burst_curve * 0.25, 0.0, 1.0)

	var yaw_delta := angle_difference(_cam_prev_yaw, yaw)
	_cam_prev_yaw = yaw
	var raw_yaw_vel := clampf(yaw_delta / dt, -5.5, 5.5)
	cam_yaw_vel = lerpf(cam_yaw_vel, raw_yaw_vel, minf(1.0, 10.0 * dt))

	var move_bob_target := clampf(horiz_speed / sprint_speed, 0.0, 1.0) if (on_floor and horiz_speed > 0.45) else 0.0
	_cam_bob_weight = lerpf(_cam_bob_weight, move_bob_target, minf(1.0, 9.5 * dt))
	_cam_handheld_t += dt * lerpf(1.0, 2.35, _cam_sprint_blend)

	var bob_x := 0.0
	var bob_y := 0.0
	var step_roll := 0.0
	var handheld_pitch := 0.0
	var handheld_yaw := 0.0
	var handheld_roll := 0.0
	if _cam_bob_weight > 0.01:
		var speed_norm := clampf(horiz_speed / sprint_speed, 0.0, 1.0)
		var bob_freq := lerpf(6.4, 12.4, speed_norm)
		_cam_bob_phase += dt * bob_freq
		var amp_scale := 0.22 if aiming else 1.0
		var foot_impact := -pow(absf(sin(_cam_bob_phase)), 1.65)
		var amp_y := lerpf(0.017, 0.068, _cam_sprint_blend * 0.72 + speed_norm * 0.28) * amp_scale
		var amp_x := lerpf(0.010, 0.036, _cam_sprint_blend * 0.72 + speed_norm * 0.28) * amp_scale
		bob_y = (foot_impact + 0.35) * amp_y * _cam_bob_weight
		bob_x = cos(_cam_bob_phase) * amp_x * _cam_bob_weight
		step_roll = sin(_cam_bob_phase) * deg_to_rad(1.45) * _cam_sprint_blend * _cam_bob_weight * amp_scale
		if not aiming and _cam_sprint_blend > 0.05:
			var hh := _cam_sprint_blend * _cam_bob_weight
			handheld_pitch = (sin(_cam_handheld_t * 3.7) * 0.55 + cos(_cam_handheld_t * 6.3) * 0.45) * 0.0085 * hh
			handheld_yaw = (cos(_cam_handheld_t * 2.9) * 0.6 + sin(_cam_handheld_t * 5.1) * 0.4) * 0.0065 * hh
			handheld_roll = (sin(_cam_handheld_t * 4.1) * 0.5 + cos(_cam_handheld_t * 7.4) * 0.5) * 0.009 * hh
	elif on_floor:
		_cam_idle_breath_phase += dt * 1.45
		bob_y = sin(_cam_idle_breath_phase) * (0.002 if aiming else 0.0055)

	var corner_roll := clampf(cam_yaw_vel * lerpf(0.005, 0.018, _cam_sprint_blend), -0.048, 0.048)
	var target_cam_roll := 0.0 if aiming else clampf(bank_roll * 0.22 + corner_roll + step_roll + handheld_roll, -0.058, 0.058)
	_cam_roll = lerpf(_cam_roll, target_cam_roll, minf(1.0, 10.5 * dt))
	var sprint_pitch_dip := -0.022 * _cam_sprint_blend - 0.018 * burst_curve
	_cam_pivot.rotation = Vector3(
		clampf(pitch + cam_rec_pitch + sprint_pitch_dip + handheld_pitch, deg_to_rad(-55.0), deg_to_rad(72.0)),
		yaw + cam_rec_yaw + handheld_yaw,
		_cam_roll + _cam_rec_roll
	)

	var lag_scale := 0.007 if aiming else lerpf(0.032, 0.048, _cam_sprint_blend)
	var raw_lag := Vector3(-_p.velocity.x * lag_scale, clampf(-_p.velocity.y * 0.020, -0.16, 0.12), -_p.velocity.z * lag_scale)
	var horiz_lag := Vector2(raw_lag.x, raw_lag.z)
	var max_lag := CAM_LAG_MAX * (0.24 if aiming else lerpf(0.78, 1.12, _cam_sprint_blend))
	if horiz_lag.length() > max_lag:
		horiz_lag = horiz_lag.normalized() * max_lag
		raw_lag.x = horiz_lag.x
		raw_lag.z = horiz_lag.y
	var lag_k := 95.0 if aiming else lerpf(42.0, 32.0, _cam_sprint_blend)
	var lag_d := 19.0 if aiming else lerpf(11.5, 9.2, _cam_sprint_blend)
	var lag_accel := (raw_lag - _cam_lag_offset) * lag_k - _cam_lag_vel * lag_d
	_cam_lag_vel += lag_accel * dt
	_cam_lag_offset += _cam_lag_vel * dt

	var dip_accel := (-98.0 * _cam_land_dip - 15.5 * cam_land_dip_v)
	cam_land_dip_v += dip_accel * dt
	_cam_land_dip = clampf(_cam_land_dip + cam_land_dip_v * dt, -0.26, 0.08)

	var cover_cam_drop := -0.22 * (1.0 - cover_peek_blend * 0.7) if in_cover else 0.0
	var sprint_cam_drop := -0.075 * _cam_sprint_blend
	_cam_pivot.position = Vector3(0.0, CAM_PIVOT_HEIGHT + _cam_land_dip + cover_cam_drop + sprint_cam_drop, 0.0) + _cam_lag_offset

	var sprint_target_len := lerpf(CAM_LEN_EXPLORE, CAM_LEN_SPRINT, _cam_sprint_blend) - (CAM_LEN_SPRINT - CAM_LEN_SPRINT_BURST) * burst_curve
	var target_len := CAM_LEN_AIM if aiming else sprint_target_len
	var turn_shoulder_bias := 0.0 if aiming else clampf(-cam_yaw_vel * 0.032 * _cam_sprint_blend, -0.12, 0.12)
	var desired_shoulder := CAM_SHOULDER_AIM if aiming else (lerpf(CAM_SHOULDER_EXPLORE, CAM_SHOULDER_SPRINT, _cam_sprint_blend) + turn_shoulder_bias)
	if in_cover and cover_peek_blend > 0.02:
		desired_shoulder += cover_peek_side * 0.28 * cover_peek_blend
	var target_y := 0.06 if aiming else (-0.03 * _cam_sprint_blend)
	var sprint_fov := lerpf(CAM_FOV_EXPLORE, CAM_FOV_SPRINT, _cam_sprint_blend) + burst_curve * 2.8
	var target_fov := (CAM_FOV_AIM if aiming else sprint_fov) + _cam_rec_fov

	var safe_shoulder := desired_shoulder
	var space := _p.get_world_3d().direct_space_state
	if space != null and desired_shoulder > 0.05:
		var pivot_origin := _cam_pivot.global_position
		var right_dir := _cam_pivot.global_transform.basis.x.normalized()
		var check_dist := desired_shoulder + CAM_SPRING_MARGIN
		var side_q := PhysicsRayQueryParameters3D.create(pivot_origin, pivot_origin + right_dir * check_dist, 1)
		side_q.exclude = [_p.get_rid()]
		var side_hit := space.intersect_ray(side_q)
		if not side_hit.is_empty():
			var hit_dist := pivot_origin.distance_to(side_hit["position"] as Vector3)
			safe_shoulder = clampf(hit_dist - CAM_SPRING_MARGIN, 0.0, desired_shoulder)

	var shoulder_rate := 20.0 if safe_shoulder < _cam_shoulder_smooth else 10.0
	_cam_shoulder_smooth = lerpf(_cam_shoulder_smooth, safe_shoulder, minf(1.0, shoulder_rate * dt))

	_spring_arm.margin = CAM_SPRING_MARGIN
	_spring_arm.spring_length = lerpf(_spring_arm.spring_length, target_len, minf(1.0, 9.5 * dt))
	_spring_arm.position.x = _cam_shoulder_smooth
	_spring_arm.position.y = lerpf(_spring_arm.position.y, target_y, minf(1.0, 10.5 * dt))
	_camera.fov = lerpf(_camera.fov, target_fov, minf(1.0, 8.5 * dt))

	var shake_x := 0.0
	var shake_y := 0.0
	if shake_strength > 0.001:
		shake_x = randf_range(-shake_strength, shake_strength)
		shake_y = randf_range(-shake_strength, shake_strength)
		shake_strength = lerpf(shake_strength, 0.0, minf(1.0, 14.0 * dt))
	else:
		shake_strength = 0.0

	_camera.h_offset = bob_x + shake_x
	_camera.v_offset = bob_y + shake_y


func reset_camera(yaw: float, pitch: float, set_current_and_margin: bool = true) -> void:
	_cam_lag_offset = Vector3.ZERO
	_cam_lag_vel = Vector3.ZERO
	_cam_bob_weight = 0.0
	_cam_land_dip = 0.0
	cam_land_dip_v = 0.0
	_cam_roll = 0.0
	_cam_sprint_blend = 0.0
	_cam_sprint_burst = 0.0
	sprint_cam_intensity = 0.0
	_cam_shoulder_smooth = CAM_SHOULDER_EXPLORE
	if is_instance_valid(_cam_pivot):
		_cam_pivot.position = Vector3(0.0, CAM_PIVOT_HEIGHT, 0.0)
		_cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
	if is_instance_valid(_spring_arm):
		if set_current_and_margin:
			_spring_arm.margin = CAM_SPRING_MARGIN
		_spring_arm.spring_length = CAM_LEN_EXPLORE
		_spring_arm.position = Vector3(CAM_SHOULDER_EXPLORE, 0.0, 0.0)
	if is_instance_valid(_camera):
		_camera.fov = CAM_FOV_EXPLORE
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
		if set_current_and_margin:
			_camera.current = true
