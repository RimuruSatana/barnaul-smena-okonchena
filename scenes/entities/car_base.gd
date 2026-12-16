class_name CarBase
extends VehicleBody3D
## Базовый класс управляемого и ИИ-транспорта для «Барнаул: Смена окончена».

signal damaged(hp: float, max_hp: float)
signal destroyed(car: CarBase)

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

# Тюнинг
const ENGINE_MULT_BY_LEVEL: Array[float] = [1.0, 1.18, 1.38, 1.62]
var engine_level: int = 0
var engine_mult: float = 1.0
var armor_level: int = 0
var tire_mode: String = "city"
var current_tuning: Dictionary = {}
var _loaded_engine_audio_level: int = -1

# ИИ-режим (ДПС / ОМОН)
var ai_controlled: bool = false:
	set(val):
		ai_controlled = val
		if is_inside_tree():
			_refresh_ai_crew_visuals()
var ai_mode: String = "IDLE" # "IDLE", "DRIVE_TO_CALL", "SEARCH_PATROL", "PURSUIT", "DISPERSE", "ROADBLOCK", "DRIVE_BY_ESCORT"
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
var _ai_service_brake: float = 0.0
var _ai_stuck_timer: float = 0.0
var _ai_reverse_timer: float = 0.0
var _ai_stuck_recoveries: int = 0
var _ai_crew_root: Node3D = null
var _ai_crew_deployed: bool = false
var _megaphone_timer: float = 4.5

# Камера
var _cam_pivot: Node3D
var _spring_arm: SpringArm3D
var _camera: Camera3D
var _cam_yaw: float = PI
var _cam_pitch: float = -0.22
var _cam_idle_timer: float = 0.0
var _cam_distances: Array[float] = [4.8, 6.4, 8.6]
var _cam_dist_idx: int = 1
var _mouse_sens: float = 0.0028
var _cam_look_offset_x: float = 0.0
var _cam_roll: float = 0.0
var _cam_impact_shake: float = 0.0
var _cam_noise_t: float = 0.0
var _look_back: bool = false
var _look_back_offset: float = 0.0

const DamageSystem = preload("res://scripts/vehicle_damage_system.gd")
var _damage: DamageSystem

# Узлы модели и колёса
var _visual_root: Node3D
var _model_root: Node3D
var _body_mesh: MeshInstance3D
var _door_fl: Node3D
var _spoiler_node: Node3D
var _steering_wheel: Node3D
var _lightbar_node: Node3D
var _red_lamp: MeshInstance3D
var _blue_lamp: MeshInstance3D
var _wheels: Array[VehicleWheel3D] = []
var _front_wheels: Array[VehicleWheel3D] = []
var _rear_wheels: Array[VehicleWheel3D] = []
var _wheel_nodes: Array[Node3D] = []
var _wheel_base_ys: Array[float] = []
var _ai_pursuit_reroute_timer: float = 0.0
var _ai_pursuit_stuck_t: float = 0.0
var _driver_seat: Marker3D
var _mud_detector: Area3D

# Свет и эффекты
var _headlight_l: SpotLight3D
var _headlight_r: SpotLight3D
var _taillight_mat: StandardMaterial3D
var _red_lamp_mat: StandardMaterial3D
var _blue_lamp_mat: StandardMaterial3D
var _alloy_rim_mat: StandardMaterial3D
var _steel_rim_mat: StandardMaterial3D
var _alloy_hub_mat: StandardMaterial3D
var _steel_hub_mat: StandardMaterial3D
var _siren_active: bool = false
var siren_on: bool:
	get:
		return _siren_active
var _siren_timer: float = 0.0
var _red_siren_light: OmniLight3D
var _blue_siren_light: OmniLight3D
var _smoke_fx: GPUParticles3D
var _fire_fx: GPUParticles3D
var _fire_light: OmniLight3D
var _drift_fx_l: GPUParticles3D
var _drift_fx_r: GPUParticles3D
var _dust_fx_l: GPUParticles3D
var _dust_fx_r: GPUParticles3D
var _engine_audio: AudioStreamPlayer3D
var _engine_mid_audio: AudioStreamPlayer3D
var _engine_high_audio: AudioStreamPlayer3D
var _tire_roll_audio: AudioStreamPlayer3D
var _tire_roll_wet_mode: bool = false
var _burnout_sfx_cd: float = 0.0
var _siren_audio: AudioStreamPlayer3D
var _screech_audio: AudioStreamPlayer3D
var _impact_sfx_cooldown: float = 0.0
var _collision_damage_cooldown: float = 0.0
var _bump_sfx_cooldown: float = 0.0
var _horn_cooldown: float = 0.0
var _spawn_grace_timer: float = 0.7
var _door_tween: Tween
var _last_speed_mps: float = 0.0
var _prev_linear_vel: Vector3 = Vector3.ZERO
var _prev_vy: float = 0.0
var _current_rear_grip: float = 2.95
var _traction_wheel_count: int = 4
var _flipped_timer: float = 0.0
var _flip_recovering: bool = false
var _engine_rpm_norm: float = 0.0
var current_gear: int = 1 # -1 = R, 1..5 = передние передачи
var engine_rpm: float = 900.0
var _gear_shift_timer: float = 0.0
var _shift_cooldown: float = 0.0
const GEAR_MAX_FRAC: Array[float] = [0.24, 0.43, 0.64, 0.84, 1.02]
const GEAR_TORQUE_MULT: Array[float] = [1.46, 1.20, 1.00, 0.85, 0.72]

# Индивидуальные профили шасси и привода (GTA IV мягкая подвеска + GTA V управляемый дрифт)
const CHASSIS_PROFILES: Dictionary = {
	"2109": {
		"drive": "FWD",
		"stiffness": 52.0,
		"travel": 0.20,
		"roll_influence": 0.14,
		"anti_roll": 6.8,
		"pitch_weight": 0.32,
		"front_grip": 3.50,
		"rear_grip": 3.35,
		"drift_rear_grip": 1.05,
		"drift_assist": 0.78,
	},
	"sedan": {
		"drive": "RWD",
		"stiffness": 56.0,
		"travel": 0.20,
		"roll_influence": 0.14,
		"anti_roll": 7.2,
		"pitch_weight": 0.30,
		"front_grip": 3.55,
		"rear_grip": 3.15,
		"drift_rear_grip": 0.98,
		"drift_assist": 0.85,
	},
	"dps": {
		"drive": "AWD",
		"stiffness": 62.0,
		"travel": 0.20,
		"roll_influence": 0.12,
		"anti_roll": 8.4,
		"pitch_weight": 0.24,
		"front_grip": 3.85,
		"rear_grip": 3.65,
		"drift_rear_grip": 1.18,
		"drift_assist": 0.80,
	},
	"suv": {
		"drive": "AWD",
		"stiffness": 54.0,
		"travel": 0.24,
		"roll_influence": 0.17,
		"anti_roll": 6.8,
		"pitch_weight": 0.34,
		"front_grip": 3.55,
		"rear_grip": 3.45,
		"drift_rear_grip": 1.22,
		"drift_assist": 0.74,
	},
	"gazelle": {
		"drive": "RWD",
		"stiffness": 58.0,
		"travel": 0.22,
		"roll_influence": 0.18,
		"anti_roll": 7.2,
		"pitch_weight": 0.36,
		"front_grip": 3.25,
		"rear_grip": 3.15,
		"drift_rear_grip": 1.12,
		"drift_assist": 0.70,
	},
	"omon": {
		"drive": "AWD",
		"stiffness": 68.0,
		"travel": 0.24,
		"roll_influence": 0.13,
		"anti_roll": 9.4,
		"pitch_weight": 0.22,
		"front_grip": 3.75,
		"rear_grip": 3.65,
		"drift_rear_grip": 1.30,
		"drift_assist": 0.72,
	},
}

var _chassis_profile: Dictionary = {}
var _long_accel_smooth: float = 0.0
var _lat_accel_smooth: float = 0.0
var _current_front_grip: float = 3.35
var _gear_shift_kick: float = 0.0
var _prev_skid_pos: Array[Vector3] = []
var _prev_skid_valid: Array[bool] = []
var _weather_check_timer: float = 0.0
var _cached_weather_grip: float = 1.0
var _cached_headlights_rec: bool = false


func _ready() -> void:
	if not is_in_group("vehicles"):
		add_to_group("vehicles")
	collision_layer = 4
	collision_mask = 15
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = com_offset
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.08
	phys_mat.bounce = 0.0
	physics_material_override = phys_mat
	continuous_cd = true
	linear_damp = 0.06
	angular_damp = 0.12
	contact_monitor = true
	max_contacts_reported = 4

	max_hp = base_max_hp
	hp = max_hp
	_chassis_profile = CHASSIS_PROFILES.get(car_id, CHASSIS_PROFILES["sedan"])
	suspension_stiffness_val = float(_chassis_profile.get("stiffness", suspension_stiffness_val))
	suspension_travel_val = float(_chassis_profile.get("travel", suspension_travel_val))
	suspension_roll_influence = float(_chassis_profile.get("roll_influence", suspension_roll_influence))
	anti_roll_strength = float(_chassis_profile.get("anti_roll", anti_roll_strength))
	front_grip_base = float(_chassis_profile.get("front_grip", front_grip_base))
	rear_grip_base = float(_chassis_profile.get("rear_grip", rear_grip_base))
	drift_rear_grip = float(_chassis_profile.get("drift_rear_grip", drift_rear_grip))
	_current_front_grip = front_grip_base
	_current_rear_grip = rear_grip_base
	_prev_linear_vel = linear_velocity
	_prev_vy = linear_velocity.y
	_spawn_grace_timer = 0.7

	_collect_wheels()
	_setup_visual_model()
	_setup_driver_seat()
	_setup_mud_detector()
	_setup_lights_and_fx()
	_setup_engine_audio()
	_setup_camera()

	body_entered.connect(_on_body_entered)

	if is_player_home_car:
		GameManager.player_home_car = self
		apply_tuning(GameManager.car_tuning)
	else:
		_apply_paint_color(default_paint_color)

	if has_siren:
		set_siren(ai_controlled)
	_refresh_ai_crew_visuals()


func _collect_wheels() -> void:
	_wheels.clear()
	_front_wheels.clear()
	_rear_wheels.clear()
	_wheel_nodes.clear()
	_wheel_base_ys.clear()
	_prev_skid_pos.clear()
	_prev_skid_valid.clear()
	_traction_wheel_count = 0
	var drive_type := str(_chassis_profile.get("drive", "AWD"))
	var max_force := maxf(24000.0, mass * 9.8 * 2.2)
	var sqrt_stiff := sqrt(maxf(1.0, suspension_stiffness_val))
	var comp_damp := 0.68 * sqrt_stiff
	var relax_damp := 0.90 * sqrt_stiff
	for child in get_children():
		if child is VehicleWheel3D:
			var w := child as VehicleWheel3D
			_wheels.append(w)
			_prev_skid_pos.append(Vector3.ZERO)
			_prev_skid_valid.append(false)
			var is_front := w.use_as_steering or "FL" in w.name or "FR" in w.name
			# Применяем реальный тип привода (FWD / RWD / AWD)
			if drive_type == "FWD":
				w.use_as_traction = is_front
			elif drive_type == "RWD":
				w.use_as_traction = not is_front
			else:
				w.use_as_traction = true
			if w.use_as_traction:
				_traction_wheel_count += 1
			# Расширяем ход мягкой подвески без изменения клиренса
			var old_rest := w.wheel_rest_length
			var new_rest := maxf(old_rest, suspension_travel_val)
			if new_rest > old_rest + 0.001:
				w.position.y += (new_rest - old_rest) * 0.42
				w.wheel_rest_length = new_rest
			_wheel_base_ys.append(w.position.y)
			w.wheel_roll_influence = suspension_roll_influence
			w.suspension_max_force = max_force
			w.suspension_stiffness = suspension_stiffness_val
			w.damping_compression = comp_damp
			w.damping_relaxation = relax_damp
			w.suspension_travel = suspension_travel_val
			if is_front:
				w.wheel_friction_slip = front_grip_base
				_front_wheels.append(w)
			else:
				w.wheel_friction_slip = rear_grip_base
				_rear_wheels.append(w)
			_attach_wheel_visual(w)
	if _traction_wheel_count <= 0:
		_traction_wheel_count = max(1, _wheels.size())


func _attach_wheel_visual(wheel: VehicleWheel3D) -> void:
	for c in wheel.get_children():
		if c is MeshInstance3D or c.name == "WheelVisual":
			if c is Node3D and not ((c as Node3D) in _wheel_nodes):
				_wheel_nodes.append(c as Node3D)
			return
	var holder := Node3D.new()
	holder.name = "WheelVisual"
	wheel.add_child(holder)
	_wheel_nodes.append(holder)

	var wheel_glb := "res://assets/blender/veh_wheel.glb"
	if ResourceLoader.exists(wheel_glb):
		var packed := load(wheel_glb) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			holder.add_child(inst)
			if wheel.position.x < 0.0:
				holder.rotation_degrees.y = 180.0
			var scale_ratio := wheel.wheel_radius / 0.35
			holder.scale = Vector3.ONE * clampf(scale_ratio, 0.75, 1.55)
			return

	# Процедурный фолбэк колеса
	var tire := MeshInstance3D.new()
	tire.name = "Tire"
	var cyl := CylinderMesh.new()
	cyl.top_radius = wheel.wheel_radius
	cyl.bottom_radius = wheel.wheel_radius
	cyl.height = 0.22
	cyl.radial_segments = 16
	tire.mesh = cyl
	tire.rotation_degrees.z = 90.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.11, 0.11, 0.12)
	mat.roughness = 0.85
	tire.material_override = mat
	holder.add_child(tire)

	var rim := MeshInstance3D.new()
	rim.name = "Rim"
	var rcyl := CylinderMesh.new()
	rcyl.top_radius = wheel.wheel_radius * 0.58
	rcyl.bottom_radius = wheel.wheel_radius * 0.58
	rcyl.height = 0.23
	rcyl.radial_segments = 12
	rim.mesh = rcyl
	rim.rotation_degrees.z = 90.0
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.7, 0.72, 0.75)
	rmat.metallic = 0.75
	rmat.roughness = 0.35
	rim.material_override = rmat
	holder.add_child(rim)


func _setup_visual_model() -> void:
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	if _visual_root == null:
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)

	if ResourceLoader.exists(veh_model_path):
		var packed := load(veh_model_path) as PackedScene
		if packed != null:
			_model_root = packed.instantiate() as Node3D
			if _model_root != null:
				_model_root.rotation_degrees.y = model_yaw_offset_deg
				_visual_root.add_child(_model_root)
				_bind_model_nodes(_model_root)
				_damage = DamageSystem.new(_model_root)
				return

	_build_fallback_body()


func _bind_model_nodes(root_node: Node) -> void:
	for node in _get_all_descendants(root_node):
		if node is MeshInstance3D:
			var m := node as MeshInstance3D
			var lname := m.name.to_lower()
			if lname == "body" or ( _body_mesh == null and "body" in lname ):
				_body_mesh = m
			elif "redlamp" in lname:
				_red_lamp = m
			elif "bluelamp" in lname:
				_blue_lamp = m
		if node is Node3D:
			var n3 := node as Node3D
			var lname := n3.name.to_lower()
			if lname == "door_fl" or "door_fl" in lname:
				_door_fl = n3
				_door_fl.rotation = Vector3.ZERO
			elif lname == "spoiler" or "spoiler" in lname:
				_spoiler_node = n3
				_spoiler_node.visible = false
			elif lname == "steeringwheel" or "steeringwheel" in lname:
				_steering_wheel = n3
			elif lname == "lightbar" or "lightbar" in lname:
				_lightbar_node = n3


func _build_fallback_body() -> void:
	var body := MeshInstance3D.new()
	body.name = "Body"
	var box := BoxMesh.new()
	var dims := Vector3(1.75, 0.72, 4.1)
	if car_id == "gazelle":
		dims = Vector3(2.05, 1.35, 5.1)
	elif car_id == "omon":
		dims = Vector3(2.25, 1.65, 5.6)
	elif car_id == "suv":
		dims = Vector3(1.92, 0.92, 4.4)
	box.size = dims
	body.mesh = box
	body.position = Vector3(0.0, 0.65 + dims.y * 0.35, 0.0)
	var paint_mat := StandardMaterial3D.new()
	paint_mat.albedo_color = default_paint_color
	paint_mat.roughness = 0.32
	paint_mat.metallic = 0.25
	body.set_surface_override_material(0, paint_mat)
	_visual_root.add_child(body)
	_body_mesh = body

	var cabin := MeshInstance3D.new()
	cabin.name = "Cabin"
	var cbox := BoxMesh.new()
	cbox.size = Vector3(dims.x * 0.86, 0.56, dims.z * 0.52)
	cabin.mesh = cbox
	cabin.position = Vector3(0.0, body.position.y + dims.y * 0.5 + 0.24, -0.15)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.15, 0.22, 0.28, 0.72)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cabin.material_override = glass_mat
	_visual_root.add_child(cabin)

	var spoiler := MeshInstance3D.new()
	spoiler.name = "Spoiler"
	var sbox := BoxMesh.new()
	sbox.size = Vector3(dims.x * 0.82, 0.08, 0.26)
	spoiler.mesh = sbox
	spoiler.position = Vector3(0.0, body.position.y + dims.y * 0.5 + 0.14, -dims.z * 0.44)
	spoiler.visible = false
	_visual_root.add_child(spoiler)
	_spoiler_node = spoiler

	var tl_z := -2.6 if car_id in ["gazelle", "omon"] else -2.05
	_taillight_mat = _create_default_taillight_mat()
	for sx in [-0.66, 0.66]:
		var tl := MeshInstance3D.new()
		tl.name = "FallbackTaillight"
		var tbox := BoxMesh.new()
		tbox.size = Vector3(0.28, 0.12, 0.06)
		tl.mesh = tbox
		tl.material_override = _taillight_mat
		tl.position = Vector3(sx, 0.72, tl_z)
		_visual_root.add_child(tl)


func _setup_driver_seat() -> void:
	_driver_seat = get_node_or_null("DriverSeat") as Marker3D
	if _driver_seat == null:
		_driver_seat = Marker3D.new()
		_driver_seat.name = "DriverSeat"
		_driver_seat.position = driver_seat_offset
		add_child(_driver_seat)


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
	add_child(_mud_detector)


func _setup_lights_and_fx() -> void:
	var hl_z := 2.6 if car_id in ["gazelle", "omon"] else 2.05
	if _damage != null:
		hl_z = -_damage.shell.get_aabb().position.z + .025

	_headlight_l = SpotLight3D.new()
	_headlight_l.position = Vector3(-0.62, 0.68, hl_z)
	_headlight_l.rotation_degrees.y = 180.0
	_headlight_l.spot_range = 32.0
	_headlight_l.spot_angle = 36.0
	_headlight_l.light_energy = 3.2
	_headlight_l.light_color = Color(1.0, 0.96, 0.84)
	_headlight_l.distance_fade_enabled = true
	_headlight_l.distance_fade_begin = 65.0
	_headlight_l.distance_fade_length = 25.0
	_headlight_l.visible = false
	add_child(_headlight_l)

	_headlight_r = SpotLight3D.new()
	_headlight_r.position = Vector3(0.62, 0.68, hl_z)
	_headlight_r.rotation_degrees.y = 180.0
	_headlight_r.spot_range = 32.0
	_headlight_r.spot_angle = 36.0
	_headlight_r.light_energy = 3.2
	_headlight_r.light_color = Color(1.0, 0.96, 0.84)
	_headlight_r.distance_fade_enabled = true
	_headlight_r.distance_fade_begin = 65.0
	_headlight_r.distance_fade_length = 25.0
	_headlight_r.visible = false
	add_child(_headlight_r)

	if _taillight_mat == null:
		_bind_glb_taillight_material()

	if has_siren:
		_red_siren_light = OmniLight3D.new()
		_red_siren_light.position = Vector3(-0.38, 1.92, 0.15)
		if is_instance_valid(_red_lamp):
			_red_siren_light.position = to_local(_red_lamp.global_position) + Vector3.UP * .07
		_red_siren_light.light_color = Color(1.0, 0.08, 0.08)
		_red_siren_light.light_energy = 0.0
		_red_siren_light.omni_range = 24.0
		_red_siren_light.omni_attenuation = 1.4
		_red_siren_light.distance_fade_enabled = true
		_red_siren_light.distance_fade_begin = 95.0
		_red_siren_light.distance_fade_length = 30.0
		add_child(_red_siren_light)

		_blue_siren_light = OmniLight3D.new()
		_blue_siren_light.position = Vector3(0.38, 1.92, 0.15)
		if is_instance_valid(_blue_lamp):
			_blue_siren_light.position = to_local(_blue_lamp.global_position) + Vector3.UP * .07
		_blue_siren_light.light_color = Color(0.08, 0.38, 1.0)
		_blue_siren_light.light_energy = 0.0
		_blue_siren_light.omni_range = 24.0
		_blue_siren_light.omni_attenuation = 1.4
		_blue_siren_light.distance_fade_enabled = true
		_blue_siren_light.distance_fade_begin = 95.0
		_blue_siren_light.distance_fade_length = 30.0
		add_child(_blue_siren_light)

	_smoke_fx = _create_car_particles(Color(0.26, 0.26, 0.26, 0.65), 16, 1.1, 0.25)
	_smoke_fx.position = Vector3(0.0, 1.0, 1.55)
	add_child(_smoke_fx)

	_fire_fx = _create_car_particles(Color(1.0, 0.42, 0.08, 0.9), 22, 0.55, 0.22, true)
	_fire_fx.position = Vector3(0.0, 1.0, 1.55)
	add_child(_fire_fx)

	_fire_light = OmniLight3D.new()
	_fire_light.position = Vector3(0.0, 1.25, 1.6)
	_fire_light.light_color = Color(1.0, 0.45, 0.1)
	_fire_light.light_energy = 0.0
	_fire_light.omni_range = 6.0
	add_child(_fire_light)

	var rear_l_pos := Vector3(-0.78, 0.2, -1.35)
	var rear_r_pos := Vector3(0.78, 0.2, -1.35)
	for w in _rear_wheels:
		var contact_y := maxf(0.08, w.position.y - w.wheel_radius * 0.72)
		if w.position.x < 0.0:
			rear_l_pos = Vector3(w.position.x, contact_y, w.position.z)
		else:
			rear_r_pos = Vector3(w.position.x, contact_y, w.position.z)

	_drift_fx_l = _create_car_particles(Color(0.82, 0.82, 0.82, 0.45), 14, 0.7, 0.18)
	_drift_fx_l.position = rear_l_pos
	add_child(_drift_fx_l)

	_drift_fx_r = _create_car_particles(Color(0.82, 0.82, 0.82, 0.45), 14, 0.7, 0.18)
	_drift_fx_r.position = rear_r_pos
	add_child(_drift_fx_r)

	_dust_fx_l = _create_car_particles(Color(0.48, 0.39, 0.27, 0.55), 16, 0.85, 0.22)
	_dust_fx_l.position = rear_l_pos + Vector3(0.0, 0.04, -0.14)
	add_child(_dust_fx_l)

	_dust_fx_r = _create_car_particles(Color(0.48, 0.39, 0.27, 0.55), 16, 0.85, 0.22)
	_dust_fx_r.position = rear_r_pos + Vector3(0.0, 0.04, -0.14)
	add_child(_dust_fx_r)


func _create_default_taillight_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.03, 0.03)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.08, 0.04)
	mat.emission_energy_multiplier = 0.4
	return mat


func _bind_glb_taillight_material() -> void:
	if not is_instance_valid(_body_mesh) or _body_mesh.mesh == null:
		return
	var surf_count := _body_mesh.mesh.get_surface_count()
	for i in surf_count:
		var mat := _body_mesh.get_active_material(i)
		var surf_name: String = str(_body_mesh.mesh.surface_get_name(i))
		var mat_name: String = mat.resource_name if mat != null else ""
		if "taillight" in mat_name.to_lower() or "taillight" in surf_name.to_lower():
			var sm: StandardMaterial3D
			if mat is StandardMaterial3D:
				sm = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			else:
				sm = _create_default_taillight_mat()
			sm.emission_enabled = true
			if sm.emission.r < 0.2:
				sm.emission = Color(1.0, 0.08, 0.04)
			sm.emission_energy_multiplier = 0.4
			_body_mesh.set_surface_override_material(i, sm)
			_taillight_mat = sm
			return


func _load_looping_wav(wav_path: String) -> AudioStream:
	if not ResourceLoader.exists(wav_path):
		return null
	var loaded := load(wav_path)
	if loaded is AudioStreamOggVorbis:
		var ogg := (loaded as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		ogg.loop = true
		return ogg
	if loaded is AudioStreamWAV:
		var wav := (loaded as AudioStreamWAV).duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
		return wav
	if loaded is AudioStream:
		return loaded as AudioStream
	return null


func get_effective_top_speed_kmh() -> float:
	return top_speed_kmh * (1.0 + float(engine_level) * 0.14)


func _refresh_engine_audio_stream() -> void:
	if not is_instance_valid(_engine_audio):
		return
	var lvl := clampi(engine_level, 0, 3)
	if _loaded_engine_audio_level == lvl and _engine_audio.stream != null:
		return
	var is_v8 := car_id in ["suv", "omon", "gazelle"]
	var idle_path := "res://assets/audio/sfx/car_engine_v8_loop.wav" if is_v8 else "res://assets/audio/sfx/car_engine_idle_loop.wav"
	var new_stream := _load_looping_wav(idle_path)
	if new_stream == null:
		new_stream = _load_looping_wav("res://assets/audio/sfx/car_engine_lvl%d.ogg" % lvl)
	if new_stream == null:
		new_stream = _load_looping_wav("res://assets/audio/sfx/car_engine_loop.ogg")
	if new_stream == null:
		return
	_engine_audio.stream = new_stream
	if is_instance_valid(_engine_mid_audio):
		_engine_mid_audio.stream = _load_looping_wav("res://assets/audio/sfx/car_engine_mid_loop.wav")
	if is_instance_valid(_engine_high_audio):
		_engine_high_audio.stream = _load_looping_wav("res://assets/audio/sfx/car_engine_high_loop.wav")
	_loaded_engine_audio_level = lvl


func _setup_engine_audio() -> void:
	_engine_audio = AudioStreamPlayer3D.new()
	_engine_audio.name = "EngineIdleAudio"
	_engine_audio.bus = "SFX"
	_engine_audio.position = Vector3(0.0, 0.7, 1.4)
	_engine_audio.volume_db = -80.0
	_engine_audio.pitch_scale = 0.90
	_engine_audio.unit_size = 6.5
	_engine_audio.max_distance = 52.0
	_engine_audio.finished.connect(_on_engine_audio_finished)
	add_child(_engine_audio)

	_engine_mid_audio = AudioStreamPlayer3D.new()
	_engine_mid_audio.name = "EngineMidAudio"
	_engine_mid_audio.bus = "SFX"
	_engine_mid_audio.position = Vector3(0.0, 0.65, 1.2)
	_engine_mid_audio.volume_db = -80.0
	_engine_mid_audio.unit_size = 7.0
	_engine_mid_audio.max_distance = 58.0
	add_child(_engine_mid_audio)

	_engine_high_audio = AudioStreamPlayer3D.new()
	_engine_high_audio.name = "EngineHighAudio"
	_engine_high_audio.bus = "SFX"
	_engine_high_audio.position = Vector3(0.0, 0.55, -1.6)
	_engine_high_audio.volume_db = -80.0
	_engine_high_audio.unit_size = 7.5
	_engine_high_audio.max_distance = 62.0
	add_child(_engine_high_audio)

	_refresh_engine_audio_stream()

	_tire_roll_audio = AudioStreamPlayer3D.new()
	_tire_roll_audio.name = "TireRollAudio"
	_tire_roll_audio.bus = "SFX"
	_tire_roll_audio.position = Vector3(0.0, 0.22, 0.0)
	_tire_roll_audio.volume_db = -80.0
	_tire_roll_audio.unit_size = 5.5
	_tire_roll_audio.max_distance = 36.0
	_tire_roll_audio.stream = _load_looping_wav("res://assets/audio/sfx/tire_roll_asphalt_loop.wav")
	add_child(_tire_roll_audio)

	_siren_audio = AudioStreamPlayer3D.new()
	_siren_audio.name = "SirenAudio"
	_siren_audio.bus = "SFX"
	_siren_audio.position = Vector3(0.0, 1.9, 0.15)
	_siren_audio.volume_db = -3.0
	_siren_audio.pitch_scale = randf_range(0.98, 1.02)
	_siren_audio.unit_size = 14.0
	_siren_audio.max_distance = 110.0
	_siren_audio.stream = _load_looping_wav("res://assets/audio/sfx/siren_loop.ogg")
	_siren_audio.finished.connect(_on_siren_audio_finished)
	add_child(_siren_audio)

	_screech_audio = AudioStreamPlayer3D.new()
	_screech_audio.name = "ScreechAudio"
	_screech_audio.bus = "SFX"
	_screech_audio.position = Vector3(0.0, 0.2, -1.35)
	_screech_audio.volume_db = -10.5
	_screech_audio.unit_size = 6.5
	_screech_audio.max_distance = 48.0
	var new_scr := _load_looping_wav("res://assets/audio/sfx/tire_screech_loop.wav")
	_screech_audio.stream = new_scr if new_scr != null else _load_looping_wav("res://assets/audio/sfx/tire_screech_loop.ogg")
	add_child(_screech_audio)


func _on_engine_audio_finished() -> void:
	if is_destroyed or not is_instance_valid(_engine_audio) or _engine_audio.stream == null:
		return
	if player_driving or (ai_controlled and _last_speed_mps > 1.0):
		_engine_audio.play()


func _on_siren_audio_finished() -> void:
	if _siren_active and not is_destroyed and is_instance_valid(_siren_audio) and _siren_audio.stream != null:
		_siren_audio.play()


func _update_gearbox(delta: float, forward_speed: float, throttle: float, handbrake: bool) -> void:
	if _gear_shift_timer > 0.0:
		_gear_shift_timer = maxf(0.0, _gear_shift_timer - delta)
	if _shift_cooldown > 0.0:
		_shift_cooldown = maxf(0.0, _shift_cooldown - delta)

	var top_mps := maxf(10.0, get_effective_top_speed_kmh() / 3.6)
	if forward_speed < -0.5 or (throttle < -0.15 and forward_speed < 0.8):
		current_gear = -1
		var rev_ratio := clampf(absf(forward_speed) / 10.5, 0.0, 1.0)
		var target_rev_rpm := lerpf(1050.0, 5400.0, rev_ratio) + absf(throttle) * 550.0
		engine_rpm = lerpf(engine_rpm, clampf(target_rev_rpm, 850.0, 6200.0), clampf(delta * 9.0, 0.0, 1.0))
		_engine_rpm_norm = clampf((engine_rpm - 850.0) / 5550.0, 0.0, 1.0)
		return

	if current_gear < 1:
		current_gear = 1

	var g_idx := clampi(current_gear - 1, 0, GEAR_MAX_FRAC.size() - 1)
	var g_min_mps := (GEAR_MAX_FRAC[g_idx - 1] * 0.62 * top_mps) if g_idx > 0 else 0.0
	var g_max_mps := GEAR_MAX_FRAC[g_idx] * top_mps
	var g_span := maxf(2.0, g_max_mps - g_min_mps)
	var gear_prog := clampf((maxf(0.0, forward_speed) - g_min_mps) / g_span, 0.0, 1.12)

	var idle_rpm := 880.0
	var wheel_rpm := lerpf(1450.0 if current_gear > 1 else idle_rpm, 6350.0, gear_prog)
	var load_boost := maxf(0.0, throttle) * (650.0 if forward_speed < 3.0 else 280.0)
	var target_rpm := clampf(wheel_rpm + load_boost, idle_rpm, 6500.0)
	if _gear_shift_timer > 0.0:
		target_rpm = maxf(idle_rpm + 350.0, engine_rpm * 0.78)

	var rpm_rate := 11.0 if target_rpm > engine_rpm else 6.5
	engine_rpm = lerpf(engine_rpm, target_rpm, clampf(rpm_rate * delta, 0.0, 1.0))

	# Автоматическое переключение передач 1 -> 2 -> 3 -> 4 -> 5 со звуком КПП и хлопком выхлопа!
	if _shift_cooldown <= 0.0 and not handbrake:
		if current_gear < 5 and engine_rpm >= 5850.0 and throttle > 0.12 and forward_speed > 3.5:
			current_gear += 1
			_gear_shift_timer = 0.13
			_shift_cooldown = 0.42
			_gear_shift_kick = 1.0
			engine_rpm = maxf(2650.0, engine_rpm * 0.58)
			if player_driving:
				_play_sfx("gear_shift_clunk", global_position)
				if throttle > 0.65 and (engine_level >= 1 or car_id in ["dps", "suv"]):
					_play_sfx("gear_shift_exhaust_pop", global_position - global_transform.basis.z * 1.8)
		elif current_gear > 1 and (engine_rpm <= 2150.0 or forward_speed < g_min_mps * 0.92):
			current_gear -= 1
			_shift_cooldown = 0.35
			engine_rpm = minf(5200.0, engine_rpm * 1.24)
			if player_driving:
				_play_sfx("gear_shift_clunk", global_position)

	_engine_rpm_norm = clampf((engine_rpm - 850.0) / 5650.0, 0.0, 1.0)


func _update_engine_audio(delta: float, speed_kmh: float, throttle: float) -> void:
	if not is_instance_valid(_engine_audio):
		return
	if _burnout_sfx_cd > 0.0:
		_burnout_sfx_cd = maxf(0.0, _burnout_sfx_cd - delta)
	if is_destroyed or _engine_audio.stream == null:
		_stop_engine_layers()
		return

	var rpm_t := clampf(_engine_rpm_norm, 0.0, 1.0)
	var lvl_f := float(engine_level)
	var is_heavy := car_id in ["suv", "omon", "gazelle"]
	var pitch_bias := 0.84 if is_heavy else (1.06 if car_id == "dps" else 1.0)

	if player_driving:
		_engine_audio.unit_size = 18.0
		if is_instance_valid(_engine_mid_audio):
			_engine_mid_audio.unit_size = 18.0
		if is_instance_valid(_engine_high_audio):
			_engine_high_audio.unit_size = 18.0
		var throttle_abs := absf(throttle)
		var shift_dip := -2.8 if _gear_shift_timer > 0.0 else 0.0
		var load_db := lerpf(-2.0, 3.2, throttle_abs) + lvl_f * 0.75 + shift_dip

		# 3-слойный RPM-кроссфейд: Idle (0..0.52), Mid (0.12..0.88), High (0.42..1.0)
		var w_idle := clampf(1.0 - maxf(0.0, (rpm_t - 0.14) / 0.44), 0.0, 1.0)
		var w_mid := clampf(minf((rpm_t - 0.06) / 0.26, 1.0 - maxf(0.0, (rpm_t - 0.70) / 0.30)), 0.0, 1.0)
		var w_high := clampf((rpm_t - 0.40) / 0.48, 0.0, 1.0)

		_drive_engine_layer(_engine_audio, w_idle, lerpf(0.84, 1.44, rpm_t) * pitch_bias, -4.5 + load_db * 0.55, delta)
		_drive_engine_layer(_engine_mid_audio, w_mid, lerpf(0.72, 1.40, rpm_t) * pitch_bias, -1.8 + load_db, delta)
		_drive_engine_layer(_engine_high_audio, w_high, lerpf(0.78, 1.38, rpm_t) * pitch_bias, -0.8 + load_db, delta)

		# Шуршание шин по сухому / мокрому асфальту (зависит от скорости и дождя!)
		if is_instance_valid(_tire_roll_audio):
			_tire_roll_audio.unit_size = 14.0
			var is_wet := _cached_weather_grip < 0.92
			if is_wet != _tire_roll_wet_mode:
				_tire_roll_wet_mode = is_wet
				var roll_path := "res://assets/audio/sfx/tire_roll_wet_loop.wav" if is_wet else "res://assets/audio/sfx/tire_roll_asphalt_loop.wav"
				var rst := _load_looping_wav(roll_path)
				if rst != null:
					_tire_roll_audio.stream = rst
			var roll_norm := clampf((speed_kmh - 10.0) / 110.0, 0.0, 1.0)
			if roll_norm > 0.02 and _any_wheel_in_contact():
				var roll_db := lerpf(-26.0, -6.5 if is_wet else -9.0, roll_norm)
				_tire_roll_audio.volume_db = lerpf(_tire_roll_audio.volume_db, roll_db, clampf(8.0 * delta, 0.0, 1.0))
				_tire_roll_audio.pitch_scale = lerpf(0.74, 1.48, roll_norm)
				if _tire_roll_audio.stream != null and not _tire_roll_audio.playing:
					_tire_roll_audio.play()
			else:
				_tire_roll_audio.volume_db = lerpf(_tire_roll_audio.volume_db, -80.0, clampf(10.0 * delta, 0.0, 1.0))
				if _tire_roll_audio.volume_db < -65.0 and _tire_roll_audio.playing:
					_tire_roll_audio.stop()
	elif ai_controlled and speed_kmh > 3.0:
		_engine_audio.unit_size = 7.0
		var ai_ratio := clampf(speed_kmh / maxf(1.0, top_speed_kmh), 0.0, 1.0)
		_drive_engine_layer(_engine_audio, 1.0 - ai_ratio * 0.5, lerpf(0.85, 1.45, ai_ratio) * pitch_bias, -17.0, delta)
		_drive_engine_layer(_engine_mid_audio, ai_ratio, lerpf(0.75, 1.32, ai_ratio) * pitch_bias, -15.5, delta)
		_drive_engine_layer(_engine_high_audio, 0.0, 1.0, -80.0, delta)
		if is_instance_valid(_tire_roll_audio) and _tire_roll_audio.playing:
			_tire_roll_audio.stop()
	else:
		_engine_rpm_norm = lerpf(_engine_rpm_norm, 0.0, clampf(6.0 * delta, 0.0, 1.0))
		_stop_engine_layers()


func _drive_engine_layer(player_3d: AudioStreamPlayer3D, weight: float, target_pitch: float, base_db: float, delta: float) -> void:
	if not is_instance_valid(player_3d) or player_3d.stream == null:
		return
	if weight <= 0.02:
		player_3d.volume_db = lerpf(player_3d.volume_db, -80.0, clampf(10.0 * delta, 0.0, 1.0))
		if player_3d.volume_db < -68.0 and player_3d.playing:
			player_3d.stop()
		return
	var target_db := base_db + linear_to_db(clampf(weight, 0.05, 1.0))
	player_3d.pitch_scale = lerpf(player_3d.pitch_scale, clampf(target_pitch, 0.55, 2.2), clampf(12.0 * delta, 0.0, 1.0))
	player_3d.volume_db = lerpf(player_3d.volume_db, clampf(target_db, -60.0, 3.0), clampf(10.0 * delta, 0.0, 1.0))
	if not player_3d.playing:
		player_3d.play()


func _stop_engine_layers() -> void:
	for p in [_engine_audio, _engine_mid_audio, _engine_high_audio, _tire_roll_audio]:
		if is_instance_valid(p):
			p.volume_db = -80.0
			if p.playing:
				p.stop()


func _create_car_particles(col: Color, amount: int, lifetime: float, radius: float, emissive: bool = false) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0, 1, 0)
	proc.spread = 32.0
	proc.initial_velocity_min = 1.4
	proc.initial_velocity_max = 3.2
	proc.gravity = Vector3(0, 2.2, 0)
	p.process_material = proc

	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 6
	sm.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emissive:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 2.6
	sm.material = mat
	p.draw_pass_1 = sm
	return p


func _setup_camera() -> void:
	_cam_pivot = Node3D.new()
	_cam_pivot.name = "CarCamPivot"
	_cam_pivot.top_level = true
	add_child(_cam_pivot)

	_spring_arm = SpringArm3D.new()
	_spring_arm.name = "SpringArm3D"
	_spring_arm.collision_mask = 1
	_spring_arm.spring_length = _cam_distances[_cam_dist_idx]
	_spring_arm.margin = 0.25
	_cam_pivot.add_child(_spring_arm)

	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.fov = 72.0
	_camera.current = false
	_spring_arm.add_child(_camera)


func _input(event: InputEvent) -> void:
	if not player_driving or is_destroyed:
		return
	if not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var sens := GameManager.mouse_sensitivity if GameManager.mouse_sensitivity > 0.0 else _mouse_sens
		_cam_yaw -= mm.relative.x * sens
		_cam_pitch = clampf(_cam_pitch - mm.relative.y * sens, deg_to_rad(-40.0), deg_to_rad(25.0))
		_cam_idle_timer = 0.0
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not player_driving or is_destroyed:
		return
	if GameManager.in_cutscene or GameManager.ui_modal_open:
		return

	if event.is_action_pressed("camera_toggle", false, true):
		_cam_dist_idx = (_cam_dist_idx + 1) % _cam_distances.size()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.keycode == KEY_C:
			_look_back = ke.pressed
		elif ke.pressed and not ke.echo and (ke.keycode == KEY_H or ke.keycode == KEY_G):
			if has_siren:
				set_siren(not _siren_active)
				if _siren_active:
					_notify_pedestrians_horn()
			else:
				_honk()


func _honk() -> void:
	if _horn_cooldown > 0.0:
		return
	_horn_cooldown = 0.35
	_play_sfx("car_horn", global_position)
	_notify_pedestrians_horn()


func _notify_pedestrians_horn() -> void:
	if not is_inside_tree():
		return
	for ped in get_tree().get_nodes_in_group("pedestrians"):
		if ped is Node3D and is_instance_valid(ped):
			var p3 := ped as Node3D
			if p3.global_position.distance_to(global_position) <= 16.0 and p3.has_method("on_car_nearby_or_horn"):
				p3.call("on_car_nearby_or_horn", global_position, 1.0)


func _physics_process(delta: float) -> void:
	var dt := maxf(delta, 0.001)
	var speed_mps := linear_velocity.length()
	var speed_kmh := speed_mps * 3.6
	var raw_accel := (linear_velocity - _prev_linear_vel) / dt
	_last_speed_mps = speed_mps
	_prev_linear_vel = linear_velocity
	_gear_shift_kick = maxf(0.0, _gear_shift_kick - delta * 4.5)

	if _spawn_grace_timer > 0.0:
		_spawn_grace_timer = maxf(0.0, _spawn_grace_timer - delta)
	if _impact_sfx_cooldown > 0.0:
		_impact_sfx_cooldown = maxf(0.0, _impact_sfx_cooldown - delta)
	if _collision_damage_cooldown > 0.0:
		_collision_damage_cooldown = maxf(0.0, _collision_damage_cooldown - delta)
	if _bump_sfx_cooldown > 0.0:
		_bump_sfx_cooldown = maxf(0.0, _bump_sfx_cooldown - delta)
	if _horn_cooldown > 0.0:
		_horn_cooldown = maxf(0.0, _horn_cooldown - delta)

	_update_siren(delta)
	_update_damage_fx(delta)

	if cutscene_controlled:
		engine_force = 0.0
		brake = 0.0
		return

	# Предохранитель от провала машины под карту (кроме падения в реку Обь!)
	if global_position.y < -1.0:
		var pos_2d := Vector2(global_position.x, global_position.z)
		if not BarnaulMapLayout.is_in_ob_river(pos_2d):
			var target_pos := Vector3(global_position.x, 0.58, global_position.z)
			if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
				var rg := GameManager.world_node.call("get_road_graph") as RoadGraph
				if rg != null:
					var rp := rg.get_nearest_road_point(global_position)
					target_pos = Vector3(rp.x, rp.y + 0.58, rp.z)
			teleport_to(target_pos, rad_to_deg(global_rotation.y))
			return

	if is_destroyed:
		_update_engine_audio(delta, 0.0, 0.0)
		_prev_vy = linear_velocity.y
		engine_force = 0.0
		_clear_wheel_brakes()
		brake = base_brake_force
		steering = 0.0
		_drift_fx_l.emitting = false
		_drift_fx_r.emitting = false
		if is_instance_valid(_dust_fx_l):
			_dust_fx_l.emitting = false
		if is_instance_valid(_dust_fx_r):
			_dust_fx_r.emitting = false
		if is_instance_valid(_screech_audio):
			_screech_audio.stop()
		if player_driving:
			GameManager.speed_changed.emit(0.0)
		return

	# Детектор жёстких кочек и приземлений подвески
	var dv_y := linear_velocity.y - _prev_vy
	if _spawn_grace_timer <= 0.0 and dv_y > 1.8 and _bump_sfx_cooldown <= 0.0 and _any_wheel_in_contact():
		_bump_sfx_cooldown = 0.45
		_play_sfx("suspension_bump", global_position)
		if player_driving:
			_cam_impact_shake = maxf(_cam_impact_shake, clampf(dv_y * 0.045, 0.10, 0.36))
	_prev_vy = linear_velocity.y

	_weather_check_timer -= delta
	if _weather_check_timer <= 0.0:
		_weather_check_timer = 0.35
		_refresh_weather_state()

	var mud_grip := _compute_mud_grip_multiplier()
	var grip_mult := mud_grip * _cached_weather_grip
	var throttle := 0.0
	var steer_input := 0.0
	var handbrake := false
	_ai_service_brake = 0.0

	if player_driving and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		throttle = Input.get_axis("move_backward", "move_forward")
		steer_input = Input.get_axis("move_right", "move_left")
		handbrake = Input.is_action_pressed("jump")
		GameManager.speed_changed.emit(speed_kmh)
	elif ai_controlled and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		var ai_cmd := _compute_ai_controls(delta, speed_kmh)
		throttle = ai_cmd.x
		steer_input = ai_cmd.y
		# ВАЖНО: ИИ использует обычный рабочий тормоз (_ai_service_brake), а НЕ дрифтовый ручник, чтобы не закручивало!
		handbrake = false
		_ai_service_brake = clampf(ai_cmd.z, 0.0, 1.0)
	elif ai_controlled and (GameManager.in_cutscene or GameManager.ui_modal_open):
		engine_force = 0.0
		brake = base_brake_force
		steering = 0.0
		linear_velocity = linear_velocity.move_toward(Vector3.ZERO, 24.0 * delta)
		angular_velocity = angular_velocity.move_toward(Vector3.ZERO, 12.0 * delta)
		_update_engine_audio(delta, 0.0, 0.0)
		return

	var fwd := global_transform.basis.z
	var right_dir := global_transform.basis.x
	var forward_speed := linear_velocity.dot(fwd)
	var lateral_vel := linear_velocity.dot(right_dir)

	# Сглаженные продольное и поперечное ускорения для живого переноса веса (Weight Transfer)
	var raw_long_accel := clampf(raw_accel.dot(fwd), -24.0, 20.0)
	var raw_lat_accel := clampf(raw_accel.dot(right_dir), -22.0, 22.0)
	_long_accel_smooth = lerpf(_long_accel_smooth, raw_long_accel, clampf(8.5 * delta, 0.0, 1.0))
	_lat_accel_smooth = lerpf(_lat_accel_smooth, raw_lat_accel, clampf(8.5 * delta, 0.0, 1.0))

	_update_gearbox(delta, forward_speed, throttle, handbrake)
	_update_engine_audio(delta, speed_kmh, throttle)
	_apply_anti_roll(speed_mps)
	_update_flip_recovery(delta, speed_mps, steer_input)

	# Квадратичное аэродинамическое сопротивление
	if speed_mps > 1.5:
		apply_central_force(-linear_velocity * speed_mps * (mass * 0.00038))

	# Скоростная чувствительность руля + мягкий keyboard counter-steer assist при заносе (GTA V feel)
	var max_steer := lerpf(0.56, 0.22, clampf(speed_kmh / 128.0, 0.0, 1.0))
	var slip_angle := atan2(lateral_vel, maxf(3.0, absf(forward_speed)))
	var drift_assist_strength := float(_chassis_profile.get("drift_assist", 0.72))
	if player_driving:
		var hero_prof := GameManager.get_hero_profile()
		drift_assist_strength *= float(hero_prof.get("drift_control_bonus", 1.0))
	var counter_assist := 0.0
	if player_driving and _any_wheel_in_contact() and forward_speed > 5.5 and absf(slip_angle) > 0.14:
		# Когда зад несет вправо (+lateral_vel), нос уходит влево — слегка доруливаем в сторону заноса
		counter_assist = clampf(slip_angle * 0.38 * drift_assist_strength, -0.22, 0.22)
		if absf(steer_input) > 0.1 and signf(steer_input) == signf(counter_assist):
			counter_assist *= 0.45
	var target_steer := clampf(steer_input * max_steer + counter_assist, -0.62, 0.62)
	var steer_rate := 12.0 if absf(steer_input) < 0.05 else 9.5
	steering = lerpf(steering, target_steer, clampf(steer_rate * delta, 0.0, 1.0))

	if is_instance_valid(_steering_wheel):
		_steering_wheel.rotation.z = -steering * 2.4

	# Привод по передачам (1–5 + R), перенос веса (weight transfer) и нелинейное сцепление шин (Slip-Angle)
	var max_mps := get_effective_top_speed_kmh() / 3.6
	var max_rev_mps := 38.0 / 3.6
	var traction_scale := 4.0 / float(max(1, _traction_wheel_count))
	var has_spoiler := is_instance_valid(_spoiler_node) and _spoiler_node.visible
	var drive_type := str(_chassis_profile.get("drive", "AWD"))

	# Перенос веса на оси при торможении (загрузка переда / разгрузка зада) и разгоне
	var wt_norm := clampf(_long_accel_smooth / 14.0, -0.32, 0.28)
	var abs_slip := absf(slip_angle)
	# Кривая сцепления: до 10° (0.175 рад) максимум держака, затем плавный контролируемый срыв
	var slip_dropoff := 1.0
	if abs_slip > 0.175:
		slip_dropoff = lerpf(1.0, 0.76, clampf((abs_slip - 0.175) / 0.45, 0.0, 1.0))

	var target_front_grip := front_grip_base * grip_mult * (1.0 - wt_norm * 0.48) * slip_dropoff
	var target_rear_grip := rear_grip_base * grip_mult * (1.0 + wt_norm * 0.55) * slip_dropoff
	if has_spoiler and speed_kmh > 35.0:
		var spoiler_t := clampf((speed_kmh - 35.0) / 90.0, 0.0, 1.0)
		target_rear_grip += 0.38 * spoiler_t * grip_mult

	var hard_braking := false
	if handbrake:
		engine_force = 0.0
		brake = 0.0
		for w in _front_wheels:
			w.brake = 0.0
		for w in _rear_wheels:
			w.brake = base_brake_force * 0.85
		target_rear_grip = drift_rear_grip * grip_mult
		target_front_grip *= 1.08
	else:
		_clear_wheel_brakes()
		if ai_controlled and _ai_service_brake > 0.05:
			engine_force = 0.0
			brake = base_brake_force * (0.45 + 0.95 * _ai_service_brake)
			hard_braking = _ai_service_brake > 0.65 and speed_kmh > 22.0
		elif throttle > 0.05:
			if forward_speed < -0.6:
				engine_force = 0.0
				brake = base_brake_force * 1.30
				hard_braking = speed_kmh > 18.0
			else:
				var g_idx := clampi(current_gear - 1, 0, GEAR_TORQUE_MULT.size() - 1)
				var gear_mult: float = GEAR_TORQUE_MULT[g_idx]
				var shift_cut := 0.24 if _gear_shift_timer > 0.0 else 1.0
				var speed_factor := clampf(1.0 - (forward_speed / maxf(1.0, max_mps)), 0.0, 1.0)
				engine_force = throttle * base_engine_force * engine_mult * gear_mult * shift_cut * (0.38 + 0.62 * speed_factor) * traction_scale
				brake = 0.0
				# RWD силовой дрифт: на полном газе в резком повороте слегка срывает заднюю ось
				if drive_type == "RWD" and player_driving and speed_kmh > 28.0 and absf(steer_input) > 0.55 and throttle > 0.75:
					target_rear_grip *= 0.80
		elif throttle < -0.05:
			if forward_speed > 0.6:
				engine_force = 0.0
				brake = base_brake_force * 1.32
				hard_braking = speed_kmh > 22.0
			else:
				var rev_factor := clampf(1.0 - (-forward_speed / max_rev_mps), 0.0, 1.0)
				engine_force = throttle * base_engine_force * 0.68 * rev_factor * traction_scale
				brake = 0.0
		else:
			engine_force = 0.0
			if ai_controlled:
				brake = base_brake_force * 0.55
			else:
				brake = 8.0 if speed_kmh < 4.5 else 1.4

	# Физический клевок носом при торможении и приседание при разгоне (GTA IV/V weight feel)
	if _any_wheel_in_contact():
		var pitch_w := float(_chassis_profile.get("pitch_weight", 0.38))
		var pitch_cmd := 0.0
		if hard_braking:
			pitch_cmd = 1.0
		elif throttle > 0.2 and forward_speed >= 0.0 and speed_kmh < 95.0:
			pitch_cmd = -throttle * 0.72
		elif handbrake and speed_kmh > 18.0:
			pitch_cmd = 0.55
		if absf(pitch_cmd) > 0.02:
			apply_torque(right_dir * (pitch_cmd * mass * pitch_w * 2.2))

	# Мягкий демпфер рыскания (убираем «рельсовый» ESP, оставляем только контроль спина в дрифте!)
	if _any_wheel_in_contact() and speed_kmh > 16.0:
		if handbrake:
			var yaw_damp := 0.78
			if absf(angular_velocity.y) > 1.75 or (absf(steer_input) > 0.1 and signf(steer_input) != signf(angular_velocity.y)):
				yaw_damp = 1.45
			apply_torque(Vector3.UP * (-angular_velocity.y * mass * yaw_damp))
			# Небольшой толкающий импульс вперёд при входе в дрифт, чтобы машина не «умирала» на ручнике
			if speed_kmh > 25.0 and absf(steer_input) > 0.25:
				apply_torque(Vector3.UP * (steer_input * mass * 0.42))
		else:
			# Лёгкая стабилизация только при избыточном заносе (>22°), чтобы чувствовался живой снос, но без спинов
			if abs_slip > 0.36:
				var excess := clampf((abs_slip - 0.36) / 0.55, 0.0, 1.0)
				apply_central_force(right_dir * (-lateral_vel * mass * 0.75 * excess))
			if absf(angular_velocity.y) > 1.35:
				apply_torque(Vector3.UP * (-angular_velocity.y * mass * 0.95))
			elif ai_controlled:
				# Для ИИ-полиции сохраняем чуть более собранную курсовую устойчивость на скорости
				apply_central_force(right_dir * (-lateral_vel * mass * 1.15))

	var grip_rate := 11.0 if handbrake else 7.5
	_current_front_grip = lerpf(_current_front_grip, target_front_grip, clampf(grip_rate * delta, 0.0, 1.0))
	_current_rear_grip = lerpf(_current_rear_grip, target_rear_grip, clampf(grip_rate * delta, 0.0, 1.0))
	_set_axle_grip(_current_front_grip, _current_rear_grip)

	var sliding := ((handbrake and speed_kmh > 18.0) or (abs_slip > 0.24 and speed_kmh > 26.0) or (hard_braking and speed_kmh > 34.0)) and not is_destroyed and _any_wheel_in_contact()
	var launch_spin := (throttle > 0.85 and speed_kmh > 2.0 and speed_kmh < 22.0 and current_gear == 1 and not is_destroyed and _any_wheel_in_contact())
	_drift_fx_l.emitting = sliding or launch_spin
	_drift_fx_r.emitting = sliding or launch_spin

	_emit_wheel_skidmarks(sliding or launch_spin, hard_braking, mud_grip < 0.95, abs_slip)

	if is_instance_valid(_screech_audio):
		if sliding or launch_spin:
			var slip_int := clampf(abs_slip * 1.45 + (0.45 if handbrake else 0.0) + (0.35 if launch_spin else 0.0), 0.2, 1.0)
			_screech_audio.volume_db = lerpf(-22.0, -7.5, slip_int)
			_screech_audio.pitch_scale = lerpf(0.84, 1.24, slip_int)
			if _screech_audio.stream != null and not _screech_audio.playing:
				_screech_audio.play()
			if launch_spin and player_driving and _burnout_sfx_cd <= 0.0:
				_burnout_sfx_cd = 1.8
				_play_sfx("tire_burnout", global_position)
		else:
			_screech_audio.stop()

	var kicking_dust := speed_kmh > 16.0 and mud_grip < 0.95 and not is_destroyed
	if is_instance_valid(_dust_fx_l):
		_dust_fx_l.emitting = kicking_dust
	if is_instance_valid(_dust_fx_r):
		_dust_fx_r.emitting = kicking_dust

	# Стоп-сигналы
	if is_instance_valid(_taillight_mat):
		var braking_or_rev := (brake > 6.0) or (throttle < -0.05) or handbrake
		_taillight_mat.emission_energy_multiplier = 3.2 if braking_or_rev else 0.4

	if player_driving:
		_update_chase_camera(delta, speed_kmh, fwd, forward_speed, throttle, mud_grip, handbrake)


func _clear_wheel_brakes() -> void:
	for w in _wheels:
		if is_instance_valid(w):
			w.brake = 0.0


func _any_wheel_in_contact() -> bool:
	for w in _wheels:
		if is_instance_valid(w) and w.is_in_contact():
			return true
	return false


func _apply_anti_roll(speed_mps: float) -> void:
	var up_dir := global_transform.basis.y.normalized()
	var up_dot := up_dir.dot(Vector3.UP)
	var fwd := global_transform.basis.z.normalized()
	var right_axis := global_transform.basis.x.normalized()

	# Прогрессивный стабилизатор поперечной устойчивости: даёт живой крен 4-8° в поворотах,
	# но жёстко страхует от опрокидывания при опасном крене (up_dot < 0.86)
	if up_dot > 0.35 and _any_wheel_in_contact():
		var roll_error := right_axis.y
		var roll_vel := angular_velocity.dot(fwd)
		var mild_roll := clampf((absf(roll_error) - 0.05) / 0.18, 0.0, 1.0)
		var danger_t := clampf((0.86 - up_dot) / 0.36, 0.0, 1.0)
		var strength := lerpf(anti_roll_strength * 0.45, anti_roll_strength * 1.15, mild_roll)
		strength = lerpf(strength, anti_roll_strength * 3.4, danger_t)
		var damp_mult := lerpf(0.55, 2.1, danger_t)
		var roll_torque := (-roll_error * strength - roll_vel * damp_mult) * mass
		apply_torque(fwd * roll_torque)

	# Прижимная сила строго вдоль локальной оси -Y (работает и на наклонных рампах)
	if speed_mps > 6.0:
		var has_spoiler := is_instance_valid(_spoiler_node) and _spoiler_node.visible
		var downforce_coeff := 30.0 if has_spoiler else 20.0
		apply_central_force(-up_dir * speed_mps * downforce_coeff)


func _emit_wheel_skidmarks(is_sliding: bool, is_hard_brake: bool, is_dirt: bool, abs_slip: float) -> void:
	if is_destroyed or _wheels.is_empty():
		return
	var vfx: VfxManager = null
	for i in range(_wheels.size()):
		var w := _wheels[i]
		if not is_instance_valid(w) or not w.is_in_contact():
			if i < _prev_skid_valid.size():
				_prev_skid_valid[i] = false
			continue
		var is_rear := w in _rear_wheels
		var emit_here := (is_sliding and (is_rear or abs_slip > 0.30)) or is_hard_brake
		if not emit_here:
			_prev_skid_valid[i] = false
			continue
		var pt := w.get_contact_point()
		var norm := w.get_contact_normal()
		if not _prev_skid_valid[i]:
			_prev_skid_pos[i] = pt
			_prev_skid_valid[i] = true
			continue
		if pt.distance_squared_to(_prev_skid_pos[i]) >= 0.14 * 0.14:
			if vfx == null:
				vfx = VfxManager.get_or_create(get_tree())
			if vfx != null:
				var intensity := clampf(0.42 + abs_slip * 0.95 + (0.25 if is_hard_brake else 0.0), 0.30, 0.82)
				vfx.emit_skidmark(_prev_skid_pos[i], pt, norm, 0.25, intensity, is_dirt)
			_prev_skid_pos[i] = pt


func _update_flip_recovery(delta: float, speed_mps: float, steer_input: float) -> void:
	var up_dir := global_transform.basis.y.normalized()
	var up_dot := up_dir.dot(Vector3.UP)

	if up_dot > 0.72:
		_flipped_timer = 0.0
		_flip_recovering = false
		return

	if up_dot < 0.25 and speed_mps < 3.0 and (player_driving or ai_controlled):
		_flipped_timer += delta
		if player_driving:
			if (absf(steer_input) > 0.25 and _flipped_timer > 0.35) or _flipped_timer > 1.8:
				_flip_recovering = true
		elif ai_controlled and _flipped_timer > 2.2:
			_flip_recovering = true

	if not _flip_recovering:
		return

	# Аварийный фейлсейф, если машину намертво зажало на крыше между зданиями
	if _flipped_timer > 4.6:
		var fwd_flat := Vector3(global_transform.basis.z.x, 0.0, global_transform.basis.z.z)
		var yaw_deg := rad_to_deg(atan2(fwd_flat.x, fwd_flat.z)) if fwd_flat.length_squared() > 0.01 else 0.0
		teleport_to(global_position + Vector3.UP * 0.65, yaw_deg)
		return

	var fwd := global_transform.basis.z.normalized()
	var right_axis := global_transform.basis.x.normalized()
	var roll_dir := 1.0
	if player_driving and absf(steer_input) > 0.25:
		roll_dir = signf(steer_input)
	elif absf(right_axis.y) > 0.08:
		roll_dir = -signf(right_axis.y)

	if linear_velocity.y < 1.8:
		apply_central_force(Vector3.UP * mass * 12.5)
	var roll_vel := angular_velocity.dot(fwd)
	var target_roll_vel := roll_dir * 3.4
	var torque_mag := clampf((target_roll_vel - roll_vel) * 3.2, -10.0, 10.0) * mass
	apply_torque(fwd * torque_mag)
	if absf(fwd.y) > 0.45:
		var pitch_vel := angular_velocity.dot(right_axis)
		apply_torque(right_axis * (fwd.y * 4.5 - pitch_vel * 1.4) * mass)


func _compute_mud_grip_multiplier() -> float:
	if not is_instance_valid(_mud_detector):
		return 1.0
	for area in _mud_detector.get_overlapping_areas():
		if area.is_in_group("mud_zone") or "mud" in area.name.to_lower():
			return 0.78 if tire_mode == "offroad" else 0.45
	return 1.0


func _set_axle_grip(front_grip: float, rear_grip: float) -> void:
	for w in _front_wheels:
		w.wheel_friction_slip = front_grip
	for w in _rear_wheels:
		w.wheel_friction_slip = rear_grip


func set_ai_route(pts: PackedVector3Array) -> void:
	ai_route_points = pts
	ai_route_idx = 0
	ai_needs_reroute = false
	_ai_stuck_recoveries = 0
	if not pts.is_empty():
		ai_target = pts[0]


func set_ai_crew_deployed(deployed: bool) -> void:
	_ai_crew_deployed = deployed
	_refresh_ai_crew_visuals()


func _refresh_ai_crew_visuals() -> void:
	var should_show := has_siren and ai_controlled and (not player_driving) and (not _ai_crew_deployed) and (not is_destroyed)
	if not should_show:
		if is_instance_valid(_ai_crew_root):
			_ai_crew_root.visible = false
		return
	if not is_instance_valid(_ai_crew_root):
		_build_ai_police_crew()
	if is_instance_valid(_ai_crew_root):
		_ai_crew_root.visible = true


func _build_ai_police_crew() -> void:
	if is_instance_valid(_ai_crew_root) or not is_instance_valid(_visual_root):
		return
	var packed_crew: PackedScene = ResourceLoader.load("res://assets/blender/humanoid_rig.glb") as PackedScene if ResourceLoader.exists("res://assets/blender/humanoid_rig.glb") else null
	if packed_crew == null:
		return
	_ai_crew_root = Node3D.new()
	_ai_crew_root.name = "PoliceCrew3D"
	add_child(_ai_crew_root)

	var is_omon := ("omon" in car_id.to_lower()) or ("uaz" in car_id.to_lower()) or ("gazelle" in car_id.to_lower())
	var jacket_mat := StandardMaterial3D.new()
	jacket_mat.albedo_color = Color(0.11, 0.12, 0.15) if is_omon else Color(0.11, 0.17, 0.34)
	jacket_mat.roughness = 0.78
	var pants_mat := StandardMaterial3D.new()
	pants_mat.albedo_color = Color(0.08, 0.09, 0.11) if is_omon else Color(0.08, 0.12, 0.24)
	pants_mat.roughness = 0.84
	var shirt_mat := StandardMaterial3D.new()
	shirt_mat.albedo_color = Color(0.16, 0.18, 0.22) if is_omon else Color(0.72, 0.84, 0.24)
	shirt_mat.roughness = 0.75

	var seat_x := 0.48 if is_omon else 0.38
	var seat_y := 0.22 if is_omon else -0.16
	var seat_z := 0.13 if is_omon else -0.14

	for side_sign: float in [1.0, -1.0]:
		var hum := packed_crew.instantiate() as Node3D
		if hum == null:
			continue
		hum.name = "OfficerDriver" if side_sign > 0.0 else "OfficerPassenger"
		# CarBase едет по +Z, а Drive_Idle в humanoid_rig.glb смотрит по -Z -> поворот на PI!
		hum.position = Vector3(seat_x * side_sign, seat_y, seat_z)
		hum.rotation.y = PI
		hum.scale = Vector3.ONE * 0.88
		_ai_crew_root.add_child(hum)
		for mi in hum.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.visibility_range_end = 90.0
			if m.mesh != null:
				for s in range(m.mesh.get_surface_count()):
					var sname: String = (m.mesh as ArrayMesh).surface_get_name(s).to_lower() if m.mesh is ArrayMesh else ""
					# НИКОГДА не трогаем surface 0 (Skin) / Hair / Eyes! Красим только форму!
					if s == 1 or "jacket" in sname:
						m.set_surface_override_material(s, jacket_mat)
					elif s == 2 or "pants" in sname:
						m.set_surface_override_material(s, pants_mat)
					elif s == 4 or "shirt" in sname:
						m.set_surface_override_material(s, shirt_mat)
		var ap := _find_crew_anim_player(hum)
		if ap != null:
			var anim_name := "Drive_Idle" if ap.has_animation("Drive_Idle") else ("Sit_Idle" if ap.has_animation("Sit_Idle") else "")
			if anim_name != "":
				ap.play(anim_name)
				ap.advance(0.08)
				ap.active = false


func _find_crew_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_crew_anim_player(c)
		if found != null:
			return found
	return null


func _sample_pure_pursuit_target(speed_mps: float) -> Dictionary:
	## Возвращает {target: Vector3, turn_sharpness: float, final_dist: float}
	## по сглаженному маршруту ai_route_points с динамическим упреждением Pure Pursuit.
	if ai_route_points.is_empty():
		var d := Vector2(ai_target.x - global_position.x, ai_target.z - global_position.z).length()
		return {"target": ai_target, "turn_sharpness": 0.0, "final_dist": d}

	var my_pos := global_position
	var n := ai_route_points.size()
	ai_route_idx = clampi(ai_route_idx, 0, n - 1)

	# Продвигаем индекс по мере прохождения точек маршрута
	while ai_route_idx < n - 1:
		var wp := ai_route_points[ai_route_idx]
		var d_wp := Vector2(wp.x - my_pos.x, wp.z - my_pos.z).length()
		if d_wp < 10.5:
			ai_route_idx += 1
		else:
			# Проверяем, не проехали ли уже мимо сегмента (проекция > 0.9)
			var nxt := ai_route_points[ai_route_idx + 1]
			var seg := Vector2(nxt.x - wp.x, nxt.z - wp.z)
			var seg_len_sq := seg.length_squared()
			if seg_len_sq > 1.0:
				var rel := Vector2(my_pos.x - wp.x, my_pos.z - wp.z)
				var t := rel.dot(seg) / seg_len_sq
				if t > 0.85 and d_wp < 24.0:
					ai_route_idx += 1
					continue
			break

	var lookahead := clampf(speed_mps * 0.85, 8.0, 22.0)
	var chosen := ai_route_points[ai_route_idx]
	var accum := Vector2(chosen.x - my_pos.x, chosen.z - my_pos.z).length()
	var idx := ai_route_idx
	while idx < n - 1 and accum < lookahead:
		var a := ai_route_points[idx]
		var b := ai_route_points[idx + 1]
		var seg_len := Vector2(b.x - a.x, b.z - a.z).length()
		if accum + seg_len >= lookahead and seg_len > 0.5:
			var frac := clampf((lookahead - accum) / seg_len, 0.0, 1.0)
			chosen = a.lerp(b, frac)
			break
		accum += seg_len
		idx += 1
		chosen = b

	# Оценка крутизны предстоящего поворота на 18..34 м вперёд для упреждающего торможения
	var max_turn := 0.0
	var scan_dist := 0.0
	var s_idx := ai_route_idx
	while s_idx < n - 2 and scan_dist < 36.0:
		var p0 := ai_route_points[s_idx]
		var p1 := ai_route_points[s_idx + 1]
		var p2 := ai_route_points[s_idx + 2]
		var v1 := Vector2(p1.x - p0.x, p1.z - p0.z)
		var v2 := Vector2(p2.x - p1.x, p2.z - p1.z)
		if v1.length_squared() > 1.0 and v2.length_squared() > 1.0:
			var dot_t := clampf(v1.normalized().dot(v2.normalized()), -1.0, 1.0)
			var sharp := clampf((1.0 - dot_t) * 0.5, 0.0, 1.0)
			max_turn = maxf(max_turn, sharp)
		scan_dist += v1.length()
		s_idx += 1

	var last_pt := ai_route_points[n - 1]
	var final_d := Vector2(last_pt.x - my_pos.x, last_pt.z - my_pos.z).length()
	ai_target = chosen
	return {"target": chosen, "turn_sharpness": max_turn, "final_dist": final_d}


func _compute_ai_controls(delta: float, speed_kmh: float) -> Vector3:
	if ai_mode == "IDLE" or ai_mode == "ROADBLOCK":
		return Vector3(0.0, 0.0, 0.9)
	if ai_route_points.is_empty() and ai_target == Vector3.ZERO:
		return Vector3.ZERO

	var pp := _sample_pure_pursuit_target(speed_kmh / 3.6)
	var target_pt: Vector3 = pp["target"]
	var turn_sharpness: float = float(pp["turn_sharpness"])
	var final_dist: float = float(pp["final_dist"])

	# В режиме DRIVE_BY_ESCORT и PURSUIT ИИ активно строит и обновляет путь по road_graph.gd
	if ai_mode == "DRIVE_BY_ESCORT":
		if ai_drive_by_dest != Vector3.ZERO and (ai_needs_reroute or ai_route_points.is_empty()):
			_rebuild_drive_by_route_to_dest()
			ai_needs_reroute = false
		elif ai_drive_by_continuous and (ai_route_points.is_empty() or final_dist < 42.0):
			_extend_drive_by_road_route()
		pp = _sample_pure_pursuit_target(speed_kmh / 3.6)
		target_pt = pp["target"]
		turn_sharpness = float(pp["turn_sharpness"])
		final_dist = float(pp["final_dist"])
	elif ai_mode == "PURSUIT" and ai_target != Vector3.ZERO:
		_ai_pursuit_reroute_timer -= delta
		var direct_dist := Vector2(ai_target.x - global_position.x, ai_target.z - global_position.z).length()
		if direct_dist > 24.0:
			if ai_route_points.is_empty() or ai_needs_reroute or _ai_pursuit_reroute_timer <= 0.0:
				_ai_pursuit_reroute_timer = 1.25
				ai_needs_reroute = false
				if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
					var rg_p := GameManager.world_node.call("get_road_graph") as RoadGraph
					if rg_p != null:
						var route_p := rg_p.find_smoothed_path(rg_p.get_nearest_road_point(global_position), rg_p.get_nearest_road_point(ai_target), 3.2)
						if route_p.size() >= 2:
							set_ai_route(route_p)
			if speed_kmh < 4.5:
				_ai_pursuit_stuck_t += delta
				if _ai_pursuit_stuck_t > 3.0 and is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
					_ai_pursuit_stuck_t = 0.0
					var rg_s := GameManager.world_node.call("get_road_graph") as RoadGraph
					if rg_s != null:
						var rp_s := rg_s.get_nearest_road_point(global_position)
						var dir_s := ai_target - rp_s
						var yaw_s := rad_to_deg(atan2(dir_s.x, dir_s.z)) if dir_s.length_squared() > 0.1 else rad_to_deg(global_rotation.y)
						teleport_to(Vector3(rp_s.x, rp_s.y + 0.36, rp_s.z), yaw_s)
						_ai_pursuit_reroute_timer = 0.0
			else:
				_ai_pursuit_stuck_t = maxf(0.0, _ai_pursuit_stuck_t - delta * 2.0)
		else:
			if not ai_route_points.is_empty():
				ai_route_points.clear()
				ai_route_idx = 0
		pp = _sample_pure_pursuit_target(speed_kmh / 3.6)
		target_pt = pp["target"]
		turn_sharpness = float(pp["turn_sharpness"])
		final_dist = float(pp["final_dist"])

	var to_target := target_pt - global_position
	to_target.y = 0.0
	var dist := to_target.length()
	var is_cruising := (ai_mode == "SEARCH_PATROL" or ai_mode == "DISPERSE" or ai_mode == "DRIVE_BY_ESCORT")
	var stop_dist := 2.0 if (ai_ram_mode and ai_mode == "PURSUIT") else (4.0 if is_cruising else ai_stop_distance)
	if not (ai_mode == "DRIVE_BY_ESCORT" and ai_drive_by_continuous):
		if final_dist <= stop_dist and (ai_route_points.is_empty() or ai_route_idx >= ai_route_points.size() - 1):
			return Vector3(0.0, 0.0, 0.55)

	var fwd := global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.FORWARD
	else:
		fwd = fwd.normalized()
	var desired := to_target.normalized() if dist > 0.1 else fwd
	var cross_y := fwd.cross(desired).y
	var dot_f := fwd.dot(desired)

	# 7-лучевое сканирование препятствий:
	# - статические стены/столбы/бордюры (layer 1): 0°, ±12°, ±28°, ±52°
	# - транспорт (layer 4): 0°, ±16°
	var wall_c := 1.0
	var wall_l := 1.0
	var wall_r := 1.0
	var wall_l25 := 1.0
	var wall_r25 := 1.0
	var wall_l52 := 1.0
	var wall_r52 := 1.0
	var veh_c := 1.0
	var veh_l := 1.0
	var veh_r := 1.0
	var rear_clear := 1.0

	if is_inside_tree() and get_world_3d() != null:
		var space := get_world_3d().direct_space_state
		var right_axis := global_transform.basis.x
		right_axis.y = 0.0
		right_axis = right_axis.normalized() if right_axis.length_squared() > 0.001 else Vector3.RIGHT
		var ray_origin := global_position + Vector3(0.0, 0.82, 0.0) + fwd * 1.55
		var wall_len := lerpf(12.0, 25.0, clampf(speed_kmh / 70.0, 0.0, 1.0))
		var veh_len := lerpf(14.0, 26.0, clampf(speed_kmh / 70.0, 0.0, 1.0))
		var self_rid := get_rid()

		# Стены, столбы и заборы (mask = 1)
		wall_c = _cast_ai_ray(space, ray_origin, fwd, wall_len, self_rid, 1)
		wall_l = _cast_ai_ray(space, ray_origin - right_axis * 0.92, fwd.rotated(Vector3.UP, deg_to_rad(10.0)), wall_len * 0.92, self_rid, 1)
		wall_r = _cast_ai_ray(space, ray_origin + right_axis * 0.92, fwd.rotated(Vector3.UP, deg_to_rad(-10.0)), wall_len * 0.92, self_rid, 1)
		wall_l25 = _cast_ai_ray(space, ray_origin - right_axis * 0.55, fwd.rotated(Vector3.UP, deg_to_rad(28.0)), wall_len * 0.85, self_rid, 1)
		wall_r25 = _cast_ai_ray(space, ray_origin + right_axis * 0.55, fwd.rotated(Vector3.UP, deg_to_rad(-28.0)), wall_len * 0.85, self_rid, 1)
		wall_l52 = _cast_ai_ray(space, ray_origin - right_axis * 0.75, fwd.rotated(Vector3.UP, deg_to_rad(52.0)), wall_len * 0.52, self_rid, 1)
		wall_r52 = _cast_ai_ray(space, ray_origin + right_axis * 0.75, fwd.rotated(Vector3.UP, deg_to_rad(-52.0)), wall_len * 0.52, self_rid, 1)

		# Машины и трафик (mask = 4)
		veh_c = _cast_ai_ray(space, ray_origin, fwd, veh_len, self_rid, 4)
		veh_l = _cast_ai_ray(space, ray_origin - right_axis * 1.20, fwd.rotated(Vector3.UP, deg_to_rad(16.0)), veh_len * 0.92, self_rid, 4)
		veh_r = _cast_ai_ray(space, ray_origin + right_axis * 1.20, fwd.rotated(Vector3.UP, deg_to_rad(-16.0)), veh_len * 0.92, self_rid, 4)

		# Луч назад (проверка свободного отката)
		var rear_origin := global_position + Vector3(0.0, 0.82, 0.0) - fwd * 1.85
		rear_clear = _cast_ai_ray(space, rear_origin, -fwd, 6.8, self_rid, 1 | 4)

	var wall_front := minf(wall_c, minf(wall_l, wall_r))
	var wall_left_open := wall_l * 0.35 + wall_l25 * 0.40 + wall_l52 * 0.25
	var wall_right_open := wall_r * 0.35 + wall_r25 * 0.40 + wall_r52 * 0.25
	var veh_front := veh_c
	var left_open := minf(wall_left_open, veh_l)
	var right_open := minf(wall_right_open, veh_r)

	# Быстрый умный откат назад с выворотом руля при утыкании
	if _ai_reverse_timer > 0.0:
		_ai_reverse_timer -= delta
		if rear_clear < 0.26:
			_ai_reverse_timer = 0.0
			var escape_steer := 1.0 if left_open > right_open else -1.0
			return Vector3(0.68, escape_steer, 0.0)
		var rev_steer := 1.0 if left_open < right_open else -1.0
		return Vector3(-0.78, rev_steer, 0.0)

	# Детектор застревания (срабатывает быстрее, без долгого тыкания в стену)
	if (speed_kmh < 4.8 and final_dist > stop_dist + 3.0) or (wall_front < 0.20 and speed_kmh < 14.0):
		_ai_stuck_timer += delta
		if _ai_stuck_timer > 0.72:
			_ai_stuck_timer = 0.0
			_ai_stuck_recoveries += 1
			if rear_clear >= 0.28:
				_ai_reverse_timer = 0.88
			if _ai_stuck_recoveries >= 2:
				ai_needs_reroute = true
				_ai_stuck_recoveries = 0
				if ai_mode == "DRIVE_BY_ESCORT":
					_realign_drive_by_onto_road()
	else:
		_ai_stuck_timer = maxf(0.0, _ai_stuck_timer - delta * 2.4)

	# Pure Pursuit руление с удержанием дорожного коридора
	var local_tgt := global_transform.affine_inverse() * target_pt
	var look_dist_sq := maxf(local_tgt.x * local_tgt.x + local_tgt.z * local_tgt.z, 18.0)
	var pp_curv := (2.0 * local_tgt.x) / look_dist_sq
	var steer_gain := 2.35 if ai_mode == "DRIVE_BY_ESCORT" else 3.1
	var steer := clampf(pp_curv * steer_gain, -1.0, 1.0)
	if dot_f < -0.15:
		steer = 1.0 if cross_y >= 0.0 else -1.0

	# Строгий приоритет дорог: если съехали на газон/тротуар далеко от оси дороги, мягко тянемся обратно на полосу
	if not ai_route_points.is_empty():
		var off_road := BarnaulMapLayout.distance_to_nearest_road(Vector2(global_position.x, global_position.z))
		if off_road > 0.8:
			var road_pull := clampf(local_tgt.x * 0.14, -0.55, 0.55)
			steer = clampf(steer + road_pull, -1.0, 1.0)

	var target_speed_kmh := 56.0
	var throttle := 0.75
	match ai_mode:
		"DRIVE_BY_ESCORT":
			target_speed_kmh = clampf(ai_drive_by_speed_kmh, 38.0, 82.0)
			throttle = 0.76
		"SEARCH_PATROL":
			target_speed_kmh = 44.0
			throttle = 0.56
		"DISPERSE":
			target_speed_kmh = 46.0
			throttle = 0.58
		"DRIVE_TO_CALL":
			target_speed_kmh = 64.0
			throttle = 0.82 if final_dist > 24.0 else 0.54
		"PURSUIT":
			target_speed_kmh = minf(get_effective_top_speed_kmh(), 92.0)
			throttle = 0.92 if ai_ram_mode else (0.86 if final_dist > 18.0 else 0.58)
		_:
			target_speed_kmh = 52.0
			throttle = 0.62

	# Упреждающее снижение скорости перед поворотом по кривизне маршрута!
	if turn_sharpness > 0.14:
		var corner_min := 22.0 if ai_mode == "DRIVE_BY_ESCORT" else 25.0
		var corner_cap := lerpf(50.0, corner_min, clampf((turn_sharpness - 0.14) / 0.52, 0.0, 1.0))
		target_speed_kmh = minf(target_speed_kmh, corner_cap)

	var brake_val := 0.0
	if dot_f < 0.68 and speed_kmh > 24.0:
		throttle = 0.0
		brake_val = 0.70
	elif absf(steer) > 0.48 and speed_kmh > 32.0:
		throttle *= 0.28
		brake_val = 0.40

	if speed_kmh > target_speed_kmh:
		throttle = 0.0
		if speed_kmh > target_speed_kmh + 8.0:
			brake_val = maxf(brake_val, 0.48)
	elif speed_kmh > target_speed_kmh * 0.88:
		throttle *= 0.44

	# 1. Объезд статических стен/столбов/заборов (включая боковые датчики ±52°)
	if wall_front < 0.88 or wall_l25 < 0.68 or wall_r25 < 0.68 or wall_l52 < 0.42 or wall_r52 < 0.42:
		var avoid_wall_dir := 1.0 if wall_left_open > wall_right_open else -1.0
		var closest_w := minf(wall_front, minf(minf(wall_l25, wall_r25), minf(wall_l52, wall_r52) + 0.15))
		var w_weight := clampf((1.0 - closest_w) * 1.65, 0.0, 1.0)
		steer = clampf(lerpf(steer, avoid_wall_dir, w_weight), -1.0, 1.0)
		if wall_front < 0.34:
			throttle = 0.0
			brake_val = maxf(brake_val, 0.85)
		elif wall_front < 0.68:
			throttle *= 0.42

	# 2. Умный обгон гражданского трафика
	if veh_front < 0.88 and not (ai_ram_mode and ai_mode == "PURSUIT"):
		var pass_dir := 1.0 if left_open >= right_open else -1.0
		var pass_weight := clampf((1.0 - veh_front) * 1.45, 0.25, 0.95)
		steer = clampf(lerpf(steer, pass_dir, pass_weight), -1.0, 1.0)
		var can_pass := (left_open > 0.48 or right_open > 0.48) and wall_front > 0.45
		if can_pass:
			throttle = maxf(throttle * 0.68, 0.40)
			brake_val = minf(brake_val, 0.12)
		elif veh_front < 0.30:
			throttle = 0.0
			brake_val = maxf(brake_val, 0.74)

	return Vector3(throttle, steer, brake_val)


func _rebuild_drive_by_route_to_dest() -> void:
	if ai_drive_by_dest == Vector3.ZERO or not is_instance_valid(GameManager.world_node) or not GameManager.world_node.has_method("get_road_graph"):
		return
	var rg_v: Variant = GameManager.world_node.call("get_road_graph")
	if not (rg_v is RoadGraph):
		return
	var rg := rg_v as RoadGraph
	var start_pt := rg.get_nearest_road_point(global_position)
	var route := rg.find_smoothed_path(start_pt, ai_drive_by_dest, 3.2)
	if route.size() >= 2:
		set_ai_route(route)


func _realign_drive_by_onto_road() -> void:
	if not is_instance_valid(GameManager.world_node) or not GameManager.world_node.has_method("get_road_graph"):
		return
	var rg_v: Variant = GameManager.world_node.call("get_road_graph")
	if not (rg_v is RoadGraph):
		return
	var rg := rg_v as RoadGraph
	var rp := rg.get_nearest_road_point(global_position)
	if global_position.distance_to(rp) > 3.5:
		var look_pt := ai_route_points[mini(ai_route_idx + 1, ai_route_points.size() - 1)] if not ai_route_points.is_empty() else rp + Vector3(0.0, 0.0, -10.0)
		var dir := look_pt - rp
		var yaw_deg := rad_to_deg(atan2(dir.x, dir.z)) if dir.length_squared() > 0.1 else rad_to_deg(global_rotation.y)
		teleport_to(Vector3(rp.x, rp.y + 0.58, rp.z), yaw_deg)


func _extend_drive_by_road_route() -> void:
	if not is_instance_valid(GameManager.world_node) or not GameManager.world_node.has_method("get_road_graph"):
		return
	var rg_v: Variant = GameManager.world_node.call("get_road_graph")
	if not (rg_v is RoadGraph):
		return
	var rg := rg_v as RoadGraph
	var fwd := global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
	var goal := rg.get_random_road_point_annulus(global_position, 190.0, 420.0, fwd)
	if goal == Vector3.ZERO:
		return
	var route := rg.find_smoothed_path(global_position, goal, 3.2)
	if route.size() >= 2:
		set_ai_route(route)


func _cast_ai_ray(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3, max_len: float, exclude_rid: RID, mask: int = 5) -> float:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_len, mask)
	q.exclude = [exclude_rid]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 1.0
	return clampf(origin.distance_to(hit["position"]) / maxf(max_len, 0.01), 0.0, 1.0)


func _update_chase_camera(delta: float, speed_kmh: float, fwd: Vector3, forward_speed: float, throttle: float, grip_mult: float, handbrake: bool) -> void:
	if not is_instance_valid(_cam_pivot) or not is_instance_valid(_spring_arm) or not is_instance_valid(_camera):
		return

	var speed_norm := clampf(speed_kmh / 135.0, 0.0, 1.0)
	var target_pivot_pos := global_position + Vector3(0.0, 1.48, 0.0)
	var horiz_follow := clampf(lerpf(16.0, 24.0, speed_norm) * delta, 0.0, 1.0)
	var vert_follow := clampf(12.0 * delta, 0.0, 1.0)
	var cur_pos := _cam_pivot.global_position
	_cam_pivot.global_position = Vector3(
		lerpf(cur_pos.x, target_pivot_pos.x, horiz_follow),
		lerpf(cur_pos.y, target_pivot_pos.y, vert_follow),
		lerpf(cur_pos.z, target_pivot_pos.z, horiz_follow)
	)

	_look_back = Input.is_key_pressed(KEY_C)
	_cam_idle_timer += delta

	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if _cam_idle_timer > 0.65 and speed_kmh > 6.0 and flat_fwd.length_squared() > 0.01:
		flat_fwd = flat_fwd.normalized()
		var aim_dir := flat_fwd
		var follow_rate := 4.8
		if forward_speed > 2.5:
			var flat_vel := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
			if flat_vel.length_squared() > 0.25:
				aim_dir = flat_fwd.lerp(flat_vel.normalized(), 0.45).normalized()
			follow_rate = lerpf(4.0, 6.2, speed_norm)
		elif forward_speed < -2.5:
			follow_rate = 1.2
		var behind_yaw := atan2(-aim_dir.x, -aim_dir.z)
		_cam_yaw = lerp_angle(_cam_yaw, behind_yaw, clampf(follow_rate * delta, 0.0, 1.0))
		if not _look_back:
			_cam_pitch = lerpf(_cam_pitch, -0.22, clampf(3.2 * delta, 0.0, 1.0))

	_look_back_offset = lerpf(_look_back_offset, PI if _look_back else 0.0, clampf(12.0 * delta, 0.0, 1.0))
	_cam_pivot.rotation = Vector3(_cam_pitch, _cam_yaw + _look_back_offset, 0.0)

	# Скоростная дистанция, зум при торможении, толчок на переключении передач и динамический FOV
	var braking_hard := (brake > 15.0 or (throttle < -0.05 and forward_speed > 2.5) or handbrake) and speed_kmh > 15.0
	var shift_pull := sin(_gear_shift_kick * PI) * 0.24 if _gear_shift_kick > 0.0 else 0.0
	var target_dist := _cam_distances[_cam_dist_idx] + speed_norm * 1.25 - (0.52 if braking_hard else 0.0) + shift_pull
	_spring_arm.spring_length = lerpf(_spring_arm.spring_length, target_dist, clampf(7.5 * delta, 0.0, 1.0))

	var target_fov := lerpf(70.0, 92.0, speed_norm) + (2.6 if throttle > 0.3 else 0.0) + shift_pull * 4.5
	_camera.fov = lerpf(_camera.fov, target_fov, clampf(6.5 * delta, 0.0, 1.0))

	# Заглядывание в поворот и выраженный вынос камеры в заносе (GTA V drift camera)
	var lateral_drift := linear_velocity.dot(global_transform.basis.x)
	var look_sign := -1.0 if _look_back else 1.0
	var target_offset_x := clampf(-steering * 1.25 + lateral_drift * 0.14, -1.15, 1.15) * look_sign
	_cam_look_offset_x = lerpf(_cam_look_offset_x, target_offset_x, clampf(6.8 * delta, 0.0, 1.0))
	_spring_arm.position.x = _cam_look_offset_x

	var target_roll := clampf(-steering * 0.062 + lateral_drift * 0.0055, -0.058, 0.058) * look_sign
	_cam_roll = lerpf(_cam_roll, target_roll, clampf(6.5 * delta, 0.0, 1.0))
	_camera.rotation.z = _cam_roll

	# Микротряска на высокой скорости, бездорожье и при ударах
	_cam_noise_t += delta
	_cam_impact_shake = maxf(0.0, _cam_impact_shake - delta * 2.2)
	var speed_shake := clampf((speed_kmh - 95.0) / 50.0, 0.0, 1.0) * 0.018
	var offroad_shake := (0.024 * clampf(speed_kmh / 45.0, 0.2, 1.0)) if (grip_mult < 0.95 and speed_kmh > 8.0) else 0.0
	var shake_amp := speed_shake + offroad_shake + _cam_impact_shake
	if shake_amp > 0.0005:
		_camera.h_offset = (sin(_cam_noise_t * 37.0) * 0.6 + cos(_cam_noise_t * 53.0) * 0.4) * shake_amp
		_camera.v_offset = (cos(_cam_noise_t * 43.0) * 0.6 + sin(_cam_noise_t * 61.0) * 0.4) * shake_amp
	else:
		_camera.h_offset = lerpf(_camera.h_offset, 0.0, clampf(15.0 * delta, 0.0, 1.0))
		_camera.v_offset = lerpf(_camera.v_offset, 0.0, clampf(15.0 * delta, 0.0, 1.0))


func _refresh_weather_state() -> void:
	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null:
		var wg: Variant = wm.get("weather_grip_multiplier")
		if wg is float or wg is int:
			_cached_weather_grip = clampf(float(wg), 0.35, 1.25)
		else:
			_cached_weather_grip = 1.0
		if wm.has_method("is_headlights_recommended"):
			_cached_headlights_rec = bool(wm.call("is_headlights_recommended"))
		else:
			_cached_headlights_rec = false
	else:
		_cached_weather_grip = 1.0
		_cached_headlights_rec = false

	var show_hl := (player_driving or _cached_headlights_rec) and not is_destroyed
	if is_instance_valid(_headlight_l):
		_headlight_l.visible = show_hl
	if is_instance_valid(_headlight_r):
		_headlight_r.visible = show_hl


func set_player_driving(active: bool) -> void:
	player_driving = active
	if active:
		ai_controlled = false
		_ai_crew_deployed = true
	_refresh_ai_crew_visuals()
	_refresh_weather_state()
	if is_instance_valid(_camera):
		_camera.current = active
		if not active:
			_camera.h_offset = 0.0
			_camera.v_offset = 0.0
			_camera.rotation.z = 0.0
	if is_instance_valid(_spring_arm) and not active:
		_spring_arm.position.x = 0.0
	if is_instance_valid(_engine_audio):
		if active and not is_destroyed and _engine_audio.stream != null:
			_engine_audio.volume_db = -18.0
			_engine_audio.pitch_scale = 0.80
			if not _engine_audio.playing:
				_engine_audio.play()
		else:
			_engine_audio.volume_db = -80.0
			if _engine_audio.playing:
				_engine_audio.stop()
	if not active:
		engine_force = 0.0
		steering = 0.0
		_clear_wheel_brakes()
		if has_siren and not ai_controlled:
			set_siren(false)
	if active:
		ai_controlled = false
		ai_mode = "IDLE"
		var fwd := global_transform.basis.z
		_cam_yaw = atan2(-fwd.x, -fwd.z)
		_cam_pitch = -0.22
		_cam_look_offset_x = 0.0
		_cam_roll = 0.0
		_cam_impact_shake = 0.0
		_look_back = false
		_look_back_offset = 0.0
		_prev_linear_vel = linear_velocity
		_prev_vy = linear_velocity.y
		_cam_pivot.global_position = global_position + Vector3(0.0, 1.48, 0.0)
		_play_sfx("car_door", global_position)
		if is_player_home_car:
			apply_tuning(GameManager.car_tuning)
		if not bool(current_tuning.get("tint", false)):
			set_cutscene_clear_glass(0.24)


func get_driver_seat_transform() -> Transform3D:
	if is_instance_valid(_driver_seat):
		return _driver_seat.global_transform
	return global_transform.translated_local(driver_seat_offset)


func get_passenger_seat_transform() -> Transform3D:
	var d_off := _driver_seat.position if is_instance_valid(_driver_seat) else driver_seat_offset
	var p_off := Vector3(-d_off.x, d_off.y, d_off.z)
	return global_transform.translated_local(p_off)


func set_cutscene_controlled(active: bool) -> void:
	cutscene_controlled = active
	if active:
		ai_controlled = false
		player_driving = false
		freeze = true
		engine_force = 0.0
		brake = 0.0
		steering = 0.0
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_clear_wheel_brakes()
		if is_instance_valid(_drift_fx_l):
			_drift_fx_l.emitting = false
		if is_instance_valid(_drift_fx_r):
			_drift_fx_r.emitting = false
		if is_instance_valid(_dust_fx_l):
			_dust_fx_l.emitting = false
		if is_instance_valid(_dust_fx_r):
			_dust_fx_r.emitting = false
		if is_instance_valid(_screech_audio):
			_screech_audio.stop()
		# Ставим колёса ровно на уровень радиуса, чтобы шины плотно касались асфальта
		for w in _wheels:
			if is_instance_valid(w):
				w.position.y = w.wheel_radius
	else:
		reset_suspension_and_wake()
		if is_instance_valid(_engine_audio) and not player_driving:
			_engine_audio.volume_db = -80.0
			_engine_audio.stop()


func reset_suspension_and_wake() -> void:
	cutscene_controlled = false
	freeze = false
	sleeping = false
	engine_force = 0.0
	brake = 0.0
	steering = 0.0
	_clear_wheel_brakes()
	for i in range(mini(_wheels.size(), _wheel_base_ys.size())):
		if is_instance_valid(_wheels[i]):
			_wheels[i].position.y = _wheel_base_ys[i]
	if is_inside_tree():
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, false)
		apply_central_impulse(Vector3(0.0, -4.0, 0.0))


func set_cutscene_headlights(on: bool) -> void:
	if is_instance_valid(_headlight_l):
		_headlight_l.visible = on
	if is_instance_valid(_headlight_r):
		_headlight_r.visible = on


func set_cutscene_taillights(braking: bool) -> void:
	if is_instance_valid(_taillight_mat):
		_taillight_mat.emission_energy_multiplier = 3.6 if braking else 0.7


func set_cutscene_clear_glass(alpha: float = 0.22) -> void:
	var targets := _get_body_and_door_meshes()
	if targets.is_empty():
		return
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.76, 0.88, 0.94, clampf(alpha, 0.08, 0.65))
	sm.roughness = 0.06
	sm.metallic = 0.12
	for mi in targets:
		var idx := _find_surface_index(mi, "glass", -1)
		if idx >= 0:
			mi.set_surface_override_material(idx, sm)


func spin_cutscene_wheels(speed_mps: float, steer_rad: float, delta: float) -> void:
	var radius := 0.34
	if not _wheels.is_empty() and is_instance_valid(_wheels[0]):
		radius = maxf(0.2, _wheels[0].wheel_radius)
	_cutscene_wheel_spin = fmod(_cutscene_wheel_spin + (speed_mps / radius) * delta, TAU)
	for w in _wheels:
		if not is_instance_valid(w):
			continue
		var is_front := w in _front_wheels
		var vis := w.get_node_or_null("WheelVisual") as Node3D
		if is_instance_valid(vis):
			var sign_x := -1.0 if w.position.x < 0.0 else 1.0
			var base_y := PI if w.position.x < 0.0 else 0.0
			vis.rotation = Vector3(_cutscene_wheel_spin * sign_x, base_y + (steer_rad if is_front else 0.0), 0.0)
	if is_instance_valid(_steering_wheel):
		_steering_wheel.rotation.z = -steer_rad * 2.4


func set_cutscene_engine_audio(active: bool, speed_kmh: float, throttle: float, delta: float) -> void:
	if not is_instance_valid(_engine_audio) or _engine_audio.stream == null:
		return
	if not active:
		_engine_audio.volume_db = -80.0
		if _engine_audio.playing:
			_engine_audio.stop()
		return
	var ratio := clampf(speed_kmh / 120.0, 0.0, 1.0)
	var target_pitch := lerpf(0.74, 1.46, ratio) + clampf(throttle, 0.0, 1.0) * 0.12
	var target_vol := lerpf(-22.0, -13.5, clampf(ratio * 0.65 + clampf(throttle, 0.0, 1.0) * 0.35, 0.0, 1.0))
	_engine_audio.pitch_scale = lerpf(_engine_audio.pitch_scale, target_pitch, clampf(delta * 8.0, 0.0, 1.0))
	_engine_audio.volume_db = lerpf(_engine_audio.volume_db, target_vol, clampf(delta * 8.0, 0.0, 1.0))
	if not _engine_audio.playing:
		_engine_audio.play()


func set_siren_audio_volume_db(vol_db: float) -> void:
	if is_instance_valid(_siren_audio):
		_siren_audio.volume_db = vol_db


func teleport_to(pos: Vector3, yaw_deg: float = 0.0) -> void:
	var safe_pos := pos
	if is_inside_tree() and get_world_3d() != null:
		var space := get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(Vector3(pos.x, pos.y + 4.0, pos.z), Vector3(pos.x, pos.y - 6.0, pos.z), 1)
			q.exclude = [get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var gy: float = (hit["position"] as Vector3).y
				safe_pos.y = clampf(gy + 0.16, gy + 0.10, gy + 0.32)

	freeze = false
	sleeping = false
	cutscene_controlled = false
	var upright_basis := Basis.from_euler(Vector3(0.0, deg_to_rad(yaw_deg), 0.0))
	var xf := Transform3D(upright_basis, safe_pos)
	global_transform = xf
	engine_force = 0.0
	brake = 0.0
	steering = 0.0
	_clear_wheel_brakes()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_linear_vel = Vector3.ZERO
	_prev_vy = 0.0
	_flipped_timer = 0.0
	_flip_recovering = false
	_spawn_grace_timer = 0.5
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	reset_suspension_and_wake()
	if is_instance_valid(_cam_pivot):
		_cam_pivot.global_position = safe_pos + Vector3(0.0, 1.85, 0.0)
		_cam_yaw = deg_to_rad(yaw_deg) + PI
		_cam_pivot.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)


func open_driver_door(open: bool) -> void:
	if not is_instance_valid(_door_fl) or not _door_fl.visible:
		return
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	_door_tween = create_tween()
	var target_deg := -58.0 if open else 0.0
	_door_tween.tween_property(_door_fl, "rotation_degrees:y", target_deg, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if open:
		_door_tween.tween_interval(0.52)
		_door_tween.tween_property(_door_fl, "rotation_degrees:y", 0.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func set_siren(active: bool) -> void:
	_siren_active = active and has_siren and not is_destroyed
	if is_instance_valid(_siren_audio):
		if _siren_active:
			if _siren_audio.stream != null and not _siren_audio.playing:
				_siren_audio.play()
		else:
			_siren_audio.stop()
	if not _siren_active:
		if is_instance_valid(_red_siren_light):
			_red_siren_light.light_energy = 0.0
		if is_instance_valid(_blue_siren_light):
			_blue_siren_light.light_energy = 0.0
		_set_lamp_emission(_red_lamp, Color(1.0, 0.06, 0.06), 0.2)
		_set_lamp_emission(_blue_lamp, Color(0.08, 0.38, 1.0), 0.2)


func _update_siren(delta: float) -> void:
	if not has_siren:
		return

	# Громкоговоритель ДПС во время активной погони
	if ai_controlled and ai_mode == "PURSUIT" and not is_destroyed and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		_megaphone_timer -= delta
		if _megaphone_timer <= 0.0:
			_megaphone_timer = randf_range(26.0, 42.0)
			if GameManager.wanted_phase == GameManager.WantedPhase.ACTIVE_PURSUIT and GameManager.police_seeing_player:
				var p_ref: Node3D = GameManager.current_car if is_instance_valid(GameManager.current_car) else GameManager.player_node
				if is_instance_valid(p_ref) and global_position.distance_to(p_ref.global_position) <= 45.0:
					var vm := get_node_or_null("/root/VoiceManager")
					if vm != null and vm.has_method("play_bark"):
						var bark_cat := "police_megaphone" if is_instance_valid(GameManager.current_car) else "police_shout"
						vm.call("play_bark", bark_cat, global_position, 24.0)

	if not _siren_active:
		return

	if is_instance_valid(_siren_audio) and _siren_audio.stream != null and not _siren_audio.playing:
		_siren_audio.play()

	# Двойной стробоскоп ~5.5 Гц (красный-красный / синий-синий)
	_siren_timer += delta * 5.5
	var phase := fmod(_siren_timer, 2.0)
	var red_on := false
	var blue_on := false
	if phase < 1.0:
		red_on = fmod(phase, 0.5) < 0.28
	else:
		blue_on = fmod(phase - 1.0, 0.5) < 0.28

	if is_instance_valid(_red_siren_light):
		_red_siren_light.light_energy = 7.5 if red_on else 0.0
	if is_instance_valid(_blue_siren_light):
		_blue_siren_light.light_energy = 7.5 if blue_on else 0.0
	_set_lamp_emission(_red_lamp, Color(1.0, 0.06, 0.06), 9.0 if red_on else 0.2)
	_set_lamp_emission(_blue_lamp, Color(0.08, 0.38, 1.0), 9.0 if blue_on else 0.2)


func _set_lamp_emission(lamp: MeshInstance3D, col: Color, energy: float) -> void:
	if not is_instance_valid(lamp):
		return
	var sm: StandardMaterial3D = null
	if lamp == _red_lamp:
		sm = _red_lamp_mat
	elif lamp == _blue_lamp:
		sm = _blue_lamp_mat

	if sm == null:
		var mat := lamp.get_active_material(0)
		if mat is StandardMaterial3D:
			sm = mat.duplicate() as StandardMaterial3D
		else:
			sm = StandardMaterial3D.new()
		lamp.set_surface_override_material(0, sm)
		if lamp == _red_lamp:
			_red_lamp_mat = sm
		elif lamp == _blue_lamp:
			_blue_lamp_mat = sm

	sm.emission_enabled = true
	sm.emission = col
	sm.emission_energy_multiplier = energy


func _update_damage_fx(delta: float) -> void:
	if is_destroyed:
		return
	var ratio := hp / maxf(1.0, max_hp)
	_smoke_fx.emitting = ratio < 0.36
	var on_fire := ratio < 0.10
	_fire_fx.emitting = on_fire
	_fire_light.light_energy = randf_range(2.2, 4.2) if on_fire else 0.0
	if on_fire:
		take_damage(5.0 * delta, Vector3.ZERO, Vector3.ZERO, true)


func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO, lethal_allowed: bool = true) -> bool:
	if is_destroyed or amount <= 0.0:
		return false
	if _damage != null and (not hit_dir.is_zero_approx() or not from_pos.is_zero_approx()):
		_damage.hit(amount, from_pos, hit_dir, linear_velocity)
	var min_floor := 0.0 if lethal_allowed else (max_hp * 0.14)
	var next_hp := maxf(min_floor, hp - amount)
	if not lethal_allowed and hp < min_floor:
		next_hp = hp
	hp = next_hp
	damaged.emit(hp, max_hp)
	if lethal_allowed and hp <= 0.0:
		_explode()
		return true
	return false


func _stop_all_audio() -> void:
	if is_instance_valid(_siren_audio):
		_siren_audio.stop()
	if is_instance_valid(_screech_audio):
		_screech_audio.stop()
	_stop_engine_layers()


func _exit_tree() -> void:
	_stop_all_audio()


func _explode() -> void:
	if is_destroyed:
		return
	is_destroyed = true
	if _damage != null:
		_damage.burst(linear_velocity)
	set_siren(false)
	_stop_all_audio()
	_drift_fx_l.emitting = false
	_drift_fx_r.emitting = false
	if is_instance_valid(_dust_fx_l):
		_dust_fx_l.emitting = false
	if is_instance_valid(_dust_fx_r):
		_dust_fx_r.emitting = false
	_smoke_fx.emitting = true
	_fire_fx.emitting = false
	_fire_light.light_energy = 0.0
	if is_instance_valid(_headlight_l):
		_headlight_l.visible = false
	if is_instance_valid(_headlight_r):
		_headlight_r.visible = false

	_apply_paint_color(Color(0.1, 0.1, 0.1))

	var ignore_nodes: Array = []
	if player_driving:
		var player := get_tree().get_first_node_in_group("player")
		if is_instance_valid(player):
			ignore_nodes.append(player)
			if player.has_method("force_exit_car"):
				player.call("force_exit_car")
		GameManager.damage_player(45.0)

	var vfx := VfxManager.get_or_create(get_tree())
	if vfx != null:
		vfx.spawn_explosion(global_position + Vector3(0.0, 0.8, 0.0), ignore_nodes)

	destroyed.emit(self)


func repair_and_restore() -> void:
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	if is_instance_valid(_door_fl):
		_door_fl.rotation.y = 0.0
	if _damage != null:
		_damage.restore()
	is_destroyed = false
	hp = max_hp
	if is_instance_valid(_smoke_fx):
		_smoke_fx.emitting = false
	if is_instance_valid(_fire_fx):
		_fire_fx.emitting = false
	if is_instance_valid(_fire_light):
		_fire_light.light_energy = 0.0
	if is_instance_valid(_drift_fx_l):
		_drift_fx_l.emitting = false
	if is_instance_valid(_drift_fx_r):
		_drift_fx_r.emitting = false
	if is_instance_valid(_dust_fx_l):
		_dust_fx_l.emitting = false
	if is_instance_valid(_dust_fx_r):
		_dust_fx_r.emitting = false
	freeze = false
	sleeping = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	engine_force = 0.0
	brake = 0.0
	steering = 0.0
	_prev_linear_vel = Vector3.ZERO
	_collision_damage_cooldown = 0.5
	_spawn_grace_timer = 1.0
	if is_player_home_car:
		apply_tuning(GameManager.car_tuning)
		hp = max_hp
	else:
		_apply_paint_color(default_paint_color)


func _impact_point(body: Node, relative_velocity: Vector3) -> Vector3:
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	var point := Vector3.ZERO
	var count := 0
	if state != null:
		for i in state.get_contact_count():
			if state.get_contact_collider_object(i) == body:
				point += state.get_contact_local_position(i)
				count += 1
	if count > 0:
		return point / count
	return global_position + Vector3.UP * .72 + relative_velocity.normalized() * 4.0


func _on_body_entered(body: Node) -> void:
	if is_destroyed or _spawn_grace_timer > 0.0:
		return
	if body is StaticBody3D or body is VehicleBody3D or body is AnimatableBody3D:
		var other_vel := Vector3.ZERO
		var traffic: TrafficCar = null
		var other_car: CarBase = null
		var is_vehicle_hit := false

		if body is CarBase:
			other_car = body as CarBase
			other_vel = other_car._prev_linear_vel
			is_vehicle_hit = true
		elif body is TrafficCar:
			traffic = body as TrafficCar
			other_vel = traffic.linear_velocity
			is_vehicle_hit = true
		elif body is RigidBody3D:
			other_vel = (body as RigidBody3D).linear_velocity
			is_vehicle_hit = body is VehicleBody3D
		elif body is AnimatableBody3D:
			var parent := body.get_parent()
			if parent is TrafficCar:
				traffic = parent as TrafficCar
				other_vel = -traffic.global_transform.basis.z * traffic.current_speed
				is_vehicle_hit = true

		var rel_vel := _prev_linear_vel - other_vel
		var rel_speed := rel_vel.length()
		var speed_drop := (_prev_linear_vel - linear_velocity).length()
		var impact_intensity := speed_drop
		if is_vehicle_hit and body is Node3D:
			var to_other := ((body as Node3D).global_position - global_position)
			to_other.y = 0.0
			if to_other.length_squared() > 0.001:
				var closing_speed := rel_vel.dot(to_other.normalized())
				impact_intensity = maxf(speed_drop, closing_speed)

		if impact_intensity > 4.5:
			if player_driving:
				_cam_impact_shake = maxf(_cam_impact_shake, clampf((impact_intensity - 4.0) * 0.024, 0.06, 0.38))
			if _impact_sfx_cooldown <= 0.0:
				_impact_sfx_cooldown = 0.30
				var sfx_id := "car_impact_heavy" if impact_intensity > 13.0 else "car_impact_light"
				_play_sfx(sfx_id, global_position)
				if impact_intensity > 21.0:
					_play_sfx("glass_break", global_position)

		if _collision_damage_cooldown <= 0.0:
			var sparked := false
			if impact_intensity > 10.0:
				var vfx := VfxManager.get_or_create(get_tree())
				if vfx != null:
					var spark_dir := -_prev_linear_vel.normalized() if _prev_linear_vel.length_squared() > 0.1 else Vector3.UP
					vfx.spawn_collision_sparks(global_position + Vector3(0.0, 0.65, 0.0), spark_dir)
					sparked = true

			var point := _impact_point(body, rel_vel)
			var inward := -rel_vel.normalized()
			var dealt_damage := false
			# От обычных столкновений машины НЕ взрываются (lethal_allowed = false) и прощают средние удары (<13.5 м/с ≈ 49 км/ч)
			if other_car != null:
				if impact_intensity > 13.5 and rel_speed > 13.5:
					var hit_dir := (other_car.global_position - global_position).normalized()
					var mass_ratio := clampf(mass / maxf(500.0, other_car.mass), 0.65, 1.75)
					var target_dmg := minf(50.0, (impact_intensity - 13.5) * 1.45 * mass_ratio)
					var self_dmg := minf(38.0, (impact_intensity - 13.5) * (0.95 if player_driving else 1.15))
					other_car.take_damage(target_dmg, point, hit_dir, false)
					take_damage(self_dmg, point, inward, false)
					dealt_damage = true
			elif traffic != null:
				if impact_intensity > 13.5 and rel_speed > 13.5:
					var hit_dir := (traffic.global_position - global_position).normalized()
					var target_dmg := minf(55.0, (impact_intensity - 13.5) * 1.65)
					var self_dmg := minf(32.0, (impact_intensity - 13.5) * (0.85 if player_driving else 1.10))
					traffic.take_damage(target_dmg, point, hit_dir, false)
					take_damage(self_dmg, point, inward, false)
					dealt_damage = true
			elif impact_intensity > 14.0:
				var dmg := minf(42.0, (impact_intensity - 14.0) * 1.25)
				take_damage(dmg, point, inward, false)
				dealt_damage = true

			if dealt_damage or sparked:
				_collision_damage_cooldown = 0.85
	elif _last_speed_mps > 5.0 and body.is_in_group("npc") and body.has_method("take_damage") and body is Node3D:
		var n3 := body as Node3D
		var push_dir: Vector3 = (n3.global_position - global_position + Vector3.UP * 0.4).normalized()
		n3.call("take_damage", _last_speed_mps * 7.5, global_position, push_dir)
		if player_driving:
			if n3.is_in_group("pedestrians") or n3.is_in_group("police"):
				var hit_pts := 34.0 if n3.is_in_group("pedestrians") else 62.0
				var hit_cap := 2 if n3.is_in_group("pedestrians") else 4
				GameManager.add_wanted_heat(hit_pts, hit_cap, global_position, "ДТП с наездом")


func apply_tuning(tuning_dict: Dictionary) -> void:
	current_tuning = tuning_dict.duplicate()
	var color_idx: int = clampi(int(tuning_dict.get("color_index", 0)), 0, GameManager.CAR_COLORS.size() - 1)
	if not has_siren:
		var paint_col: Color = GameManager.CAR_COLORS[color_idx]["color"]
		_apply_paint_color(paint_col)

	engine_level = clampi(int(tuning_dict.get("engine_level", 0)), 0, 3)
	engine_mult = ENGINE_MULT_BY_LEVEL[engine_level]
	_refresh_engine_audio_stream()

	var prev_max := max_hp
	armor_level = clampi(int(tuning_dict.get("armor_level", 0)), 0, 3)
	max_hp = base_max_hp * (1.0 + 0.35 * float(armor_level))
	if prev_max > 0.0:
		hp = clampf(hp * (max_hp / prev_max), 0.0, max_hp)

	tire_mode = String(tuning_dict.get("tire_mode", "city"))

	if is_instance_valid(_spoiler_node):
		_spoiler_node.visible = bool(tuning_dict.get("spoiler", false))

	var tint: bool = bool(tuning_dict.get("tint", false))
	_apply_glass_tint(tint)

	var alloys: bool = bool(tuning_dict.get("alloys", false))
	_apply_alloys(alloys)


func _get_body_and_door_meshes() -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if _damage != null:
		return _damage.panels
	if is_instance_valid(_body_mesh):
		meshes.append(_body_mesh)
	return meshes


func _find_surface_index(mi: MeshInstance3D, keyword: String, fallback_idx: int) -> int:
	if mi.mesh == null:
		return -1
	var surf_count := mi.mesh.get_surface_count()
	for i in surf_count:
		var mat := mi.mesh.surface_get_material(i)
		var mat_name := mat.resource_name.to_lower() if mat != null else ""
		var surf_name := str(mi.mesh.surface_get_name(i)).to_lower()
		if keyword in mat_name or keyword in surf_name:
			return i
	if fallback_idx >= 0 and fallback_idx < surf_count:
		return fallback_idx
	return -1


func _apply_paint_color(col: Color) -> void:
	var targets := _get_body_and_door_meshes()
	if targets.is_empty():
		return
	var paint_mat: Material = null
	var sh_path := "res://assets/shaders/car_paint.gdshader"
	if ResourceLoader.exists(sh_path):
		var sh := load(sh_path) as Shader
		if sh != null:
			var sh_mat := ShaderMaterial.new()
			sh_mat.shader = sh
			sh_mat.set_shader_parameter("paint_color", col)
			paint_mat = sh_mat
	if paint_mat == null:
		var base_mat := targets[0].get_active_material(0)
		var sm: StandardMaterial3D
		if base_mat is StandardMaterial3D:
			sm = base_mat.duplicate() as StandardMaterial3D
		else:
			sm = StandardMaterial3D.new()
		sm.albedo_color = col
		sm.clearcoat_enabled = true
		sm.roughness = 0.25
		sm.metallic = 0.4
		paint_mat = sm
	for mi in targets:
		var idx := _find_surface_index(mi, "paint", -1 if _damage != null else 0)
		if idx >= 0:
			mi.set_surface_override_material(idx, paint_mat)
	if is_instance_valid(_spoiler_node) and _spoiler_node is MeshInstance3D:
		var smi := _spoiler_node as MeshInstance3D
		var sidx := _find_surface_index(smi, "paint", -1)
		if sidx >= 0:
			smi.set_surface_override_material(sidx, paint_mat)


func _apply_glass_tint(tinted: bool) -> void:
	var targets := _get_body_and_door_meshes()
	if targets.is_empty():
		return
	var sm: StandardMaterial3D = null
	for mi in targets:
		var idx := _find_surface_index(mi, "glass", -1)
		if idx < 0:
			continue
		if sm == null:
			var mat := mi.get_active_material(idx)
			sm = mat.duplicate() as StandardMaterial3D if mat is StandardMaterial3D else StandardMaterial3D.new()
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.albedo_color = Color(0.05, 0.05, 0.07, 0.90) if tinted else Color(0.55, 0.72, 0.80, 0.42)
			sm.roughness = 0.1
		mi.set_surface_override_material(idx, sm)


func _apply_alloys(alloys: bool) -> void:
	if _alloy_rim_mat == null:
		_alloy_rim_mat = StandardMaterial3D.new()
		_alloy_rim_mat.albedo_color = Color(0.88, 0.90, 0.94)
		_alloy_rim_mat.metallic = 0.96
		_alloy_rim_mat.roughness = 0.14
	if _steel_rim_mat == null:
		_steel_rim_mat = StandardMaterial3D.new()
		_steel_rim_mat.albedo_color = Color(0.28, 0.29, 0.31)
		_steel_rim_mat.metallic = 0.55
		_steel_rim_mat.roughness = 0.52
	if _alloy_hub_mat == null:
		_alloy_hub_mat = StandardMaterial3D.new()
		_alloy_hub_mat.albedo_color = Color(0.72, 0.74, 0.78)
		_alloy_hub_mat.metallic = 0.90
		_alloy_hub_mat.roughness = 0.20
	if _steel_hub_mat == null:
		_steel_hub_mat = StandardMaterial3D.new()
		_steel_hub_mat.albedo_color = Color(0.16, 0.16, 0.18)
		_steel_hub_mat.metallic = 0.45
		_steel_hub_mat.roughness = 0.55

	var rim_mat := _alloy_rim_mat if alloys else _steel_rim_mat
	var hub_mat := _alloy_hub_mat if alloys else _steel_hub_mat

	for wnode in _wheel_nodes:
		if not is_instance_valid(wnode):
			continue
		var candidates: Array[Node] = [wnode]
		candidates.append_array(_get_all_descendants(wnode))
		for n in candidates:
			if not (n is MeshInstance3D):
				continue
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var surf_cnt := mi.mesh.get_surface_count()
			if surf_cnt >= 2:
				mi.set_surface_override_material(1, rim_mat)
				if surf_cnt >= 3:
					mi.set_surface_override_material(2, hub_mat)
			elif "rim" in mi.name.to_lower():
				mi.set_surface_override_material(0, rim_mat)


func _get_all_descendants(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	for c in node.get_children():
		result.append(c)
		result.append_array(_get_all_descendants(c))
	return result


func _play_sfx(sfx_name: String, pos: Vector3) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm == null:
		return
	if pos != Vector3.ZERO and vm.has_method("play_sfx_3d"):
		vm.call("play_sfx_3d", sfx_name, pos)
	elif vm.has_method("play_sfx"):
		vm.call("play_sfx", sfx_name)
