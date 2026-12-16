class_name Player
extends CharacterBody3D
## Играбельный протагонист (Олег / Аля) - координатор подмодулей движения, камеры, боя, рига и транспорта.

const PlayerRigBuilderScript := preload("res://scripts/player/player_rig_builder.gd")
const PlayerCameraRigScript := preload("res://scripts/player/player_camera_rig.gd")
const PlayerLocomotionScript := preload("res://scripts/player/player_locomotion.gd")
const PlayerCombatScript := preload("res://scripts/player/player_combat.gd")
const PlayerVehicleSeatScript := preload("res://scripts/player/player_vehicle_seat.gd")

@export var mouse_sensitivity: float = 0.0026
@export var model_yaw_offset_deg: float = 0.0

@onready var _col_shape: CollisionShape3D = $CollisionShape3D
@onready var _visual_root: Node3D = $VisualRoot
@onready var _cam_pivot: Node3D = $CameraPivot
@onready var _spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var _camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D

var _yaw: float = 0.0
var _pitch: float = -0.18
var _is_dead: bool = false
var _death_anim_played: bool = false
var _action_anim_timer: float = 0.0
var _action_anim_name: String = ""

var current_hero_id: String = "oleg"
var is_in_car: bool = false
var is_drive_by_passenger: bool = false
var drive_by_seat_mode: String = "window"
var current_car: CarBase = null
var cutscene_actor_driven: bool = false
var _cutscene_hide_weapon: bool = false

var _rig_mod: PlayerRigBuilderScript = null
var _cam_mod: PlayerCameraRigScript = null
var _loco_mod: PlayerLocomotionScript = null
var _combat_mod: PlayerCombatScript = null
var _seat_mod: PlayerVehicleSeatScript = null

var _shoot_anim_timer: float = 0.0:
	set(v):
		_shoot_anim_timer = v
		if _combat_mod != null:
			_combat_mod.shoot_anim_timer = v
	get:
		return _combat_mod.shoot_anim_timer if _combat_mod != null else _shoot_anim_timer

var sprint_cam_intensity: float = 0.0:
	set(v):
		sprint_cam_intensity = v
		if _cam_mod != null:
			_cam_mod.sprint_cam_intensity = v
	get:
		return _cam_mod.sprint_cam_intensity if _cam_mod != null else sprint_cam_intensity

var _is_sprinting_now: bool = false:
	get:
		return _loco_mod.is_sprinting_now if _loco_mod != null else _is_sprinting_now


func _ready() -> void:
	if not is_in_group("player"):
		add_to_group("player")
	collision_layer = 2
	collision_mask = 13

	GameManager.player_node = self
	GameManager.player_died.connect(_on_player_died)
	GameManager.weapon_changed.connect(_on_weapon_changed)

	_rig_mod = PlayerRigBuilderScript.new()
	_cam_mod = PlayerCameraRigScript.new()
	_loco_mod = PlayerLocomotionScript.new()
	_combat_mod = PlayerCombatScript.new()
	_seat_mod = PlayerVehicleSeatScript.new()
	for mod in [_rig_mod, _cam_mod, _loco_mod, _combat_mod, _seat_mod]:
		add_child(mod)

	_rig_mod.setup(_visual_root)
	_cam_mod.setup(self, _cam_pivot, _spring_arm, _camera)
	_loco_mod.setup(self, _visual_root, _rig_mod, _cam_mod)
	_combat_mod.setup(self, _visual_root, _camera, _rig_mod, _cam_mod)
	_seat_mod.setup(self, _col_shape, _visual_root, _camera, _rig_mod, _cam_mod, _loco_mod, _combat_mod)

	_cam_mod.init_ready()
	apply_hero_identity(GameManager.active_hero_id)
	_rig_mod.refresh_weapon_visibility(_is_weapon_hidden())


func apply_hero_identity(hero_id: String) -> void:
	current_hero_id = _rig_mod.apply_hero_identity(hero_id, model_yaw_offset_deg)
	_rig_mod.refresh_weapon_visibility(_is_weapon_hidden())


func play_custom_anim(anim_name: String, loop: bool = false) -> bool:
	var res: Dictionary = _rig_mod.play_custom_anim(anim_name, loop)
	if not bool(res.get("ok", false)):
		return false
	_action_anim_name = anim_name
	_action_anim_timer = float(res.get("dur", 1.5))
	return true


func get_weapon_rig(wid: String = "") -> Node3D:
	return _rig_mod.get_weapon_rig(wid)


func get_weapon_pose_modifier() -> SkeletonModifier3D:
	return _rig_mod.weapon_pose_mod


func _input(event: InputEvent) -> void:
	if _is_dead or (is_in_car and not is_drive_by_passenger) or not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var sens := GameManager.mouse_sensitivity if GameManager.mouse_sensitivity > 0.0 else mouse_sensitivity
		_yaw -= mm.relative.x * sens
		_pitch = clampf(_pitch - mm.relative.y * sens, deg_to_rad(-45.0), deg_to_rad(65.0))
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if _is_dead or GameManager.in_cutscene or GameManager.ui_modal_open:
		return

	if event.is_action_pressed("interact", false, true):
		if _seat_mod.car_transitioning:
			return
		if is_drive_by_passenger:
			exit_drive_by_passenger(false)
		elif is_in_car:
			_seat_mod.exit_current_car()
		elif not GameManager.has_active_prompt_above(5):
			_seat_mod.try_enter_nearest_car()
		return

	if _seat_mod.car_transitioning or (is_in_car and not is_drive_by_passenger):
		return

	if event.is_action_pressed("slot_1", false, true): _combat_mod.switch_weapon_slot(1)
	elif event.is_action_pressed("slot_2", false, true): _combat_mod.switch_weapon_slot(2)
	elif event.is_action_pressed("slot_3", false, true): _combat_mod.switch_weapon_slot(3)
	elif event.is_action_pressed("slot_4", false, true): _combat_mod.switch_weapon_slot(4)
	elif event.is_action_pressed("reload", false, true): _combat_mod.start_reload(is_in_car)
	elif event.is_action_pressed("cover", false, true) and not is_drive_by_passenger:
		_loco_mod.toggle_cover(_yaw, _action_anim_timer)
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP: _combat_mod.cycle_weapon(1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN: _combat_mod.cycle_weapon(-1)


func _physics_process(delta: float) -> void:
	_combat_mod.tick_timers(delta)
	_loco_mod.tick_timers(delta)
	if _action_anim_timer > 0.0:
		_action_anim_timer = maxf(0.0, _action_anim_timer - delta)
		if _action_anim_timer <= 0.0:
			_action_anim_name = ""

	if _is_dead:
		_loco_mod.relax_dead_tilt(delta)
		if not is_on_floor():
			velocity.y -= _loco_mod.GRAVITY * delta
			velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
			velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)
			move_and_slide()
		else:
			velocity = Vector3.ZERO
		return

	if _seat_mod.car_transitioning:
		_update_third_person_camera(delta)
		return

	if cutscene_actor_driven and GameManager.in_cutscene:
		velocity = Vector3.ZERO
		return

	if is_drive_by_passenger:
		_seat_mod.process_drive_by_passenger(delta, cutscene_actor_driven, _death_anim_played)
		if not GameManager.in_cutscene and not GameManager.ui_modal_open:
			_combat_mod.process_combat(true, current_car, _action_anim_timer)
		return

	if is_in_car:
		_seat_mod.process_in_car(delta, cutscene_actor_driven, _death_anim_played)
		return

	if GameManager.in_cutscene or GameManager.ui_modal_open:
		_loco_mod.process_cutscene_or_modal(delta, _anim_state_snapshot())
		return

	_loco_mod.process_movement(delta, _yaw, _anim_state_snapshot())
	_update_third_person_camera(delta)
	_combat_mod.process_combat(is_drive_by_passenger, current_car, _action_anim_timer)
	_seat_mod.update_car_prompt()


func _update_third_person_camera(delta: float) -> void:
	_cam_mod.process_camera(
		delta,
		_loco_mod.WALK_SPEED,
		_loco_mod.SPRINT_SPEED,
		_yaw,
		_pitch,
		_loco_mod.is_sprinting_now,
		_loco_mod.bank_roll,
		_loco_mod.in_cover,
		_loco_mod.cover_peek_blend,
		_loco_mod.cover_peek_side
	)


func _anim_state_snapshot() -> Dictionary:
	return {
		"cutscene_actor_driven": cutscene_actor_driven,
		"is_in_car": is_in_car,
		"is_drive_by_passenger": is_drive_by_passenger,
		"car_transitioning": _seat_mod.car_transitioning,
		"cutscene_hide_weapon": _cutscene_hide_weapon,
		"is_dead": _is_dead,
		"death_anim_played": _death_anim_played,
		"action_anim_timer": _action_anim_timer,
		"action_anim_name": _action_anim_name,
		"hit_react_timer": _combat_mod.hit_react_timer,
		"shoot_anim_timer": _combat_mod.shoot_anim_timer,
		"combat_ready_timer": _combat_mod.combat_ready_timer,
		"melee_combo_index": _combat_mod.melee_combo_index,
		"pitch": _pitch,
		"is_reloading": _combat_mod.is_reloading,
	}


func _is_weapon_hidden() -> bool:
	return (is_in_car and not is_drive_by_passenger) or _cutscene_hide_weapon


func _on_weapon_changed(_slot: int, wid: String, clip: int, _reserve: int) -> void:
	_combat_mod.on_weapon_changed(wid, clip, _is_weapon_hidden())


func get_live_crosshair_pos() -> Vector2:
	return _combat_mod.get_live_crosshair_pos(is_in_car, is_drive_by_passenger)


func enter_car(best_car: CarBase, instant: bool = false) -> void:
	_seat_mod.enter_car(best_car, instant)


func enter_car_immediate(car: CarBase) -> void:
	if is_drive_by_passenger:
		exit_drive_by_passenger(true)
	enter_car(car, true)


func force_exit_car() -> void:
	_seat_mod.force_exit_car()


func enter_drive_by_passenger(car: CarBase, seat_mode: String = "window") -> void:
	_seat_mod.enter_drive_by_passenger(car, seat_mode)


func exit_drive_by_passenger(returning_to_driver: bool = false) -> void:
	_seat_mod.exit_drive_by_passenger(returning_to_driver)


func play_action_anim(anim_name: String, duration: float) -> void:
	_action_anim_name = anim_name
	_action_anim_timer = duration
	_rig_mod.play_anim(anim_name, _death_anim_played, cutscene_actor_driven)


func reset_action_anim() -> void:
	_action_anim_timer = 0.0
	_action_anim_name = ""
	cutscene_actor_driven = false
	_cutscene_hide_weapon = false
	if _rig_mod.anim_ctrl != null and _rig_mod.anim_ctrl.is_ready():
		_rig_mod.anim_ctrl.set_bypass(false)
	if is_instance_valid(_visual_root):
		_visual_root.visible = true
	_rig_mod.refresh_weapon_visibility(_is_weapon_hidden())


func set_cutscene_driven(active: bool, hide_weapon: bool = true) -> void:
	cutscene_actor_driven = active
	_cutscene_hide_weapon = active and hide_weapon
	if _rig_mod.anim_ctrl != null and _rig_mod.anim_ctrl.is_ready():
		_rig_mod.anim_ctrl.set_bypass(active)
	if is_instance_valid(_rig_mod.weapon_pose_mod) and active:
		_rig_mod.weapon_pose_mod.pose_enabled = false
	_rig_mod.refresh_weapon_visibility(_is_weapon_hidden())


func cutscene_face_point(target: Vector3, blend_weight: float = 1.0) -> void:
	var dir := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if dir.length_squared() < 0.0004:
		return
	var target_yaw := atan2(-dir.x, -dir.z)
	if is_instance_valid(_visual_root):
		if blend_weight >= 0.99:
			_visual_root.rotation.y = target_yaw
		else:
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, clampf(blend_weight, 0.0, 1.0))
	_yaw = target_yaw


func cutscene_play_anim(anim_name: String, blend: float = 0.22, speed: float = 1.0) -> void:
	_action_anim_name = anim_name
	_action_anim_timer = 999.0
	_rig_mod.play_anim(anim_name, _death_anim_played, cutscene_actor_driven, blend, speed)


func get_cutscene_skeleton() -> Skeleton3D:
	return _rig_mod.skeleton


func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO, _hit_dir: Vector3 = Vector3.ZERO) -> bool:
	if _is_dead or GameManager.in_cutscene:
		return false
	var final_dmg := amount * (0.35 if (_loco_mod.in_cover and not Input.is_action_pressed("aim")) else 1.0)
	GameManager.damage_player(final_dmg, from_pos)
	_combat_mod.hit_react_timer = 0.25
	if _rig_mod.current_anim == "Hit_React":
		_rig_mod.current_anim = ""
	_cam_mod.shake_strength = maxf(_cam_mod.shake_strength, 0.24)
	_play_sfx("player_hurt", global_position)
	return GameManager.hp <= 0.0


func _on_player_died() -> void:
	_is_dead = true
	_seat_mod.car_transitioning = false
	_loco_mod.clear_cover()
	if is_drive_by_passenger:
		exit_drive_by_passenger(false)
	elif is_in_car:
		force_exit_car()
	_rig_mod.play_anim("Death", _death_anim_played, cutscene_actor_driven)
	_death_anim_played = true


func revive_at(pos: Vector3) -> void:
	_seat_mod.car_transitioning = false
	if is_drive_by_passenger:
		exit_drive_by_passenger(false)
	elif is_in_car:
		force_exit_car()
	process_physics_priority = 0
	_is_dead = false
	_death_anim_played = false
	_loco_mod.reset_state(true)
	_rig_mod.current_anim = ""
	_action_anim_timer = 0.0
	_action_anim_name = ""
	_combat_mod.reset_state()
	if is_instance_valid(_visual_root):
		_visual_root.position = Vector3.ZERO
		_visual_root.rotation = Vector3(0.0, _yaw, 0.0)
	_cam_mod.reset_camera(_yaw, _pitch, false)
	velocity = Vector3.ZERO
	global_transform = Transform3D(Basis.IDENTITY, pos)
	collision_layer = 2
	collision_mask = 13
	if is_instance_valid(_col_shape):
		_col_shape.disabled = false
	_rig_mod.play_anim("Idle", _death_anim_played, cutscene_actor_driven)


func _notify_nearby_danger(pos: Vector3) -> void:
	for ped in get_tree().get_nodes_in_group("pedestrians"):
		if is_instance_valid(ped) and ped.has_method("notify_danger"):
			ped.call("notify_danger", pos)


func _play_sfx(sfx_name: String, pos: Vector3 = Vector3.ZERO, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var vm: Node = get_node_or_null("/root/VoiceManager")
	if vm == null:
		return
	if pos != Vector3.ZERO and vm.has_method("play_sfx_3d"):
		vm.call("play_sfx_3d", sfx_name, pos, volume_db, pitch)
	elif vm.has_method("play_sfx"):
		vm.call("play_sfx", sfx_name, volume_db, pitch)
