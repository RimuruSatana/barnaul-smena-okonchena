extends Node
## 3D-орбитальная камера карты Барнаула: плавный взлет/посадка, парение WASD, драг, зум и raycast GPS.

const MAP_MIN_X := BarnaulMapLayout.WORLD_MIN_X
const MAP_MAX_X := BarnaulMapLayout.WORLD_MAX_X
const MAP_MIN_Z := BarnaulMapLayout.WORLD_MIN_Z
const MAP_MAX_Z := BarnaulMapLayout.WORLD_MAX_Z

var map_cam: Camera3D = null
var _prev_cam: Camera3D = null
var _cam_tween: Tween = null
var orbit_focus: Vector3 = Vector3.ZERO
var orbit_target_focus: Vector3 = Vector3.ZERO
var orbit_yaw: float = 0.0
var orbit_target_yaw: float = 0.0
var orbit_pitch: float = deg_to_rad(56.0)
var orbit_target_pitch: float = deg_to_rad(56.0)
var orbit_dist: float = 240.0
var orbit_target_dist: float = 240.0
var dragging_pan: bool = false
var dragging_orbit: bool = false
var _pan_drag_dist: float = 0.0


func _exit_tree() -> void:
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	if is_instance_valid(map_cam):
		map_cam.queue_free()


func activate(player_pos: Vector3, owner_node: Node) -> void:
	var vp := owner_node.get_viewport()
	if vp == null:
		return
	_prev_cam = vp.get_camera_3d()
	orbit_focus = Vector3(player_pos.x, 0.0, player_pos.z)
	orbit_target_focus = orbit_focus
	orbit_yaw = 0.0
	orbit_target_yaw = 0.0
	orbit_pitch = deg_to_rad(56.0)
	orbit_target_pitch = deg_to_rad(56.0)
	orbit_dist = 235.0
	orbit_target_dist = 235.0

	if not is_instance_valid(map_cam):
		map_cam = Camera3D.new()
		map_cam.name = "Gta6Map3DCamera"
		map_cam.fov = 52.0
		map_cam.near = 1.0
		map_cam.far = 4200.0
		map_cam.process_mode = Node.PROCESS_MODE_ALWAYS
		var parent_3d: Node = GameManager.world_node if is_instance_valid(GameManager.world_node) else (owner_node.get_tree().current_scene if owner_node.get_tree().current_scene != null else owner_node)
		if parent_3d != null:
			parent_3d.add_child(map_cam)

	if not is_instance_valid(map_cam) or not map_cam.is_inside_tree():
		return

	var target_xf := _compute_orbit_transform(orbit_focus, orbit_yaw, orbit_pitch, orbit_dist)
	map_cam.global_transform = _prev_cam.global_transform if is_instance_valid(_prev_cam) else target_xf
	map_cam.current = true

	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	_cam_tween = create_tween()
	_cam_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_cam_tween.tween_property(map_cam, "global_transform", target_xf, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func deactivate_smooth(root_ctrl: Control, on_finished: Callable) -> void:
	dragging_pan = false
	dragging_orbit = false
	if is_instance_valid(map_cam) and map_cam.is_inside_tree() and is_instance_valid(_prev_cam) and _prev_cam.is_inside_tree():
		if _cam_tween != null and _cam_tween.is_valid():
			_cam_tween.kill()
		_cam_tween = create_tween()
		_cam_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_cam_tween.tween_property(map_cam, "global_transform", _prev_cam.global_transform, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_cam_tween.finished.connect(on_finished)
		root_ctrl.visible = false
	else:
		on_finished.call()


func restore_prev_camera() -> void:
	if is_instance_valid(map_cam):
		map_cam.current = false
	if is_instance_valid(_prev_cam):
		_prev_cam.current = true


func _compute_orbit_transform(focus: Vector3, yaw: float, pitch: float, dist: float) -> Transform3D:
	var h_dist := cos(pitch) * dist
	var v_dist := sin(pitch) * dist
	var cam_pos := focus + Vector3(sin(yaw) * h_dist, v_dist, cos(yaw) * h_dist)
	var look_dir := (focus - cam_pos).normalized()
	return Transform3D(Basis.looking_at(look_dir, Vector3.UP), cam_pos)


func process_controls(delta: float) -> void:
	if _cam_tween != null and _cam_tween.is_running():
		return
	var pan_in := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): pan_in.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): pan_in.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): pan_in.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): pan_in.x += 1.0

	if pan_in.length_squared() > 0.01:
		pan_in = pan_in.normalized()
		var pan_spd := orbit_dist * 0.95
		var fwd := Vector3(-sin(orbit_yaw), 0.0, -cos(orbit_yaw))
		var right := Vector3(cos(orbit_yaw), 0.0, -sin(orbit_yaw))
		orbit_target_focus += (right * pan_in.x - fwd * pan_in.y) * pan_spd * delta
		_clamp_orbit_focus()

	apply_orbit(delta)


func apply_orbit(delta: float) -> void:
	if not is_instance_valid(map_cam):
		return
	if _cam_tween != null and _cam_tween.is_running():
		return
	var t := clampf(delta * 10.5, 0.0, 1.0)
	orbit_focus = orbit_focus.lerp(orbit_target_focus, t)
	orbit_yaw = lerp_angle(orbit_yaw, orbit_target_yaw, t)
	orbit_pitch = lerpf(orbit_pitch, orbit_target_pitch, t)
	orbit_dist = lerpf(orbit_dist, orbit_target_dist, t)
	map_cam.global_transform = _compute_orbit_transform(orbit_focus, orbit_yaw, orbit_pitch, orbit_dist)


func _clamp_orbit_focus() -> void:
	orbit_target_focus.x = clampf(orbit_target_focus.x, MAP_MIN_X, MAP_MAX_X)
	orbit_target_focus.z = clampf(orbit_target_focus.z, MAP_MIN_Z, MAP_MAX_Z)
	orbit_target_focus.y = 0.0


func center_on_player(player_pos: Vector3) -> void:
	orbit_target_focus = Vector3(player_pos.x, 0.0, player_pos.z)
	orbit_target_dist = 220.0


func handle_gui_input(event: InputEvent, on_click_gps: Callable, on_hover: Callable) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			orbit_target_dist = clampf(orbit_target_dist * 0.86, 68.0, 2200.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			orbit_target_dist = clampf(orbit_target_dist * 1.16, 68.0, 2200.0)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			dragging_orbit = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				dragging_pan = true
				_pan_drag_dist = 0.0
			else:
				var was_click := dragging_pan and _pan_drag_dist < 8.0
				dragging_pan = false
				if was_click:
					on_click_gps.call(mb.position)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if dragging_orbit:
			orbit_target_yaw -= mm.relative.x * 0.0055
			orbit_target_pitch = clampf(orbit_target_pitch + mm.relative.y * 0.0045, deg_to_rad(28.0), deg_to_rad(82.0))
		elif dragging_pan:
			_pan_drag_dist += mm.relative.length()
			var scale := orbit_dist * 0.0018
			var fwd := Vector3(-sin(orbit_yaw), 0.0, -cos(orbit_yaw))
			var right := Vector3(cos(orbit_yaw), 0.0, -sin(orbit_yaw))
			orbit_target_focus += (-right * mm.relative.x + fwd * mm.relative.y) * scale
			_clamp_orbit_focus()
		else:
			on_hover.call(mm.position)


func raycast_ground_at_screen(screen_pos: Vector2) -> Dictionary:
	if not is_instance_valid(map_cam):
		return {"ok": false}
	var ray_o := map_cam.project_ray_origin(screen_pos)
	var ray_d := map_cam.project_ray_normal(screen_pos)
	if absf(ray_d.y) < 0.001:
		return {"ok": false}
	var t := -ray_o.y / ray_d.y
	if t <= 0.0 or t > 3000.0:
		return {"ok": false}
	var world_pt := ray_o + ray_d * t
	world_pt.x = clampf(world_pt.x, MAP_MIN_X, MAP_MAX_X)
	world_pt.z = clampf(world_pt.z, MAP_MIN_Z, MAP_MAX_Z)
	world_pt.y = 0.2
	return {"ok": true, "pos": world_pt}
