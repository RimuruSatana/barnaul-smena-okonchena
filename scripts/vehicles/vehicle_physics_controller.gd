extends Node
## Физика транспорта CarBase: подвеска, колёса, КПП 1-5+R, занос/anti-roll, следы шин, переворот и камера погони.

const VehicleVisualKit := preload("res://scripts/vehicles/vehicle_visual_kit.gd")
const VehicleChaseCameraScript := preload("res://scripts/vehicles/vehicle_chase_camera.gd")

const GEAR_MAX_FRAC: Array[float] = [0.24, 0.43, 0.64, 0.84, 1.02]
const GEAR_TORQUE_MULT: Array[float] = [1.46, 1.20, 1.00, 0.85, 0.72]
const CHASSIS_PROFILES: Dictionary = {
	"2109": {"drive": "FWD", "stiffness": 52.0, "travel": 0.20, "roll_influence": 0.14, "anti_roll": 6.8, "pitch_weight": 0.32, "front_grip": 3.50, "rear_grip": 3.35, "drift_rear_grip": 1.05, "drift_assist": 0.78},
	"sedan": {"drive": "RWD", "stiffness": 56.0, "travel": 0.20, "roll_influence": 0.14, "anti_roll": 7.2, "pitch_weight": 0.30, "front_grip": 3.55, "rear_grip": 3.15, "drift_rear_grip": 0.98, "drift_assist": 0.85},
	"dps": {"drive": "AWD", "stiffness": 62.0, "travel": 0.20, "roll_influence": 0.12, "anti_roll": 8.4, "pitch_weight": 0.24, "front_grip": 3.85, "rear_grip": 3.65, "drift_rear_grip": 1.18, "drift_assist": 0.80},
	"suv": {"drive": "AWD", "stiffness": 54.0, "travel": 0.24, "roll_influence": 0.17, "anti_roll": 6.8, "pitch_weight": 0.34, "front_grip": 3.55, "rear_grip": 3.45, "drift_rear_grip": 1.22, "drift_assist": 0.74},
	"gazelle": {"drive": "RWD", "stiffness": 58.0, "travel": 0.22, "roll_influence": 0.18, "anti_roll": 7.2, "pitch_weight": 0.36, "front_grip": 3.25, "rear_grip": 3.15, "drift_rear_grip": 1.12, "drift_assist": 0.70},
	"omon": {"drive": "AWD", "stiffness": 68.0, "travel": 0.24, "roll_influence": 0.13, "anti_roll": 9.4, "pitch_weight": 0.22, "front_grip": 3.75, "rear_grip": 3.65, "drift_rear_grip": 1.30, "drift_assist": 0.72},
}

var cam: VehicleChaseCameraScript = null

var engine_rpm_norm: float = 0.0
var gear_shift_timer: float = 0.0
var _shift_cooldown: float = 0.0
var _gear_shift_kick: float = 0.0
var _long_accel_smooth: float = 0.0
var _lat_accel_smooth: float = 0.0
var _current_front_grip: float = 3.35
var _current_rear_grip: float = 2.95
var _traction_wheel_count: int = 4
var _prev_skid_pos: Array[Vector3] = []
var _prev_skid_valid: Array[bool] = []
var _flipped_timer: float = 0.0
var _flip_recovering: bool = false
var _mud_detector: Area3D = null

var _car: VehicleBody3D = null
var _audio: Node = null
var _fx: Node = null


func setup(car: VehicleBody3D, audio_rig: Node, fx_rig: Node) -> Dictionary:
	_car = car
	_audio = audio_rig
	_fx = fx_rig
	var prof: Dictionary = CHASSIS_PROFILES.get(str(car.car_id), CHASSIS_PROFILES["sedan"])
	car.suspension_stiffness_val = float(prof.get("stiffness", car.suspension_stiffness_val))
	car.suspension_travel_val = float(prof.get("travel", car.suspension_travel_val))
	car.suspension_roll_influence = float(prof.get("roll_influence", car.suspension_roll_influence))
	car.anti_roll_strength = float(prof.get("anti_roll", car.anti_roll_strength))
	car.front_grip_base = float(prof.get("front_grip", car.front_grip_base))
	car.rear_grip_base = float(prof.get("rear_grip", car.rear_grip_base))
	car.drift_rear_grip = float(prof.get("drift_rear_grip", car.drift_rear_grip))
	_current_front_grip = car.front_grip_base
	_current_rear_grip = car.rear_grip_base
	_setup_mud_detector()
	cam = VehicleChaseCameraScript.new()
	_car.add_child(cam)
	cam.setup(_car)
	return prof


func _setup_mud_detector() -> void:
	_mud_detector = Area3D.new()
	_mud_detector.name = "MudDetector"
	_mud_detector.collision_layer = 0
	_mud_detector.collision_mask = 16
	_mud_detector.monitoring = true
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.6
	col.shape = sphere
	col.position = Vector3(0.0, 0.4, 0.0)
	_mud_detector.add_child(col)
	_car.add_child(_mud_detector)


func collect_wheels(chassis_profile: Dictionary) -> void:
	_car._wheels.clear()
	_car._front_wheels.clear()
	_car._rear_wheels.clear()
	_car._wheel_nodes.clear()
	_car._wheel_base_ys.clear()
	_prev_skid_pos.clear()
	_prev_skid_valid.clear()
	_traction_wheel_count = 0

	var drive_type := str(chassis_profile.get("drive", "AWD"))
	var max_force := maxf(24000.0, _car.mass * 9.8 * 2.2)
	var sqrt_stiff := sqrt(maxf(1.0, _car.suspension_stiffness_val))
	var comp_damp := 0.68 * sqrt_stiff
	var relax_damp := 0.90 * sqrt_stiff

	for child in _car.get_children():
		if not (child is VehicleWheel3D):
			continue
		var w := child as VehicleWheel3D
		_car._wheels.append(w)
		_prev_skid_pos.append(Vector3.ZERO)
		_prev_skid_valid.append(false)
		var is_front := w.use_as_steering or ("FL" in w.name) or ("FR" in w.name)
		w.use_as_traction = is_front if drive_type == "FWD" else ((not is_front) if drive_type == "RWD" else true)
		if w.use_as_traction:
			_traction_wheel_count += 1
		var old_rest := w.wheel_rest_length
		var new_rest := maxf(old_rest, _car.suspension_travel_val)
		if new_rest > old_rest + 0.001:
			w.position.y += (new_rest - old_rest) * 0.42
			w.wheel_rest_length = new_rest
		_car._wheel_base_ys.append(w.position.y)
		w.wheel_roll_influence = _car.suspension_roll_influence
		w.suspension_max_force = max_force
		w.suspension_stiffness = _car.suspension_stiffness_val
		w.damping_compression = comp_damp
		w.damping_relaxation = relax_damp
		w.suspension_travel = _car.suspension_travel_val
		if is_front:
			w.wheel_friction_slip = _car.front_grip_base
			_car._front_wheels.append(w)
		else:
			w.wheel_friction_slip = _car.rear_grip_base
			_car._rear_wheels.append(w)
		_attach_wheel_visual(w)
	if _traction_wheel_count <= 0:
		_traction_wheel_count = max(1, _car._wheels.size())


func _attach_wheel_visual(wheel: VehicleWheel3D) -> void:
	for c in wheel.get_children():
		if c is MeshInstance3D or c.name == "WheelVisual":
			if c is Node3D and not ((c as Node3D) in _car._wheel_nodes):
				_car._wheel_nodes.append(c as Node3D)
			return
	var holder := Node3D.new()
	holder.name = "WheelVisual"
	wheel.add_child(holder)
	_car._wheel_nodes.append(holder)
	VehicleVisualKit.build_wheel_mesh_into(holder, wheel.wheel_radius, wheel.position.x < 0.0)


func clear_wheel_brakes() -> void:
	for w in _car._wheels:
		if is_instance_valid(w):
			w.brake = 0.0


func any_wheel_in_contact() -> bool:
	for w in _car._wheels:
		if is_instance_valid(w) and w.is_in_contact():
			return true
	return false


func teleport_car(pos: Vector3, yaw_deg: float) -> void:
	var safe_pos := pos
	if _car.is_inside_tree() and _car.get_world_3d() != null:
		var space := _car.get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(Vector3(pos.x, pos.y + 4.0, pos.z), Vector3(pos.x, pos.y - 6.0, pos.z), 1)
			q.exclude = [_car.get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var gy: float = (hit["position"] as Vector3).y
				safe_pos.y = clampf(gy + 0.16, gy + 0.10, gy + 0.32)
	var xf := Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(yaw_deg), 0.0)), safe_pos)
	_car.global_transform = xf
	_car.engine_force = 0.0; _car.brake = 0.0; _car.steering = 0.0
	clear_wheel_brakes()
	_car.linear_velocity = Vector3.ZERO; _car.angular_velocity = Vector3.ZERO
	_car._prev_linear_vel = Vector3.ZERO; _car._prev_vy = 0.0
	reset_flip_timers()
	_car._spawn_grace_timer = 0.5
	PhysicsServer3D.body_set_state(_car.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer3D.body_set_state(_car.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(_car.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	_car.call("reset_suspension_and_wake")
	cam.reset_on_teleport(safe_pos, yaw_deg)


func reset_flip_timers() -> void:
	_flipped_timer = 0.0
	_flip_recovering = false


func step_driving_physics(delta: float, dt: float, speed_mps: float, speed_kmh: float, raw_accel: Vector3, throttle: float, steer_input: float, handbrake: bool, ai_service_brake: float, chassis_profile: Dictionary, weather_grip: float) -> void:
	_gear_shift_kick = maxf(0.0, _gear_shift_kick - delta * 4.5)
	var mud_grip := _compute_mud_grip_multiplier()
	var grip_mult := mud_grip * weather_grip
	var fwd := _car.global_transform.basis.z
	var right_dir := _car.global_transform.basis.x
	var forward_speed := _car.linear_velocity.dot(fwd)
	var lateral_vel := _car.linear_velocity.dot(right_dir)

	var raw_long := clampf(raw_accel.dot(fwd), -24.0, 20.0)
	var raw_lat := clampf(raw_accel.dot(right_dir), -22.0, 22.0)
	_long_accel_smooth = lerpf(_long_accel_smooth, raw_long, clampf(8.5 * delta, 0.0, 1.0))
	_lat_accel_smooth = lerpf(_lat_accel_smooth, raw_lat, clampf(8.5 * delta, 0.0, 1.0))

	_update_gearbox(delta, forward_speed, throttle, handbrake)
	_audio.update_engine_audio(delta, speed_kmh, throttle, {
		"is_destroyed": _car.is_destroyed, "car_id": _car.car_id, "rpm_norm": engine_rpm_norm,
		"engine_level": _car.engine_level, "player_driving": _car.player_driving, "ai_controlled": _car.ai_controlled,
		"gear_shift_timer": gear_shift_timer, "weather_grip": weather_grip,
		"any_wheel_contact": any_wheel_in_contact(), "top_speed_kmh": _car.top_speed_kmh,
	})
	_apply_anti_roll(speed_mps)
	_update_flip_recovery(delta, speed_mps, steer_input)

	if speed_mps > 1.5:
		_car.apply_central_force(-_car.linear_velocity * speed_mps * (_car.mass * 0.00038))

	var max_steer := lerpf(0.56, 0.22, clampf(speed_kmh / 128.0, 0.0, 1.0))
	var slip_angle := atan2(lateral_vel, maxf(3.0, absf(forward_speed)))
	var drift_assist := float(chassis_profile.get("drift_assist", 0.72))
	if _car.player_driving:
		drift_assist *= float(GameManager.get_hero_profile().get("drift_control_bonus", 1.0))
	var counter_assist := 0.0
	if _car.player_driving and any_wheel_in_contact() and forward_speed > 5.5 and absf(slip_angle) > 0.14:
		counter_assist = clampf(slip_angle * 0.38 * drift_assist, -0.22, 0.22)
		if absf(steer_input) > 0.1 and signf(steer_input) == signf(counter_assist):
			counter_assist *= 0.45
	var target_steer := clampf(steer_input * max_steer + counter_assist, -0.62, 0.62)
	_car.steering = lerpf(_car.steering, target_steer, clampf((12.0 if absf(steer_input) < 0.05 else 9.5) * delta, 0.0, 1.0))
	if is_instance_valid(_car._steering_wheel):
		_car._steering_wheel.rotation.z = -_car.steering * 2.4

	var max_mps: float = float(_car.call("get_effective_top_speed_kmh")) / 3.6
	var max_rev_mps := 38.0 / 3.6
	var traction_scale := 4.0 / float(max(1, _traction_wheel_count))
	var has_spoiler: bool = is_instance_valid(_car._spoiler_node) and bool(_car._spoiler_node.visible)
	var drive_type := str(chassis_profile.get("drive", "AWD"))
	var wt_norm := clampf(_long_accel_smooth / 14.0, -0.32, 0.28)
	var abs_slip := absf(slip_angle)
	var slip_dropoff := lerpf(1.0, 0.76, clampf((abs_slip - 0.175) / 0.45, 0.0, 1.0)) if abs_slip > 0.175 else 1.0

	var target_front: float = float(_car.front_grip_base) * grip_mult * (1.0 - wt_norm * 0.48) * slip_dropoff
	var target_rear: float = float(_car.rear_grip_base) * grip_mult * (1.0 + wt_norm * 0.55) * slip_dropoff
	if has_spoiler and speed_kmh > 35.0:
		target_rear += 0.38 * clampf((speed_kmh - 35.0) / 90.0, 0.0, 1.0) * grip_mult

	var hard_braking := false
	if handbrake:
		_car.engine_force = 0.0; _car.brake = 0.0
		for w in _car._front_wheels: w.brake = 0.0
		for w in _car._rear_wheels: w.brake = _car.base_brake_force * 0.85
		target_rear = _car.drift_rear_grip * grip_mult
		target_front *= 1.08
	else:
		clear_wheel_brakes()
		if _car.ai_controlled and ai_service_brake > 0.05:
			_car.engine_force = 0.0
			_car.brake = _car.base_brake_force * (0.45 + 0.95 * ai_service_brake)
			hard_braking = ai_service_brake > 0.65 and speed_kmh > 22.0
		elif throttle > 0.05:
			if forward_speed < -0.6:
				_car.engine_force = 0.0; _car.brake = _car.base_brake_force * 1.30; hard_braking = speed_kmh > 18.0
			else:
				var g_idx := clampi(_car.current_gear - 1, 0, GEAR_TORQUE_MULT.size() - 1)
				var shift_cut := 0.24 if gear_shift_timer > 0.0 else 1.0
				var speed_factor := clampf(1.0 - (forward_speed / maxf(1.0, max_mps)), 0.0, 1.0)
				_car.engine_force = throttle * _car.base_engine_force * _car.engine_mult * GEAR_TORQUE_MULT[g_idx] * shift_cut * (0.38 + 0.62 * speed_factor) * traction_scale
				_car.brake = 0.0
				if drive_type == "RWD" and _car.player_driving and speed_kmh > 28.0 and absf(steer_input) > 0.55 and throttle > 0.75:
					target_rear *= 0.80
		elif throttle < -0.05:
			if forward_speed > 0.6:
				_car.engine_force = 0.0; _car.brake = _car.base_brake_force * 1.32; hard_braking = speed_kmh > 22.0
			else:
				_car.engine_force = throttle * _car.base_engine_force * 0.68 * clampf(1.0 - (-forward_speed / max_rev_mps), 0.0, 1.0) * traction_scale
				_car.brake = 0.0
		else:
			_car.engine_force = 0.0
			_car.brake = (_car.base_brake_force * 0.55) if _car.ai_controlled else (8.0 if speed_kmh < 4.5 else 1.4)

	if any_wheel_in_contact():
		var pitch_w := float(chassis_profile.get("pitch_weight", 0.38))
		var pitch_cmd := 1.0 if hard_braking else ((-throttle * 0.72) if (throttle > 0.2 and forward_speed >= 0.0 and speed_kmh < 95.0) else (0.55 if (handbrake and speed_kmh > 18.0) else 0.0))
		if absf(pitch_cmd) > 0.02:
			_car.apply_torque(right_dir * (pitch_cmd * _car.mass * pitch_w * 2.2))

		if speed_kmh > 16.0:
			if handbrake:
				var yaw_damp := 1.45 if (absf(_car.angular_velocity.y) > 1.75 or (absf(steer_input) > 0.1 and signf(steer_input) != signf(_car.angular_velocity.y))) else 0.78
				_car.apply_torque(Vector3.UP * (-_car.angular_velocity.y * _car.mass * yaw_damp))
				if speed_kmh > 25.0 and absf(steer_input) > 0.25:
					_car.apply_torque(Vector3.UP * (steer_input * _car.mass * 0.42))
			else:
				if abs_slip > 0.36:
					_car.apply_central_force(right_dir * (-lateral_vel * _car.mass * 0.75 * clampf((abs_slip - 0.36) / 0.55, 0.0, 1.0)))
				if absf(_car.angular_velocity.y) > 1.35:
					_car.apply_torque(Vector3.UP * (-_car.angular_velocity.y * _car.mass * 0.95))
				elif _car.ai_controlled:
					_car.apply_central_force(right_dir * (-lateral_vel * _car.mass * 1.15))

	var grip_rate := 11.0 if handbrake else 7.5
	_current_front_grip = lerpf(_current_front_grip, target_front, clampf(grip_rate * delta, 0.0, 1.0))
	_current_rear_grip = lerpf(_current_rear_grip, target_rear, clampf(grip_rate * delta, 0.0, 1.0))
	for w in _car._front_wheels: w.wheel_friction_slip = _current_front_grip
	for w in _car._rear_wheels: w.wheel_friction_slip = _current_rear_grip

	var sliding: bool = ((handbrake and speed_kmh > 18.0) or (abs_slip > 0.24 and speed_kmh > 26.0) or (hard_braking and speed_kmh > 34.0)) and not _car.is_destroyed and any_wheel_in_contact()
	var launch_spin: bool = (throttle > 0.85 and speed_kmh > 2.0 and speed_kmh < 22.0 and _car.current_gear == 1 and not _car.is_destroyed and any_wheel_in_contact())
	_fx.set_wheel_fx(sliding or launch_spin, speed_kmh > 16.0 and mud_grip < 0.95 and not _car.is_destroyed, (_car.brake > 6.0) or (throttle < -0.05) or handbrake)
	_emit_wheel_skidmarks(sliding or launch_spin, hard_braking, mud_grip < 0.95, abs_slip)
	_audio.update_screech(sliding, launch_spin, abs_slip, handbrake, _car.player_driving)

	if _car.player_driving:
		cam.update_chase_camera(dt, speed_kmh, fwd, forward_speed, throttle, mud_grip, handbrake, _gear_shift_kick)


func _update_gearbox(delta: float, forward_speed: float, throttle: float, handbrake: bool) -> void:
	if gear_shift_timer > 0.0: gear_shift_timer = maxf(0.0, gear_shift_timer - delta)
	if _shift_cooldown > 0.0: _shift_cooldown = maxf(0.0, _shift_cooldown - delta)

	var top_mps := maxf(10.0, float(_car.call("get_effective_top_speed_kmh")) / 3.6)
	if forward_speed < -0.5 or (throttle < -0.15 and forward_speed < 0.8):
		_car.current_gear = -1
		var target_rev := lerpf(1050.0, 5400.0, clampf(absf(forward_speed) / 10.5, 0.0, 1.0)) + absf(throttle) * 550.0
		_car.engine_rpm = lerpf(_car.engine_rpm, clampf(target_rev, 850.0, 6200.0), clampf(delta * 9.0, 0.0, 1.0))
		engine_rpm_norm = clampf((_car.engine_rpm - 850.0) / 5550.0, 0.0, 1.0)
		return

	if _car.current_gear < 1: _car.current_gear = 1
	var g_idx := clampi(_car.current_gear - 1, 0, GEAR_MAX_FRAC.size() - 1)
	var g_min_mps := (GEAR_MAX_FRAC[g_idx - 1] * 0.62 * top_mps) if g_idx > 0 else 0.0
	var g_max_mps := GEAR_MAX_FRAC[g_idx] * top_mps
	var gear_prog := clampf((maxf(0.0, forward_speed) - g_min_mps) / maxf(2.0, g_max_mps - g_min_mps), 0.0, 1.12)
	var target_rpm := clampf(lerpf(1450.0 if _car.current_gear > 1 else 880.0, 6350.0, gear_prog) + maxf(0.0, throttle) * (650.0 if forward_speed < 3.0 else 280.0), 880.0, 6500.0)
	if gear_shift_timer > 0.0: target_rpm = maxf(1230.0, _car.engine_rpm * 0.78)
	_car.engine_rpm = lerpf(_car.engine_rpm, target_rpm, clampf((11.0 if target_rpm > _car.engine_rpm else 6.5) * delta, 0.0, 1.0))

	if _shift_cooldown <= 0.0 and not handbrake:
		if _car.current_gear < 5 and _car.engine_rpm >= 5850.0 and throttle > 0.12 and forward_speed > 3.5:
			_car.current_gear += 1; gear_shift_timer = 0.13; _shift_cooldown = 0.42; _gear_shift_kick = 1.0
			_car.engine_rpm = maxf(2650.0, _car.engine_rpm * 0.58)
			if _car.player_driving:
				_audio.play_sfx("gear_shift_clunk", _car.global_position)
				if throttle > 0.65 and (_car.engine_level >= 1 or _car.car_id in ["dps", "suv"]):
					_audio.play_sfx("gear_shift_exhaust_pop", _car.global_position - _car.global_transform.basis.z * 1.8)
		elif _car.current_gear > 1 and (_car.engine_rpm <= 2150.0 or forward_speed < g_min_mps * 0.92):
			_car.current_gear -= 1; _shift_cooldown = 0.35; _car.engine_rpm = minf(5200.0, _car.engine_rpm * 1.24)
			if _car.player_driving: _audio.play_sfx("gear_shift_clunk", _car.global_position)
	engine_rpm_norm = clampf((_car.engine_rpm - 850.0) / 5650.0, 0.0, 1.0)


func _apply_anti_roll(speed_mps: float) -> void:
	var up_dir := _car.global_transform.basis.y.normalized()
	var up_dot := up_dir.dot(Vector3.UP)
	var fwd := _car.global_transform.basis.z.normalized()
	var right_axis := _car.global_transform.basis.x.normalized()
	if up_dot > 0.35 and any_wheel_in_contact():
		var roll_error := right_axis.y
		var roll_vel := _car.angular_velocity.dot(fwd)
		var mild := clampf((absf(roll_error) - 0.05) / 0.18, 0.0, 1.0)
		var danger := clampf((0.86 - up_dot) / 0.36, 0.0, 1.0)
		var strength := lerpf(lerpf(_car.anti_roll_strength * 0.45, _car.anti_roll_strength * 1.15, mild), _car.anti_roll_strength * 3.4, danger)
		_car.apply_torque(fwd * ((-roll_error * strength - roll_vel * lerpf(0.55, 2.1, danger)) * _car.mass))
	if speed_mps > 6.0:
		var has_spoiler: bool = is_instance_valid(_car._spoiler_node) and bool(_car._spoiler_node.visible)
		_car.apply_central_force(-up_dir * speed_mps * (30.0 if has_spoiler else 20.0))


func _emit_wheel_skidmarks(is_sliding: bool, is_hard_brake: bool, is_dirt: bool, abs_slip: float) -> void:
	if _car.is_destroyed or _car._wheels.is_empty(): return
	var vfx: VfxManager = null
	for i in range(_car._wheels.size()):
		var w: VehicleWheel3D = _car._wheels[i]
		if not is_instance_valid(w) or not w.is_in_contact():
			if i < _prev_skid_valid.size(): _prev_skid_valid[i] = false
			continue
		if not ((is_sliding and ((w in _car._rear_wheels) or abs_slip > 0.30)) or is_hard_brake):
			_prev_skid_valid[i] = false; continue
		var pt: Vector3 = w.get_contact_point()
		if not _prev_skid_valid[i]:
			_prev_skid_pos[i] = pt; _prev_skid_valid[i] = true; continue
		if pt.distance_squared_to(_prev_skid_pos[i]) >= 0.14 * 0.14:
			if vfx == null: vfx = VfxManager.get_or_create(_car.get_tree())
			if vfx != null:
				vfx.emit_skidmark(_prev_skid_pos[i], pt, w.get_contact_normal(), 0.25, clampf(0.42 + abs_slip * 0.95 + (0.25 if is_hard_brake else 0.0), 0.30, 0.82), is_dirt)
			_prev_skid_pos[i] = pt


func _update_flip_recovery(delta: float, speed_mps: float, steer_input: float) -> void:
	var up_dot := _car.global_transform.basis.y.normalized().dot(Vector3.UP)
	if up_dot > 0.72: reset_flip_timers(); return
	if up_dot < 0.25 and speed_mps < 3.0 and (_car.player_driving or _car.ai_controlled):
		_flipped_timer += delta
		if (_car.player_driving and ((absf(steer_input) > 0.25 and _flipped_timer > 0.35) or _flipped_timer > 1.8)) or (_car.ai_controlled and _flipped_timer > 2.2):
			_flip_recovering = true
	if not _flip_recovering: return
	if _flipped_timer > 4.6:
		var fwd_flat := Vector3(_car.global_transform.basis.z.x, 0.0, _car.global_transform.basis.z.z)
		_car.call("teleport_to", _car.global_position + Vector3.UP * 0.65, rad_to_deg(atan2(fwd_flat.x, fwd_flat.z)) if fwd_flat.length_squared() > 0.01 else 0.0)
		return
	var fwd := _car.global_transform.basis.z.normalized()
	var right_axis := _car.global_transform.basis.x.normalized()
	var roll_dir := signf(steer_input) if (_car.player_driving and absf(steer_input) > 0.25) else (-signf(right_axis.y) if absf(right_axis.y) > 0.08 else 1.0)
	if _car.linear_velocity.y < 1.8: _car.apply_central_force(Vector3.UP * _car.mass * 12.5)
	_car.apply_torque(fwd * clampf((roll_dir * 3.4 - _car.angular_velocity.dot(fwd)) * 3.2, -10.0, 10.0) * _car.mass)
	if absf(fwd.y) > 0.45:
		_car.apply_torque(right_axis * (fwd.y * 4.5 - _car.angular_velocity.dot(right_axis) * 1.4) * _car.mass)


func _compute_mud_grip_multiplier() -> float:
	if not is_instance_valid(_mud_detector): return 1.0
	for area in _mud_detector.get_overlapping_areas():
		if area.is_in_group("mud_zone") or "mud" in area.name.to_lower():
			return 0.78 if _car.tire_mode == "offroad" else 0.45
	return 1.0
