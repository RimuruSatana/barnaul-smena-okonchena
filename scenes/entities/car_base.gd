class_name CarBase
extends VehicleBody3D
## Управляемый и ИИ-транспорт: координатор визуала, физики, звука, автопилота и эффектов.

signal damaged(hp: float, max_hp: float)
signal destroyed(car: CarBase)

const VehicleVisualKit := preload("res://scripts/vehicles/vehicle_visual_kit.gd")
const VehicleAudioRigScript := preload("res://scripts/vehicles/vehicle_audio_rig.gd")
const VehicleAutopilotScript := preload("res://scripts/vehicles/vehicle_autopilot.gd")
const VehiclePhysicsScript := preload("res://scripts/vehicles/vehicle_physics_controller.gd")
const VehicleEffectsScript := preload("res://scripts/vehicles/vehicle_effects_rig.gd")
const DamageSystem := preload("res://scripts/vehicle_damage_system.gd")

const ENGINE_MULT_BY_LEVEL: Array[float] = [1.0, 1.18, 1.38, 1.62]

@export var car_id: String = "2109"
@export var display_name: String = "ВАЗ-2109"
@export var veh_model_path: String = "res://assets/blender/veh_2109.glb"
@export var base_max_hp: float = 220.0
@export var base_engine_force: float = 3050.0
@export var base_brake_force: float = 65.0
@export var top_speed_kmh: float = 154.0
@export var has_siren: bool = false
@export var is_player_home_car: bool = false
@export var default_paint_color: Color = Color(0.88, 0.88, 0.86)
@export var model_yaw_offset_deg: float = 180.0
@export var driver_seat_offset: Vector3 = Vector3(0.36, 0.48, 0.02)

@export_group("Suspension & Handling")
@export var com_offset: Vector3 = Vector3(0.0, 0.22, 0.08)
@export var suspension_stiffness_val: float = 28.0
@export var suspension_damping_comp: float = 3.2
@export var suspension_damping_relax: float = 4.2
@export var suspension_travel_val: float = 0.20
@export var suspension_roll_influence: float = 0.24
@export var anti_roll_strength: float = 9.5
@export var front_grip_base: float = 3.55
@export var rear_grip_base: float = 4.25
@export var drift_rear_grip: float = 1.25

var max_hp: float = 220.0
var hp: float = 220.0
var is_destroyed: bool = false
var player_driving: bool = false
var cutscene_controlled: bool = false
var _cutscene_wheel_spin: float = 0.0

var engine_level: int = 0
var engine_mult: float = 1.0
var armor_level: int = 0
var tire_mode: String = "city"
var current_tuning: Dictionary = {}

var ai_controlled: bool = false:
	set(val):
		ai_controlled = val
		if is_inside_tree() and _fx != null:
			_fx.refresh_ai_crew_visuals()
var ai_mode: String = "IDLE"
var ai_target: Vector3 = Vector3.ZERO
var ai_route_points: PackedVector3Array = PackedVector3Array()
var ai_route_idx: int = 0
var ai_needs_reroute: bool = false
var ai_home_station_pos: Vector3 = Vector3.ZERO
var ai_ram_mode: bool = false
var ai_stop_distance: float = 11.0
var ai_drive_by_speed_kmh: float = 60.0
var ai_drive_by_continuous: bool = true
var ai_drive_by_dest: Vector3 = Vector3.ZERO

var _cam_yaw: float = PI
var _mouse_sens: float = 0.0028
var _damage: DamageSystem
var _visual_root: Node3D
var _model_root: Node3D
var _body_mesh: MeshInstance3D
var _door_fl: Node3D
var _spoiler_node: Node3D
var _steering_wheel: Node3D
var _red_lamp: MeshInstance3D
var _blue_lamp: MeshInstance3D
var _lightbar_node: Node3D
var _wheels: Array[VehicleWheel3D] = []
var _front_wheels: Array[VehicleWheel3D] = []
var _rear_wheels: Array[VehicleWheel3D] = []
var _wheel_nodes: Array[Node3D] = []
var _wheel_base_ys: Array[float] = []
var _driver_seat: Marker3D

var _siren_active: bool = false
var siren_on: bool:
	get: return _siren_active
var current_gear: int = 1
var engine_rpm: float = 900.0
var _last_speed_mps: float = 0.0
var _prev_linear_vel: Vector3 = Vector3.ZERO
var _prev_vy: float = 0.0
var _impact_sfx_cooldown: float = 0.0
var _collision_damage_cooldown: float = 0.0
var _bump_sfx_cooldown: float = 0.0
var _horn_cooldown: float = 0.0
var _spawn_grace_timer: float = 0.7
var _door_tween: Tween
var _weather_check_timer: float = 0.0
var _cached_weather_grip: float = 1.0
var _cached_headlights_rec: bool = false
var _chassis_profile: Dictionary = {}
var _alloy_mat_cache: Dictionary = {}

var _audio: VehicleAudioRigScript
var _ai: VehicleAutopilotScript
var _phys: VehiclePhysicsScript
var _fx: VehicleEffectsScript


func _ready() -> void:
	if not is_in_group("vehicles"): add_to_group("vehicles")
	collision_layer = 4; collision_mask = 15
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = com_offset
	var phys_mat := PhysicsMaterial.new(); phys_mat.friction = 0.08; phys_mat.bounce = 0.0
	physics_material_override = phys_mat
	continuous_cd = true; linear_damp = 0.06; angular_damp = 0.12
	contact_monitor = true; max_contacts_reported = 4

	max_hp = base_max_hp; hp = max_hp
	_prev_linear_vel = linear_velocity; _prev_vy = linear_velocity.y; _spawn_grace_timer = 0.7

	_audio = VehicleAudioRigScript.new()
	_ai = VehicleAutopilotScript.new()
	_fx = VehicleEffectsScript.new()
	_phys = VehiclePhysicsScript.new()
	for mod in [_audio, _ai, _fx, _phys]:
		add_child(mod)

	_setup_visual_model()
	_setup_driver_seat()
	_chassis_profile = _phys.setup(self, _audio, _fx)
	_phys.collect_wheels(_chassis_profile)
	_audio.setup(self)
	_ai.setup(self)
	_fx.setup(self, _audio)
	_fx.set_physics(_phys)
	body_entered.connect(_on_body_entered)

	if is_player_home_car:
		GameManager.player_home_car = self
		apply_tuning(GameManager.car_tuning)
	else:
		_apply_paint_color(default_paint_color)
	if has_siren: set_siren(ai_controlled)
	_fx.refresh_ai_crew_visuals()


func _setup_visual_model() -> void:
	var vis_info: Dictionary = VehicleVisualKit.setup_car_base_visual(self, DamageSystem)
	_visual_root = vis_info["visual_root"] as Node3D
	_model_root = vis_info["model_root"] as Node3D
	_body_mesh = vis_info["body_mesh"] as MeshInstance3D
	_door_fl = vis_info["door_fl"] as Node3D
	_spoiler_node = vis_info["spoiler"] as Node3D
	_steering_wheel = vis_info["steering_wheel"] as Node3D
	_lightbar_node = vis_info["lightbar"] as Node3D
	_red_lamp = vis_info["red_lamp"] as MeshInstance3D
	_blue_lamp = vis_info["blue_lamp"] as MeshInstance3D
	_damage = vis_info["damage"] as DamageSystem


func _setup_driver_seat() -> void:
	_driver_seat = get_node_or_null("DriverSeat") as Marker3D
	if _driver_seat == null:
		_driver_seat = Marker3D.new(); _driver_seat.name = "DriverSeat"
		_driver_seat.position = driver_seat_offset; add_child(_driver_seat)


func get_effective_top_speed_kmh() -> float: return top_speed_kmh * (1.0 + float(engine_level) * 0.14)
func _any_wheel_in_contact() -> bool: return _phys != null and _phys.any_wheel_in_contact()
func _find_surface_index(mi: MeshInstance3D, keyword: String, fallback_idx: int) -> int: return VehicleVisualKit.find_surface_index(mi, keyword, fallback_idx)


func _input(event: InputEvent) -> void:
	if not player_driving or is_destroyed or not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var sens := GameManager.mouse_sensitivity if GameManager.mouse_sensitivity > 0.0 else _mouse_sens
		_cam_yaw -= mm.relative.x * sens
		_phys.cam.cam_pitch = clampf(_phys.cam.cam_pitch - mm.relative.y * sens, deg_to_rad(-40.0), deg_to_rad(25.0))
		_phys.cam.cam_idle_timer = 0.0
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not player_driving or is_destroyed or GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	if event.is_action_pressed("camera_toggle", false, true):
		_phys.cam.cam_dist_idx = (_phys.cam.cam_dist_idx + 1) % _phys.cam.cam_distances.size()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.keycode == KEY_C: _phys.cam.look_back = ke.pressed
		elif ke.pressed and not ke.echo and (ke.keycode == KEY_H or ke.keycode == KEY_G):
			if has_siren:
				set_siren(not _siren_active)
				if _siren_active: _notify_pedestrians_horn()
			elif _horn_cooldown <= 0.0:
				_horn_cooldown = 0.35; _audio.play_sfx("car_horn", global_position); _notify_pedestrians_horn()


func _notify_pedestrians_horn() -> void:
	if not is_inside_tree(): return
	for ped in get_tree().get_nodes_in_group("pedestrians"):
		if ped is Node3D and is_instance_valid(ped) and (ped as Node3D).global_position.distance_to(global_position) <= 16.0 and ped.has_method("on_car_nearby_or_horn"):
			ped.call("on_car_nearby_or_horn", global_position, 1.0)


func _physics_process(delta: float) -> void:
	var prev := _prev_linear_vel
	var dt := maxf(delta, 0.001); var speed_mps := linear_velocity.length(); var speed_kmh := speed_mps * 3.6
	var raw_accel := (linear_velocity - prev) / dt
	_last_speed_mps = speed_mps; _prev_linear_vel = linear_velocity
	_spawn_grace_timer = maxf(0.0, _spawn_grace_timer - delta); _impact_sfx_cooldown = maxf(0.0, _impact_sfx_cooldown - delta)
	_collision_damage_cooldown = maxf(0.0, _collision_damage_cooldown - delta); _bump_sfx_cooldown = maxf(0.0, _bump_sfx_cooldown - delta); _horn_cooldown = maxf(0.0, _horn_cooldown - delta)
	_fx.update_siren(delta, _siren_active); _fx.update_damage_fx(delta)
	if cutscene_controlled: engine_force = 0.0; brake = 0.0; return
	if global_position.y < -1.0 and not BarnaulMapLayout.is_in_ob_river(Vector2(global_position.x, global_position.z)):
		var tp := Vector3(global_position.x, 0.58, global_position.z)
		var rg := _ai._get_road_graph() if _ai != null else null
		if rg != null: var rp := rg.get_nearest_road_point(global_position); tp = Vector3(rp.x, rp.y + 0.58, rp.z)
		teleport_to(tp, rad_to_deg(global_rotation.y)); return
	if is_destroyed:
		_audio.stop_engine_layers(); _prev_vy = linear_velocity.y; engine_force = 0.0; _phys.clear_wheel_brakes()
		brake = base_brake_force; steering = 0.0; _fx.clear_all_fx(true)
		if is_instance_valid(_audio.screech_audio): _audio.screech_audio.stop()
		if player_driving: GameManager.speed_changed.emit(0.0)
		return
	var dv_y := linear_velocity.y - _prev_vy
	if _spawn_grace_timer <= 0.0 and dv_y > 1.8 and _bump_sfx_cooldown <= 0.0 and _any_wheel_in_contact():
		_bump_sfx_cooldown = 0.45; _audio.play_sfx("suspension_bump", global_position)
		if player_driving: _phys.cam.cam_impact_shake = maxf(_phys.cam.cam_impact_shake, clampf(dv_y * 0.045, 0.10, 0.36))
	_prev_vy = linear_velocity.y
	_weather_check_timer -= delta
	if _weather_check_timer <= 0.0: _weather_check_timer = 0.35; _refresh_weather_state()
	var throttle := 0.0; var steer_in := 0.0; var handbrake := false; var ai_brake := 0.0
	if player_driving and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		throttle = Input.get_axis("move_backward", "move_forward"); steer_in = Input.get_axis("move_right", "move_left")
		handbrake = Input.is_action_pressed("jump"); GameManager.speed_changed.emit(speed_kmh)
	elif ai_controlled and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		var cmd := _ai.compute_ai_controls(delta, speed_kmh); throttle = cmd.x; steer_in = cmd.y; ai_brake = clampf(cmd.z, 0.0, 1.0)
	elif ai_controlled:
		engine_force = 0.0; brake = base_brake_force; steering = 0.0
		linear_velocity = linear_velocity.move_toward(Vector3.ZERO, 24.0 * delta); angular_velocity = angular_velocity.move_toward(Vector3.ZERO, 12.0 * delta)
		_audio.stop_engine_layers(); return
	_phys.step_driving_physics(delta, dt, speed_mps, speed_kmh, raw_accel, throttle, steer_in, handbrake, ai_brake, _chassis_profile, _cached_weather_grip)


func set_ai_route(pts: PackedVector3Array) -> void:
	ai_route_points = pts; ai_route_idx = 0; ai_needs_reroute = false
	if _ai != null: _ai.reset_stuck()
	if not pts.is_empty(): ai_target = pts[0]


func _compute_ai_controls(delta: float, speed_kmh: float) -> Vector3:
	return _ai.compute_ai_controls(delta, speed_kmh) if _ai != null else Vector3.ZERO


func set_ai_crew_deployed(deployed: bool) -> void:
	if _fx != null: _fx.ai_crew_deployed = deployed; _fx.refresh_ai_crew_visuals()


func _refresh_weather_state() -> void:
	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null:
		var wg: Variant = wm.get("weather_grip_multiplier")
		_cached_weather_grip = clampf(float(wg), 0.35, 1.25) if (wg is float or wg is int) else 1.0
		_cached_headlights_rec = bool(wm.call("is_headlights_recommended")) if wm.has_method("is_headlights_recommended") else false
	else:
		_cached_weather_grip = 1.0; _cached_headlights_rec = false
	_fx.set_headlights((player_driving or _cached_headlights_rec) and not is_destroyed)


func set_player_driving(active: bool) -> void:
	player_driving = active
	if active: ai_controlled = false; ai_mode = "IDLE"; if _fx != null: _fx.ai_crew_deployed = true
	if _fx != null: _fx.refresh_ai_crew_visuals()
	_refresh_weather_state()
	_phys.cam.sync_camera_active(active)
	_audio.set_player_driving_audio(active, is_destroyed)
	if not active:
		engine_force = 0.0; steering = 0.0; _phys.clear_wheel_brakes()
		if has_siren and not ai_controlled: set_siren(false)
	else:
		_prev_linear_vel = linear_velocity; _prev_vy = linear_velocity.y
		_audio.play_sfx("car_door", global_position)
		if is_player_home_car: apply_tuning(GameManager.car_tuning)
		if not bool(current_tuning.get("tint", false)): set_cutscene_clear_glass(0.24)


func get_driver_seat_transform() -> Transform3D:
	return _driver_seat.global_transform if is_instance_valid(_driver_seat) else global_transform.translated_local(driver_seat_offset)


func get_passenger_seat_transform() -> Transform3D:
	var d_off := _driver_seat.position if is_instance_valid(_driver_seat) else driver_seat_offset
	return global_transform.translated_local(Vector3(-d_off.x, d_off.y, d_off.z))


func set_cutscene_controlled(active: bool) -> void:
	cutscene_controlled = active
	if active:
		ai_controlled = false; player_driving = false; freeze = true; engine_force = 0.0; brake = 0.0; steering = 0.0
		linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO; _phys.clear_wheel_brakes()
		_fx.clear_all_fx(false)
		if is_instance_valid(_audio.screech_audio): _audio.screech_audio.stop()
		for w in _wheels: if is_instance_valid(w): w.position.y = w.wheel_radius
	else:
		reset_suspension_and_wake()
		if not player_driving: _audio.set_cutscene_engine_audio(false, 0.0, 0.0, 0.016)


func reset_suspension_and_wake() -> void:
	cutscene_controlled = false; freeze = false; sleeping = false; engine_force = 0.0; brake = 0.0; steering = 0.0
	_phys.clear_wheel_brakes()
	for i in range(mini(_wheels.size(), _wheel_base_ys.size())):
		if is_instance_valid(_wheels[i]): _wheels[i].position.y = _wheel_base_ys[i]
	if is_inside_tree():
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, false)
		apply_central_impulse(Vector3(0.0, -4.0, 0.0))


func set_cutscene_headlights(on: bool) -> void: _fx.set_headlights(on)
func set_cutscene_taillights(braking: bool) -> void: _fx.set_taillights(3.6 if braking else 0.7)
func set_cutscene_engine_audio(active: bool, speed_kmh: float, throttle: float, delta: float) -> void: _audio.set_cutscene_engine_audio(active, speed_kmh, throttle, delta)
func set_siren_audio_volume_db(vol_db: float) -> void: _audio.set_siren_audio_volume_db(vol_db)


func set_cutscene_clear_glass(alpha: float = 0.22) -> void:
	VehicleVisualKit.apply_glass_alpha(_get_body_meshes(), Color(0.76, 0.88, 0.94, clampf(alpha, 0.08, 0.65)), 0.06, 0.12)


func spin_cutscene_wheels(speed_mps: float, steer_rad: float, delta: float) -> void:
	var radius := maxf(0.2, _wheels[0].wheel_radius) if (not _wheels.is_empty() and is_instance_valid(_wheels[0])) else 0.34
	_cutscene_wheel_spin = fmod(_cutscene_wheel_spin + (speed_mps / radius) * delta, TAU)
	for w in _wheels:
		if not is_instance_valid(w): continue
		var vis := w.get_node_or_null("WheelVisual") as Node3D
		if is_instance_valid(vis):
			vis.rotation = Vector3(_cutscene_wheel_spin * (-1.0 if w.position.x < 0.0 else 1.0), (PI if w.position.x < 0.0 else 0.0) + (steer_rad if w in _front_wheels else 0.0), 0.0)
	if is_instance_valid(_steering_wheel): _steering_wheel.rotation.z = -steer_rad * 2.4


func open_driver_door(open: bool) -> void:
	if not is_instance_valid(_door_fl) or not _door_fl.visible: return
	if _door_tween != null and _door_tween.is_valid(): _door_tween.kill()
	_door_tween = create_tween()
	_door_tween.tween_property(_door_fl, "rotation_degrees:y", -58.0 if open else 0.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if open:
		_door_tween.tween_interval(0.52); _door_tween.tween_property(_door_fl, "rotation_degrees:y", 0.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func set_siren(active: bool) -> void:
	_siren_active = active and has_siren and not is_destroyed
	_audio.set_siren_audio_active(_siren_active)
	if not _siren_active: _fx.set_siren_visuals_off()


func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO, lethal_allowed: bool = true) -> bool:
	if is_destroyed or amount <= 0.0: return false
	if _damage != null and (not hit_dir.is_zero_approx() or not from_pos.is_zero_approx()):
		_damage.hit(amount, from_pos, hit_dir, linear_velocity)
	var min_floor := 0.0 if lethal_allowed else (max_hp * 0.14)
	var next_hp := maxf(min_floor, hp - amount)
	hp = hp if (not lethal_allowed and hp < min_floor) else next_hp
	damaged.emit(hp, max_hp)
	if lethal_allowed and hp <= 0.0: _explode(); return true
	return false


func teleport_to(pos: Vector3, yaw_deg: float = 0.0) -> void:
	_phys.teleport_car(pos, yaw_deg)


func _exit_tree() -> void: _audio.stop_all_audio()


func _explode() -> void:
	if is_destroyed: return
	is_destroyed = true
	if _damage != null: _damage.burst(linear_velocity)
	set_siren(false); _audio.stop_all_audio(); _fx.clear_all_fx(true); _apply_paint_color(Color(0.1, 0.1, 0.1))
	var ignore_nodes: Array = []
	if player_driving:
		var player := get_tree().get_first_node_in_group("player")
		if is_instance_valid(player):
			ignore_nodes.append(player)
			if player.has_method("force_exit_car"): player.call("force_exit_car")
		GameManager.damage_player(45.0)
	var vfx := VfxManager.get_or_create(get_tree())
	if vfx != null: vfx.spawn_explosion(global_position + Vector3(0.0, 0.8, 0.0), ignore_nodes)
	destroyed.emit(self)


func repair_and_restore() -> void:
	if _door_tween != null and _door_tween.is_valid(): _door_tween.kill()
	if is_instance_valid(_door_fl): _door_fl.rotation.y = 0.0
	if _damage != null: _damage.restore()
	is_destroyed = false; hp = max_hp; _fx.clear_all_fx(false)
	freeze = false; sleeping = false; linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO
	engine_force = 0.0; brake = 0.0; steering = 0.0; _prev_linear_vel = Vector3.ZERO
	_collision_damage_cooldown = 0.5; _spawn_grace_timer = 1.0
	if is_player_home_car: apply_tuning(GameManager.car_tuning); hp = max_hp
	else: _apply_paint_color(default_paint_color)


func _on_body_entered(body: Node) -> void:
	if is_destroyed or _spawn_grace_timer > 0.0: return
	var res := _fx.handle_body_entered(body, _prev_linear_vel)
	if bool(res.get("impact_cd", false)): _impact_sfx_cooldown = 0.30
	if bool(res.get("dmg_cd", false)): _collision_damage_cooldown = 0.85


func apply_tuning(tuning_dict: Dictionary) -> void:
	current_tuning = tuning_dict.duplicate()
	var cidx := clampi(int(tuning_dict.get("color_index", 0)), 0, GameManager.CAR_COLORS.size() - 1)
	if not has_siren: _apply_paint_color(GameManager.CAR_COLORS[cidx]["color"])
	engine_level = clampi(int(tuning_dict.get("engine_level", 0)), 0, 3); engine_mult = ENGINE_MULT_BY_LEVEL[engine_level]
	_audio.refresh_engine_audio_stream(car_id, engine_level)
	var prev_max := max_hp; armor_level = clampi(int(tuning_dict.get("armor_level", 0)), 0, 3)
	max_hp = base_max_hp * (1.0 + 0.35 * float(armor_level))
	if prev_max > 0.0: hp = clampf(hp * (max_hp / prev_max), 0.0, max_hp)
	tire_mode = String(tuning_dict.get("tire_mode", "city"))
	if is_instance_valid(_spoiler_node): _spoiler_node.visible = bool(tuning_dict.get("spoiler", false))
	var tinted := bool(tuning_dict.get("tint", false))
	VehicleVisualKit.apply_glass_alpha(_get_body_meshes(), Color(0.05, 0.05, 0.07, 0.90) if tinted else Color(0.55, 0.72, 0.80, 0.42), 0.1)
	VehicleVisualKit.apply_alloys_to_wheels(_wheel_nodes, bool(tuning_dict.get("alloys", false)), _alloy_mat_cache)


func _get_body_meshes() -> Array[MeshInstance3D]:
	if _damage != null: return _damage.panels
	var out: Array[MeshInstance3D] = []; if is_instance_valid(_body_mesh): out.append(_body_mesh)
	return out


func _apply_paint_color(col: Color) -> void:
	VehicleVisualKit.apply_paint_to_meshes(_get_body_meshes(), _spoiler_node, col, _damage != null)
