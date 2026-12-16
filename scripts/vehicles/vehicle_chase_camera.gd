extends Node
## Следящая камера транспорта CarBase: плавный возврат за спину, смещение в заносе, крен и микротряска.

var cam_pivot: Node3D = null
var spring_arm: SpringArm3D = null
var camera: Camera3D = null
var cam_pitch: float = -0.22
var cam_idle_timer: float = 0.0
var cam_distances: Array[float] = [4.8, 6.4, 8.6]
var cam_dist_idx: int = 1
var cam_impact_shake: float = 0.0
var look_back: bool = false

var _cam_look_offset_x: float = 0.0
var _cam_roll: float = 0.0
var _cam_noise_t: float = 0.0
var _look_back_offset: float = 0.0
var _car: VehicleBody3D = null


func setup(car: VehicleBody3D) -> void:
	_car = car
	cam_pivot = Node3D.new()
	cam_pivot.name = "CarCamPivot"
	cam_pivot.top_level = true
	_car.add_child(cam_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.name = "SpringArm3D"
	spring_arm.collision_mask = 1
	spring_arm.spring_length = cam_distances[cam_dist_idx]
	spring_arm.margin = 0.25
	cam_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 72.0
	camera.current = false
	spring_arm.add_child(camera)


func update_chase_camera(delta: float, speed_kmh: float, fwd: Vector3, forward_speed: float, throttle: float, grip_mult: float, handbrake: bool, gear_shift_kick: float) -> void:
	if not is_instance_valid(cam_pivot) or not is_instance_valid(spring_arm) or not is_instance_valid(camera):
		return
	var speed_norm := clampf(speed_kmh / 135.0, 0.0, 1.0)
	var target_pivot_pos := _car.global_position + Vector3(0.0, 1.48, 0.0)
	var hf := clampf(lerpf(16.0, 24.0, speed_norm) * delta, 0.0, 1.0)
	var vf := clampf(12.0 * delta, 0.0, 1.0)
	var cp := cam_pivot.global_position
	cam_pivot.global_position = Vector3(lerpf(cp.x, target_pivot_pos.x, hf), lerpf(cp.y, target_pivot_pos.y, vf), lerpf(cp.z, target_pivot_pos.z, hf))

	look_back = Input.is_key_pressed(KEY_C)
	cam_idle_timer += delta
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if cam_idle_timer > 0.65 and speed_kmh > 6.0 and flat_fwd.length_squared() > 0.01:
		flat_fwd = flat_fwd.normalized()
		var aim_dir := flat_fwd
		var follow_rate := 4.8
		if forward_speed > 2.5:
			var flat_vel := Vector3(_car.linear_velocity.x, 0.0, _car.linear_velocity.z)
			if flat_vel.length_squared() > 0.25:
				aim_dir = flat_fwd.lerp(flat_vel.normalized(), 0.45).normalized()
			follow_rate = lerpf(4.0, 6.2, speed_norm)
		elif forward_speed < -2.5:
			follow_rate = 1.2
		_car._cam_yaw = lerp_angle(_car._cam_yaw, atan2(-aim_dir.x, -aim_dir.z), clampf(follow_rate * delta, 0.0, 1.0))
		if not look_back:
			cam_pitch = lerpf(cam_pitch, -0.22, clampf(3.2 * delta, 0.0, 1.0))

	_look_back_offset = lerpf(_look_back_offset, PI if look_back else 0.0, clampf(12.0 * delta, 0.0, 1.0))
	cam_pivot.rotation = Vector3(cam_pitch, _car._cam_yaw + _look_back_offset, 0.0)

	var braking_hard := (_car.brake > 15.0 or (throttle < -0.05 and forward_speed > 2.5) or handbrake) and speed_kmh > 15.0
	var shift_pull := sin(gear_shift_kick * PI) * 0.24 if gear_shift_kick > 0.0 else 0.0
	spring_arm.spring_length = lerpf(spring_arm.spring_length, cam_distances[cam_dist_idx] + speed_norm * 1.25 - (0.52 if braking_hard else 0.0) + shift_pull, clampf(7.5 * delta, 0.0, 1.0))
	camera.fov = lerpf(camera.fov, lerpf(70.0, 92.0, speed_norm) + (2.6 if throttle > 0.3 else 0.0) + shift_pull * 4.5, clampf(6.5 * delta, 0.0, 1.0))

	var lateral_drift := _car.linear_velocity.dot(_car.global_transform.basis.x)
	var look_sign := -1.0 if look_back else 1.0
	_cam_look_offset_x = lerpf(_cam_look_offset_x, clampf(-_car.steering * 1.25 + lateral_drift * 0.14, -1.15, 1.15) * look_sign, clampf(6.8 * delta, 0.0, 1.0))
	spring_arm.position.x = _cam_look_offset_x
	_cam_roll = lerpf(_cam_roll, clampf(-_car.steering * 0.062 + lateral_drift * 0.0055, -0.058, 0.058) * look_sign, clampf(6.5 * delta, 0.0, 1.0))
	camera.rotation.z = _cam_roll

	_cam_noise_t += delta
	cam_impact_shake = maxf(0.0, cam_impact_shake - delta * 2.2)
	var shake_amp := clampf((speed_kmh - 95.0) / 50.0, 0.0, 1.0) * 0.018 + ((0.024 * clampf(speed_kmh / 45.0, 0.2, 1.0)) if (grip_mult < 0.95 and speed_kmh > 8.0) else 0.0) + cam_impact_shake
	if shake_amp > 0.0005:
		camera.h_offset = (sin(_cam_noise_t * 37.0) * 0.6 + cos(_cam_noise_t * 53.0) * 0.4) * shake_amp
		camera.v_offset = (cos(_cam_noise_t * 43.0) * 0.6 + sin(_cam_noise_t * 61.0) * 0.4) * shake_amp
	else:
		camera.h_offset = lerpf(camera.h_offset, 0.0, clampf(15.0 * delta, 0.0, 1.0))
		camera.v_offset = lerpf(camera.v_offset, 0.0, clampf(15.0 * delta, 0.0, 1.0))


func sync_camera_active(active: bool) -> void:
	if is_instance_valid(camera):
		camera.current = active
		if not active:
			camera.h_offset = 0.0; camera.v_offset = 0.0; camera.rotation.z = 0.0
	if is_instance_valid(spring_arm) and not active:
		spring_arm.position.x = 0.0
	if active:
		var fwd := _car.global_transform.basis.z
		_car._cam_yaw = atan2(-fwd.x, -fwd.z)
		cam_pitch = -0.22; _cam_look_offset_x = 0.0; _cam_roll = 0.0
		cam_impact_shake = 0.0; look_back = false; _look_back_offset = 0.0
		cam_pivot.global_position = _car.global_position + Vector3(0.0, 1.48, 0.0)


func reset_on_teleport(safe_pos: Vector3, yaw_deg: float) -> void:
	if is_instance_valid(cam_pivot):
		cam_pivot.global_position = safe_pos + Vector3(0.0, 1.85, 0.0)
		_car._cam_yaw = deg_to_rad(yaw_deg) + PI
		cam_pivot.rotation = Vector3(cam_pitch, _car._cam_yaw, 0.0)
