extends Node
## Камерный контроллер кат-сцен: Entry/Exit swoop, sub_shots, дыхание камеры и защита от стен raycast.

var _cm: Node
var _camera: Camera3D = null
var _prev_camera: Camera3D = null
var _cam_sway_time: float = 0.0
var _last_safe_cam_pos: Vector3 = Vector3.ZERO
var _has_last_cam_pos: bool = false


func setup(cm: Node) -> void:
	_cm = cm


func init_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "CutsceneCamera"
	_camera.fov = 50.0
	_camera.near = 0.08
	_camera.far = 1800.0
	_camera.current = false
	_cm.add_child(_camera)


func get_camera() -> Camera3D:
	return _camera


func get_prev_camera() -> Camera3D:
	return _prev_camera


func capture_prev_camera() -> void:
	_has_last_cam_pos = false
	_prev_camera = _cm.get_viewport().get_camera_3d()


func reset_last_cam_pos() -> void:
	_has_last_cam_pos = false


func advance_sway_time(dt: float) -> void:
	_cam_sway_time += dt


func activate_camera(copy_prev: bool, fov_override: float = -1.0) -> void:
	if copy_prev and is_instance_valid(_prev_camera) and _prev_camera != _camera:
		_camera.global_transform = _prev_camera.global_transform
		_camera.fov = _prev_camera.fov
	if fov_override > 0.0:
		_camera.fov = fov_override
	_camera.current = true


func restore_gameplay_camera() -> void:
	if is_instance_valid(_camera):
		_camera.current = false
	if is_instance_valid(GameManager.current_car):
		var cam := GameManager.current_car.get_node_or_null("CarCamPivot/SpringArm3D/Camera3D") as Camera3D
		if cam != null:
			cam.current = true
			return
	if is_instance_valid(GameManager.player_node):
		var cam := GameManager.player_node.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if cam != null:
			cam.current = true
			return
	if is_instance_valid(_prev_camera) and _prev_camera != _camera:
		_prev_camera.current = true


func run_seamless_entry_swoop(target_pos: Vector3, target_look: Vector3, target_fov: float, dur: float, token: int) -> void:
	if not is_instance_valid(_camera):
		return
	var start_pos := _camera.global_position
	var start_look := start_pos - _camera.global_transform.basis.z * 8.0
	var start_fov := _camera.fov
	var elapsed := 0.0
	while elapsed < dur:
		if not bool(_cm._is_playing) or int(_cm._play_token) != token or bool(_cm._skip_requested):
			return
		var dt := clampf(_cm.get_process_delta_time(), 0.002, 0.05) * maxf(0.1, float(_cm.debug_time_scale))
		var t := clampf(elapsed / maxf(0.05, dur), 0.0, 1.0)
		var st := t * t * (3.0 - 2.0 * t)
		var pos := start_pos.lerp(target_pos, st)
		var lk := start_look.lerp(target_look, st)
		apply_camera_pose(pos, lk, lerpf(start_fov, target_fov, st), 0.006, elapsed <= 0.001, dt, true)
		await _cm.get_tree().process_frame
		elapsed += dt


func run_seamless_exit_swoop(dur: float, token: int) -> void:
	if not is_instance_valid(_camera):
		return
	var dst_cam: Camera3D = null
	if is_instance_valid(GameManager.current_car):
		dst_cam = GameManager.current_car.get_node_or_null("CarCamPivot/SpringArm3D/Camera3D") as Camera3D
	elif is_instance_valid(GameManager.player_node):
		dst_cam = GameManager.player_node.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if not is_instance_valid(dst_cam):
		return
	var start_pos := _camera.global_position
	var start_look := start_pos - _camera.global_transform.basis.z * 8.0
	var start_fov := _camera.fov
	var dst_pos := dst_cam.global_position
	var dst_look := dst_pos - dst_cam.global_transform.basis.z * 8.0
	if start_pos.distance_to(dst_pos) > 55.0:
		return
	var elapsed := 0.0
	while elapsed < dur:
		if not bool(_cm._is_playing) or int(_cm._play_token) != token or bool(_cm._skip_requested):
			return
		var dt := clampf(_cm.get_process_delta_time(), 0.002, 0.05) * maxf(0.1, float(_cm.debug_time_scale))
		var t := clampf(elapsed / maxf(0.05, dur), 0.0, 1.0)
		var st := t * t * (3.0 - 2.0 * t)
		var pos := start_pos.lerp(dst_pos, st)
		var lk := start_look.lerp(dst_look, st)
		apply_camera_pose(pos, lk, lerpf(start_fov, dst_cam.fov, st), 0.004, false, dt, false)
		await _cm.get_tree().process_frame
		elapsed += dt


func tween_camera_shot(
	c_from: Vector3, c_to: Vector3,
	l_from: Vector3, l_to: Vector3,
	dur: float, token: int,
	fov_from: float = 52.0, fov_to: float = 52.0
) -> void:
	_has_last_cam_pos = false
	var elapsed := 0.0
	while elapsed < dur:
		if bool(_cm._skip_requested) or int(_cm._play_token) != token:
			return
		var dt := clampf(_cm.get_process_delta_time(), 0.002, 0.05) * maxf(0.1, float(_cm.debug_time_scale))
		var t := clampf(elapsed / maxf(0.05, dur), 0.0, 1.0)
		var st := t * t * (3.0 - 2.0 * t)
		var p := c_from.lerp(c_to, st)
		var l := l_from.lerp(l_to, st)
		apply_camera_pose(p, l, lerpf(fov_from, fov_to, st), 0.012, elapsed <= 0.001, dt, false)
		await _cm.get_tree().process_frame
		elapsed += dt


func apply_camera_pose(
	desired_pos: Vector3,
	look_target: Vector3,
	fov_val: float,
	sway_amp: float,
	is_hard_cut: bool,
	dt: float,
	check_world_collision: bool = true
) -> void:
	if not is_instance_valid(_camera):
		return
	var target_pos := desired_pos
	if check_world_collision:
		target_pos = resolve_safe_camera_pos(look_target, desired_pos)

	if is_hard_cut or not _has_last_cam_pos:
		_last_safe_cam_pos = target_pos
		_has_last_cam_pos = true
	else:
		_last_safe_cam_pos = _last_safe_cam_pos.lerp(target_pos, clampf(dt * 18.0, 0.0, 1.0))

	var base_pos := _last_safe_cam_pos
	_camera.fov = fov_val
	_camera.global_position = base_pos
	if base_pos.distance_squared_to(look_target) > 0.008:
		_camera.look_at(look_target, Vector3.UP)

	if sway_amp > 0.0001:
		var t := _cam_sway_time
		var dx := (sin(t * 0.85) * 0.62 + sin(t * 1.92 + 1.1) * 0.38) * sway_amp
		var dy := (sin(t * 1.18 + 0.45) * 0.65 + cos(t * 2.25) * 0.35) * sway_amp * 0.72
		var roll := sin(t * 0.68 + 0.3) * clampf(sway_amp * 0.18, 0.0, 0.0055)
		var right_v := _camera.global_transform.basis.x
		var up_v := _camera.global_transform.basis.y
		_camera.global_position = base_pos + right_v * dx + up_v * dy
		if _camera.global_position.distance_squared_to(look_target) > 0.008:
			_camera.look_at(look_target, Vector3.UP)
		_camera.rotate_object_local(Vector3.FORWARD, roll)


func resolve_safe_camera_pos(look_target: Vector3, desired_pos: Vector3) -> Vector3:
	var world: Node3D = _cm._get_world()
	if world == null or not world.is_inside_tree():
		return desired_pos
	var w3d := world.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return desired_pos
	var space := w3d.direct_space_state
	var seg := desired_pos - look_target
	var dist := seg.length()
	if dist < 0.35:
		return desired_pos

	var exclude: Array[RID] = []
	if is_instance_valid(GameManager.player_node) and GameManager.player_node is CollisionObject3D:
		exclude.append((GameManager.player_node as CollisionObject3D).get_rid())
	var actors: Array[Node3D] = _cm._director.get_actors()
	for a in actors:
		if is_instance_valid(a) and a is CollisionObject3D:
			exclude.append((a as CollisionObject3D).get_rid())

	var safe_pos := desired_pos
	if dist <= 18.0:
		var q := PhysicsRayQueryParameters3D.create(look_target, desired_pos, 1)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"]
			var hit_dist := look_target.distance_to(hit_pos)
			var dir := seg / dist
			var clamped_dist := maxf(0.85, hit_dist - 0.38)
			if clamped_dist < dist:
				safe_pos = look_target + dir * clamped_dist
	else:
		var to_look := -seg / dist
		var probe_from := desired_pos + to_look * 5.0
		var q := PhysicsRayQueryParameters3D.create(probe_from, desired_pos, 1)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"]
			safe_pos = hit_pos + to_look * 0.45

	var gq := PhysicsRayQueryParameters3D.create(safe_pos + Vector3(0.0, 2.2, 0.0), safe_pos + Vector3(0.0, -3.5, 0.0), 1)
	gq.exclude = exclude
	var ghit := space.intersect_ray(gq)
	if not ghit.is_empty():
		var gy: float = (ghit["position"] as Vector3).y
		if safe_pos.y < gy + 0.45:
			safe_pos.y = gy + 0.45

	return safe_pos
