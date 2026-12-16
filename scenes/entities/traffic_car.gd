class_name TrafficCar
extends RigidBody3D
## Автономный физический трафик на дорожной сетке Барнаула (координатор визуала, навигации, физики и стейтов ИИ).

const TrafficVisualRigScript := preload("res://scripts/vehicles/traffic_visual_rig.gd")
const TrafficNavigationScript := preload("res://scripts/vehicles/traffic_navigation.gd")
const TrafficPhysicsDriverScript := preload("res://scripts/vehicles/traffic_physics_driver.gd")
const TrafficAIStatesScript := preload("res://scripts/vehicles/traffic_ai_states.gd")
const DamageSystem := preload("res://scripts/vehicle_damage_system.gd")

const NS_STREETS: Array[float] = [-560.0, -240.0, 0.0, 320.0, 560.0]
const EW_STREETS: Array[float] = [-620.0, -420.0, -200.0, 60.0, 320.0, 520.0]
const LENIN_IX: int = 2
const OKTYABR_IZ: int = 2
const ROUNDABOUT_RADIUS: float = 38.0
const LANE_OFFSET_STD: float = 3.2
const LANE_OFFSET_LENIN: float = 10.0
const BROKEN_RESPAWN_DELAY: float = 10.0
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

enum State { CRUISE, TURN, ROUNDABOUT, PULL_OVER, PARKED, PULL_OUT, OVERTAKE, PANIC_FLEE, CRASHED_RECOVERY }

const CAR_SCENE_BY_KEY := {
	"2109": "res://scenes/entities/car_2109.tscn",
	"sedan": "res://scenes/entities/car_sedan.tscn",
	"suv": "res://scenes/entities/car_suv.tscn",
	"gazelle": "res://scenes/entities/car_gazelle.tscn",
}
const PEDESTRIAN_SCENE_PATH := "res://scenes/entities/npc_pedestrian.tscn"

@export var cruise_speed: float = 13.5
@export var accel_rate: float = 7.0
@export var brake_rate: float = 18.0
@export var model_yaw_offset_deg: float = 0.0

var current_speed: float = 0.0
var hp: float = 520.0
var max_hp: float = 520.0
var is_stopped_broken: bool = false

var _state: int = State.CRUISE
var _damage: DamageSystem
var _wheel_radius: float = 0.34
var _wheels: Array[Node3D] = []
var _front_wheels: Array[Node3D] = []
var _wheel_rays: Array[RayCast3D] = []
var _wheel_offsets: Array[Vector3] = []
var _prev_wheel_comp: Array[float] = [0.12, 0.12, 0.12, 0.12]
var _grounded_wheels: int = 4

var _model_key: String = "sedan"
var _paint_color: Color = Color(0.86, 0.87, 0.89)
var _driver_clothes_col: Color = Color(0.25, 0.35, 0.52)
var _has_driver_inside: bool = true
var _driver_profile: int = 1
var _overtake_patience: float = 2.2
var _overtake_offset: float = 0.0
var _turn_signal_dir: int = 0
var _horn_cooldown: float = 0.0
var _spawn_grace_timer: float = 0.65
var _impact_cooldown: float = 0.0
var _prev_vel: Vector3 = Vector3.ZERO
var _lod_timer: float = 0.0
var _far_mode: bool = false
var _far_accum: float = 0.0

var _vis: TrafficVisualRigScript
var _nav: TrafficNavigationScript
var _phys: TrafficPhysicsDriverScript
var _ai: TrafficAIStatesScript

@onready var _col_shape: CollisionShape3D = $CollisionShape3D
@onready var _front_ray: RayCast3D = $FrontRay
@onready var _visual_root: Node3D = $VisualRoot


func _ready() -> void:
	if not is_in_group("traffic"): add_to_group("traffic")
	if not is_in_group("vehicles"): add_to_group("vehicles")
	collision_layer = 4; collision_mask = 15
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.18, 0.0)
	linear_damp = 0.14; angular_damp = 2.8
	var pm := PhysicsMaterial.new(); pm.friction = 0.12; pm.bounce = 0.06
	physics_material_override = pm; contact_monitor = true; max_contacts_reported = 3

	var prof_roll := randf()
	if prof_roll < 0.30: _driver_profile = 0; cruise_speed = randf_range(10.0, 12.2); _overtake_patience = 3.6
	elif prof_roll < 0.80: _driver_profile = 1; cruise_speed = randf_range(12.4, 15.0); _overtake_patience = 2.2
	else: _driver_profile = 2; cruise_speed = randf_range(15.2, 18.2); _overtake_patience = 1.4
	_driver_clothes_col = Color.from_hsv(randf(), randf_range(0.25, 0.65), randf_range(0.32, 0.75))

	_front_ray.collision_mask = 2 | 4 | 8; _front_ray.add_exception(self); _front_ray.enabled = false
	_lod_timer = randf_range(0.0, 0.25)

	_ensure_modules()
	body_entered.connect(_on_body_entered)
	if not GameManager.crime_committed.is_connected(_on_crime_committed):
		GameManager.crime_committed.connect(_on_crime_committed)

	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = (DisplayServer.get_name() == "headless")
	if not _nav.grid_initialized: _nav.setup_on_grid(2, 3, 2, randf_range(0.2, 0.65))
	else: _nav.snap_pose_to_cruise()


func _ensure_modules() -> void:
	if _vis != null: return
	_vis = TrafficVisualRigScript.new()
	_nav = TrafficNavigationScript.new()
	_phys = TrafficPhysicsDriverScript.new()
	_ai = TrafficAIStatesScript.new()
	for mod in [_vis, _nav, _phys, _ai]: add_child(mod)
	_vis.setup(self, _visual_root, _col_shape, _front_ray)
	_nav.setup(self)
	_phys.setup(self)
	_ai.setup(self, _front_ray, _vis, _nav, _phys)


static func is_valid_grid_node(ix: int, iz: int) -> bool:
	return TrafficNavigationScript.is_valid_grid_node(ix, iz)


func setup_on_road_graph(rg: RoadGraph, start_id: int = -1, next_id: int = -1, initial_frac: float = 0.25) -> bool:
	_ensure_modules()
	return _nav.setup_on_road_graph(rg, start_id, next_id, initial_frac)


func setup_on_grid(ix: int, iz: int, dir_idx: int, initial_frac: float = 0.25) -> void:
	_ensure_modules()
	_nav.setup_on_grid(ix, iz, dir_idx, initial_frac)


func recycle_to_grid_slot(ix: int, iz: int, dir_idx: int, initial_frac: float = 0.25) -> void:
	_reset_state_for_recycle()
	setup_on_grid(ix, iz, dir_idx, initial_frac)


func _reset_state_for_recycle() -> void:
	var was_broken := is_stopped_broken
	if _damage != null: _damage.restore()
	_vis.despawn_sidewalk_driver(_far_mode, _get_focus_pos())
	hp = max_hp; is_stopped_broken = false; current_speed = 0.0
	linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO; _prev_vel = Vector3.ZERO
	_spawn_grace_timer = 0.65; _nav.curb_offset = 0.0; _overtake_offset = 0.0
	_turn_signal_dir = 0; _has_driver_inside = true; _vis.set_driver_seat_visible(true)
	_horn_cooldown = 0.0; _state = State.CRUISE
	_ai.reset_for_recycle(); _vis.reset_pitch_roll()
	_vis.set_headlights(true); _vis.set_brake_lights(false)
	if was_broken and is_instance_valid(_visual_root): _reroll_paint_for_recycle()


func _reroll_paint_for_recycle() -> void:
	if is_instance_valid(_visual_root):
		_paint_color = _vis.pick_realistic_paint_color()
		_vis.tint_body(_visual_root, _paint_color)


func _get_focus_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car): return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node): return GameManager.player_node.global_position
	return Vector3.ZERO


func _physics_process(delta: float) -> void:
	if GameManager.in_cutscene or GameManager.ui_modal_open:
		if not freeze: linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO
		return
	_spawn_grace_timer = maxf(0.0, _spawn_grace_timer - delta)
	_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	_horn_cooldown = maxf(0.0, _horn_cooldown - delta)

	_lod_timer -= delta
	if _lod_timer <= 0.0:
		_lod_timer = 0.25
		_vis.update_lod(_get_focus_pos(), _state, _has_driver_inside)

	if _far_mode:
		if not freeze: freeze = true; _vis.set_wheel_rays_enabled(false)
		_far_accum += delta
		if _far_accum < 0.25: return
		var step_dt := _far_accum; _far_accum = 0.0
		_ai.step_traffic(step_dt, true)
		return

	var is_headless := DisplayServer.get_name() == "headless"
	if not is_headless and freeze:
		freeze = false; linear_velocity = -global_transform.basis.z * current_speed; angular_velocity = Vector3.ZERO
		_vis.set_wheel_rays_enabled(true)
	_prev_vel = linear_velocity
	if not is_headless and not freeze: _phys.apply_suspension_forces(delta)
	_ai.step_traffic(delta, false)


func _on_body_entered(body: Node) -> void:
	if is_stopped_broken or _spawn_grace_timer > 0.0 or _impact_cooldown > 0.0: return
	var other_vel := Vector3.ZERO; var is_veh := false
	if body is CarBase: other_vel = (body as CarBase).linear_velocity; is_veh = true
	elif body is TrafficCar: other_vel = (body as TrafficCar).linear_velocity; is_veh = true
	var rel_vel := _prev_vel - other_vel; var rel_spd := rel_vel.length()
	if is_veh and rel_spd > 6.5:
		_impact_cooldown = 0.9; _state = State.CRASHED_RECOVERY; _ai.crash_recovery_timer = randf_range(1.6, 2.5)
		if _horn_cooldown <= 0.0: _horn_cooldown = 3.0; _play_sfx("car_horn", global_position)
		if rel_spd > 13.0: take_damage(minf(45.0, (rel_spd - 13.0) * 1.5), global_position, -rel_vel.normalized(), false)
	elif not is_veh and rel_spd > 11.0:
		_impact_cooldown = 0.8; _state = State.CRASHED_RECOVERY; _ai.crash_recovery_timer = 1.4
		take_damage(minf(30.0, (rel_spd - 11.0) * 1.2), global_position, -rel_vel.normalized(), false)


func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO, lethal_allowed: bool = true) -> bool:
	if is_stopped_broken or amount <= 0.0: return false
	var vel := linear_velocity if not freeze else (-global_basis.z * current_speed)
	if _damage != null and (not hit_dir.is_zero_approx() or not from_pos.is_zero_approx()):
		_damage.hit(amount, from_pos, hit_dir, vel)
	var min_floor := 0.0 if lethal_allowed else 90.0
	var next_hp := maxf(min_floor, hp - amount)
	hp = hp if (not lethal_allowed and hp < min_floor) else next_hp
	if lethal_allowed and hp <= 0.0:
		is_stopped_broken = true
		if _damage != null: _damage.burst(vel)
		_ai.broken_timer = BROKEN_RESPAWN_DELAY; _vis.despawn_sidewalk_driver(_far_mode, _get_focus_pos())
		_vis.set_headlights(false); _vis.set_brake_lights(false)
		_vis.tint_body(_visual_root, Color(0.12, 0.12, 0.12))
		var vfx := VfxManager.get_or_create(get_tree())
		if vfx != null: vfx.spawn_explosion(global_position + Vector3(0, 0.8, 0))
		return true
	return false


func _exit_tree() -> void:
	if GameManager != null and GameManager.crime_committed.is_connected(_on_crime_committed):
		GameManager.crime_committed.disconnect(_on_crime_committed)
	if _vis != null and is_instance_valid(_vis.driver_walker): _vis.driver_walker.queue_free()


func _on_crime_committed(sev: int, pos: Vector3, _desc: String) -> void:
	if is_stopped_broken or GameManager.in_cutscene or not _has_driver_inside or sev < 2 or _state == State.PARKED or _state == State.PANIC_FLEE:
		return
	if global_position.distance_squared_to(pos) > 26.0 * 26.0: return
	if randf() < 0.72:
		_state = State.PANIC_FLEE; _ai.panic_timer = randf_range(5.5, 8.5); _play_sfx("car_horn", global_position)
	else:
		current_speed = 0.0; _has_driver_inside = false; _vis.set_driver_seat_visible(false)
		_state = State.PARKED; _ai.park_timer = 25.0; _vis.spawn_panic_driver_ped(pos, PEDESTRIAN_SCENE_PATH)


func _compute_lane_lookahead(look_m: float = 9.0) -> Vector3:
	return _nav.compute_lane_lookahead(look_m) if _nav != null else (global_position - global_transform.basis.z * look_m)


func can_be_hijacked() -> bool:
	return not is_stopped_broken and current_speed <= 9.5


func convert_to_drivable_car() -> CarBase:
	var scene_path: String = CAR_SCENE_BY_KEY.get(_model_key, CAR_SCENE_BY_KEY["sedan"])
	if not ResourceLoader.exists(scene_path): return null
	var packed := load(scene_path) as PackedScene
	if packed == null: return null
	var new_car := packed.instantiate() as CarBase
	if new_car == null: return null
	new_car.default_paint_color = _paint_color; new_car.is_player_home_car = false
	var target_parent: Node = get_parent() if get_parent() != null else get_tree().current_scene
	if target_parent == null: new_car.queue_free(); return null
	target_parent.add_child(new_car)
	var spawn_pos := global_position + Vector3(0.0, 0.14, 0.0)
	new_car.global_position = spawn_pos; new_car.rotation = Vector3(0.0, rotation.y + PI, 0.0)
	new_car.linear_velocity = (linear_velocity if not freeze else (-global_transform.basis.z * current_speed)) * 0.55
	new_car._apply_paint_color(_paint_color)
	if _damage != null and new_car._damage != null:
		_damage.transfer_to(new_car._damage)
		new_car.hp = new_car.max_hp * clampf(hp / maxf(1.0, max_hp), 0.15, 1.0)
	if _has_driver_inside and _state != State.PARKED:
		_vis.spawn_panic_driver_ped(spawn_pos, PEDESTRIAN_SCENE_PATH)
		GameManager.add_wanted_heat(24.0, 1, spawn_pos, "Угон автомобиля")
	else:
		GameManager.add_wanted_heat(14.0, 1, spawn_pos, "Угон припаркованного авто")
	_nav.recycle_on_grid()
	return new_car


func _play_sfx(sfx_name: String, pos: Vector3) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm == null: return
	if pos != Vector3.ZERO and vm.has_method("play_sfx_3d"): vm.call("play_sfx_3d", sfx_name, pos)
	elif vm.has_method("play_sfx"): vm.call("play_sfx", sfx_name)
