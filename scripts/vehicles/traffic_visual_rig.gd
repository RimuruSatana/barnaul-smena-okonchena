extends Node
## Визуал трафика: модель авто (через VehicleVisualKit), колёса с лучами подвески, фары/стопы/поворотники, водитель и LOD.

const VehicleVisualKit := preload("res://scripts/vehicles/vehicle_visual_kit.gd")
const DamageSystem := preload("res://scripts/vehicle_damage_system.gd")

const DRIVER_CULL_DIST_SQ: float = 55.0 * 55.0
const DRIVER_CULL_LOW_DIST_SQ: float = 34.0 * 34.0
const SHADOW_CULL_DIST_SQ: float = 65.0 * 65.0
const BEHIND_FAR_DIST_SQ: float = 80.0 * 80.0
const VISUAL_CULL_DIST_SQ: float = 280.0 * 280.0
const ACTIVE_PHYS_DIST_SQ: float = 85.0 * 85.0
const FAR_PHYS_DIST_SQ: float = 95.0 * 95.0

var driver_walker: Node3D = null
var _driver_walk_anim: AnimationPlayer = null
var driver_walk_anchor: Vector3 = Vector3.ZERO
var driver_walk_dir: Vector3 = Vector3.ZERO

var _visual_meshes: Array[MeshInstance3D] = []
var _brake_mat: StandardMaterial3D = null
var _headlight_mat: StandardMaterial3D = null
var _turn_left_mat: StandardMaterial3D = null
var _turn_right_mat: StandardMaterial3D = null
var _driver_seat_root: Node3D = null
var _brake_lights_on: bool = false
var _headlights_on: bool = true
var _shadows_on: bool = true
var _turn_blink_t: float = 0.0
var _prev_speed: float = 0.0
var _prev_yaw: float = 0.0
var _vis_pitch: float = 0.0
var _vis_roll: float = 0.0

var _tc: RigidBody3D = null
var _visual_root: Node3D = null
var _col_shape: CollisionShape3D = null
var _front_ray: RayCast3D = null


func setup(tc: RigidBody3D, visual_root: Node3D, col_shape: CollisionShape3D, front_ray: RayCast3D) -> void:
	_tc = tc; _visual_root = visual_root; _col_shape = col_shape; _front_ray = front_ray
	_setup_random_vehicle_visual()
	_setup_car_lights()
	_setup_seated_driver()
	_cache_visual_meshes(_visual_root)


func _setup_random_vehicle_visual() -> void:
	var model_specs := [
		{"key": "2109", "path": "res://assets/blender/veh_2109.glb", "mass": 1150.0, "hp": 480.0, "wx": 0.76, "wz_f": -1.24, "wz_r": 1.24, "wy": 0.33},
		{"key": "sedan", "path": "res://assets/blender/veh_sedan.glb", "mass": 1350.0, "hp": 520.0, "wx": 0.79, "wz_f": -1.32, "wz_r": 1.32, "wy": 0.34},
		{"key": "suv", "path": "res://assets/blender/veh_suv.glb", "mass": 1850.0, "hp": 640.0, "wx": 0.84, "wz_f": -1.34, "wz_r": 1.34, "wy": 0.38},
		{"key": "gazelle", "path": "res://assets/blender/veh_gazelle.glb", "mass": 2200.0, "hp": 680.0, "wx": 0.88, "wz_f": -1.48, "wz_r": 1.44, "wy": 0.36},
	]
	var spec: Dictionary = model_specs[randi() % model_specs.size()]
	_tc._model_key = str(spec["key"])
	_tc.mass = float(spec["mass"])
	_tc.max_hp = float(spec["hp"])
	_tc.hp = _tc.max_hp
	var chosen: String = str(spec["path"])
	_tc._paint_color = pick_realistic_paint_color()

	var model_inst: Node3D = null
	if ResourceLoader.exists(chosen):
		var packed := load(chosen) as PackedScene
		if packed != null: model_inst = packed.instantiate() as Node3D

	if model_inst != null:
		model_inst.rotation_degrees.y = float(_tc.model_yaw_offset_deg)
		_visual_root.add_child(model_inst)
		var dmg := DamageSystem.new(model_inst)
		_tc._damage = dmg
		var spoiler := model_inst.find_child("Spoiler", true, false) as Node3D
		if spoiler != null: spoiler.hide()
		var bounds := dmg.shell.get_aabb()
		var shape := BoxShape3D.new()
		var bottom_y := maxf(0.28, bounds.position.y + 0.16)
		var top_y := maxf(bottom_y + 0.75, bounds.end.y)
		shape.size = Vector3(bounds.size.x, top_y - bottom_y, bounds.size.z + 0.08)
		_col_shape.shape = shape
		_col_shape.position = Vector3(bounds.get_center().x, (bottom_y + top_y) * 0.5, bounds.get_center().z)
		_front_ray.position.z = bounds.position.z - 0.16
		tint_body(model_inst, _tc._paint_color)
		_setup_rotating_wheels(model_inst, spec)
		return

	var mesh := MeshInstance3D.new(); var box := BoxMesh.new(); box.size = Vector3(1.78, 0.85, 4.1)
	mesh.mesh = box; mesh.position = Vector3(0.0, 0.72, 0.0)
	mesh.material_override = VehicleVisualKit.make_shared_paint_material(_tc._paint_color)
	_visual_root.add_child(mesh)
	_setup_rotating_wheels(null, spec)


static func pick_realistic_paint_color() -> Color:
	var palette: Array[Color] = [
		Color(0.86, 0.87, 0.89), Color(0.14, 0.16, 0.19), Color(0.76, 0.15, 0.14), Color(0.12, 0.24, 0.44),
		Color(0.16, 0.34, 0.23), Color(0.88, 0.86, 0.80), Color(0.42, 0.36, 0.30), Color(0.24, 0.34, 0.46),
	]
	if GameManager.CAR_COLORS.size() > 0 and randf() < 0.35:
		return GameManager.CAR_COLORS[randi() % GameManager.CAR_COLORS.size()]["color"]
	return palette[randi() % palette.size()]


func tint_body(root_node: Node, col: Color) -> void:
	_apply_tint_recursive(root_node, VehicleVisualKit.make_shared_paint_material(col))


func _apply_tint_recursive(node: Node, paint_mat: Material) -> void:
	for c in node.get_children():
		if c == _driver_seat_root or c.name == "SeatedDriver" or c.name == "DriverHumanoid":
			continue
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.mesh != null:
				for i in mi.mesh.get_surface_count():
					if mi.mesh.surface_get_name(i) == "Paint":
						mi.set_surface_override_material(i, paint_mat)
		_apply_tint_recursive(c, paint_mat)


func _setup_rotating_wheels(model_inst: Node3D, spec: Dictionary) -> void:
	_tc._wheels.clear(); _tc._front_wheels.clear(); _tc._wheel_rays.clear(); _tc._wheel_offsets.clear()
	var embedded: Array[Vector3] = []
	if model_inst != null:
		for id in ["FL", "FR", "RL", "RR"]:
			var hub := model_inst.get_node_or_null("Hub_" + id) as Node3D
			if hub != null: embedded.append(model_inst.transform * hub.position)

	var positions: Array[Vector3] = embedded
	if positions.size() != 4:
		var wx := float(spec["wx"]); var wz_f := float(spec["wz_f"]); var wz_r := float(spec["wz_r"]); var wy := float(spec["wy"])
		positions = [Vector3(-wx, wy, wz_f), Vector3(wx, wy, wz_f), Vector3(-wx, wy, wz_r), Vector3(wx, wy, wz_r)]

	var rad: float = positions[0].y
	_tc._wheel_radius = rad
	_tc._prev_wheel_comp.resize(positions.size())
	for i in range(positions.size()):
		_tc._prev_wheel_comp[i] = 0.12
		var p := positions[i]
		_tc._wheel_offsets.append(Vector3(p.x, 0.0, p.z))

		var pivot := Node3D.new(); pivot.name = "WheelPivot_%d" % i; pivot.position = p; _visual_root.add_child(pivot)
		var spin_node := Node3D.new(); spin_node.name = "Spin"; pivot.add_child(spin_node)
		VehicleVisualKit.build_wheel_mesh_into(spin_node, rad, p.x > 0.0)
		_tc._wheels.append(spin_node)
		if p.z < 0.0: _tc._front_wheels.append(pivot)

		var wray := RayCast3D.new(); wray.name = "WheelRay_%d" % i
		wray.position = Vector3(p.x, 0.72, p.z); wray.target_position = Vector3(0.0, -1.00, 0.0)
		wray.collision_mask = 1; wray.enabled = false; wray.add_exception(_tc); _tc.add_child(wray)
		_tc._wheel_rays.append(wray)


func set_wheel_rays_enabled(enabled: bool) -> void:
	for r in _tc._wheel_rays:
		if is_instance_valid(r): r.enabled = enabled


func _setup_car_lights() -> void:
	_brake_mat = _make_std_emissive(Color(0.45, 0.05, 0.04), true, Color(0.65, 0.06, 0.04), 0.45)
	_headlight_mat = _make_std_emissive(Color(1.0, 0.96, 0.86), true, Color(1.0, 0.94, 0.80), 2.4)
	_turn_left_mat = _make_std_emissive(Color(0.45, 0.25, 0.04), false, Color(1.0, 0.56, 0.06), 3.2)
	_turn_right_mat = _make_std_emissive(Color(0.45, 0.25, 0.04), false, Color(1.0, 0.56, 0.06), 3.2)
	if _tc._damage != null:
		var lights := {"Taillight": _brake_mat, "Headlight": _headlight_mat, "IndicatorL": _turn_left_mat, "IndicatorR": _turn_right_mat}
		var body: MeshInstance3D = _tc._damage.shell
		for i in body.mesh.get_surface_count():
			var surf: String = body.mesh.surface_get_name(i)
			if lights.has(surf): body.set_surface_override_material(i, lights[surf])


func _make_std_emissive(albedo: Color, em_on: bool, em_col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = albedo; m.emission_enabled = em_on
	m.emission = em_col; m.emission_energy_multiplier = energy
	return m


func _setup_seated_driver() -> void:
	_driver_seat_root = Node3D.new(); _driver_seat_root.name = "SeatedDriver"
	var mkey: String = str(_tc._model_key)
	var seat_pos := Vector3(-0.36, -0.17, 0.17) if mkey == "2109" else (Vector3(-0.44, 0.09, 0.01) if mkey == "suv" else (Vector3(-0.46, 0.13, -1.02) if mkey == "gazelle" else Vector3(-0.37, -0.18, 0.15)))
	_driver_seat_root.position = seat_pos; _visual_root.add_child(_driver_seat_root)
	var dcol: Color = _tc._driver_clothes_col
	if ResourceLoader.exists(VehicleVisualKit.PATH_HUMANOID_GLB):
		var packed := ResourceLoader.load(VehicleVisualKit.PATH_HUMANOID_GLB) as PackedScene
		if packed != null:
			var hum := packed.instantiate() as Node3D
			if hum != null:
				hum.name = "DriverHumanoid"; hum.scale = Vector3.ONE * 0.88; _driver_seat_root.add_child(hum)
				VehicleVisualKit.tint_humanoid_uniform(hum, dcol, dcol.darkened(0.45), dcol.lightened(0.35), 55.0)
				VehicleVisualKit.play_seated_anim(hum, ["Drive_Idle", "Sit_Idle", "Sit", "Idle"], true)
				return
	var torso := MeshInstance3D.new(); var tbox := BoxMesh.new(); tbox.size = Vector3(0.38, 0.42, 0.24)
	torso.mesh = tbox; torso.position = Vector3(0.0, 0.95, 0.0); torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tmat := StandardMaterial3D.new(); tmat.albedo_color = dcol; torso.material_override = tmat
	_driver_seat_root.add_child(torso)


func _cache_visual_meshes(node: Node) -> void:
	if node is MeshInstance3D: _visual_meshes.append(node as MeshInstance3D)
	for c in node.get_children(): _cache_visual_meshes(c)


func set_driver_seat_visible(vis: bool) -> void:
	if is_instance_valid(_driver_seat_root): _driver_seat_root.visible = vis


func update_lod(focus: Vector3, state: int, has_driver_inside: bool) -> void:
	var dist_sq := _tc.global_position.distance_squared_to(focus)
	var behind_cam := false
	var vp := _tc.get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if is_instance_valid(cam):
			behind_cam = (_tc.global_position - cam.global_position).dot(-cam.global_transform.basis.z) < -0.15

	var allow_far := (state != 8) # CRASHED_RECOVERY = 8
	if allow_far:
		_tc._far_mode = (dist_sq > ACTIVE_PHYS_DIST_SQ or (behind_cam and dist_sq > BEHIND_FAR_DIST_SQ)) if _tc._far_mode else (dist_sq > FAR_PHYS_DIST_SQ or (behind_cam and dist_sq > BEHIND_FAR_DIST_SQ))
	else:
		_tc._far_mode = false

	if is_instance_valid(_front_ray):
		_front_ray.enabled = not bool(_tc._far_mode) and dist_sq <= 115.0 * 115.0 and state != 4 # PARKED = 4

	if dist_sq > VISUAL_CULL_DIST_SQ:
		if _visual_root.visible: _visual_root.visible = false
		_set_car_shadows(false)
	else:
		if not _visual_root.visible: _visual_root.visible = true
		_set_car_shadows(dist_sq <= SHADOW_CULL_DIST_SQ)

	if is_instance_valid(_driver_seat_root):
		var wm := _tc.get_node_or_null("/root/WeatherManager")
		var is_low := wm != null and str(wm.get("graphics_quality")) == "LOW"
		_driver_seat_root.visible = has_driver_inside and (state != 4) and (not bool(_tc._far_mode)) and (dist_sq <= (DRIVER_CULL_LOW_DIST_SQ if is_low else DRIVER_CULL_DIST_SQ))


func _set_car_shadows(enabled: bool) -> void:
	if _shadows_on == enabled: return
	_shadows_on = enabled
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi in _visual_meshes:
		if is_instance_valid(mi): mi.cast_shadow = mode


func set_brake_lights(on: bool, is_parked: bool = false) -> void:
	if _brake_lights_on == on or _brake_mat == null: return
	_brake_lights_on = on
	if is_parked:
		_brake_mat.emission_enabled = false; _brake_mat.albedo_color = Color(0.28, 0.03, 0.03); return
	_brake_mat.emission_enabled = true
	if on: _brake_mat.albedo_color = Color(0.95, 0.08, 0.06); _brake_mat.emission = Color(1.0, 0.1, 0.06); _brake_mat.emission_energy_multiplier = 3.8
	else: _brake_mat.albedo_color = Color(0.45, 0.05, 0.04); _brake_mat.emission = Color(0.65, 0.06, 0.04); _brake_mat.emission_energy_multiplier = 0.45


func set_headlights(on: bool) -> void:
	if _headlights_on == on or _headlight_mat == null: return
	_headlights_on = on; _headlight_mat.emission_enabled = on
	if on: _headlight_mat.albedo_color = Color(1.0, 0.96, 0.86); _headlight_mat.emission = Color(1.0, 0.94, 0.80); _headlight_mat.emission_energy_multiplier = 2.4
	else: _headlight_mat.albedo_color = Color(0.36, 0.38, 0.40)


func update_visual_suspension_and_signals(delta: float, state: int, turn_signal_dir: int, next_dir_idx: int, dir_idx: int) -> void:
	var dt := maxf(delta, 0.001)
	if is_instance_valid(_visual_root) and _tc.freeze:
		var spd: float = _tc.current_speed
		var long_acc := clampf((spd - _prev_speed) / dt, -16.0, 12.0)
		var yaw_rate := clampf(angle_difference(_prev_yaw, _tc.rotation.y) / dt, -2.5, 2.5)
		_prev_speed = spd; _prev_yaw = _tc.rotation.y
		_vis_pitch = lerpf(_vis_pitch, clampf(-long_acc * 0.0042, -0.055, 0.065), clampf(9.0 * dt, 0.0, 1.0))
		_vis_roll = lerpf(_vis_roll, clampf(yaw_rate * clampf(spd / 12.0, 0.0, 1.4) * 0.048, -0.075, 0.075), clampf(9.0 * dt, 0.0, 1.0))
		_visual_root.rotation.x = _vis_pitch; _visual_root.rotation.z = _vis_roll
	elif is_instance_valid(_visual_root):
		_visual_root.rotation.x = lerpf(_visual_root.rotation.x, 0.0, clampf(8.0 * dt, 0.0, 1.0))
		_visual_root.rotation.z = lerpf(_visual_root.rotation.z, 0.0, clampf(8.0 * dt, 0.0, 1.0))

	var sig := turn_signal_dir
	if _tc.is_stopped_broken or state == 8: sig = 2
	elif state == 3: sig = 1
	elif state == 5: sig = -1
	elif state == 1 and sig == 0:
		var rel_dir := posmod(next_dir_idx - dir_idx, 4)
		sig = 1 if rel_dir == 1 else (-1 if rel_dir == 3 else 0)
	elif state == 0: sig = 0

	_turn_blink_t += dt
	var blink_on := fmod(_turn_blink_t, 0.56) < 0.28
	if _turn_left_mat != null:
		var l_on := blink_on and (sig == -1 or sig == 2)
		_turn_left_mat.emission_enabled = l_on; _turn_left_mat.albedo_color = Color(1.0, 0.62, 0.08) if l_on else Color(0.45, 0.25, 0.04)
	if _turn_right_mat != null:
		var r_on := blink_on and (sig == 1 or sig == 2)
		_turn_right_mat.emission_enabled = r_on; _turn_right_mat.albedo_color = Color(1.0, 0.62, 0.08) if r_on else Color(0.45, 0.25, 0.04)


func reset_pitch_roll() -> void:
	_prev_speed = 0.0; _vis_pitch = 0.0; _vis_roll = 0.0


func spawn_sidewalk_driver() -> void:
	despawn_sidewalk_driver(false, Vector3.ZERO)
	if is_instance_valid(_driver_seat_root): _driver_seat_root.visible = false
	if not ResourceLoader.exists(VehicleVisualKit.PATH_HUMANOID_GLB): return
	var packed := load(VehicleVisualKit.PATH_HUMANOID_GLB) as PackedScene
	if packed == null: return
	var inst := packed.instantiate() as Node3D
	if inst == null: return
	driver_walker = Node3D.new(); driver_walker.name = "SidewalkDriver_%d" % _tc.get_instance_id(); driver_walker.add_child(inst)
	var dcol: Color = _tc._driver_clothes_col
	VehicleVisualKit.tint_humanoid_uniform(inst, dcol, dcol.darkened(0.45), dcol.lightened(0.35))
	var fwd := Vector3(-_tc.global_transform.basis.z.x, 0.0, -_tc.global_transform.basis.z.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
	driver_walk_anchor = _tc.global_position + Vector3(-fwd.z, 0.0, fwd.x) * 2.15 + Vector3(0.0, 0.14, 0.0)
	driver_walk_dir = fwd
	var parent_node: Node = _tc.get_parent() if _tc.get_parent() != null else _tc
	parent_node.add_child(driver_walker); driver_walker.global_position = driver_walk_anchor
	var ap := VehicleVisualKit.find_animation_player(inst)
	if ap != null:
		for cand in ["Walk", "walk", "Walk_Loop", "Idle"]:
			if ap.has_animation(cand): ap.play(cand); break


func despawn_sidewalk_driver(far_mode: bool, focus_pos: Vector3) -> void:
	if is_instance_valid(driver_walker): driver_walker.queue_free()
	driver_walker = null; _driver_walk_anim = null
	if is_instance_valid(_driver_seat_root):
		_driver_seat_root.visible = (not far_mode) and (_tc.global_position.distance_squared_to(focus_pos) <= DRIVER_CULL_DIST_SQ)


func spawn_panic_driver_ped(danger_origin: Vector3, ped_scene_path: String) -> void:
	if not ResourceLoader.exists(ped_scene_path): return
	var packed := load(ped_scene_path) as PackedScene
	if packed == null: return
	var ped := packed.instantiate() as Node3D
	if ped == null: return
	var target_parent: Node = _tc.get_parent() if _tc.get_parent() != null else _tc.get_tree().current_scene
	if target_parent == null: ped.queue_free(); return
	target_parent.add_child(ped)
	var dcol: Color = _tc._driver_clothes_col
	VehicleVisualKit.tint_humanoid_uniform(ped, dcol, dcol.darkened(0.45), dcol.lightened(0.35))
	ped.global_position = _tc.global_position + (-_tc.global_transform.basis.x * 1.9) + Vector3(0.0, 0.1, 0.0)
	if ped.has_method("notify_danger"): ped.call("notify_danger", danger_origin)
