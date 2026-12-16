class_name TrafficCar
extends RigidBody3D
## Автономный физический трафик на дорожной сетке Барнаула:
## полноценное RigidBody3D шасси, 4-точечная пружинно-демпферная подвеска,
## удержание полосы через Pure Pursuit и Rust-сольвер дистанции, реальные столкновения
## без «картонных» взрывов от каждого чиха и кинематический LOD > 125 м.

@export var cruise_speed: float = 13.5
@export var accel_rate: float = 7.0
@export var brake_rate: float = 18.0
@export var model_yaw_offset_deg: float = 0.0

const NS_STREETS: Array[float] = [-560.0, -240.0, 0.0, 320.0, 560.0]
const EW_STREETS: Array[float] = [-620.0, -420.0, -200.0, 60.0, 320.0, 520.0]
const LENIN_IX: int = 2
const OKTYABR_IZ: int = 2
const ROUNDABOUT_RADIUS: float = 38.0
const LANE_OFFSET_STD: float = 3.2
const LANE_OFFSET_LENIN: float = 10.0

static var _shared_paint_mats: Dictionary = {}

const BROKEN_RESPAWN_DELAY: float = 10.0
const ACTIVE_PHYS_DIST_SQ: float = 85.0 * 85.0
const FAR_PHYS_DIST_SQ: float = 95.0 * 95.0
const DRIVER_CULL_DIST_SQ: float = 55.0 * 55.0
const DRIVER_CULL_LOW_DIST_SQ: float = 34.0 * 34.0
const SHADOW_CULL_DIST_SQ: float = 65.0 * 65.0
const BEHIND_FAR_DIST_SQ: float = 80.0 * 80.0
const VISUAL_CULL_DIST_SQ: float = 280.0 * 280.0

const DamageSystem = preload("res://scripts/vehicle_damage_system.gd")
var _damage: DamageSystem
var _wheel_radius := 0.34
const PATH_CAR_PAINT_SHADER: String = "res://assets/shaders/car_paint.gdshader"
const PATH_WHEEL_GLB: String = "res://assets/blender/veh_wheel.glb"
const PATH_HUMANOID_GLB: String = "res://assets/blender/humanoid_rig.glb"

const DIRS: Array[Vector2i] = [
	Vector2i(0, -1), # 0: North (-Z)
	Vector2i(1, 0),  # 1: East  (+X)
	Vector2i(0, 1),  # 2: South (+Z)
	Vector2i(-1, 0), # 3: West  (-X)
]

enum State { CRUISE, TURN, ROUNDABOUT, PULL_OVER, PARKED, PULL_OUT, OVERTAKE, PANIC_FLEE, CRASHED_RECOVERY }

const CAR_SCENE_BY_KEY := {
	"2109": "res://scenes/entities/car_2109.tscn",
	"sedan": "res://scenes/entities/car_sedan.tscn",
	"suv": "res://scenes/entities/car_suv.tscn",
	"gazelle": "res://scenes/entities/car_gazelle.tscn",
}
const PEDESTRIAN_SCENE_PATH := "res://scenes/entities/npc_pedestrian.tscn"

var current_speed: float = 0.0
var hp: float = 520.0
var max_hp: float = 520.0
var is_stopped_broken: bool = false

var _state: int = State.CRUISE
var _cur_ix: int = 2
var _cur_iz: int = 3
var _tgt_ix: int = 2
var _tgt_iz: int = 4
var _dir_idx: int = 2

# Straight segment tracking
var _seg_start: Vector3 = Vector3.ZERO
var _seg_end: Vector3 = Vector3.ZERO
var _seg_len: float = 100.0
var _seg_progress: float = 0.0
var _curb_offset: float = 0.0

# Turn Bezier tracking
var _turn_p0: Vector3 = Vector3.ZERO
var _turn_p1: Vector3 = Vector3.ZERO
var _turn_p2: Vector3 = Vector3.ZERO
var _turn_len: float = 18.0
var _turn_t: float = 0.0
var _next_dir_idx: int = 2
var _next_ix: int = 2
var _next_iz: int = 4

# Roundabout arc tracking
var _rb_start_angle: float = 0.0
var _rb_sweep: float = 0.0
var _rb_arc_len: float = 60.0
var _rb_t: float = 0.0
var _rb_entry_radius: float = 38.0
var _rb_exit_radius: float = 38.0

# Curb parking & driver stepping out
var _park_cooldown: float = 35.0
var _park_timer: float = 0.0
var _park_duration: float = 12.0
var _driver_walker: Node3D = null
var _driver_walk_anim: AnimationPlayer = null
var _driver_walk_anchor: Vector3 = Vector3.ZERO
var _driver_walk_dir: Vector3 = Vector3.ZERO
var _driver_clothes_col: Color = Color(0.25, 0.35, 0.52)

# Visuals, wheels, 4-corner suspension rays, lights
var _visual_meshes: Array[MeshInstance3D] = []
var _wheels: Array[Node3D] = []
var _front_wheels: Array[Node3D] = []
var _wheel_rays: Array[RayCast3D] = []
var _wheel_offsets: Array[Vector3] = []
var _prev_wheel_comp: Array[float] = [0.12, 0.12, 0.12, 0.12]
var _grounded_wheels: int = 4

var _brake_mat: StandardMaterial3D = null
var _headlight_mat: StandardMaterial3D = null
var _turn_left_mat: StandardMaterial3D = null
var _turn_right_mat: StandardMaterial3D = null
var _driver_seat_root: Node3D = null
var _brake_lights_on: bool = false
var _headlights_on: bool = true
var _shadows_on: bool = true
var _model_key: String = "sedan"
var _paint_color: Color = Color(0.86, 0.87, 0.89)

# AI & Physics timers
var _broken_timer: float = 0.0
var _horn_cooldown: float = 0.0
var _jam_timer: float = 0.0
var _deadlock_creep_timer: float = 0.0
var _turn_jam_timer: float = 0.0
var _flash_timer: float = 0.0
var _overtake_offset: float = 0.0
var _overtake_target_offset: float = 0.0
var _overtake_timer: float = 0.0
var _overtake_phase: int = 0
var _panic_timer: float = 0.0
var _crash_recovery_timer: float = 0.0
var _spawn_grace_timer: float = 0.65
var _impact_cooldown: float = 0.0
var _prev_vel: Vector3 = Vector3.ZERO
var _turn_signal_dir: int = 0
var _turn_blink_t: float = 0.0
var _prev_speed: float = 0.0
var _prev_yaw: float = 0.0
var _vis_pitch: float = 0.0
var _vis_roll: float = 0.0
var _has_driver_inside: bool = true
var _ray_frame_counter: int = 0
var _cached_blocked: bool = false
var _lod_timer: float = 0.0
var _far_mode: bool = false
var _far_accum: float = 0.0
var _traffic_lights: Node = null
var _grid_initialized: bool = false

# RoadGraph navigation
var _road_graph: RoadGraph = null
var _use_graph: bool = false
var _rg_cur_id: int = -1
var _rg_tgt_id: int = -1
var _rg_next_id: int = -1
var _rg_turn_steer: float = 0.0
var _driver_profile: int = 1
var _overtake_patience: float = 2.2
var _driver_humanoid_root: Node3D = null
var _driver_anim_player: AnimationPlayer = null

@onready var _col_shape: CollisionShape3D = $CollisionShape3D
@onready var _front_ray: RayCast3D = $FrontRay
@onready var _visual_root: Node3D = $VisualRoot


func setup_on_road_graph(rg: RoadGraph, start_id: int = -1, next_id: int = -1, initial_frac: float = 0.25) -> bool:
	if rg == null or rg.get_node_count() < 2:
		return false
	_road_graph = rg
	var all_ids := rg.get_all_node_ids()
	if all_ids.is_empty():
		return false
	var sid := start_id
	if sid == -1 or rg.get_neighbors(sid).is_empty():
		for _try in range(20):
			var cand := int(all_ids[randi() % all_ids.size()])
			if not rg.get_neighbors(cand).is_empty():
				var cp := rg.get_node_pos(cand)
				var near_rb := false
				for rb in BarnaulMapLayout.ROUNDABOUTS:
					if Vector2(cp.x, cp.z).distance_to(rb["center"] as Vector2) < float(rb["radius"]) + 16.0:
						near_rb = true
						break
				if not near_rb:
					sid = cand
					break
	if sid == -1:
		sid = int(all_ids[0])
	var nbrs := rg.get_neighbors(sid)
	if nbrs.is_empty():
		return false
	var tid := next_id
	if tid == -1 or not (tid in nbrs):
		tid = int(nbrs[randi() % nbrs.size()])
	_rg_cur_id = sid
	_rg_tgt_id = tid
	_rg_next_id = -1
	_use_graph = true
	_rebuild_graph_segment()
	_seg_progress = clampf(initial_frac, 0.12, 0.72) * _seg_len
	_state = State.CRUISE
	_grid_initialized = true
	_snap_pose_to_cruise()
	return true


func _resolve_road_graph() -> RoadGraph:
	if _road_graph != null:
		return _road_graph
	if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
		var rg: Variant = GameManager.world_node.call("get_road_graph")
		if rg is RoadGraph:
			_road_graph = rg as RoadGraph
	return _road_graph


func setup_on_grid(ix: int, iz: int, dir_idx: int, initial_frac: float = 0.25) -> void:
	_cur_ix = clampi(ix, 0, NS_STREETS.size() - 1)
	_cur_iz = clampi(iz, 0, EW_STREETS.size() - 1)
	if not _is_valid_node(_cur_ix, _cur_iz):
		_cur_ix = clampi(_cur_ix, 1, NS_STREETS.size() - 2)
		if not _is_valid_node(_cur_ix, _cur_iz):
			_cur_ix = LENIN_IX
			_cur_iz = 3
	_dir_idx = posmod(dir_idx, 4)
	var rg := _resolve_road_graph()
	if rg != null and rg.get_node_count() >= 10:
		var seed_pos := Vector3(NS_STREETS[_cur_ix], 0.05, EW_STREETS[_cur_iz])
		var sid := rg.get_nearest_node_id(seed_pos)
		if sid != -1:
			var nbrs := rg.get_neighbors(sid)
			if not nbrs.is_empty():
				var d: Vector2i = DIRS[_dir_idx]
				var want := Vector2(float(d.x), float(d.y))
				var sp := rg.get_node_pos(sid)
				var best_tid := int(nbrs[randi() % nbrs.size()])
				var best_dot := -2.0
				for nb in nbrs:
					var np := rg.get_node_pos(int(nb))
					var v := Vector2(np.x - sp.x, np.z - sp.z)
					if v.length_squared() > 1.0:
						var dt := v.normalized().dot(want)
						if dt > best_dot:
							best_dot = dt
							best_tid = int(nb)
				if setup_on_road_graph(rg, sid, best_tid, initial_frac):
					return
	_use_graph = false
	var d: Vector2i = DIRS[_dir_idx]
	var nx := _cur_ix + d.x
	var nz := _cur_iz + d.y
	if not _is_valid_node(nx, nz):
		var opts := _valid_dirs_from(_cur_ix, _cur_iz, -1)
		if not opts.is_empty():
			_dir_idx = opts[0]
			d = DIRS[_dir_idx]
			nx = _cur_ix + d.x
			nz = _cur_iz + d.y
	_tgt_ix = clampi(nx, 0, NS_STREETS.size() - 1)
	_tgt_iz = clampi(nz, 0, EW_STREETS.size() - 1)
	_rebuild_straight_segment()
	_seg_progress = clampf(initial_frac, 0.15, 0.72) * _seg_len
	_state = State.CRUISE
	_grid_initialized = true
	_snap_pose_to_cruise()


func recycle_to_grid_slot(ix: int, iz: int, dir_idx: int, initial_frac: float = 0.25) -> void:
	_reset_state_for_recycle()
	setup_on_grid(ix, iz, dir_idx, initial_frac)


func _reset_state_for_recycle() -> void:
	var was_broken := is_stopped_broken
	if _damage != null:
		_damage.restore()
	_despawn_sidewalk_driver()
	hp = max_hp
	is_stopped_broken = false
	_broken_timer = 0.0
	current_speed = 0.0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_vel = Vector3.ZERO
	_spawn_grace_timer = 0.65
	_crash_recovery_timer = 0.0
	_curb_offset = 0.0
	_overtake_offset = 0.0
	_overtake_target_offset = 0.0
	_overtake_timer = 0.0
	_overtake_phase = 0
	_panic_timer = 0.0
	_turn_signal_dir = 0
	_prev_speed = 0.0
	_vis_pitch = 0.0
	_vis_roll = 0.0
	_has_driver_inside = true
	if is_instance_valid(_driver_seat_root):
		_driver_seat_root.visible = true
	_jam_timer = 0.0
	_deadlock_creep_timer = 0.0
	_turn_jam_timer = 0.0
	_flash_timer = 0.0
	_horn_cooldown = 0.0
	_park_timer = 0.0
	_park_cooldown = randf_range(25.0, 55.0)
	_cached_blocked = false
	_state = State.CRUISE
	_set_headlights(true)
	_set_brake_lights(false)
	if was_broken and is_instance_valid(_visual_root):
		_paint_color = _pick_realistic_paint_color()
		_tint_body(_visual_root, _paint_color)


func _ready() -> void:
	if not is_in_group("traffic"):
		add_to_group("traffic")
	if not is_in_group("vehicles"):
		add_to_group("vehicles")

	collision_layer = 4
	collision_mask = 15
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.18, 0.0)
	linear_damp = 0.14
	angular_damp = 2.8
	var pm := PhysicsMaterial.new()
	pm.friction = 0.12
	pm.bounce = 0.06
	physics_material_override = pm
	contact_monitor = true
	max_contacts_reported = 3

	var prof_roll := randf()
	if prof_roll < 0.30:
		_driver_profile = 0
		cruise_speed = randf_range(10.0, 12.2)
		_overtake_patience = 3.6
	elif prof_roll < 0.80:
		_driver_profile = 1
		cruise_speed = randf_range(12.4, 15.0)
		_overtake_patience = 2.2
	else:
		_driver_profile = 2
		cruise_speed = randf_range(15.2, 18.2)
		_overtake_patience = 1.4

	_park_cooldown = randf_range(28.0, 62.0)
	_driver_clothes_col = Color.from_hsv(randf(), randf_range(0.25, 0.65), randf_range(0.32, 0.75))

	_front_ray.collision_mask = 2 | 4 | 8
	_front_ray.add_exception(self)
	_front_ray.enabled = false
	_ray_frame_counter = int(get_instance_id() % 3)
	_lod_timer = randf_range(0.0, 0.25)

	_setup_random_vehicle_visual()
	_setup_car_lights()
	_setup_seated_driver()
	_cache_visual_meshes(_visual_root)

	body_entered.connect(_on_body_entered)
	if not GameManager.crime_committed.is_connected(_on_crime_committed):
		GameManager.crime_committed.connect(_on_crime_committed)

	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = (DisplayServer.get_name() == "headless")

	if not _grid_initialized:
		setup_on_grid(2, 3, 2, randf_range(0.2, 0.65))
	else:
		_snap_pose_to_cruise()


func _cache_visual_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		_visual_meshes.append(node as MeshInstance3D)
	for c in node.get_children():
		_cache_visual_meshes(c)


func _get_focus_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node.global_position
	return Vector3.ZERO


func _get_traffic_lights() -> Node:
	if not is_instance_valid(_traffic_lights):
		_traffic_lights = get_tree().get_first_node_in_group("traffic_lights")
	return _traffic_lights


func _set_car_shadows(enabled: bool) -> void:
	if _shadows_on == enabled:
		return
	_shadows_on = enabled
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi in _visual_meshes:
		if is_instance_valid(mi):
			mi.cast_shadow = mode


func _set_brake_lights(on: bool) -> void:
	if _brake_lights_on == on or _brake_mat == null:
		return
	_brake_lights_on = on
	if _state == State.PARKED:
		_brake_mat.emission_enabled = false
		_brake_mat.albedo_color = Color(0.28, 0.03, 0.03)
		return
	_brake_mat.emission_enabled = true
	if on:
		_brake_mat.albedo_color = Color(0.95, 0.08, 0.06)
		_brake_mat.emission = Color(1.0, 0.1, 0.06)
		_brake_mat.emission_energy_multiplier = 3.8
	else:
		_brake_mat.albedo_color = Color(0.45, 0.05, 0.04)
		_brake_mat.emission = Color(0.65, 0.06, 0.04)
		_brake_mat.emission_energy_multiplier = 0.45


func _set_headlights(on: bool) -> void:
	if _headlights_on == on or _headlight_mat == null:
		return
	_headlights_on = on
	_headlight_mat.emission_enabled = on
	if on:
		_headlight_mat.albedo_color = Color(1.0, 0.96, 0.86)
		_headlight_mat.emission = Color(1.0, 0.94, 0.80)
		_headlight_mat.emission_energy_multiplier = 2.4
	else:
		_headlight_mat.albedo_color = Color(0.36, 0.38, 0.40)


func _setup_random_vehicle_visual() -> void:
	var model_specs := [
		{"key": "2109",    "path": "res://assets/blender/veh_2109.glb",    "mass": 1150.0, "hp": 480.0, "wx": 0.76, "wz_f": -1.24, "wz_r": 1.24, "wy": 0.33},
		{"key": "sedan",   "path": "res://assets/blender/veh_sedan.glb",   "mass": 1350.0, "hp": 520.0, "wx": 0.79, "wz_f": -1.32, "wz_r": 1.32, "wy": 0.34},
		{"key": "suv",     "path": "res://assets/blender/veh_suv.glb",     "mass": 1850.0, "hp": 640.0, "wx": 0.84, "wz_f": -1.34, "wz_r": 1.34, "wy": 0.38},
		{"key": "gazelle", "path": "res://assets/blender/veh_gazelle.glb", "mass": 2200.0, "hp": 680.0, "wx": 0.88, "wz_f": -1.48, "wz_r": 1.44, "wy": 0.36},
	]
	var spec: Dictionary = model_specs[randi() % model_specs.size()]
	_model_key = str(spec["key"])
	mass = float(spec["mass"])
	max_hp = float(spec["hp"])
	hp = max_hp
	var chosen: String = str(spec["path"])
	_paint_color = _pick_realistic_paint_color()

	var model_inst: Node3D = null
	if ResourceLoader.exists(chosen):
		var packed := load(chosen) as PackedScene
		if packed != null:
			model_inst = packed.instantiate() as Node3D

	if model_inst != null:
		model_inst.rotation_degrees.y = model_yaw_offset_deg
		_visual_root.add_child(model_inst)
		_damage = DamageSystem.new(model_inst)
		var spoiler := model_inst.find_child("Spoiler", true, false) as Node3D
		if spoiler != null:
			spoiler.hide()
		var bounds := _damage.shell.get_aabb()
		var shape := BoxShape3D.new()
		var bottom_y := maxf(0.28, bounds.position.y + 0.16)
		var top_y := maxf(bottom_y + 0.75, bounds.end.y)
		shape.size = Vector3(bounds.size.x, top_y - bottom_y, bounds.size.z + 0.08)
		_col_shape.shape = shape
		_col_shape.position = Vector3(bounds.get_center().x, (bottom_y + top_y) * 0.5, bounds.get_center().z)
		_front_ray.position.z = bounds.position.z - 0.16
		_tint_body(model_inst, _paint_color)
		_setup_rotating_wheels(model_inst, spec)
		return

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.78, 0.85, 4.1)
	mesh.mesh = box
	mesh.position = Vector3(0.0, 0.72, 0.0)
	mesh.material_override = _make_paint_material(_paint_color)
	_visual_root.add_child(mesh)
	_setup_rotating_wheels(null, spec)


func _pick_realistic_paint_color() -> Color:
	var palette: Array[Color] = [
		Color(0.86, 0.87, 0.89),
		Color(0.14, 0.16, 0.19),
		Color(0.76, 0.15, 0.14),
		Color(0.12, 0.24, 0.44),
		Color(0.16, 0.34, 0.23),
		Color(0.88, 0.86, 0.80),
		Color(0.42, 0.36, 0.30),
		Color(0.24, 0.34, 0.46),
	]
	if GameManager.CAR_COLORS.size() > 0 and randf() < 0.35:
		return GameManager.CAR_COLORS[randi() % GameManager.CAR_COLORS.size()]["color"]
	return palette[randi() % palette.size()]


func _make_paint_material(col: Color) -> Material:
	var ckey := col.to_html(false)
	if _shared_paint_mats.has(ckey):
		return _shared_paint_mats[ckey] as Material
	if ResourceLoader.exists(PATH_CAR_PAINT_SHADER):
		var sh := load(PATH_CAR_PAINT_SHADER) as Shader
		if sh != null:
			var smat := ShaderMaterial.new()
			smat.shader = sh
			var set_color := false
			for u in sh.get_shader_uniform_list():
				var uname: String = str(u.get("name", ""))
				var utype: int = int(u.get("type", 0))
				if utype == TYPE_COLOR:
					var ul := uname.to_lower()
					if not set_color or "albedo" in ul or "paint" in ul or "base" in ul or "body" in ul:
						smat.set_shader_parameter(uname, col)
						set_color = true
			_shared_paint_mats[ckey] = smat
			return smat
	var std := StandardMaterial3D.new()
	std.albedo_color = col
	std.metallic = 0.45
	std.roughness = 0.24
	std.clearcoat_enabled = true
	std.clearcoat = 0.65
	std.clearcoat_roughness = 0.18
	_shared_paint_mats[ckey] = std
	return std


func _tint_body(root_node: Node, col: Color) -> void:
	var paint_mat := _make_paint_material(col)
	_apply_tint_recursive(root_node, paint_mat)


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
	_wheels.clear()
	_front_wheels.clear()
	_wheel_rays.clear()
	_wheel_offsets.clear()
	var embedded_positions: Array[Vector3] = []
	if model_inst != null:
		for id in ["FL", "FR", "RL", "RR"]:
			var hub := model_inst.get_node_or_null("Hub_" + id) as Node3D
			if hub != null:
				embedded_positions.append(model_inst.transform * hub.position)

	var wheel_packed: PackedScene = null
	if ResourceLoader.exists(PATH_WHEEL_GLB):
		wheel_packed = load(PATH_WHEEL_GLB) as PackedScene

	var positions: Array[Vector3] = []
	if embedded_positions.size() == 4:
		positions = embedded_positions
	else:
		var wx := float(spec["wx"])
		var wz_f := float(spec["wz_f"])
		var wz_r := float(spec["wz_r"])
		var wy := float(spec["wy"])
		positions = [
			Vector3(-wx, wy, wz_f),
			Vector3(wx, wy, wz_f),
			Vector3(-wx, wy, wz_r),
			Vector3(wx, wy, wz_r),
		]

	_wheel_radius = positions[0].y
	_prev_wheel_comp.resize(positions.size())
	for i in range(positions.size()):
		_prev_wheel_comp[i] = 0.12
		var p := positions[i]
		_wheel_offsets.append(Vector3(p.x, 0.0, p.z))

		var pivot := Node3D.new()
		pivot.name = "WheelPivot_%d" % i
		pivot.position = p
		_visual_root.add_child(pivot)

		var spin_node := Node3D.new()
		spin_node.name = "Spin"
		pivot.add_child(spin_node)

		if wheel_packed != null:
			var w := wheel_packed.instantiate() as Node3D
			if w != null:
				if p.x > 0.0:
					w.rotation_degrees.y = 180.0
				w.scale = Vector3.ONE * (_wheel_radius / 0.35)
				spin_node.add_child(w)
		else:
			var cyl := CylinderMesh.new()
			cyl.top_radius = _wheel_radius
			cyl.bottom_radius = _wheel_radius
			cyl.height = 0.24
			var mi := MeshInstance3D.new()
			mi.mesh = cyl
			mi.rotation_degrees.z = 90.0
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.11, 0.11, 0.12)
			mat.roughness = 0.82
			mi.material_override = mat
			spin_node.add_child(mi)

		_wheels.append(spin_node)
		if p.z < 0.0:
			_front_wheels.append(pivot)

		var wray := RayCast3D.new()
		wray.name = "WheelRay_%d" % i
		wray.position = Vector3(p.x, 0.72, p.z)
		wray.target_position = Vector3(0.0, -1.00, 0.0)
		wray.collision_mask = 1
		wray.enabled = false
		wray.add_exception(self)
		add_child(wray)
		_wheel_rays.append(wray)


func _set_wheel_rays_enabled(enabled: bool) -> void:
	for r in _wheel_rays:
		if is_instance_valid(r):
			r.enabled = enabled


func _setup_car_lights() -> void:
	_brake_mat = StandardMaterial3D.new()
	_brake_mat.albedo_color = Color(0.45, 0.05, 0.04)
	_brake_mat.emission_enabled = true
	_brake_mat.emission = Color(0.65, 0.06, 0.04)
	_brake_mat.emission_energy_multiplier = 0.45

	_headlight_mat = StandardMaterial3D.new()
	_headlight_mat.albedo_color = Color(1.0, 0.96, 0.86)
	_headlight_mat.emission_enabled = true
	_headlight_mat.emission = Color(1.0, 0.94, 0.80)
	_headlight_mat.emission_energy_multiplier = 2.4

	_turn_left_mat = StandardMaterial3D.new()
	_turn_left_mat.albedo_color = Color(0.45, 0.25, 0.04)
	_turn_left_mat.emission_enabled = false
	_turn_left_mat.emission = Color(1.0, 0.56, 0.06)
	_turn_left_mat.emission_energy_multiplier = 3.2

	_turn_right_mat = StandardMaterial3D.new()
	_turn_right_mat.albedo_color = Color(0.45, 0.25, 0.04)
	_turn_right_mat.emission_enabled = false
	_turn_right_mat.emission = Color(1.0, 0.56, 0.06)
	_turn_right_mat.emission_energy_multiplier = 3.2

	if _damage != null:
		var lights := {
			"Taillight": _brake_mat, "Headlight": _headlight_mat,
			"IndicatorL": _turn_left_mat, "IndicatorR": _turn_right_mat,
		}
		var body := _damage.shell
		for i in body.mesh.get_surface_count():
			var surface: String = body.mesh.surface_get_name(i)
			if lights.has(surface):
				body.set_surface_override_material(i, lights[surface])


func _setup_seated_driver() -> void:
	_driver_seat_root = Node3D.new()
	_driver_seat_root.name = "SeatedDriver"
	var seat_pos := Vector3(-0.37, -0.18, 0.15)
	match _model_key:
		"2109":
			seat_pos = Vector3(-0.36, -0.17, 0.17)
		"suv":
			seat_pos = Vector3(-0.44, 0.09, 0.01)
		"gazelle":
			seat_pos = Vector3(-0.46, 0.13, -1.02)
		_:
			seat_pos = Vector3(-0.37, -0.18, 0.15)
	_driver_seat_root.position = seat_pos
	_visual_root.add_child(_driver_seat_root)

	var packed_hum: PackedScene = ResourceLoader.load(PATH_HUMANOID_GLB) as PackedScene if ResourceLoader.exists(PATH_HUMANOID_GLB) else null
	if packed_hum != null:
		var hum := packed_hum.instantiate() as Node3D
		if hum != null:
			hum.name = "DriverHumanoid"
			hum.rotation.y = 0.0
			hum.scale = Vector3.ONE * 0.88
			_driver_seat_root.add_child(hum)
			_driver_humanoid_root = hum
			_tint_humanoid(hum, _driver_clothes_col)
			for mi in hum.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				m.visibility_range_end = 55.0
			_driver_anim_player = _find_animation_player(hum)
			if _driver_anim_player != null:
				_play_matching_anim(_driver_anim_player, ["Drive_Idle", "Sit_Idle", "Sit", "Idle"])
				_driver_anim_player.advance(0.08)
				_driver_anim_player.active = false
				_driver_anim_player.process_mode = Node.PROCESS_MODE_DISABLED
			return

	var torso := MeshInstance3D.new()
	var tbox := BoxMesh.new()
	tbox.size = Vector3(0.38, 0.42, 0.24)
	torso.mesh = tbox
	torso.position = Vector3(0.0, 0.95, 0.0)
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = _driver_clothes_col
	torso.material_override = tmat
	_driver_seat_root.add_child(torso)


func _tint_humanoid(node: Node, col: Color) -> void:
	var jacket_mat := StandardMaterial3D.new()
	jacket_mat.albedo_color = col
	jacket_mat.roughness = 0.78
	var pants_mat := StandardMaterial3D.new()
	pants_mat.albedo_color = col.darkened(0.45)
	pants_mat.roughness = 0.84
	var shirt_mat := StandardMaterial3D.new()
	shirt_mat.albedo_color = col.lightened(0.35)
	shirt_mat.roughness = 0.80
	for mi_v in node.find_children("*", "MeshInstance3D", true, false):
		var mi := mi_v as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var sc := mi.mesh.get_surface_count()
		for s in range(sc):
			var sname: String = (mi.mesh as ArrayMesh).surface_get_name(s).to_lower() if mi.mesh is ArrayMesh else ""
			if s == 1 or "jacket" in sname:
				mi.set_surface_override_material(s, jacket_mat)
			elif s == 2 or "pants" in sname:
				mi.set_surface_override_material(s, pants_mat)
			elif s == 4 or "shirt" in sname:
				mi.set_surface_override_material(s, shirt_mat)


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_animation_player(c)
		if found != null:
			return found
	return null


func _play_matching_anim(ap: AnimationPlayer, candidates: Array[String]) -> void:
	var list := ap.get_animation_list()
	if list.is_empty():
		return
	for cand in candidates:
		if ap.has_animation(cand):
			ap.play(cand)
			return
		var cl := cand.to_lower()
		for aname in list:
			if cl in String(aname).to_lower():
				ap.play(aname)
				return
	ap.play(list[0])


func _physics_process(delta: float) -> void:
	if GameManager.in_cutscene or GameManager.ui_modal_open:
		if not freeze:
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
		return

	if _spawn_grace_timer > 0.0:
		_spawn_grace_timer = maxf(0.0, _spawn_grace_timer - delta)
	if _impact_cooldown > 0.0:
		_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	if _horn_cooldown > 0.0:
		_horn_cooldown = maxf(0.0, _horn_cooldown - delta)

	_lod_timer -= delta
	if _lod_timer <= 0.0:
		_lod_timer = 0.25
		_update_lod()

	if _far_mode:
		if not freeze:
			freeze = true
			_set_wheel_rays_enabled(false)
		_far_accum += delta
		if _far_accum < 0.25:
			return
		var step_dt := _far_accum
		_far_accum = 0.0
		_step_traffic(step_dt, true)
		return

	var is_headless := DisplayServer.get_name() == "headless"
	if not is_headless and freeze:
		freeze = false
		linear_velocity = -global_transform.basis.z * current_speed
		angular_velocity = Vector3.ZERO
		_set_wheel_rays_enabled(true)

	_prev_vel = linear_velocity
	if not is_headless and not freeze:
		_apply_suspension_forces(delta)
	_step_traffic(delta, false)


func _update_lod() -> void:
	var focus := _get_focus_pos()
	var dist_sq := global_position.distance_squared_to(focus)
	var behind_cam := false
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if is_instance_valid(cam):
			var to_car := global_position - cam.global_position
			var cam_fwd := -cam.global_transform.basis.z
			behind_cam = to_car.dot(cam_fwd) < -0.15

	var allow_far := _state != State.CRASHED_RECOVERY
	if allow_far:
		if _far_mode:
			_far_mode = dist_sq > ACTIVE_PHYS_DIST_SQ or (behind_cam and dist_sq > BEHIND_FAR_DIST_SQ)
		else:
			_far_mode = dist_sq > FAR_PHYS_DIST_SQ or (behind_cam and dist_sq > BEHIND_FAR_DIST_SQ)
	else:
		_far_mode = false

	if is_instance_valid(_front_ray):
		_front_ray.enabled = not _far_mode and dist_sq <= 115.0 * 115.0 and _state != State.PARKED

	if dist_sq > VISUAL_CULL_DIST_SQ:
		if _visual_root.visible:
			_visual_root.visible = false
		_set_car_shadows(false)
	else:
		if not _visual_root.visible:
			_visual_root.visible = true
		_set_car_shadows(dist_sq <= SHADOW_CULL_DIST_SQ)

	if is_instance_valid(_driver_seat_root):
		var wm := get_node_or_null("/root/WeatherManager")
		var is_low := wm != null and str(wm.get("graphics_quality")) == "LOW"
		var cull_sq := DRIVER_CULL_LOW_DIST_SQ if is_low else DRIVER_CULL_DIST_SQ
		_driver_seat_root.visible = _has_driver_inside and (_state != State.PARKED) and (not _far_mode) and (dist_sq <= cull_sq)


func _apply_suspension_forces(delta: float) -> void:
	var dt := maxf(delta, 0.004)
	var stiffness := mass * 17.5
	var damping := mass * 3.6
	var rest_len := 0.86
	var grounded := 0
	var basis_cur := global_transform.basis

	for i in range(_wheel_rays.size()):
		var wray := _wheel_rays[i]
		if not is_instance_valid(wray) or not wray.enabled:
			continue
		wray.force_raycast_update()
		if wray.is_colliding():
			grounded += 1
			var hit_p := wray.get_collision_point()
			var ray_world_orig := global_position + basis_cur * wray.position
			var hit_dist := ray_world_orig.distance_to(hit_p)
			var comp := clampf(rest_len - hit_dist, 0.0, 0.36)
			var comp_vel := (comp - _prev_wheel_comp[i]) / dt
			_prev_wheel_comp[i] = comp
			var force_y := clampf(comp * stiffness + comp_vel * damping, 0.0, mass * 22.0)
			var hit_n := wray.get_collision_normal()
			if hit_n.y < 0.35:
				hit_n = Vector3.UP
			var offset := basis_cur * _wheel_offsets[i]
			apply_force(hit_n * force_y, offset)
		else:
			_prev_wheel_comp[i] = lerpf(_prev_wheel_comp[i], 0.0, clampf(8.0 * dt, 0.0, 1.0))

	_grounded_wheels = grounded

	# Удержание корпуса от опрокидывания (сохраняет живой крен, но не даёт улететь на крышу от бордюра)
	var up_dir := basis_cur.y.normalized()
	var up_dot := up_dir.dot(Vector3.UP)
	if up_dot > 0.30 and grounded > 0:
		var corr := up_dir.cross(Vector3.UP)
		apply_torque(corr * mass * 14.0)


func _drive_physics_toward(target_world: Vector3, desired_speed: float, steer_bias: float, delta: float) -> void:
	var fwd := -global_transform.basis.z
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3.FORWARD
	else:
		flat_fwd = flat_fwd.normalized()
	var right_dir := Vector3(-flat_fwd.z, 0.0, flat_fwd.x)

	var fwd_speed := linear_velocity.dot(flat_fwd)
	var lat_vel := linear_velocity.dot(right_dir)
	current_speed = maxf(0.0, fwd_speed)

	# Longitudinal thrust / braking
	if _grounded_wheels > 0:
		if desired_speed <= 0.15 and absf(fwd_speed) < 0.85:
			linear_velocity.x = move_toward(linear_velocity.x, 0.0, 18.0 * delta)
			linear_velocity.z = move_toward(linear_velocity.z, 0.0, 18.0 * delta)
		else:
			var spd_err := desired_speed - fwd_speed
			var max_push := mass * 11.5 if spd_err > 0.0 else mass * 18.5
			var push_f := clampf(spd_err * mass * 4.5, -max_push, max_push)
			apply_central_force(flat_fwd * push_f)

		# Lateral tire grip (keeps lane clean when cruising, allows realistic drift when hit)
		var grip_k := 2.2 if _state == State.CRASHED_RECOVERY else 6.2
		apply_central_force(right_dir * (-lat_vel * mass * grip_k))

		# Pure Pursuit yaw steering
		var to_tgt := Vector3(target_world.x - global_position.x, 0.0, target_world.z - global_position.z)
		var desired_yaw := rotation.y
		if to_tgt.length_squared() > 0.35:
			var td := to_tgt.normalized()
			desired_yaw = atan2(-td.x, -td.z)
		var yaw_err := wrapf(desired_yaw - rotation.y, -PI, PI) + steer_bias * 0.25
		yaw_err = clampf(yaw_err, -1.2, 1.2)
		var steer_torque := clampf(yaw_err * 4.2 - angular_velocity.y * 0.92, -1.4, 1.4) * mass * 2.8
		apply_torque(Vector3.UP * steer_torque)
		_set_front_steer(clampf(yaw_err, -0.45, 0.45), delta)
	else:
		_set_front_steer(0.0, delta)


func _advance_progress_from_physics() -> void:
	var seg_v := _seg_end - _seg_start
	var flat_seg := Vector3(seg_v.x, 0.0, seg_v.z)
	if flat_seg.length_squared() > 0.1:
		var seg_dir := flat_seg.normalized()
		_seg_progress = maxf(_seg_progress, (global_position - _seg_start).dot(seg_dir))


func _compute_lane_lookahead(look_m: float = 9.0) -> Vector3:
	var seg_v := _seg_end - _seg_start
	var flat_seg := Vector3(seg_v.x, 0.0, seg_v.z)
	var seg_dir := flat_seg.normalized() if flat_seg.length_squared() > 0.001 else Vector3.FORWARD
	var right := Vector3(-seg_dir.z, 0.0, seg_dir.x)
	var cur_p := _seg_start + seg_dir * clampf(_seg_progress, 0.0, _seg_len) + right * (_curb_offset + _overtake_offset)
	if _state == State.CRUISE or _state == State.OVERTAKE or _state == State.PULL_OVER or _state == State.PULL_OUT or _state == State.PANIC_FLEE:
		var tgt_prog := clampf(_seg_progress + look_m, 0.0, _seg_len + 4.0)
		return _seg_start + seg_dir * tgt_prog + right * (_curb_offset + _overtake_offset)
	return cur_p + seg_dir * look_m


func _step_traffic(delta: float, is_far: bool) -> void:
	if is_stopped_broken:
		current_speed = move_toward(current_speed, 0.0, brake_rate * delta)
		_set_brake_lights(false)
		_broken_timer -= delta
		if _broken_timer <= 0.0:
			_recycle_on_grid()
		return

	if _state == State.CRASHED_RECOVERY:
		_tick_crashed_recovery(delta)
		if not is_far:
			_update_visual_suspension_and_signals(delta)
		return

	if _deadlock_creep_timer > 0.0:
		_deadlock_creep_timer = maxf(0.0, _deadlock_creep_timer - delta)

	var blocked := false
	var siren_yield := false
	var steer_bias := 0.0
	var spd_factor := 1.0

	if _state != State.PARKED and _deadlock_creep_timer <= 0.0:
		if not is_far and is_instance_valid(_front_ray) and _front_ray.enabled:
			_ray_frame_counter += 1
			if _ray_frame_counter >= 2:
				_ray_frame_counter = 0
				_front_ray.force_raycast_update()
				if _front_ray.is_colliding():
					var hit_col := _front_ray.get_collider()
					if hit_col is TrafficCar:
						var other_tc := hit_col as TrafficCar
						var my_f := -global_transform.basis.z
						var ot_f := -other_tc.global_transform.basis.z
						_cached_blocked = (my_f.dot(ot_f) > -0.45) or (global_position.distance_squared_to(other_tc.global_position) < 28.0)
					else:
						_cached_blocked = true
				else:
					_cached_blocked = false
			blocked = _cached_blocked

		var pop_mgr := get_tree().get_first_node_in_group("city_population")
		if pop_mgr != null and pop_mgr.has_method("get_traffic_spatial_state"):
			var mt_st: Dictionary = pop_mgr.call("get_traffic_spatial_state", get_instance_id())
			if bool(mt_st.get("has_data", false)):
				if not blocked:
					blocked = bool(mt_st.get("blocked", false))
				siren_yield = bool(mt_st.get("siren_yield", false))
				spd_factor = float(mt_st.get("speed_factor", 1.0))
				steer_bias = float(mt_st.get("steer_bias", 0.0))
		elif not blocked and pop_mgr != null and pop_mgr.has_method("is_lane_blocked_ahead"):
			var chk_d := 7.8 if (_state == State.TURN or _state == State.ROUNDABOUT) else 10.5
			blocked = bool(pop_mgr.call("is_lane_blocked_ahead", global_position, -global_transform.basis.z, chk_d))
	else:
		_cached_blocked = false

	match _state:
		State.CRUISE:
			_tick_cruise(delta, blocked, siren_yield, spd_factor, steer_bias, is_far)
		State.TURN:
			_tick_turn(delta, blocked, is_far)
		State.ROUNDABOUT:
			_tick_roundabout(delta, blocked, is_far)
		State.PULL_OVER:
			_tick_pull_over(delta, blocked, is_far)
		State.PARKED:
			_tick_parked(delta, is_far)
		State.PULL_OUT:
			_tick_pull_out(delta, blocked, is_far)
		State.OVERTAKE:
			_tick_overtake(delta, blocked, is_far)
		State.PANIC_FLEE:
			_tick_panic_flee(delta, blocked, is_far)

	if not is_far:
		_update_visual_suspension_and_signals(delta)

	if not is_far and current_speed > 0.05:
		var wheel_spin := (current_speed / _wheel_radius) * delta
		for w in _wheels:
			if is_instance_valid(w):
				w.rotation.x -= wheel_spin


func _tick_crashed_recovery(delta: float) -> void:
	_crash_recovery_timer -= delta
	_turn_signal_dir = 2
	_set_brake_lights(_crash_recovery_timer > 0.85)
	if _grounded_wheels > 0 and not freeze:
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
		if _crash_recovery_timer <= 0.85 and _crash_recovery_timer > 0.15:
			# Умный быстрый откат назад с выворотом руля для освобождения от столкновения
			var rev_spd := linear_velocity.dot(-fwd)
			if rev_spd < 4.0:
				apply_central_force(-fwd * mass * 7.5)
			var steer_dir := 1.0 if (get_instance_id() % 2 == 0) else -1.0
			apply_torque(Vector3.UP * steer_dir * mass * 2.2)
			_set_front_steer(steer_dir * 0.40, delta)
		else:
			linear_velocity.x = move_toward(linear_velocity.x, 0.0, 8.5 * delta)
			linear_velocity.z = move_toward(linear_velocity.z, 0.0, 8.5 * delta)
	current_speed = Vector2(linear_velocity.x, linear_velocity.z).length()
	if _crash_recovery_timer <= 0.0:
		_turn_signal_dir = 0
		_reacquire_nearest_road_segment()


func _reacquire_nearest_road_segment() -> void:
	var rg := _resolve_road_graph()
	if rg != null and rg.get_node_count() >= 4:
		var sid := rg.get_nearest_node_id(global_position)
		if sid != -1:
			var nbrs := rg.get_neighbors(sid)
			if not nbrs.is_empty():
				var my_fwd := Vector2(-global_transform.basis.z.x, -global_transform.basis.z.z).normalized()
				var sp := rg.get_node_pos(sid)
				var best_nb := int(nbrs[0])
				var best_dot := -2.0
				for nb_v in nbrs:
					var nb := int(nb_v)
					var np := rg.get_node_pos(nb)
					var dv := Vector2(np.x - sp.x, np.z - sp.z)
					if dv.length_squared() > 0.5:
						var dt := dv.normalized().dot(my_fwd)
						if dt > best_dot:
							best_dot = dt
							best_nb = nb
				_rg_cur_id = sid
				_rg_tgt_id = best_nb
				_rg_next_id = -1
				_use_graph = true
				_rebuild_graph_segment()
				var seg_dir := (_seg_end - _seg_start).normalized()
				_seg_progress = clampf((global_position - _seg_start).dot(seg_dir), 0.0, _seg_len * 0.85)
				_overtake_offset = 0.0
				_curb_offset = 0.0
				_state = State.CRUISE
				return
	_recycle_on_grid()


func _tick_cruise(delta: float, blocked: bool, siren_yield: bool, spd_factor: float, steer_bias: float, is_far: bool) -> void:
	var dist_to_inter := _seg_len - _seg_progress
	var is_rb_target := (not _use_graph) and (_tgt_ix == LENIN_IX and _tgt_iz == OKTYABR_IZ)
	var stop_dist := minf(12.5, _seg_len * 0.25) if _use_graph else (42.0 if is_rb_target else (18.5 if _tgt_ix == LENIN_IX else 13.5))

	var red_stop := false
	if not is_rb_target and dist_to_inter <= stop_dist + 6.0 and dist_to_inter >= stop_dist - 1.5:
		var tlc := _get_traffic_lights()
		if is_instance_valid(tlc) and tlc.has_method("is_red_for_direction"):
			var seg_v := _seg_end - _seg_start
			var check_dir := Vector2(seg_v.x, seg_v.z)
			if check_dir.length_squared() > 0.1:
				var major_inter := true
				if _use_graph and _road_graph != null and _rg_tgt_id != -1:
					major_inter = _road_graph.get_neighbors(_rg_tgt_id).size() >= 4
				if major_inter and bool(tlc.call("is_red_for_direction", check_dir.normalized())):
					red_stop = true

	var cordon_ahead := false
	if _road_graph != null:
		var ahead_pt := global_position + (-global_transform.basis.z) * 16.0
		if _road_graph.is_point_blocked(ahead_pt, 4.0):
			cordon_ahead = true

	var must_stop := blocked or red_stop or cordon_ahead
	# Плавное снижение скорости перед перекрёстком/поворотом, чтобы машина чётко вписывалась в полосу
	var corner_cap := cruise_speed
	if dist_to_inter < stop_dist + 22.0:
		var approach_t := clampf((dist_to_inter - stop_dist) / 22.0, 0.0, 1.0)
		corner_cap = lerpf(minf(cruise_speed, 7.2), cruise_speed, approach_t)
	var desired := 0.0 if (must_stop or siren_yield) else (minf(corner_cap, 6.2) if _deadlock_creep_timer > 0.0 else minf(corner_cap, cruise_speed * spd_factor))
	_set_brake_lights(must_stop or siren_yield or desired < 0.8 or current_speed > desired + 2.5)

	if siren_yield:
		_curb_offset = move_toward(_curb_offset, 3.45, 4.4 * delta)
	elif absf(_overtake_offset) > 0.01 or absf(_curb_offset) > 0.01:
		_overtake_offset = move_toward(_overtake_offset, 0.0, 2.0 * delta)
		_curb_offset = move_toward(_curb_offset, 0.0, 2.0 * delta)

	if blocked and not red_stop and not cordon_ahead:
		_jam_timer += delta
		if not is_far and _jam_timer >= 1.8 and _horn_cooldown <= 0.0:
			_horn_cooldown = randf_range(4.5, 7.5)
			_flash_timer = 0.55
			_play_sfx("car_horn", global_position)
		if not is_far and _jam_timer >= _overtake_patience and dist_to_inter > stop_dist + 20.0 and _seg_progress > 14.0:
			var pop_mgr := get_tree().get_first_node_in_group("city_population")
			if pop_mgr != null and pop_mgr.has_method("is_side_lane_clear"):
				var car_fwd := -global_transform.basis.z
				var side_choice := 0.0
				if bool(pop_mgr.call("is_side_lane_clear", global_position, car_fwd, -3.2, 16.0, 6.5)):
					side_choice = -3.2
				elif bool(pop_mgr.call("is_side_lane_clear", global_position, car_fwd, 2.8, 15.0, 6.0)):
					side_choice = 2.8
				if absf(side_choice) > 0.5:
					_overtake_target_offset = side_choice
					_overtake_phase = 0
					_overtake_timer = 0.0
					_jam_timer = 0.0
					_turn_signal_dir = -1 if side_choice < 0.0 else 1
					_state = State.OVERTAKE
					return
		if _jam_timer >= 4.2:
			_jam_timer = 0.0
			if dist_to_inter <= stop_dist + 24.0:
				_deadlock_creep_timer = 2.6
			else:
				var dist_sq := global_position.distance_squared_to(_get_focus_pos())
				var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
				var off_screen := (cam == null) or (not cam.is_position_in_frustum(global_position + Vector3(0.0, 1.2, 0.0)))
				if (dist_sq > 75.0 * 75.0 and off_screen) or dist_sq > 195.0 * 195.0:
					_recycle_on_grid()
					return
				else:
					_deadlock_creep_timer = 1.8
	else:
		_jam_timer = maxf(0.0, _jam_timer - delta * 2.0)

	if _flash_timer > 0.0:
		_flash_timer -= delta
		var blink_on := fmod(_flash_timer, 0.22) > 0.11
		_set_headlights(blink_on or _flash_timer <= 0.0)

	if is_far or freeze:
		var rate := brake_rate if (must_stop or siren_yield) else accel_rate
		current_speed = move_toward(current_speed, desired, rate * delta)
		_seg_progress += current_speed * delta
		_snap_pose_to_cruise()
	else:
		_advance_progress_from_physics()
		var look_tgt := _compute_lane_lookahead(9.5)
		_drive_physics_toward(look_tgt, desired, steer_bias, delta)

	if not is_far and not must_stop:
		_park_cooldown -= delta
		if _park_cooldown <= 0.0:
			var away_from_ends := _seg_progress > 48.0 and dist_to_inter > 52.0
			var away_from_rb := true
			var gp2 := Vector2(global_position.x, global_position.z)
			for rb in BarnaulMapLayout.ROUNDABOUTS:
				if gp2.distance_to(rb["center"] as Vector2) <= float(rb["radius"]) + 32.0:
					away_from_rb = false
					break
			if away_from_ends and away_from_rb:
				_state = State.PULL_OVER
				return
			else:
				_park_cooldown = 6.0

	if dist_to_inter <= stop_dist and not red_stop:
		_begin_intersection_transition()


func _begin_intersection_transition() -> void:
	if _use_graph and _road_graph != null:
		_begin_graph_intersection()
		return
	var valid_dirs := _valid_dirs_from(_tgt_ix, _tgt_iz, _dir_idx)
	if valid_dirs.is_empty():
		valid_dirs = _valid_dirs_from(_tgt_ix, _tgt_iz, -1)
	if valid_dirs.is_empty():
		_recycle_on_grid()
		return

	var chosen_dir: int = valid_dirs[0]
	var straight_dir := _dir_idx
	var right_dir := posmod(_dir_idx + 1, 4)
	var left_dir := posmod(_dir_idx + 3, 4)
	var roll := randf()
	if straight_dir in valid_dirs and roll < 0.50:
		chosen_dir = straight_dir
	elif right_dir in valid_dirs and roll < 0.78:
		chosen_dir = right_dir
	elif left_dir in valid_dirs:
		chosen_dir = left_dir
	else:
		chosen_dir = valid_dirs[randi() % valid_dirs.size()]

	var nd: Vector2i = DIRS[chosen_dir]
	_next_dir_idx = chosen_dir
	_next_ix = _tgt_ix + nd.x
	_next_iz = _tgt_iz + nd.y

	if _tgt_ix == LENIN_IX and _tgt_iz == OKTYABR_IZ:
		var center := Vector3(0.0, 0.05, -200.0)
		var entry_vec := global_position - center
		entry_vec.y = 0.0
		_rb_entry_radius = clampf(entry_vec.length(), 30.0, 48.0)
		_rb_start_angle = atan2(entry_vec.z, entry_vec.x)
		var exit_pt := _lane_point_leaving(_tgt_ix, _tgt_iz, chosen_dir, ROUNDABOUT_RADIUS + 4.0)
		var exit_vec := exit_pt - center
		exit_vec.y = 0.0
		_rb_exit_radius = clampf(exit_vec.length(), 30.0, 48.0)
		var exit_angle := atan2(exit_vec.z, exit_vec.x)
		var sweep := fposmod(_rb_start_angle - exit_angle, TAU)
		if sweep < 0.35:
			sweep += TAU
		_rb_sweep = -sweep
		_rb_arc_len = maxf(absf(_rb_sweep) * ROUNDABOUT_RADIUS, 18.0)
		_rb_t = 0.0
		_state = State.ROUNDABOUT
		return

	if chosen_dir == _dir_idx:
		_cur_ix = _tgt_ix
		_cur_iz = _tgt_iz
		_tgt_ix = _next_ix
		_tgt_iz = _next_iz
		var cur_pos := global_position
		_rebuild_straight_segment()
		var seg_dir := (_seg_end - _seg_start).normalized()
		var right := Vector3(-seg_dir.z, 0.0, seg_dir.x)
		var rel := cur_pos - _seg_start
		_seg_progress = clampf(rel.dot(seg_dir), -32.0, _seg_len * 0.5)
		_overtake_offset = clampf(rel.dot(right) - _curb_offset, -12.0, 12.0)
		_state = State.CRUISE
		return

	var exit_dist := 18.5 if _tgt_ix == LENIN_IX else 13.5
	_turn_p0 = global_position
	_turn_p2 = _lane_point_leaving(_tgt_ix, _tgt_iz, chosen_dir, exit_dist)
	var in_d: Vector2i = DIRS[_dir_idx]
	var out_d: Vector2i = DIRS[chosen_dir]
	if in_d == -out_d:
		_turn_p1 = (_turn_p0 + _turn_p2) * 0.5 + Vector3(float(in_d.x), 0.0, float(in_d.y)) * 12.0
		_turn_p1.y = 0.05
	elif in_d.x == 0:
		_turn_p1 = Vector3(_turn_p0.x, 0.05, _turn_p2.z)
	else:
		_turn_p1 = Vector3(_turn_p2.x, 0.05, _turn_p0.z)

	_turn_len = maxf((_turn_p0.distance_to(_turn_p1) + _turn_p1.distance_to(_turn_p2)) * 0.85, 8.0)
	_turn_t = 0.0
	_state = State.TURN


func _tick_turn(delta: float, blocked: bool, is_far: bool) -> void:
	if blocked:
		_turn_jam_timer += delta
		if _turn_jam_timer >= 2.2:
			_turn_jam_timer = 0.0
			_deadlock_creep_timer = 2.4
			blocked = false
	else:
		_turn_jam_timer = 0.0
	var target_speed := 0.0 if blocked else minf(cruise_speed, 6.8)
	_set_brake_lights(blocked)

	if is_far or freeze:
		var rate := brake_rate if blocked else accel_rate
		current_speed = move_toward(current_speed, target_speed, rate * delta)
		_turn_t += (current_speed * delta) / _turn_len
		var t := clampf(_turn_t, 0.0, 1.0)
		var omt := 1.0 - t
		var pos := omt * omt * _turn_p0 + 2.0 * omt * t * _turn_p1 + t * t * _turn_p2
		var tangent := 2.0 * omt * (_turn_p1 - _turn_p0) + 2.0 * t * (_turn_p2 - _turn_p1)
		tangent.y = 0.0
		global_position = Vector3(pos.x, lerpf(_turn_p0.y, _turn_p2.y, t), pos.z)
		if tangent.length_squared() > 0.001:
			var fwd := tangent.normalized()
			rotation.y = lerp_angle(rotation.y, atan2(-fwd.x, -fwd.z), minf(1.0, 12.0 * delta))
		var steer_sign := _rg_turn_steer if _use_graph else (1.0 if posmod(_next_dir_idx - _dir_idx, 4) == 3 else -1.0)
		_set_front_steer(steer_sign * 0.32, delta)
	else:
		var look_t := clampf(_turn_t + minf(0.45, 7.5 / maxf(_turn_len, 4.0)), 0.0, 1.0)
		var omt := 1.0 - look_t
		var look_pos := omt * omt * _turn_p0 + 2.0 * omt * look_t * _turn_p1 + look_t * look_t * _turn_p2
		_drive_physics_toward(look_pos, target_speed, 0.0, delta)
		_turn_t += (maxf(0.5, current_speed) * delta) / maxf(_turn_len, 4.0)
		if global_position.distance_squared_to(_turn_p2) < 3.5 * 3.5:
			_turn_t = 1.0

	if _turn_t >= 1.0:
		_finish_turn_into_cruise()


func _begin_graph_intersection() -> void:
	var nbrs := _road_graph.get_neighbors(_rg_tgt_id)
	if nbrs.is_empty():
		_recycle_on_grid()
		return
	var tgt_pos := _road_graph.get_node_pos(_rg_tgt_id)
	var in_dir := Vector3(_seg_end.x - _seg_start.x, 0.0, _seg_end.z - _seg_start.z)
	in_dir = in_dir.normalized() if in_dir.length_squared() > 0.01 else Vector3.FORWARD

	var forward_opts: Array[int] = []
	var turn_opts: Array[int] = []
	var fallback_opts: Array[int] = []
	for nb_v in nbrs:
		var nb := int(nb_v)
		var np := _road_graph.get_node_pos(nb)
		var mid := tgt_pos.lerp(np, 0.5)
		if _road_graph.is_point_blocked(mid, 4.0):
			continue
		if nb == _rg_cur_id:
			fallback_opts.append(nb)
			continue
		var out_v := Vector3(np.x - tgt_pos.x, 0.0, np.z - tgt_pos.z)
		if out_v.length_squared() < 1.0:
			continue
		var dot_f := in_dir.dot(out_v.normalized())
		if dot_f > 0.65:
			forward_opts.append(nb)
		else:
			turn_opts.append(nb)

	var chosen := -1
	if not forward_opts.is_empty() and (turn_opts.is_empty() or randf() < 0.56):
		chosen = forward_opts[randi() % forward_opts.size()]
	elif not turn_opts.is_empty():
		chosen = turn_opts[randi() % turn_opts.size()]
	elif not forward_opts.is_empty():
		chosen = forward_opts[randi() % forward_opts.size()]
	elif not fallback_opts.is_empty():
		chosen = fallback_opts[0]
	else:
		_recycle_on_grid()
		return

	_rg_next_id = chosen
	var next_pos := _road_graph.get_node_pos(chosen)
	var out_vec := Vector3(next_pos.x - tgt_pos.x, 0.0, next_pos.z - tgt_pos.z)
	var out_dir := out_vec.normalized() if out_vec.length_squared() > 0.1 else in_dir
	var dot_turn := in_dir.dot(out_dir)

	if dot_turn > 0.84:
		var cur_pos := global_position
		_rg_cur_id = _rg_tgt_id
		_rg_tgt_id = _rg_next_id
		_rebuild_graph_segment()
		var seg_dir := (_seg_end - _seg_start).normalized()
		var right := Vector3(-seg_dir.z, 0.0, seg_dir.x)
		var rel := cur_pos - _seg_start
		_seg_progress = clampf(rel.dot(seg_dir), -18.0, _seg_len * 0.45)
		_overtake_offset = clampf(rel.dot(right) - _curb_offset, -10.0, 10.0)
		_state = State.CRUISE
		return

	var out_right := Vector3(-out_dir.z, 0.0, out_dir.x)
	var out_lane_off := _road_graph.get_lane_offset_for_segment(tgt_pos, next_pos, LANE_OFFSET_STD)
	var exit_d := minf(12.0, out_vec.length() * 0.35)
	_turn_p0 = global_position
	_turn_p2 = tgt_pos + out_dir * exit_d + out_right * out_lane_off
	_turn_p2.y = next_pos.y if absf(next_pos.y - tgt_pos.y) < 0.2 else lerpf(tgt_pos.y, next_pos.y, 0.25)
	var cross_y := in_dir.cross(out_dir).y
	_rg_turn_steer = 1.0 if cross_y > 0.0 else -1.0
	_turn_signal_dir = -1 if cross_y > 0.0 else 1
	if dot_turn < -0.5:
		_turn_p1 = (_turn_p0 + _turn_p2) * 0.5 + in_dir * 10.0
	else:
		_turn_p1 = tgt_pos + (in_dir * 2.5) + (Vector3(-in_dir.z, 0.0, in_dir.x) * out_lane_off * 0.5)
	_turn_p1.y = (_turn_p0.y + _turn_p2.y) * 0.5
	_turn_len = maxf((_turn_p0.distance_to(_turn_p1) + _turn_p1.distance_to(_turn_p2)) * 0.85, 6.5)
	_turn_t = 0.0
	_state = State.TURN


func _rebuild_graph_segment() -> void:
	var a := _road_graph.get_node_pos(_rg_cur_id)
	var b := _road_graph.get_node_pos(_rg_tgt_id)
	var seg := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var d := seg.normalized() if seg.length_squared() > 0.01 else Vector3.FORWARD
	var right := Vector3(-d.z, 0.0, d.x)
	var off := _road_graph.get_lane_offset_for_segment(a, b, LANE_OFFSET_STD)
	_seg_start = Vector3(a.x + right.x * off, a.y, a.z + right.z * off)
	_seg_end = Vector3(b.x + right.x * off, b.y, b.z + right.z * off)
	_seg_len = maxf(Vector2(_seg_end.x - _seg_start.x, _seg_end.z - _seg_start.z).length(), 8.0)


func _tick_roundabout(delta: float, blocked: bool, is_far: bool) -> void:
	var target_speed := 0.0 if blocked else minf(cruise_speed, 9.2)
	_set_brake_lights(blocked)

	if is_far or freeze:
		var rate := brake_rate if blocked else accel_rate
		current_speed = move_toward(current_speed, target_speed, rate * delta)
		_rb_t += (current_speed * delta) / _rb_arc_len
		var t := clampf(_rb_t, 0.0, 1.0)
		var ang := _rb_start_angle + _rb_sweep * t
		var r := ROUNDABOUT_RADIUS
		if t < 0.25:
			r = lerpf(_rb_entry_radius, ROUNDABOUT_RADIUS, smoothstep(0.0, 0.25, t))
		elif t > 0.75:
			r = lerpf(ROUNDABOUT_RADIUS, _rb_exit_radius, smoothstep(0.75, 1.0, t))
		global_position = Vector3(cos(ang) * r, 0.05, -200.0 + sin(ang) * r)
		var tx := -sin(ang) * signf(_rb_sweep)
		var tz := cos(ang) * signf(_rb_sweep)
		rotation.y = lerp_angle(rotation.y, atan2(-tx, -tz), minf(1.0, 10.0 * delta))
		_set_front_steer(0.20, delta)
	else:
		var look_t := clampf(_rb_t + 0.16, 0.0, 1.0)
		var ang := _rb_start_angle + _rb_sweep * look_t
		var look_p := Vector3(cos(ang) * ROUNDABOUT_RADIUS, 0.05, -200.0 + sin(ang) * ROUNDABOUT_RADIUS)
		_drive_physics_toward(look_p, target_speed, 0.0, delta)
		_rb_t += (maxf(0.5, current_speed) * delta) / _rb_arc_len

	if _rb_t >= 1.0:
		_finish_turn_into_cruise()


func _finish_turn_into_cruise() -> void:
	var cur_pos := global_position
	if _use_graph and _road_graph != null:
		_rg_cur_id = _rg_tgt_id
		_rg_tgt_id = _rg_next_id
		_rebuild_graph_segment()
	else:
		_cur_ix = _tgt_ix
		_cur_iz = _tgt_iz
		_dir_idx = _next_dir_idx
		_tgt_ix = _next_ix
		_tgt_iz = _next_iz
		_rebuild_straight_segment()
	var seg_dir := (_seg_end - _seg_start).normalized()
	var right := Vector3(-seg_dir.z, 0.0, seg_dir.x)
	var rel := cur_pos - _seg_start
	_seg_progress = clampf(rel.dot(seg_dir), -24.0, _seg_len * 0.5)
	_overtake_offset = clampf(rel.dot(right) - _curb_offset, -12.0, 12.0)
	_turn_signal_dir = 0
	_state = State.CRUISE


func _tick_pull_over(delta: float, blocked: bool, is_far: bool) -> void:
	var target_speed := 0.0 if (blocked or _curb_offset > 1.85) else 4.2
	_curb_offset = move_toward(_curb_offset, 2.2, 1.35 * delta)
	_set_brake_lights(true)
	if is_far or freeze:
		current_speed = move_toward(current_speed, target_speed, brake_rate * 0.65 * delta)
		_seg_progress += current_speed * delta
		_snap_pose_to_cruise()
		_set_front_steer(-0.18 if _curb_offset < 1.9 else 0.0, delta)
	else:
		_advance_progress_from_physics()
		_drive_physics_toward(_compute_lane_lookahead(7.5), target_speed, 0.0, delta)

	if _curb_offset >= 2.15 and current_speed <= 0.35:
		current_speed = 0.0
		if not freeze:
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
		_state = State.PARKED
		_park_duration = randf_range(10.0, 16.0)
		_park_timer = 0.0
		_set_headlights(false)
		_set_brake_lights(false)
		_spawn_sidewalk_driver()


func _tick_parked(delta: float, is_far: bool) -> void:
	_park_timer += delta
	if not freeze and _grounded_wheels > 0:
		linear_velocity.x = move_toward(linear_velocity.x, 0.0, 16.0 * delta)
		linear_velocity.z = move_toward(linear_velocity.z, 0.0, 16.0 * delta)
		current_speed = 0.0
	if is_instance_valid(_driver_walker):
		var half := _park_duration * 0.5
		var walk_dist := 9.0
		var phase_p := clampf(_park_timer / maxf(half - 0.8, 1.0), 0.0, 1.0) if _park_timer < half else clampf(1.0 - (_park_timer - half) / maxf(half - 0.8, 1.0), 0.0, 1.0)
		var walking_out := _park_timer < half
		_driver_walker.global_position = _driver_walk_anchor + _driver_walk_dir * (phase_p * walk_dist)
		var face_dir := _driver_walk_dir if walking_out else -_driver_walk_dir
		_driver_walker.rotation.y = atan2(face_dir.x, face_dir.z)
		_driver_walker.visible = not is_far

	if _park_timer >= _park_duration:
		_despawn_sidewalk_driver()
		_set_headlights(true)
		_park_cooldown = randf_range(30.0, 58.0)
		_state = State.PULL_OUT


func _tick_pull_out(delta: float, blocked: bool, is_far: bool) -> void:
	var target_speed := 0.0 if blocked else 5.5
	_curb_offset = move_toward(_curb_offset, 0.0, 1.45 * delta)
	_set_brake_lights(blocked)
	if is_far or freeze:
		current_speed = move_toward(current_speed, target_speed, accel_rate * delta)
		_seg_progress += current_speed * delta
		_snap_pose_to_cruise()
		_set_front_steer(0.18 if _curb_offset > 0.25 else 0.0, delta)
	else:
		_advance_progress_from_physics()
		_drive_physics_toward(_compute_lane_lookahead(8.5), target_speed, 0.0, delta)

	if _curb_offset <= 0.05:
		_curb_offset = 0.0
		_state = State.CRUISE


func _spawn_sidewalk_driver() -> void:
	_despawn_sidewalk_driver()
	if is_instance_valid(_driver_seat_root):
		_driver_seat_root.visible = false
	if not ResourceLoader.exists(PATH_HUMANOID_GLB):
		return
	var packed := load(PATH_HUMANOID_GLB) as PackedScene
	if packed == null:
		return
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return

	_driver_walker = Node3D.new()
	_driver_walker.name = "SidewalkDriver_%d" % get_instance_id()
	_driver_walker.add_child(inst)
	_tint_humanoid(inst, _driver_clothes_col)

	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	_driver_walk_anchor = global_position + right * 2.15 + Vector3(0.0, 0.14, 0.0)
	_driver_walk_dir = fwd

	var parent_node := get_parent() if get_parent() != null else self
	parent_node.add_child(_driver_walker)
	_driver_walker.global_position = _driver_walk_anchor

	_driver_walk_anim = _find_animation_player(inst)
	if _driver_walk_anim != null:
		_play_matching_anim(_driver_walk_anim, ["Walk", "walk", "Walk_Loop", "Idle"])


func _despawn_sidewalk_driver() -> void:
	if is_instance_valid(_driver_walker):
		_driver_walker.queue_free()
	_driver_walker = null
	_driver_walk_anim = null
	if is_instance_valid(_driver_seat_root):
		var dist_sq := global_position.distance_squared_to(_get_focus_pos())
		_driver_seat_root.visible = (not _far_mode) and (dist_sq <= DRIVER_CULL_DIST_SQ)


func _set_front_steer(angle_rad: float, delta: float) -> void:
	for fw in _front_wheels:
		if is_instance_valid(fw):
			fw.rotation.y = move_toward(fw.rotation.y, angle_rad, 3.0 * delta)


func _rebuild_straight_segment() -> void:
	var sx := NS_STREETS[_cur_ix]
	var sz := EW_STREETS[_cur_iz]
	var tx := NS_STREETS[_tgt_ix]
	var tz := EW_STREETS[_tgt_iz]
	var d: Vector2i = DIRS[_dir_idx]

	if d.x == 0:
		var off := LANE_OFFSET_LENIN if _cur_ix == LENIN_IX else LANE_OFFSET_STD
		var lane_x := sx + (off if d.y < 0 else -off)
		_seg_start = Vector3(lane_x, 0.05, sz)
		_seg_end = Vector3(lane_x, 0.05, tz)
	else:
		var lane_z := sz + (LANE_OFFSET_STD if d.x > 0 else -LANE_OFFSET_STD)
		_seg_start = Vector3(sx, 0.05, lane_z)
		_seg_end = Vector3(tx, 0.05, lane_z)

	_seg_len = maxf(_seg_start.distance_to(_seg_end), 10.0)


func _lane_point_leaving(ix: int, iz: int, dir_idx: int, dist_out: float) -> Vector3:
	var sx := NS_STREETS[ix]
	var sz := EW_STREETS[iz]
	var d: Vector2i = DIRS[dir_idx]
	if d.x == 0:
		var off := LANE_OFFSET_LENIN if ix == LENIN_IX else LANE_OFFSET_STD
		var lane_x := sx + (off if d.y < 0 else -off)
		return Vector3(lane_x, 0.05, sz + float(d.y) * dist_out)
	else:
		var lane_z := sz + (LANE_OFFSET_STD if d.x > 0 else -LANE_OFFSET_STD)
		return Vector3(sx + float(d.x) * dist_out, 0.05, lane_z)


func _snap_pose_to_cruise() -> void:
	var seg_v := _seg_end - _seg_start
	var flat_seg := Vector3(seg_v.x, 0.0, seg_v.z)
	var seg_dir := flat_seg.normalized() if flat_seg.length_squared() > 0.001 else Vector3.FORWARD
	var right := Vector3(-seg_dir.z, 0.0, seg_dir.x)
	var frac := clampf(_seg_progress / maxf(_seg_len, 1.0), 0.0, 1.0)
	var y_val := lerpf(_seg_start.y, _seg_end.y, frac)
	var pos := _seg_start + seg_dir * _seg_progress + right * (_curb_offset + _overtake_offset)
	global_position = Vector3(pos.x, y_val, pos.z)
	rotation = Vector3(0.0, atan2(-seg_dir.x, -seg_dir.z), 0.0)


static func is_valid_grid_node(ix: int, iz: int) -> bool:
	if ix < 0 or ix >= NS_STREETS.size() or iz < 0 or iz >= EW_STREETS.size():
		return false
	if iz == 5 and (ix == 0 or ix == 4):
		return false
	return true


func _is_valid_node(ix: int, iz: int) -> bool:
	return is_valid_grid_node(ix, iz)


func _valid_dirs_from(ix: int, iz: int, incoming_dir: int) -> Array[int]:
	var opp := posmod(incoming_dir + 2, 4) if incoming_dir >= 0 else -1
	var out: Array[int] = []
	for di in range(4):
		if di == opp:
			continue
		var d: Vector2i = DIRS[di]
		if _is_valid_node(ix + d.x, iz + d.y):
			out.append(di)
	return out


func _recycle_on_grid() -> void:
	_reset_state_for_recycle()
	var focus := _get_focus_pos()
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var rg := _resolve_road_graph()
	if rg != null and rg.get_node_count() >= 10:
		var best_nid := -1
		var best_score := -1.0
		for _attempt in range(30):
			var rp := rg.get_random_road_point_annulus(focus, 95.0, 245.0)
			var cand := rg.get_nearest_node_id(rp)
			if cand == -1 or rg.get_neighbors(cand).is_empty():
				continue
			var p := rg.get_node_pos(cand)
			var near_rb := false
			for rb in BarnaulMapLayout.ROUNDABOUTS:
				if Vector2(p.x, p.z).distance_to(rb["center"] as Vector2) < float(rb["radius"]) + 16.0:
					near_rb = true
					break
			if near_rb:
				continue
			var d_sq := p.distance_squared_to(focus)
			if d_sq < 95.0 * 95.0 or d_sq > 265.0 * 265.0:
				continue
			var off_screen := (cam == null) or (not cam.is_position_in_frustum(p + Vector3(0, 1.2, 0)))
			var score := (80000.0 if off_screen else 0.0) - absf(sqrt(d_sq) - 165.0) * 150.0
			if score > best_score:
				best_score = score
				best_nid = cand
		if best_nid != -1:
			if is_instance_valid(_visual_root):
				_paint_color = _pick_realistic_paint_color()
				_tint_body(_visual_root, _paint_color)
			setup_on_road_graph(rg, best_nid, -1, randf_range(0.15, 0.65))
			return
	var best_ix := 1
	var best_iz := 1
	var best_score := -1.0
	for _attempt in range(16):
		var cix := randi() % NS_STREETS.size()
		var ciz := randi() % EW_STREETS.size()
		if not _is_valid_node(cix, ciz):
			continue
		if cix == LENIN_IX and ciz == OKTYABR_IZ:
			continue
		var p := Vector3(NS_STREETS[cix], 1.2, EW_STREETS[ciz])
		var d_sq := p.distance_squared_to(focus)
		var off_screen := (cam == null) or (not cam.is_position_in_frustum(p))
		if not off_screen and d_sq < 200.0 * 200.0:
			continue
		var score := d_sq + (50000.0 if off_screen else 0.0)
		if score > best_score:
			best_score = score
			best_ix = cix
			best_iz = ciz
	var opts := _valid_dirs_from(best_ix, best_iz, -1)
	var chosen_dir := opts[randi() % opts.size()] if not opts.is_empty() else 2
	if is_instance_valid(_visual_root):
		_tint_body(_visual_root, _pick_realistic_paint_color())
	setup_on_grid(best_ix, best_iz, chosen_dir, randf_range(0.2, 0.6))


func _on_body_entered(body: Node) -> void:
	if is_stopped_broken or _spawn_grace_timer > 0.0 or _impact_cooldown > 0.0:
		return
	var other_vel := Vector3.ZERO
	var is_veh := false
	if body is CarBase:
		other_vel = (body as CarBase).linear_velocity
		is_veh = true
	elif body is TrafficCar:
		other_vel = (body as TrafficCar).linear_velocity
		is_veh = true
	else:
		other_vel = Vector3.ZERO

	var rel_vel := _prev_vel - other_vel
	var rel_spd := rel_vel.length()
	if is_veh and rel_spd > 6.5:
		_impact_cooldown = 0.9
		_state = State.CRASHED_RECOVERY
		_crash_recovery_timer = randf_range(1.6, 2.5)
		if _horn_cooldown <= 0.0:
			_horn_cooldown = 3.0
			_play_sfx("car_horn", global_position)
		if rel_spd > 13.0:
			take_damage(minf(45.0, (rel_spd - 13.0) * 1.5), global_position, -rel_vel.normalized(), false)
	elif not is_veh and rel_spd > 11.0:
		_impact_cooldown = 0.8
		_state = State.CRASHED_RECOVERY
		_crash_recovery_timer = 1.4
		take_damage(minf(30.0, (rel_spd - 11.0) * 1.2), global_position, -rel_vel.normalized(), false)


func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO, lethal_allowed: bool = true) -> bool:
	if is_stopped_broken or amount <= 0.0:
		return false
	var vel := linear_velocity if not freeze else (-global_basis.z * current_speed)
	if _damage != null and (not hit_dir.is_zero_approx() or not from_pos.is_zero_approx()):
		_damage.hit(amount, from_pos, hit_dir, vel)
	var min_floor := 0.0 if lethal_allowed else 90.0
	var next_hp := maxf(min_floor, hp - amount)
	if not lethal_allowed and hp < min_floor:
		next_hp = hp
	hp = next_hp
	if lethal_allowed and hp <= 0.0:
		is_stopped_broken = true
		if _damage != null:
			_damage.burst(vel)
		_broken_timer = BROKEN_RESPAWN_DELAY
		_despawn_sidewalk_driver()
		_set_headlights(false)
		_set_brake_lights(false)
		_tint_body(_visual_root, Color(0.12, 0.12, 0.12))
		var vfx := VfxManager.get_or_create(get_tree())
		if vfx != null:
			vfx.spawn_explosion(global_position + Vector3(0, 0.8, 0))
		return true
	return false


func _exit_tree() -> void:
	if is_instance_valid(_driver_walker):
		_driver_walker.queue_free()


func _on_crime_committed(sev: int, pos: Vector3, _desc: String) -> void:
	if is_stopped_broken or GameManager.in_cutscene or not _has_driver_inside:
		return
	if sev < 2 or _state == State.PARKED or _state == State.PANIC_FLEE:
		return
	if global_position.distance_squared_to(pos) > 26.0 * 26.0:
		return
	if randf() < 0.72:
		_state = State.PANIC_FLEE
		_panic_timer = randf_range(5.5, 8.5)
		_play_sfx("car_horn", global_position)
	else:
		current_speed = 0.0
		_has_driver_inside = false
		if is_instance_valid(_driver_seat_root):
			_driver_seat_root.visible = false
		_state = State.PARKED
		_park_timer = 25.0
		_spawn_panic_driver_ped(pos)


func _tick_overtake(delta: float, blocked: bool, is_far: bool) -> void:
	var dist_to_inter := _seg_len - _seg_progress
	var stop_dist := 18.5 if _tgt_ix == LENIN_IX else 13.5
	if dist_to_inter <= stop_dist + 8.0:
		_overtake_phase = 2

	var target_spd := minf(cruise_speed * 0.95, 12.0)
	if blocked and _overtake_phase == 1:
		target_spd = 0.0
	_set_brake_lights(target_spd <= 0.1)

	if _overtake_phase == 0:
		_turn_signal_dir = -1 if _overtake_target_offset < 0.0 else 1
		_overtake_offset = move_toward(_overtake_offset, _overtake_target_offset, 2.8 * delta)
		if absf(_overtake_offset - _overtake_target_offset) < 0.12:
			_overtake_phase = 1
			_overtake_timer = 0.0
			_turn_signal_dir = 0
	elif _overtake_phase == 1:
		_overtake_timer += maxf(1.0, current_speed) * delta
		if _overtake_timer >= 17.5:
			_overtake_phase = 2
	else:
		_turn_signal_dir = 1 if _overtake_offset < 0.0 else -1
		_overtake_offset = move_toward(_overtake_offset, 0.0, 2.6 * delta)
		if absf(_overtake_offset) < 0.10:
			_overtake_offset = 0.0
			_turn_signal_dir = 0
			_state = State.CRUISE

	if is_far or freeze:
		current_speed = move_toward(current_speed, target_spd, (brake_rate if target_spd <= 0.1 else accel_rate) * delta)
		_seg_progress += current_speed * delta
		_snap_pose_to_cruise()
	else:
		_advance_progress_from_physics()
		_drive_physics_toward(_compute_lane_lookahead(9.5), target_spd, 0.0, delta)

	if dist_to_inter <= stop_dist:
		_overtake_offset = 0.0
		_turn_signal_dir = 0
		_begin_intersection_transition()


func _tick_panic_flee(delta: float, blocked: bool, is_far: bool) -> void:
	_panic_timer -= delta
	var dist_to_inter := _seg_len - _seg_progress
	var is_rb_target := (_tgt_ix == LENIN_IX and _tgt_iz == OKTYABR_IZ)
	var stop_dist := 42.0 if is_rb_target else (18.5 if _tgt_ix == LENIN_IX else 13.5)

	var panic_spd := 0.0 if blocked else cruise_speed * 1.52
	_set_brake_lights(blocked)
	_overtake_offset = move_toward(_overtake_offset, 0.0, 3.0 * delta)
	_curb_offset = move_toward(_curb_offset, 0.0, 3.0 * delta)
	if is_far or freeze:
		current_speed = move_toward(current_speed, panic_spd, (brake_rate if blocked else accel_rate * 1.75) * delta)
		_seg_progress += current_speed * delta
		_snap_pose_to_cruise()
	else:
		_advance_progress_from_physics()
		_drive_physics_toward(_compute_lane_lookahead(10.5), panic_spd, 0.0, delta)

	if _panic_timer <= 0.0:
		_state = State.CRUISE
		return
	if dist_to_inter <= stop_dist:
		_begin_intersection_transition()


func _update_visual_suspension_and_signals(delta: float) -> void:
	var dt := maxf(delta, 0.001)
	if is_instance_valid(_visual_root) and freeze:
		var long_acc := clampf((current_speed - _prev_speed) / dt, -16.0, 12.0)
		var yaw_rate := clampf(angle_difference(_prev_yaw, rotation.y) / dt, -2.5, 2.5)
		_prev_speed = current_speed
		_prev_yaw = rotation.y
		var target_pitch := clampf(-long_acc * 0.0042, -0.055, 0.065)
		var target_roll := clampf(yaw_rate * clampf(current_speed / 12.0, 0.0, 1.4) * 0.048, -0.075, 0.075)
		_vis_pitch = lerpf(_vis_pitch, target_pitch, clampf(9.0 * dt, 0.0, 1.0))
		_vis_roll = lerpf(_vis_roll, target_roll, clampf(9.0 * dt, 0.0, 1.0))
		_visual_root.rotation.x = _vis_pitch
		_visual_root.rotation.z = _vis_roll
	elif is_instance_valid(_visual_root):
		_visual_root.rotation.x = lerpf(_visual_root.rotation.x, 0.0, clampf(8.0 * dt, 0.0, 1.0))
		_visual_root.rotation.z = lerpf(_visual_root.rotation.z, 0.0, clampf(8.0 * dt, 0.0, 1.0))

	var sig := _turn_signal_dir
	if is_stopped_broken or _state == State.CRASHED_RECOVERY:
		sig = 2
	elif _state == State.PULL_OVER:
		sig = 1
	elif _state == State.PULL_OUT:
		sig = -1
	elif _state == State.TURN and sig == 0:
		var rel_dir := posmod(_next_dir_idx - _dir_idx, 4)
		sig = 1 if rel_dir == 1 else (-1 if rel_dir == 3 else 0)
	elif _state == State.CRUISE:
		sig = 0

	_turn_blink_t += dt
	var blink_on := fmod(_turn_blink_t, 0.56) < 0.28
	if _turn_left_mat != null:
		var l_on := blink_on and (sig == -1 or sig == 2)
		_turn_left_mat.emission_enabled = l_on
		_turn_left_mat.albedo_color = Color(1.0, 0.62, 0.08) if l_on else Color(0.45, 0.25, 0.04)
	if _turn_right_mat != null:
		var r_on := blink_on and (sig == 1 or sig == 2)
		_turn_right_mat.emission_enabled = r_on
		_turn_right_mat.albedo_color = Color(1.0, 0.62, 0.08) if r_on else Color(0.45, 0.25, 0.04)


func can_be_hijacked() -> bool:
	return not is_stopped_broken and current_speed <= 9.5


func convert_to_drivable_car() -> CarBase:
	var scene_path: String = CAR_SCENE_BY_KEY.get(_model_key, CAR_SCENE_BY_KEY["sedan"])
	if not ResourceLoader.exists(scene_path):
		return null
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return null
	var new_car := packed.instantiate() as CarBase
	if new_car == null:
		return null

	new_car.default_paint_color = _paint_color
	new_car.is_player_home_car = false
	var target_parent: Node = get_parent() if get_parent() != null else get_tree().current_scene
	if target_parent == null:
		new_car.queue_free()
		return null
	target_parent.add_child(new_car)

	var spawn_pos := global_position + Vector3(0.0, 0.14, 0.0)
	var spawn_yaw := rotation.y + PI
	new_car.global_position = spawn_pos
	new_car.rotation = Vector3(0.0, spawn_yaw, 0.0)
	var carry_vel := linear_velocity if not freeze else (-global_transform.basis.z * current_speed)
	new_car.linear_velocity = carry_vel * 0.55
	new_car._apply_paint_color(_paint_color)
	if _damage != null and new_car._damage != null:
		_damage.transfer_to(new_car._damage)
		new_car.hp = new_car.max_hp * clampf(hp / maxf(1.0, max_hp), 0.15, 1.0)

	if _has_driver_inside and _state != State.PARKED:
		_spawn_panic_driver_ped(spawn_pos)
		GameManager.add_wanted_heat(24.0, 1, spawn_pos, "Угон автомобиля")
	else:
		GameManager.add_wanted_heat(14.0, 1, spawn_pos, "Угон припаркованного авто")

	_recycle_on_grid()
	return new_car


func _spawn_panic_driver_ped(danger_origin: Vector3) -> void:
	if not ResourceLoader.exists(PEDESTRIAN_SCENE_PATH):
		return
	var packed := load(PEDESTRIAN_SCENE_PATH) as PackedScene
	if packed == null:
		return
	var ped := packed.instantiate() as Node3D
	if ped == null:
		return
	var target_parent: Node = get_parent() if get_parent() != null else get_tree().current_scene
	if target_parent == null:
		ped.queue_free()
		return
	target_parent.add_child(ped)
	_tint_humanoid(ped, _driver_clothes_col)
	var left_out := -global_transform.basis.x * 1.9
	ped.global_position = global_position + left_out + Vector3(0.0, 0.1, 0.0)
	if ped.has_method("notify_danger"):
		ped.call("notify_danger", danger_origin)


func _play_sfx(sfx_name: String, pos: Vector3) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm == null:
		return
	if pos != Vector3.ZERO and vm.has_method("play_sfx_3d"):
		vm.call("play_sfx_3d", sfx_name, pos)
	elif vm.has_method("play_sfx"):
		vm.call("play_sfx", sfx_name)
