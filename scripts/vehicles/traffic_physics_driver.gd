extends Node
## Физическое управление трафиком: 4-лучевая подвеска, стабилизация крена, Pure Pursuit тяга/тормоз и руление колёс.

var _tc: RigidBody3D = null


func setup(tc: RigidBody3D) -> void:
	_tc = tc


func apply_suspension_forces(delta: float) -> void:
	var dt := maxf(delta, 0.004)
	var mass_val: float = float(_tc.mass)
	var stiffness := mass_val * 17.5
	var damping := mass_val * 3.6
	var rest_len := 0.86
	var grounded := 0
	var basis_cur := _tc.global_transform.basis
	var rays: Array = _tc._wheel_rays
	var offsets: Array = _tc._wheel_offsets
	var prev_comp: Array = _tc._prev_wheel_comp

	for i in range(rays.size()):
		var wray := rays[i] as RayCast3D
		if not is_instance_valid(wray) or not wray.enabled:
			continue
		wray.force_raycast_update()
		if wray.is_colliding():
			grounded += 1
			var hit_p := wray.get_collision_point()
			var ray_world_orig := _tc.global_position + basis_cur * wray.position
			var comp := clampf(rest_len - ray_world_orig.distance_to(hit_p), 0.0, 0.36)
			var comp_vel := (comp - float(prev_comp[i])) / dt
			prev_comp[i] = comp
			var force_y := clampf(comp * stiffness + comp_vel * damping, 0.0, mass_val * 22.0)
			var hit_n := wray.get_collision_normal()
			if hit_n.y < 0.35: hit_n = Vector3.UP
			_tc.apply_force(hit_n * force_y, basis_cur * (offsets[i] as Vector3))
		else:
			prev_comp[i] = lerpf(float(prev_comp[i]), 0.0, clampf(8.0 * dt, 0.0, 1.0))

	_tc._grounded_wheels = grounded
	var up_dir := basis_cur.y.normalized()
	if up_dir.dot(Vector3.UP) > 0.30 and grounded > 0:
		_tc.apply_torque(up_dir.cross(Vector3.UP) * mass_val * 14.0)


func drive_physics_toward(target_world: Vector3, desired_speed: float, steer_bias: float, delta: float) -> void:
	var fwd := -_tc.global_transform.basis.z
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	flat_fwd = flat_fwd.normalized() if flat_fwd.length_squared() >= 0.001 else Vector3.FORWARD
	var right_dir := Vector3(-flat_fwd.z, 0.0, flat_fwd.x)

	var fwd_speed := _tc.linear_velocity.dot(flat_fwd)
	var lat_vel := _tc.linear_velocity.dot(right_dir)
	_tc.current_speed = maxf(0.0, fwd_speed)
	var mass_val: float = float(_tc.mass)

	if int(_tc._grounded_wheels) > 0:
		if desired_speed <= 0.15 and absf(fwd_speed) < 0.85:
			_tc.linear_velocity.x = move_toward(_tc.linear_velocity.x, 0.0, 18.0 * delta)
			_tc.linear_velocity.z = move_toward(_tc.linear_velocity.z, 0.0, 18.0 * delta)
		else:
			var spd_err := desired_speed - fwd_speed
			var max_push := mass_val * 11.5 if spd_err > 0.0 else mass_val * 18.5
			_tc.apply_central_force(flat_fwd * clampf(spd_err * mass_val * 4.5, -max_push, max_push))

		var grip_k := 2.2 if int(_tc._state) == 8 else 6.2
		_tc.apply_central_force(right_dir * (-lat_vel * mass_val * grip_k))

		var to_tgt := Vector3(target_world.x - _tc.global_position.x, 0.0, target_world.z - _tc.global_position.z)
		var desired_yaw := _tc.rotation.y
		if to_tgt.length_squared() > 0.35:
			var td := to_tgt.normalized()
			desired_yaw = atan2(-td.x, -td.z)
		var yaw_err := clampf(wrapf(desired_yaw - _tc.rotation.y, -PI, PI) + steer_bias * 0.25, -1.2, 1.2)
		var steer_torque := clampf(yaw_err * 4.2 - _tc.angular_velocity.y * 0.92, -1.4, 1.4) * mass_val * 2.8
		_tc.apply_torque(Vector3.UP * steer_torque)
		set_front_steer(clampf(yaw_err, -0.45, 0.45), delta)
	else:
		set_front_steer(0.0, delta)


func set_front_steer(angle_rad: float, delta: float) -> void:
	for fw_v in _tc._front_wheels:
		var fw := fw_v as Node3D
		if is_instance_valid(fw): fw.rotation.y = move_toward(fw.rotation.y, angle_rad, 3.0 * delta)


func spin_wheels(delta: float) -> void:
	var spd: float = float(_tc.current_speed)
	if spd <= 0.05: return
	var spin := (spd / maxf(0.1, float(_tc._wheel_radius))) * delta
	for w_v in _tc._wheels:
		var w := w_v as Node3D
		if is_instance_valid(w): w.rotation.x -= spin
