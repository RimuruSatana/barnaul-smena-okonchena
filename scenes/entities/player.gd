class_name Player
extends CharacterBody3D
## Играбельный протагонист (Олег / Аля) — управление от 3-го лица, стрельба, Drive-By, ближний бой, транспорт и 158 анимаций.

const WeaponPoseModScript := preload("res://scripts/weapon_pose_modifier.gd")
const HumanoidAnimCtrlScript := preload("res://scripts/humanoid_anim_controller.gd")
const CharacterAssetLoaderScript := preload("res://scripts/character_asset_loader.gd")
const WEAPON_SCENE_PATHS := {
	"pm": "res://scenes/weapons/weapon_pm.tscn",
	"shotgun": "res://scenes/weapons/weapon_shotgun.tscn",
	"aksu": "res://scenes/weapons/weapon_aksu.tscn",
}
const HAND_MOUNT_POS := Vector3(0.0, 0.056, 0.018)
const HAND_MOUNT_ROT_DEG := Vector3(90.0, 0.0, 0.0)

const SLOW_WALK_SPEED := 2.35
const WALK_SPEED := 5.2
const SPRINT_SPEED := 8.6
const AIM_MOVE_SPEED := 3.3
const ACCEL_GROUND := 10.5
const ACCEL_SPRINT := 8.5
const ACCEL_AIR := 3.2
const DECEL_GROUND := 11.5
const DECEL_SKID := 7.0
const JUMP_VELOCITY := 6.2
const GRAVITY := 18.0
const ENTER_CAR_RADIUS := 3.8

const CAM_PIVOT_HEIGHT := 1.62
const CAM_SHOULDER_EXPLORE := 0.58
const CAM_SHOULDER_SPRINT := 0.42
const CAM_SHOULDER_AIM := 0.50
const CAM_LEN_EXPLORE := 3.30
const CAM_LEN_SPRINT := 3.02
const CAM_LEN_SPRINT_BURST := 2.82
const CAM_LEN_AIM := 1.65
const CAM_FOV_EXPLORE := 70.0
const CAM_FOV_SPRINT := 84.0
const CAM_FOV_AIM := 55.0
const CAM_SPRING_MARGIN := 0.22
const CAM_LAG_MAX := 0.36

@export var mouse_sensitivity: float = 0.0026
@export var model_yaw_offset_deg: float = 0.0

@onready var _col_shape: CollisionShape3D = $CollisionShape3D
@onready var _visual_root: Node3D = $VisualRoot
@onready var _cam_pivot: Node3D = $CameraPivot
@onready var _spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var _camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D

var _yaw: float = 0.0
var _pitch: float = -0.18
var _shake_strength: float = 0.0
var _stamina_regen_delay: float = 0.0

# Риг и оружие
var _skeleton: Skeleton3D
var _anim_player: AnimationPlayer
var _anim_ctrl: HumanoidAnimCtrlScript
var _hand_attachment: BoneAttachment3D
var _weapon_pose_mod: WeaponPoseModScript
var _weapon_nodes: Dictionary = {}
var _muzzle_points: Dictionary = {}
var _current_anim: String = ""
var _car_transitioning: bool = false

# Боёвка и пружинная отдача 3.0 (Call of Duty feel)
var _fire_cooldown: float = 0.0
var _recoil_bloom: float = 0.0
var _recoil_kick_pitch: float = 0.0
var _recoil_kick_yaw: float = 0.0
var _cam_rec_pitch: float = 0.0
var _cam_rec_pitch_v: float = 0.0
var _cam_rec_yaw: float = 0.0
var _cam_rec_yaw_v: float = 0.0
var _cam_rec_roll: float = 0.0
var _cam_rec_roll_v: float = 0.0
var _cam_rec_fov: float = 0.0
var _cam_rec_fov_v: float = 0.0
var _slide_kick: float = 0.0
var _reload_total_dur: float = 1.35
var _shotgun_shells_ejected: bool = false
var _is_reloading: bool = false
var _reload_timer: float = 0.0
var _action_anim_timer: float = 0.0
var _action_anim_name: String = ""
var _shoot_anim_timer: float = 0.0
var _hit_react_timer: float = 0.0
var _gunshot_wanted_cooldown: float = 0.0
var _is_dead: bool = false
var _death_anim_played: bool = false
var _melee_combo_index: int = 0
var _melee_combo_reset_timer: float = 0.0
var _combat_ready_timer: float = 0.0

# Система укрытий на [Q] (Фаза 6)
var _in_cover: bool = false
var _cover_normal: Vector3 = Vector3.FORWARD
var _cover_peek_blend: float = 0.0
var _cover_peek_side: float = 1.0

# Анимационные таймеры (idle / приземление / инерция)
var _idle_timer: float = 0.0
var _idle_variant: String = "Idle"
var _idle_variant_idx: int = 0
var _land_anim_timer: float = 0.0
var _land_anim_name: String = "Land_Soft"
var _air_min_vel_y: float = 0.0

# Инерция движения, повороты и наклон корпуса (Фаза 2)
var _was_moving: bool = false
var _was_sprinting_fast: bool = false
var _skid_timer: float = 0.0
var _pivot_turn_timer: float = 0.0
var _walk_start_timer: float = 0.0
var _walk_stop_timer: float = 0.0
var _bank_roll: float = 0.0
var _forward_lean: float = 0.0

# Динамическая камера Over-the-Shoulder (GTA 6 Sprint Camera + 2nd-order Spring)
var _cam_lag_offset: Vector3 = Vector3.ZERO
var _cam_lag_vel: Vector3 = Vector3.ZERO
var _cam_bob_phase: float = 0.0
var _cam_bob_weight: float = 0.0
var _cam_idle_breath_phase: float = 0.0
var _cam_handheld_t: float = 0.0
var _cam_land_dip: float = 0.0
var _cam_land_dip_v: float = 0.0
var _cam_roll: float = 0.0
var _cam_shoulder_smooth: float = CAM_SHOULDER_EXPLORE
var _cam_prev_yaw: float = 0.0
var _cam_yaw_vel: float = 0.0
var _cam_sprint_blend: float = 0.0
var _cam_sprint_burst: float = 0.0
var _was_sprint_cam_active: bool = false
var sprint_cam_intensity: float = 0.0
var _is_sprinting_now: bool = false

# Транспорт и Drive-By (GTA 6 — стрельба из окна / кузова пока партнёр за рулём)
var current_hero_id: String = "oleg"
var is_in_car: bool = false
var is_drive_by_passenger: bool = false
var drive_by_seat_mode: String = "window"
var current_car: CarBase = null
var _car_prompt_shown: bool = false
var _using_blender_character_glb: bool = false

# Аудио движения
var _footstep_timer: float = 0.0
var _was_on_floor: bool = true
var cutscene_actor_driven: bool = false
var _cutscene_hide_weapon: bool = false


func _ready() -> void:
	if not is_in_group("player"):
		add_to_group("player")
	collision_layer = 2
	collision_mask = 13

	GameManager.player_node = self
	GameManager.player_died.connect(_on_player_died)
	GameManager.weapon_changed.connect(_on_weapon_changed)

	_cam_pivot.position = Vector3(0.0, CAM_PIVOT_HEIGHT, 0.0)
	_spring_arm.collision_mask = 1
	_spring_arm.margin = CAM_SPRING_MARGIN
	_spring_arm.spring_length = CAM_LEN_EXPLORE
	_spring_arm.position = Vector3(CAM_SHOULDER_EXPLORE, 0.0, 0.0)
	_cam_shoulder_smooth = CAM_SHOULDER_EXPLORE
	_camera.current = true
	_camera.fov = CAM_FOV_EXPLORE

	_setup_humanoid_rig()
	_refresh_weapon_visibility()


func _setup_humanoid_rig() -> void:
	apply_hero_identity(GameManager.active_hero_id)


func apply_hero_identity(hero_id: String) -> void:
	var target_id := hero_id if hero_id != "" else "oleg"
	current_hero_id = target_id
	_using_blender_character_glb = false

	# Очищаем старую модель и привязки
	if _anim_ctrl != null:
		_anim_ctrl = null
	_skeleton = null
	_anim_player = null
	_hand_attachment = null
	_weapon_pose_mod = null
	_weapon_nodes.clear()
	_muzzle_points.clear()
	_current_anim = ""
	for child in _visual_root.get_children():
		_visual_root.remove_child(child)
		child.queue_free()
	_visual_root.position = Vector3.ZERO
	_visual_root.rotation = Vector3.ZERO
	_visual_root.scale = Vector3.ONE

	# Приоритет №1: полноценные Blender-персонажи (char_oleg.glb / char_alya.glb) + 158 анимаций из humanoid_rig_master.glb
	var loaded_char: Dictionary = CharacterAssetLoaderScript.instantiate_character(target_id, true)
	var inst := loaded_char.get("root") as Node3D
	if inst != null:
		_using_blender_character_glb = true
		inst.rotation_degrees.y = model_yaw_offset_deg
		_visual_root.add_child(inst)
		_skeleton = loaded_char.get("skeleton") as Skeleton3D
		_anim_player = loaded_char.get("anim_player") as AnimationPlayer
		_bind_rig_nodes(inst, false)
		_attach_weapons_to_hand()
		_refresh_weapon_visibility()
		return

	# Фолбэк на legacy humanoid_rig.glb только если ассеты отсутствуют
	var rig_path := "res://assets/blender/humanoid_rig.glb"
	if ResourceLoader.exists(rig_path):
		var packed := load(rig_path) as PackedScene
		if packed != null:
			var leg_inst := packed.instantiate() as Node3D
			if leg_inst != null:
				leg_inst.rotation_degrees.y = model_yaw_offset_deg
				_visual_root.add_child(leg_inst)
				_bind_rig_nodes(leg_inst, true)
				_attach_weapons_to_hand()
				_refresh_weapon_visibility()
				return

	_build_fallback_humanoid()
	_attach_weapons_to_hand()
	_refresh_weapon_visibility()


func play_custom_anim(anim_name: String, loop: bool = false) -> bool:
	if not is_instance_valid(_anim_player) or not _anim_player.has_animation(anim_name):
		return false
	var anim := _anim_player.get_animation(anim_name)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	if _anim_ctrl != null and _anim_ctrl.is_ready():
		_anim_ctrl.set_bypass(true)
	_action_anim_name = anim_name
	_action_anim_timer = 999.0 if loop else maxf(0.5, anim.length if anim != null else 1.5)
	_current_anim = anim_name
	_anim_player.stop()
	_anim_player.play(anim_name, 0.15, 1.0)
	return true


func _bind_rig_nodes(root_node: Node, override_materials: bool = false) -> void:
	for node in _get_all_descendants(root_node):
		if node is Skeleton3D and _skeleton == null:
			_skeleton = node as Skeleton3D
		elif node is AnimationPlayer and _anim_player == null:
			_anim_player = node as AnimationPlayer
		elif override_materials and node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.name == "CharacterMesh" or mi.get_surface_override_material_count() >= 0:
				_apply_oleg_materials(mi)

	if is_instance_valid(_anim_player):
		var loop_anims := [
			"Idle", "Idle_LookAround", "Idle_HandsInPockets", "Idle_CombatReady",
			"Walk", "Jog", "Run", "Sprint", "Fall_Loop",
			"Walk_Bwd", "Strafe_L", "Strafe_R", "Run_Bwd", "Run_Strafe_L", "Run_Strafe_R",
			"Cover_Idle_L", "Cover_Idle_R", "Cover_Move_L", "Cover_Move_R",
			"Aim_Pistol", "Aim_Rifle", "Drive_Idle", "Robbery_Crack",
			"Hands_Up", "Panic_Flee", "Talk_Gesture", "Block_Guard",
			"Phone_Call", "Car_Passenger_Idle", "Car_Passenger_LeanOut_Aim",
			"Car_Passenger_LeanOut_Fire", "Car_Passenger_Duck", "Truck_Back_Aim_Fire",
			"Crouch_Idle", "Crouch_Aim_Rifle"
		]
		for anim_name in loop_anims:
			if _anim_player.has_animation(anim_name):
				var anim := _anim_player.get_animation(anim_name)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
		_anim_ctrl = HumanoidAnimCtrlScript.new() as HumanoidAnimCtrlScript
		_anim_ctrl.setup(_anim_player)

	if is_instance_valid(_skeleton):
		_hand_attachment = BoneAttachment3D.new()
		_hand_attachment.name = "HandR_Attachment"
		_hand_attachment.bone_name = "Hand_R"
		_skeleton.add_child(_hand_attachment)

		_weapon_pose_mod = WeaponPoseModScript.new() as WeaponPoseModScript
		_weapon_pose_mod.name = "WeaponPoseModifier"
		_skeleton.add_child(_weapon_pose_mod)


func _apply_oleg_materials(mesh_inst: MeshInstance3D) -> void:
	if mesh_inst.mesh == null:
		return
	var mat_count := mesh_inst.mesh.get_surface_count()
	# Слоты 0..5: Skin, Jacket, Pants, Hair, Shirt, Shoes. Слоты 6..8 (глаза и металлическая фурнитура) не трогаем.
	var slot_specs := [
		{"color": Color(0.86, 0.70, 0.58), "roughness": 0.62}, # 0=Skin
		{"color": Color(0.14, 0.24, 0.40), "roughness": 0.72}, # 1=Jacket (рабочая тёмно-синяя куртка Олега)
		{"color": Color(0.14, 0.18, 0.26), "roughness": 0.80}, # 2=Pants (тёмные потёртые джинсы)
		{"color": Color(0.18, 0.12, 0.08), "roughness": 0.82}, # 3=Hair (тёмно-каштановые волосы)
		{"color": Color(0.36, 0.39, 0.35), "roughness": 0.78}, # 4=Shirt (приглушённая серо-оливковая футболка)
		{"color": Color(0.13, 0.11, 0.10), "roughness": 0.52}, # 5=Shoes (тёмные кожаные ботинки)
	]
	for i in mini(mat_count, slot_specs.size()):
		var spec: Dictionary = slot_specs[i]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = spec["color"]
		mat.roughness = float(spec["roughness"])
		mesh_inst.set_surface_override_material(i, mat)


func _build_fallback_humanoid() -> void:
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.28
	cap.height = 1.45
	body.mesh = cap
	body.position = Vector3(0.0, 0.85, 0.0)
	var jmat := StandardMaterial3D.new()
	jmat.albedo_color = Color(0.16, 0.28, 0.48)
	body.material_override = jmat
	_visual_root.add_child(body)

	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.19
	sph.height = 0.38
	head.mesh = sph
	head.position = Vector3(0.0, 1.68, 0.0)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.86, 0.70, 0.58)
	head.material_override = smat
	_visual_root.add_child(head)

	var hand_anchor := Node3D.new()
	hand_anchor.name = "FallbackHandR"
	hand_anchor.position = Vector3(0.32, 1.25, -0.32)
	_visual_root.add_child(hand_anchor)
	_weapon_nodes["_hand_anchor"] = hand_anchor


func _attach_weapons_to_hand() -> void:
	var parent_node: Node3D = _hand_attachment if is_instance_valid(_hand_attachment) else (_weapon_nodes.get("_hand_anchor") as Node3D)
	if parent_node == null:
		parent_node = _visual_root

	for wid in WEAPON_SCENE_PATHS.keys():
		var scene_path: String = WEAPON_SCENE_PATHS[wid]
		var rig: Node3D = null
		if ResourceLoader.exists(scene_path):
			var packed := load(scene_path) as PackedScene
			if packed != null:
				rig = packed.instantiate() as Node3D
		if rig == null:
			rig = Node3D.new()
		rig.name = "Weapon_" + wid
		if is_instance_valid(_hand_attachment):
			# ИСПРАВЛЕНО: +90° по X ставит ствол (-Z) строго вдоль Hand_R (+Y = вперёд в прицеле),
			# прицел (+Y) вверх (+Z кости), а затвор АКС (+X) на правую сторону (+X кости)!
			rig.rotation_degrees = HAND_MOUNT_ROT_DEG
			rig.position = HAND_MOUNT_POS
		parent_node.add_child(rig)
		if rig.has_method("set_owner_is_player"):
			rig.call("set_owner_is_player", true)

		var muzzle: Marker3D = null
		if rig.has_method("get_muzzle_marker"):
			muzzle = rig.call("get_muzzle_marker") as Marker3D
		if muzzle == null:
			muzzle = rig.get_node_or_null("Muzzle") as Marker3D

		_weapon_nodes[wid] = rig
		if muzzle != null:
			_muzzle_points[wid] = muzzle


func get_weapon_rig(wid: String = "") -> Node3D:
	var target_id := wid if wid != "" else GameManager.current_weapon_id
	return _weapon_nodes.get(target_id, null) as Node3D


func get_weapon_pose_modifier() -> SkeletonModifier3D:
	return _weapon_pose_mod


func _input(event: InputEvent) -> void:
	if _is_dead or (is_in_car and not is_drive_by_passenger) or not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var sens := GameManager.mouse_sensitivity if GameManager.mouse_sensitivity > 0.0 else mouse_sensitivity
		_yaw -= mm.relative.x * sens
		_pitch = clampf(_pitch - mm.relative.y * sens, deg_to_rad(-45.0), deg_to_rad(65.0))
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if _is_dead or GameManager.in_cutscene or GameManager.ui_modal_open:
		return

	if event.is_action_pressed("interact", false, true):
		if _car_transitioning:
			return
		if is_drive_by_passenger:
			exit_drive_by_passenger(false)
			return
		if is_in_car:
			_exit_current_car()
		else:
			if GameManager.has_active_prompt_above(5):
				return
			_try_enter_nearest_car()
		return

	if _car_transitioning:
		return

	if is_in_car and not is_drive_by_passenger:
		return

	if event.is_action_pressed("slot_1", false, true):
		_switch_weapon_slot(1)
	elif event.is_action_pressed("slot_2", false, true):
		_switch_weapon_slot(2)
	elif event.is_action_pressed("slot_3", false, true):
		_switch_weapon_slot(3)
	elif event.is_action_pressed("slot_4", false, true):
		_switch_weapon_slot(4)
	elif event.is_action_pressed("reload", false, true):
		_start_reload()
	elif event.is_action_pressed("cover", false, true):
		if not is_drive_by_passenger:
			_toggle_cover()
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cycle_weapon(1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cycle_weapon(-1)


func _physics_process(delta: float) -> void:
	if _fire_cooldown > 0.0:
		_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	if _gunshot_wanted_cooldown > 0.0:
		_gunshot_wanted_cooldown = maxf(0.0, _gunshot_wanted_cooldown - delta)
	if _shoot_anim_timer > 0.0:
		_shoot_anim_timer = maxf(0.0, _shoot_anim_timer - delta)
	if _hit_react_timer > 0.0:
		_hit_react_timer = maxf(0.0, _hit_react_timer - delta)
	if _combat_ready_timer > 0.0:
		_combat_ready_timer = maxf(0.0, _combat_ready_timer - delta)
	if _land_anim_timer > 0.0:
		_land_anim_timer = maxf(0.0, _land_anim_timer - delta)
	if _skid_timer > 0.0:
		_skid_timer = maxf(0.0, _skid_timer - delta)
	if _pivot_turn_timer > 0.0:
		_pivot_turn_timer = maxf(0.0, _pivot_turn_timer - delta)
	if _walk_start_timer > 0.0:
		_walk_start_timer = maxf(0.0, _walk_start_timer - delta)
	if _walk_stop_timer > 0.0:
		_walk_stop_timer = maxf(0.0, _walk_stop_timer - delta)
	if _melee_combo_reset_timer > 0.0:
		_melee_combo_reset_timer = maxf(0.0, _melee_combo_reset_timer - delta)
		if _melee_combo_reset_timer <= 0.0:
			_melee_combo_index = 0
	if _action_anim_timer > 0.0:
		_action_anim_timer = maxf(0.0, _action_anim_timer - delta)
		if _action_anim_timer <= 0.0:
			_action_anim_name = ""

	_recoil_bloom = maxf(0.0, _recoil_bloom - delta * 0.085)
	_update_weapon_mechanics(delta)

	if _is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()

	if _is_dead:
		_bank_roll = lerpf(_bank_roll, 0.0, 10.0 * delta)
		_forward_lean = lerpf(_forward_lean, 0.0, 10.0 * delta)
		_visual_root.rotation.x = _forward_lean
		_visual_root.rotation.z = _bank_roll
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
			velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
			velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)
			move_and_slide()
		else:
			velocity = Vector3.ZERO
		return

	if _car_transitioning:
		_process_camera(delta)
		return

	if cutscene_actor_driven and GameManager.in_cutscene:
		velocity = Vector3.ZERO
		return

	if is_drive_by_passenger:
		_process_drive_by_passenger(delta)
		if not GameManager.in_cutscene and not GameManager.ui_modal_open:
			_process_combat()
		return

	if is_in_car:
		_process_in_car(delta)
		return

	if GameManager.in_cutscene or GameManager.ui_modal_open:
		velocity.x = 0.0
		velocity.z = 0.0
		_was_moving = false
		_was_sprinting_fast = false
		_is_sprinting_now = false
		_skid_timer = 0.0
		_pivot_turn_timer = 0.0
		_walk_start_timer = 0.0
		_walk_stop_timer = 0.0
		_bank_roll = lerpf(_bank_roll, 0.0, 12.0 * delta)
		_forward_lean = lerpf(_forward_lean, 0.0, 12.0 * delta)
		_visual_root.rotation.x = _forward_lean
		_visual_root.rotation.z = _bank_roll
		if cutscene_actor_driven:
			return
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		move_and_slide()
		_update_animations(false, false, false, delta)
		return

	_process_movement(delta)
	_process_camera(delta)
	_process_combat()
	_update_car_prompt()


func _process_in_car(delta: float) -> void:
	if not is_instance_valid(current_car):
		force_exit_car()
		return
	if GameManager.stamina < GameManager.max_stamina:
		_stamina_regen_delay = 0.0
		GameManager.set_stamina(minf(GameManager.max_stamina, GameManager.stamina + 24.0 * delta))
	global_transform = current_car.get_driver_seat_transform()
	_visual_root.position = Vector3(0.0, -0.06, -0.04)
	_visual_root.rotation = Vector3(0.0, PI, 0.0)
	_visual_root.scale = Vector3.ONE * 0.92
	_play_anim("Drive_Idle")
	if is_instance_valid(_weapon_pose_mod):
		_weapon_pose_mod.pose_enabled = false
	_refresh_weapon_visibility()


func enter_drive_by_passenger(car: CarBase, seat_mode: String = "window") -> void:
	if not is_instance_valid(car) or car.is_destroyed:
		return
	_clear_car_prompt()
	_cancel_active_reload()
	_in_cover = false
	_cover_peek_blend = 0.0
	_car_transitioning = false
	_action_anim_timer = 0.0
	_action_anim_name = ""

	collision_layer = 0
	collision_mask = 0
	if is_instance_valid(_col_shape):
		_col_shape.disabled = true
	velocity = Vector3.ZERO
	is_in_car = true
	is_drive_by_passenger = true
	drive_by_seat_mode = seat_mode
	current_car = car
	process_physics_priority = 12
	GameManager.current_car = car
	GameManager.is_drive_by_active = true
	GameManager.drive_by_state_changed.emit(true, seat_mode)

	# Автовыбор лучшего огнестрельного оружия для Drive-By, если были кулаки
	if GameManager.current_weapon_id == "fists":
		for candidate_w in ["aksu", "shotgun", "pm"]:
			if GameManager.owned_weapons.has(candidate_w):
				GameManager.select_weapon(candidate_w)
				break

	var car_fwd := car.global_transform.basis.z
	if seat_mode == "truck_back":
		car_fwd = -car_fwd
	_yaw = atan2(-car_fwd.x, -car_fwd.z)
	_pitch = -0.08
	if is_instance_valid(_camera):
		_camera.current = true
	if GameManager.game_started and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_refresh_weapon_visibility()


func exit_drive_by_passenger(returning_to_driver: bool = false) -> void:
	var old_car := current_car
	is_drive_by_passenger = false
	drive_by_seat_mode = "window"
	GameManager.is_drive_by_active = false
	GameManager.drive_by_state_changed.emit(false, "")
	if returning_to_driver:
		is_in_car = false
		current_car = null
		process_physics_priority = 0
		return
	var exit_pos := _find_safe_car_exit(old_car) if is_instance_valid(old_car) else global_position
	if is_instance_valid(old_car):
		old_car.ai_controlled = false
		old_car.ai_mode = "IDLE"
	is_in_car = false
	current_car = null
	_reset_after_car_exit(exit_pos)
	GameManager.current_car = null
	if is_instance_valid(old_car):
		GameManager.player_exited_car.emit(old_car)
	_refresh_weapon_visibility()


func enter_car_immediate(car: CarBase) -> void:
	if is_drive_by_passenger:
		exit_drive_by_passenger(true)
	enter_car(car, true)


func _process_drive_by_passenger(delta: float) -> void:
	if not is_instance_valid(current_car) or current_car.is_destroyed:
		exit_drive_by_passenger(false)
		return
	var dt := clampf(delta, 0.001, 0.05)

	# Пружинный возврат отдачи камеры во время Drive-By
	const CAM_K := 165.0
	const CAM_D := 18.5
	_cam_rec_pitch_v += (-CAM_K * _cam_rec_pitch - CAM_D * _cam_rec_pitch_v) * dt
	_cam_rec_pitch = clampf(_cam_rec_pitch + _cam_rec_pitch_v * dt, -0.05, 0.22)
	_cam_rec_yaw_v += (-CAM_K * _cam_rec_yaw - CAM_D * _cam_rec_yaw_v) * dt
	_cam_rec_yaw = clampf(_cam_rec_yaw + _cam_rec_yaw_v * dt, -0.12, 0.12)
	_cam_rec_roll_v += (-190.0 * _cam_rec_roll - 20.0 * _cam_rec_roll_v) * dt
	_cam_rec_roll = clampf(_cam_rec_roll + _cam_rec_roll_v * dt, -0.045, 0.045)
	_cam_rec_fov_v += (-150.0 * _cam_rec_fov - 17.0 * _cam_rec_fov_v) * dt
	_cam_rec_fov = clampf(_cam_rec_fov + _cam_rec_fov_v * dt, -1.5, 4.5)

	var aiming := Input.is_action_pressed("aim") and GameManager.current_weapon_id != "fists" and not _is_reloading
	var firing := (_shoot_anim_timer > 0.0 or Input.is_action_pressed("fire")) and GameManager.current_weapon_id != "fists" and not _is_reloading
	var leaning_out := aiming or firing

	if drive_by_seat_mode == "truck_back":
		var bed_xf := current_car.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.88, -1.85))
		global_transform = Transform3D(Basis.IDENTITY, bed_xf.origin)
		_visual_root.position = Vector3(0.0, -0.06, 0.0)
		_visual_root.rotation = Vector3(0.0, _yaw, 0.0)
		_visual_root.scale = Vector3.ONE * 0.94
	else:
		var seat_xf := current_car.get_passenger_seat_transform()
		var out_offset := current_car.global_transform.basis.x * (-0.30 if leaning_out else 0.0) + Vector3(0.0, 0.14 if leaning_out else 0.0, 0.0)
		global_transform = Transform3D(Basis.IDENTITY, seat_xf.origin + out_offset)
		_visual_root.position = Vector3(0.0, -0.06 if not leaning_out else 0.04, 0.0)
		_visual_root.rotation = Vector3(0.0, _yaw, 0.0)
		_visual_root.scale = Vector3.ONE * 0.92

	# Камера Drive-By (вынесена за правое окно / задний борт с полным обзором 360°)
	var pivot_y := 1.42 if drive_by_seat_mode == "truck_back" else 1.24
	_cam_pivot.position = Vector3(0.0, pivot_y, 0.0)
	_cam_pivot.rotation = Vector3(
		clampf(_pitch + _cam_rec_pitch, deg_to_rad(-38.0), deg_to_rad(52.0)),
		_yaw + _cam_rec_yaw,
		_cam_rec_roll
	)
	var target_len := 1.75 if aiming else 2.65
	var target_shoulder := 0.56 if aiming else 0.68
	_spring_arm.spring_length = lerpf(_spring_arm.spring_length, target_len, minf(1.0, 12.0 * dt))
	_spring_arm.position = Vector3(lerpf(_spring_arm.position.x, target_shoulder, minf(1.0, 12.0 * dt)), 0.12, 0.0)
	_camera.fov = lerpf(_camera.fov, (56.0 if aiming else 72.0) + _cam_rec_fov, minf(1.0, 12.0 * dt))
	if _shake_strength > 0.001:
		_camera.h_offset = randf_range(-_shake_strength, _shake_strength) * 0.3
		_camera.v_offset = randf_range(-_shake_strength, _shake_strength) * 0.3
		_shake_strength = move_toward(_shake_strength, 0.0, delta * 2.2)
	else:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0

	# Анимации Drive-By (158 клипов из humanoid_rig_master.glb)
	if _anim_ctrl != null and _anim_ctrl.is_ready():
		_anim_ctrl.set_bypass(true)
	if _is_reloading:
		_play_anim("Car_Passenger_Duck", 0.12)
	elif drive_by_seat_mode == "truck_back":
		_play_anim("Truck_Back_Aim_Fire" if leaning_out else "Crouch_Aim_Rifle", 0.12)
	elif firing:
		_play_anim("Car_Passenger_LeanOut_Fire", 0.10)
	elif aiming:
		_play_anim("Car_Passenger_LeanOut_Aim", 0.12)
	else:
		_play_anim("Car_Passenger_Idle", 0.16)

	if is_instance_valid(_weapon_pose_mod):
		var wid := GameManager.current_weapon_id
		var has_gun := wid != "fists" and not _is_reloading and leaning_out
		_weapon_pose_mod.pose_enabled = has_gun
		if has_gun:
			_weapon_pose_mod.weapon_type = wid
			_weapon_pose_mod.aim_pitch = clampf(_pitch, deg_to_rad(-35.0), deg_to_rad(45.0))
			_weapon_pose_mod.is_aiming = true
	_refresh_weapon_visibility()


func _process_camera(delta: float) -> void:
	var dt := clampf(delta, 0.001, 0.05)
	# Пружинный возврат отдачи камеры (CoD camera kick + FOV punch)
	const CAM_K := 165.0
	const CAM_D := 18.5
	_cam_rec_pitch_v += (-CAM_K * _cam_rec_pitch - CAM_D * _cam_rec_pitch_v) * dt
	_cam_rec_pitch = clampf(_cam_rec_pitch + _cam_rec_pitch_v * dt, -0.05, 0.22)
	_cam_rec_yaw_v += (-CAM_K * _cam_rec_yaw - CAM_D * _cam_rec_yaw_v) * dt
	_cam_rec_yaw = clampf(_cam_rec_yaw + _cam_rec_yaw_v * dt, -0.12, 0.12)
	_cam_rec_roll_v += (-190.0 * _cam_rec_roll - 20.0 * _cam_rec_roll_v) * dt
	_cam_rec_roll = clampf(_cam_rec_roll + _cam_rec_roll_v * dt, -0.045, 0.045)
	_cam_rec_fov_v += (-150.0 * _cam_rec_fov - 17.0 * _cam_rec_fov_v) * dt
	_cam_rec_fov = clampf(_cam_rec_fov + _cam_rec_fov_v * dt, -1.5, 4.5)

	var aiming := Input.is_action_pressed("aim") and GameManager.current_weapon_id != "fists"
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var on_floor := is_on_floor()
	var raw_sprint_blend := clampf((horiz_speed - WALK_SPEED * 0.88) / maxf(0.1, SPRINT_SPEED - WALK_SPEED * 0.88), 0.0, 1.0) if (_is_sprinting_now and not aiming and on_floor and GameManager.sprint_camera_fx) else 0.0
	var sprint_rate := 7.5 if raw_sprint_blend > _cam_sprint_blend else 5.2
	_cam_sprint_blend = lerpf(_cam_sprint_blend, raw_sprint_blend, minf(1.0, sprint_rate * dt))

	# Адреналиновый импульс на старте рывка в спринт (как в GTA 6 / RDR2)
	var sprint_active_now := _is_sprinting_now and not aiming and GameManager.sprint_camera_fx and horiz_speed > WALK_SPEED * 0.82
	if sprint_active_now and not _was_sprint_cam_active:
		_cam_sprint_burst = 1.0
	_was_sprint_cam_active = sprint_active_now
	_cam_sprint_burst = maxf(0.0, _cam_sprint_burst - dt * 2.2)
	var burst_curve := sin(_cam_sprint_burst * PI) if _cam_sprint_burst > 0.0 else 0.0
	sprint_cam_intensity = clampf(_cam_sprint_blend * 0.88 + burst_curve * 0.25, 0.0, 1.0)

	# Угловая скорость поворота камеры (для живого крена и смещения плеча в виражах)
	var yaw_delta := angle_difference(_cam_prev_yaw, _yaw)
	_cam_prev_yaw = _yaw
	var raw_yaw_vel := clampf(yaw_delta / dt, -5.5, 5.5)
	_cam_yaw_vel = lerpf(_cam_yaw_vel, raw_yaw_vel, minf(1.0, 10.0 * dt))

	# Плавное покачивание (head_bob) с ударным профилем постановки стопы + органический ручной оператор
	var move_bob_target := clampf(horiz_speed / SPRINT_SPEED, 0.0, 1.0) if (on_floor and horiz_speed > 0.45) else 0.0
	_cam_bob_weight = lerpf(_cam_bob_weight, move_bob_target, minf(1.0, 9.5 * dt))
	_cam_handheld_t += dt * lerpf(1.0, 2.35, _cam_sprint_blend)

	var bob_x := 0.0
	var bob_y := 0.0
	var step_roll := 0.0
	var handheld_pitch := 0.0
	var handheld_yaw := 0.0
	var handheld_roll := 0.0
	if _cam_bob_weight > 0.01:
		var speed_norm := clampf(horiz_speed / SPRINT_SPEED, 0.0, 1.0)
		var bob_freq := lerpf(6.4, 12.4, speed_norm)
		_cam_bob_phase += dt * bob_freq
		var amp_scale := 0.22 if aiming else 1.0
		# Асимметричный импульс постановки стопы: резкий микро-удар вниз и мягкий упругий подъём
		var foot_impact := -pow(absf(sin(_cam_bob_phase)), 1.65)
		var amp_y := lerpf(0.017, 0.068, _cam_sprint_blend * 0.72 + speed_norm * 0.28) * amp_scale
		var amp_x := lerpf(0.010, 0.036, _cam_sprint_blend * 0.72 + speed_norm * 0.28) * amp_scale
		bob_y = (foot_impact + 0.35) * amp_y * _cam_bob_weight
		bob_x = cos(_cam_bob_phase) * amp_x * _cam_bob_weight
		step_roll = sin(_cam_bob_phase) * deg_to_rad(1.45) * _cam_sprint_blend * _cam_bob_weight * amp_scale
		if not aiming and _cam_sprint_blend > 0.05:
			# Операторский микродрейф «ручной камеры» на быстром беге (сумма некратных гармоник)
			var hh := _cam_sprint_blend * _cam_bob_weight
			handheld_pitch = (sin(_cam_handheld_t * 3.7) * 0.55 + cos(_cam_handheld_t * 6.3) * 0.45) * 0.0085 * hh
			handheld_yaw = (cos(_cam_handheld_t * 2.9) * 0.6 + sin(_cam_handheld_t * 5.1) * 0.4) * 0.0065 * hh
			handheld_roll = (sin(_cam_handheld_t * 4.1) * 0.5 + cos(_cam_handheld_t * 7.4) * 0.5) * 0.009 * hh
	elif on_floor:
		_cam_idle_breath_phase += dt * 1.45
		bob_y = sin(_cam_idle_breath_phase) * (0.002 if aiming else 0.0055)

	# Крен камеры при виражах, стрейфе и беге + ритм шагов + импульс отдачи
	var corner_roll := clampf(_cam_yaw_vel * lerpf(0.005, 0.018, _cam_sprint_blend), -0.048, 0.048)
	var target_cam_roll := 0.0 if aiming else clampf(_bank_roll * 0.22 + corner_roll + step_roll + handheld_roll, -0.058, 0.058)
	_cam_roll = lerpf(_cam_roll, target_cam_roll, minf(1.0, 10.5 * dt))
	var sprint_pitch_dip := -0.022 * _cam_sprint_blend - 0.018 * burst_curve
	_cam_pivot.rotation = Vector3(
		clampf(_pitch + _cam_rec_pitch + sprint_pitch_dip + handheld_pitch, deg_to_rad(-55.0), deg_to_rad(72.0)),
		_yaw + _cam_rec_yaw + handheld_yaw,
		_cam_roll + _cam_rec_roll
	)

	# Пружинная инерция 2-го порядка для точки опоры камеры (упругий рывок на старте, мягкий догон на стопе)
	var lag_scale := 0.007 if aiming else lerpf(0.032, 0.048, _cam_sprint_blend)
	var raw_lag := Vector3(-velocity.x * lag_scale, clampf(-velocity.y * 0.020, -0.16, 0.12), -velocity.z * lag_scale)
	var horiz_lag := Vector2(raw_lag.x, raw_lag.z)
	var max_lag := CAM_LAG_MAX * (0.24 if aiming else lerpf(0.78, 1.12, _cam_sprint_blend))
	if horiz_lag.length() > max_lag:
		horiz_lag = horiz_lag.normalized() * max_lag
		raw_lag.x = horiz_lag.x
		raw_lag.z = horiz_lag.y
	var lag_k := 95.0 if aiming else lerpf(42.0, 32.0, _cam_sprint_blend)
	var lag_d := 19.0 if aiming else lerpf(11.5, 9.2, _cam_sprint_blend)
	var lag_accel := (raw_lag - _cam_lag_offset) * lag_k - _cam_lag_vel * lag_d
	_cam_lag_vel += lag_accel * dt
	_cam_lag_offset += _cam_lag_vel * dt

	# Пружинный провал камеры при приземлении
	var dip_accel := (-98.0 * _cam_land_dip - 15.5 * _cam_land_dip_v)
	_cam_land_dip_v += dip_accel * dt
	_cam_land_dip = clampf(_cam_land_dip + _cam_land_dip_v * dt, -0.26, 0.08)

	var cover_cam_drop := -0.22 * (1.0 - _cover_peek_blend * 0.7) if _in_cover else 0.0
	var sprint_cam_drop := -0.075 * _cam_sprint_blend
	_cam_pivot.position = Vector3(0.0, CAM_PIVOT_HEIGHT + _cam_land_dip + cover_cam_drop + sprint_cam_drop, 0.0) + _cam_lag_offset

	# Целевые параметры камеры Over-the-Shoulder (GTA 6 динамика: ближе, центрированнее, шире FOV на спринте)
	var sprint_target_len := lerpf(CAM_LEN_EXPLORE, CAM_LEN_SPRINT, _cam_sprint_blend) - (CAM_LEN_SPRINT - CAM_LEN_SPRINT_BURST) * burst_curve
	var target_len := CAM_LEN_AIM if aiming else sprint_target_len
	var turn_shoulder_bias := 0.0 if aiming else clampf(-_cam_yaw_vel * 0.032 * _cam_sprint_blend, -0.12, 0.12)
	var desired_shoulder := CAM_SHOULDER_AIM if aiming else (lerpf(CAM_SHOULDER_EXPLORE, CAM_SHOULDER_SPRINT, _cam_sprint_blend) + turn_shoulder_bias)
	if _in_cover and _cover_peek_blend > 0.02:
		desired_shoulder += _cover_peek_side * 0.28 * _cover_peek_blend
	var target_y := 0.06 if aiming else (-0.03 * _cam_sprint_blend)
	var sprint_fov := lerpf(CAM_FOV_EXPLORE, CAM_FOV_SPRINT, _cam_sprint_blend) + burst_curve * 2.8
	var target_fov := (CAM_FOV_AIM if aiming else sprint_fov) + _cam_rec_fov

	# Умная проверка боковой стены для правого смещения плеча, чтобы SpringArm не уходил в стену
	var safe_shoulder := desired_shoulder
	var space := get_world_3d().direct_space_state
	if space != null and desired_shoulder > 0.05:
		var pivot_origin := _cam_pivot.global_position
		var right_dir := _cam_pivot.global_transform.basis.x.normalized()
		var check_dist := desired_shoulder + CAM_SPRING_MARGIN
		var side_q := PhysicsRayQueryParameters3D.create(pivot_origin, pivot_origin + right_dir * check_dist, 1)
		side_q.exclude = [get_rid()]
		var side_hit := space.intersect_ray(side_q)
		if not side_hit.is_empty():
			var hit_dist := pivot_origin.distance_to(side_hit["position"] as Vector3)
			safe_shoulder = clampf(hit_dist - CAM_SPRING_MARGIN, 0.0, desired_shoulder)

	var shoulder_rate := 20.0 if safe_shoulder < _cam_shoulder_smooth else 10.0
	_cam_shoulder_smooth = lerpf(_cam_shoulder_smooth, safe_shoulder, minf(1.0, shoulder_rate * dt))

	_spring_arm.margin = CAM_SPRING_MARGIN
	_spring_arm.spring_length = lerpf(_spring_arm.spring_length, target_len, minf(1.0, 9.5 * dt))
	_spring_arm.position.x = _cam_shoulder_smooth
	_spring_arm.position.y = lerpf(_spring_arm.position.y, target_y, minf(1.0, 10.5 * dt))
	_camera.fov = lerpf(_camera.fov, target_fov, minf(1.0, 8.5 * dt))

	# Встряска камеры (выстрелы, удары, торможение, тяжёлое приземление)
	var shake_x := 0.0
	var shake_y := 0.0
	if _shake_strength > 0.001:
		shake_x = randf_range(-_shake_strength, _shake_strength)
		shake_y = randf_range(-_shake_strength, _shake_strength)
		_shake_strength = lerpf(_shake_strength, 0.0, minf(1.0, 14.0 * dt))
	else:
		_shake_strength = 0.0

	_camera.h_offset = bob_x + shake_x
	_camera.v_offset = bob_y + shake_y


func _process_movement(delta: float) -> void:
	var on_floor_before := is_on_floor()
	if not on_floor_before:
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump") and _action_anim_timer <= 0.0:
		velocity.y = JUMP_VELOCITY
		_skid_timer = 0.0
		_pivot_turn_timer = 0.0
		_walk_start_timer = 0.0
		_walk_stop_timer = 0.0
		_play_sfx("jump", global_position)

	var input_vec := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_forward", "move_backward")
	)

	var aiming := Input.is_action_pressed("aim") and GameManager.current_weapon_id != "fists"

	# Режим укрытия на [Q]: скольжение вдоль стены (A/D) и выглядывание на ПКМ
	if _in_cover:
		if not on_floor_before or Input.is_action_just_pressed("jump") or input_vec.y > 0.72:
			_in_cover = false
			_cover_peek_blend = 0.0
			GameManager.set_interaction_prompt("cover_hint", "", false, 3)
		else:
			GameManager.set_interaction_prompt("cover_hint", "[C] Выйти из укрытия  |  [A/D] Вдоль  |  [ПКМ] Выглянуть", true, 3)
			var wall_tangent := Vector3(-_cover_normal.z, 0.0, _cover_normal.x).normalized()
			var cam_right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
			var slide_sign := 1.0 if wall_tangent.dot(cam_right) >= 0.0 else -1.0
			var slide_input := input_vec.x * slide_sign
			var cover_vel := Vector3.ZERO
			if absf(slide_input) > 0.1 and not aiming:
				var space := get_world_3d().direct_space_state
				var probe_origin := global_position + Vector3(0.0, 0.9, 0.0) + wall_tangent * (signf(slide_input) * 0.55)
				var wall_q := PhysicsRayQueryParameters3D.create(probe_origin, probe_origin - _cover_normal * 1.6, 1 | 4)
				wall_q.exclude = [get_rid()]
				if space == null or not space.intersect_ray(wall_q).is_empty():
					cover_vel = wall_tangent * (slide_input * 2.6)
					_cover_peek_side = signf(slide_input)
			_cover_peek_blend = lerpf(_cover_peek_blend, 1.0 if aiming else 0.0, minf(1.0, 12.0 * delta))
			velocity.x = lerpf(velocity.x, cover_vel.x, minf(1.0, 14.0 * delta))
			velocity.z = lerpf(velocity.z, cover_vel.z, minf(1.0, 14.0 * delta))
			move_and_slide()
			# ИСПРАВЛЕНО: в укрытии стоим спиной к стене (лицом по _cover_normal), а ноги НЕ проваливаются в землю!
			var face_yaw := _yaw if (aiming or _shoot_anim_timer > 0.0) else atan2(-_cover_normal.x, -_cover_normal.z)
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, face_yaw, minf(1.0, 14.0 * delta))
			_visual_root.position.y = lerpf(_visual_root.position.y, 0.0, minf(1.0, 14.0 * delta))
			_visual_root.rotation.x = lerpf(_visual_root.rotation.x, 0.0, minf(1.0, 12.0 * delta))
			_visual_root.rotation.z = lerpf(_visual_root.rotation.z, 0.0, minf(1.0, 12.0 * delta))
			_was_moving = cover_vel.length() > 0.3
			_is_sprinting_now = false
			_update_animations(_was_moving, false, aiming, delta)
			return
	else:
		_visual_root.position.y = lerpf(_visual_root.position.y, 0.0, minf(1.0, 14.0 * delta))

	var cam_basis := Basis(Vector3.UP, _yaw)
	var move_dir := (cam_basis * Vector3(input_vec.x, 0.0, input_vec.y))
	move_dir.y = 0.0
	var moving := move_dir.length() > 0.08
	if moving:
		move_dir = move_dir.normalized()

	var wants_slow_walk := ((Input.is_action_pressed("walk_slow") if InputMap.has_action("walk_slow") else false) or Input.is_key_pressed(KEY_ALT)) and not aiming
	var wants_sprint := Input.is_action_pressed("sprint") and moving and not aiming and not _is_reloading and not wants_slow_walk and GameManager.stamina > 1.0 and _action_anim_timer <= 0.0
	_is_sprinting_now = wants_sprint

	if wants_sprint:
		_stamina_regen_delay = 0.55
		GameManager.set_stamina(GameManager.stamina - 18.0 * delta)
	else:
		if _stamina_regen_delay > 0.0:
			_stamina_regen_delay -= delta
		elif GameManager.stamina < GameManager.max_stamina:
			GameManager.set_stamina(GameManager.stamina + 14.0 * delta)

	# 3 темпа движения: спокойный шаг (Alt), бег трусцой (WASD), спринт (Shift) + прицеливание
	var target_speed := WALK_SPEED
	if aiming:
		target_speed = AIM_MOVE_SPEED
	elif wants_sprint:
		target_speed = SPRINT_SPEED
	elif wants_slow_walk:
		target_speed = SLOW_WALK_SPEED

	if GameManager.speed_buff_timer > 0.0:
		target_speed *= 1.28
	if _action_anim_timer > 0.0:
		target_speed *= 0.15

	var horiz_vel := Vector2(velocity.x, velocity.z)
	var horiz_speed := horiz_vel.length()
	var desired_dir_2d := Vector2(move_dir.x, move_dir.z)

	# События переходов инерции: старт, резкий разворот на 180°, мягкая остановка и торможение со спринта
	if on_floor_before and not aiming and _action_anim_timer <= 0.0:
		if moving and not _was_moving:
			_skid_timer = 0.0
			_walk_stop_timer = 0.0
			if horiz_speed < 0.45 and not wants_sprint:
				_walk_start_timer = 0.22
		elif moving and horiz_speed >= WALK_SPEED * 0.72 and _pivot_turn_timer <= 0.0:
			var cur_dir_2d := horiz_vel / horiz_speed
			if cur_dir_2d.dot(desired_dir_2d) < -0.55:
				_pivot_turn_timer = 0.34
				_skid_timer = 0.0
				_walk_start_timer = 0.0
				_walk_stop_timer = 0.0
				_current_anim = ""
				_shake_strength = maxf(_shake_strength, 0.022)
		elif not moving and _was_moving:
			_walk_start_timer = 0.0
			if _was_sprinting_fast or horiz_speed >= SPRINT_SPEED * 0.68:
				_skid_timer = 0.38
				_walk_stop_timer = 0.0
				_current_anim = ""
				_shake_strength = maxf(_shake_strength, 0.028)
				_play_sfx(_get_footstep_sfx(), global_position, -7.0, 0.85)
			elif horiz_speed >= SLOW_WALK_SPEED * 0.75:
				_walk_stop_timer = 0.22

	# Разгон, инерционный поворот по дуге и торможение с весом
	if moving:
		var target_vel := desired_dir_2d * target_speed
		if not on_floor_before:
			horiz_vel = horiz_vel.move_toward(target_vel, ACCEL_AIR * delta)
		elif _pivot_turn_timer > 0.0:
			# Резкое гашение старого импульса при развороте на 180° с переносом веса
			horiz_vel = horiz_vel.move_toward(target_vel * 0.45, DECEL_SKID * 1.55 * delta)
		else:
			var accel := ACCEL_SPRINT if wants_sprint else ACCEL_GROUND
			if horiz_speed > 0.6 and not aiming:
				var cur_dir_2d := horiz_vel / horiz_speed
				var align := cur_dir_2d.dot(desired_dir_2d)
				# В крутых поворотах на бегу импульс поворачивается чуть мягче (ощущение веса)
				if align < 0.5:
					accel *= lerpf(0.76, 1.0, clampf((align + 1.0) * 0.5, 0.0, 1.0))
			horiz_vel = horiz_vel.move_toward(target_vel, accel * delta)
	else:
		var decel := DECEL_GROUND
		if not on_floor_before:
			decel = ACCEL_AIR * 0.65
		elif _skid_timer > 0.0:
			decel = DECEL_SKID
		horiz_vel = horiz_vel.move_toward(Vector2.ZERO, decel * delta)

	velocity.x = horiz_vel.x
	velocity.z = horiz_vel.y

	if not is_on_floor():
		_air_min_vel_y = minf(_air_min_vel_y, velocity.y)

	move_and_slide()

	var on_floor := is_on_floor()
	if not _was_on_floor and on_floor:
		_play_sfx("land", global_position)
		_footstep_timer = 0.15
		if _air_min_vel_y < -2.0:
			var heavy := _air_min_vel_y < -9.0
			_land_anim_timer = 0.30 if heavy else 0.22
			_land_anim_name = "Land_Heavy" if heavy else "Land_Soft"
			_cam_land_dip_v = -2.2 if heavy else -1.05
			if heavy:
				_shake_strength = maxf(_shake_strength, 0.09)
			_current_anim = ""
		_air_min_vel_y = 0.0
	elif on_floor:
		_air_min_vel_y = 0.0
	_was_on_floor = on_floor

	var post_horiz_vel := Vector2(velocity.x, velocity.z)
	var post_speed := post_horiz_vel.length()
	_was_moving = moving
	_was_sprinting_fast = wants_sprint and post_speed >= SPRINT_SPEED * 0.72

	if on_floor and post_speed > 0.65 and _action_anim_timer <= 0.0 and _skid_timer <= 0.0:
		_footstep_timer -= delta
		if _footstep_timer <= 0.0:
			if wants_sprint:
				_footstep_timer = 0.26
			elif aiming:
				_footstep_timer = 0.48
			elif wants_slow_walk or post_speed < SLOW_WALK_SPEED * 1.15:
				_footstep_timer = 0.56
			else:
				_footstep_timer = 0.38
			_play_sfx(_get_footstep_sfx(), global_position, -10.0, randf_range(0.92, 1.08))
	else:
		_footstep_timer = 0.0

	# Поворот модели по дуге (скорость зависит от темпа) + наклон корпуса в поворотах (banking)
	var target_bank_roll := 0.0
	var target_forward_lean := 0.0
	if aiming or _shoot_anim_timer > 0.0:
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, _yaw, minf(1.0, 16.0 * delta))
	elif moving or post_speed > 0.35:
		var face_vec := Vector2(move_dir.x, move_dir.z) if moving else post_horiz_vel
		if face_vec.length_squared() > 0.001:
			var target_yaw := atan2(-face_vec.x, -face_vec.y)
			var speed_ratio := clampf(post_speed / SPRINT_SPEED, 0.0, 1.0)
			var turn_rate := lerpf(11.0, 5.8, speed_ratio)
			if _pivot_turn_timer > 0.0:
				turn_rate = 12.5
			var yaw_diff := angle_difference(_visual_root.rotation.y, target_yaw)
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, minf(1.0, turn_rate * delta))
			target_bank_roll = clampf(-yaw_diff * speed_ratio * 0.24, -0.14, 0.14)
			if _skid_timer > 0.0:
				target_forward_lean = 0.065
			elif moving:
				target_forward_lean = -0.055 * clampf((post_speed - WALK_SPEED * 0.45) / maxf(0.1, SPRINT_SPEED - WALK_SPEED * 0.45), 0.0, 1.0)

	_bank_roll = lerpf(_bank_roll, target_bank_roll, minf(1.0, 9.0 * delta))
	_forward_lean = lerpf(_forward_lean, target_forward_lean, minf(1.0, 8.5 * delta))
	_visual_root.rotation.z = _bank_roll
	_visual_root.rotation.x = _forward_lean

	_update_animations(moving, wants_sprint, aiming, delta)


func _update_animations(moving: bool, sprinting: bool, aiming: bool, delta: float = 0.0) -> void:
	var wid := GameManager.current_weapon_id
	var has_firearm := (wid != "fists" and wid != "")
	var horiz_speed := Vector2(velocity.x, velocity.z).length()

	if _anim_ctrl != null and _anim_ctrl.is_ready():
		_anim_ctrl.set_bypass(GameManager.in_cutscene or cutscene_actor_driven)

	if is_instance_valid(_weapon_pose_mod):
		var rig := _weapon_nodes.get(wid) as Node3D
		_weapon_pose_mod.pose_enabled = has_firearm and not is_in_car and not _car_transitioning and not _cutscene_hide_weapon and not _is_dead and not GameManager.in_cutscene and _action_anim_timer <= 0.0
		_weapon_pose_mod.weapon_id = wid
		_weapon_pose_mod.weapon_rig = rig
		_weapon_pose_mod.aiming = aiming
		_weapon_pose_mod.firing_recent = _shoot_anim_timer > 0.0
		_weapon_pose_mod.aim_pitch = _pitch + _cam_rec_pitch
		_weapon_pose_mod.look_yaw_vel = _cam_yaw_vel
		_weapon_pose_mod.move_speed_norm = clampf(horiz_speed / WALK_SPEED, 0.0, 1.4)
		_weapon_pose_mod.is_sprinting = sprinting
		_weapon_pose_mod.in_cover = _in_cover
		_weapon_pose_mod.cover_peek_blend = _cover_peek_blend
		_weapon_pose_mod.cover_peek_side = _cover_peek_side

	_refresh_weapon_visibility()

	if _action_anim_timer > 0.0 and _action_anim_name != "":
		_idle_timer = 0.0
		_idle_variant = "Idle"
		_play_anim(_action_anim_name, 0.16)
		return
	if _hit_react_timer > 0.0:
		_idle_timer = 0.0
		_idle_variant = "Idle"
		_play_anim("Hit_React", 0.10)
		return
	if _shoot_anim_timer > 0.0 and not has_firearm:
		_idle_timer = 0.0
		_idle_variant = "Idle"
		var combo_anim := "Punch_Combo_" + str(clampi(_melee_combo_index, 1, 3))
		_play_anim(combo_anim, 0.10)
		return
	if not is_on_floor():
		_idle_timer = 0.0
		_idle_variant = "Idle"
		if velocity.y < -2.0:
			_play_anim("Fall_Loop", 0.18)
		else:
			_play_anim("Jump", 0.12)
		return
	if _land_anim_timer > 0.0 and not moving:
		_idle_timer = 0.0
		_idle_variant = "Idle"
		_play_anim(_land_anim_name, 0.10)
		return
	if _in_cover:
		_idle_timer = 0.0
		_idle_variant = "Idle"
		var cov_anim := ""
		if horiz_speed > 0.35:
			cov_anim = "Cover_Move_R" if _cover_peek_side >= 0.0 else "Cover_Move_L"
		else:
			cov_anim = "Cover_Idle_R" if _cover_peek_side >= 0.0 else "Cover_Idle_L"
		if _anim_ctrl != null and _anim_ctrl.has_state(cov_anim):
			_play_anim(cov_anim, 0.16)
			return

	if _skid_timer > 0.0 and not moving:
		_idle_timer = 0.0
		_idle_variant = "Idle"
		_play_anim("Sprint_Stop_Skid", 0.12)
		return
	if _pivot_turn_timer > 0.0 and moving:
		_idle_timer = 0.0
		_idle_variant = "Idle"
		_play_anim("Turn_180_Pivot", 0.12)
		return
	if _walk_stop_timer > 0.0 and not moving and horiz_speed > 0.15:
		_idle_timer = 0.0
		_idle_variant = "Idle"
		_play_anim("Walk_Stop", 0.14)
		return
	if moving or horiz_speed > 0.35:
		_idle_timer = 0.0
		_idle_variant = "Idle"
		if _walk_start_timer > 0.0 and moving and horiz_speed < SLOW_WALK_SPEED * 1.1 and not aiming:
			_play_anim("Walk_Start", 0.14)
			return
		# Используем AnimationTree (BlendSpace1D свободный бег / BlendSpace2D 8-way боевой стрейф)
		if _anim_ctrl != null and _anim_ctrl.is_ready() and not GameManager.in_cutscene and not cutscene_actor_driven:
			var speed_norm := clampf(horiz_speed / SPRINT_SPEED, 0.0, 1.0)
			var use_strafe := aiming or (_shoot_anim_timer > 0.0 and has_firearm)
			var local_vec := Vector2(0.0, speed_norm)
			if use_strafe and is_instance_valid(_visual_root):
				var v_fwd := -_visual_root.global_transform.basis.z
				var v_right := _visual_root.global_transform.basis.x
				v_fwd.y = 0.0
				v_right.y = 0.0
				v_fwd = v_fwd.normalized() if v_fwd.length_squared() > 0.001 else Vector3.FORWARD
				v_right = v_right.normalized() if v_right.length_squared() > 0.001 else Vector3.RIGHT
				var vel_flat := Vector3(velocity.x, 0.0, velocity.z)
				var ref_spd := maxf(AIM_MOVE_SPEED, 1.0)
				local_vec = Vector2(
					clampf(vel_flat.dot(v_right) / ref_spd, -1.0, 1.0),
					clampf(vel_flat.dot(v_fwd) / ref_spd, -1.0, 1.0)
				)
			var tscale := clampf(lerpf(0.85, 1.18, speed_norm), 0.78, 1.22)
			_anim_ctrl.update_locomotion(speed_norm, local_vec, use_strafe, tscale, maxf(delta, 0.016))
			_current_anim = "loco"
			return
		# Фолбэк на AnimationPlayer
		if sprinting and horiz_speed >= SPRINT_SPEED * 0.80:
			_play_anim("Sprint", 0.18, clampf(horiz_speed / 8.2, 0.92, 1.18))
		elif sprinting or horiz_speed > WALK_SPEED * 1.12:
			_play_anim("Run", 0.18, clampf(horiz_speed / 6.8, 0.88, 1.16))
		elif horiz_speed > SLOW_WALK_SPEED * 1.25:
			_play_anim("Jog", 0.18, clampf(horiz_speed / 5.0, 0.80, 1.18))
		else:
			_play_anim("Walk", 0.18, clampf(horiz_speed / 2.6, 0.68, 1.15))
		return

	# Стоит на месте: боевая стойка после ударов или живая смена idle-поз
	if wid == "fists" and _combat_ready_timer > 0.0:
		_idle_timer = 0.0
		_idle_variant = "Idle"
		_play_anim("Idle_CombatReady", 0.18)
	elif wid == "fists" and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		_idle_timer += delta
		if _idle_timer >= 4.5:
			_idle_timer = 0.0
			var variants := ["Idle", "Idle_LookAround", "Idle_HandsInPockets"]
			_idle_variant_idx = (_idle_variant_idx + 1) % variants.size()
			_idle_variant = variants[_idle_variant_idx]
		if _idle_variant == "Idle" and _anim_ctrl != null and _anim_ctrl.is_ready():
			_anim_ctrl.update_locomotion(0.0, Vector2.ZERO, false, 1.0, maxf(delta, 0.016))
			_current_anim = "loco"
		else:
			_play_anim(_idle_variant, 0.24)
	else:
		_idle_timer = 0.0
		_idle_variant = "Idle"
		if _anim_ctrl != null and _anim_ctrl.is_ready() and not GameManager.in_cutscene and not cutscene_actor_driven:
			_anim_ctrl.update_locomotion(0.0, Vector2.ZERO, aiming, 1.0, maxf(delta, 0.016))
			_current_anim = "loco"
		else:
			_play_anim("Idle", 0.20)


func _process_combat() -> void:
	if _is_reloading or _action_anim_timer > 0.0:
		return
	var wid := GameManager.current_weapon_id
	var data: Dictionary = GameManager.WEAPON_DATA.get(wid, GameManager.WEAPON_DATA["fists"])
	var is_auto: bool = bool(data.get("auto", false))
	var wants_fire := Input.is_action_pressed("fire") if is_auto else Input.is_action_just_pressed("fire")
	if not wants_fire or _fire_cooldown > 0.0:
		return

	if wid == "fists":
		_perform_melee(data)
		return

	var wstate: Dictionary = GameManager.owned_weapons.get(wid, {"clip": 0, "reserve": 0})
	var clip: int = int(wstate.get("clip", 0))
	if clip <= 0:
		if int(wstate.get("reserve", 0)) > 0:
			_start_reload()
		else:
			_play_sfx("empty_click", global_position)
			_fire_cooldown = 0.25
		return

	# Стрельба
	wstate["clip"] = clip - 1
	GameManager.ammo_changed.emit(wid, wstate["clip"], wstate["reserve"])
	_fire_cooldown = float(data["fire_rate"])
	_shoot_anim_timer = maxf(0.42, _fire_cooldown + 0.22)
	_visual_root.rotation.y = _yaw

	var rig := _weapon_nodes.get(wid) as Node3D
	var muzzle_pos := _get_muzzle_pos(wid)
	var cam_origin := _camera.global_position
	var cam_fwd := -_camera.global_transform.basis.z
	var cam_right := _camera.global_transform.basis.x
	var cam_up := _camera.global_transform.basis.y
	var max_range := float(data["range"])
	var pellets := int(data["pellets"])
	var hero_prof := GameManager.get_hero_profile()
	var spread_mult := float(hero_prof.get("drive_by_spread_mult", 1.0)) if is_drive_by_passenger else 1.0
	var base_spread := (float(data["spread"]) + _recoil_bloom) * spread_mult
	var dmg := float(data["damage"])

	# WeaponRig обрабатывает ход затвора (+ затворную задержку при clip==0), вспышку, дымок,
	# пул 3D-гильз из EjectionPort и пружинную отдачу самого ствола!
	if is_instance_valid(rig) and rig.has_method("trigger_fire"):
		rig.call("trigger_fire", int(wstate["clip"]), true)

	var vfx := VfxManager.get_or_create(get_tree())
	_play_sfx("shot_" + wid, muzzle_pos)
	_notify_nearby_danger(global_position)

	if wid in ["pm", "shotgun", "aksu"] and GameManager.wanted_level >= 1 and not GameManager.police_armed_escalation:
		GameManager.notify_armed_resistance(global_position, "Применение огнестрельного оружия")
	elif _gunshot_wanted_cooldown <= 0.0:
		_gunshot_wanted_cooldown = 4.2
		GameManager.add_wanted_heat(24.0, 2, global_position, "Стрельба в городе")

	var space := get_world_3d().direct_space_state
	var ray_exclude: Array[RID] = [get_rid()]
	if is_drive_by_passenger and is_instance_valid(current_car):
		ray_exclude.append(current_car.get_rid())
	var hit_any_kill := false
	var hit_any_target := false

	for i in pellets:
		var spread_x := randf_range(-base_spread, base_spread)
		var spread_y := randf_range(-base_spread, base_spread)
		var ray_dir := (cam_fwd + cam_right * spread_x + cam_up * spread_y).normalized()
		var cam_query := PhysicsRayQueryParameters3D.create(cam_origin, cam_origin + ray_dir * max_range, 1 | 4 | 8)
		cam_query.exclude = ray_exclude
		var cam_hit := space.intersect_ray(cam_query)
		var target_pt := cam_origin + ray_dir * max_range
		if not cam_hit.is_empty():
			target_pt = cam_hit["position"]

		# Проверка траектории от дула до цели
		var muzzle_dir := (target_pt - muzzle_pos).normalized()
		var muzzle_query := PhysicsRayQueryParameters3D.create(muzzle_pos, target_pt + muzzle_dir * 0.2, 1 | 4 | 8)
		muzzle_query.exclude = ray_exclude
		var hit := space.intersect_ray(muzzle_query)

		var final_pt := target_pt
		if not hit.is_empty():
			final_pt = hit["position"]
			var hit_normal: Vector3 = hit["normal"]
			var collider: Object = hit["collider"]
			var surface := _classify_surface(collider)
			if vfx != null:
				vfx.spawn_impact(final_pt, hit_normal, surface)
			if collider != null:
				var dmg_target := _resolve_damage_target(collider)
				if dmg_target != null and dmg_target.has_method("take_damage"):
					hit_any_target = true
					var killed: bool = bool(dmg_target.call("take_damage", dmg, global_position, muzzle_dir))
					if killed:
						hit_any_kill = true

		if vfx != null:
			vfx.spawn_tracer(muzzle_pos, final_pt)

	if hit_any_target:
		GameManager.hitmarker_triggered.emit(hit_any_kill)

	# Физическая пружинная отдача 3.0 (учёт перка Олега recoil_mult = 0.72)
	_slide_kick = 1.0
	var recoil_mult := float(hero_prof.get("recoil_mult", 1.0))
	var recoil := float(data["recoil"]) * recoil_mult
	if is_instance_valid(_weapon_pose_mod):
		_weapon_pose_mod.add_recoil_impulse(wid)

	if wid == "pm":
		_cam_rec_pitch_v += 0.42
		_cam_rec_yaw_v += randf_range(-0.18, 0.18)
		_cam_rec_roll_v += randf_range(-0.14, 0.14)
		_cam_rec_fov_v += 11.0
		_pitch = clampf(_pitch + recoil * 0.32, deg_to_rad(-45.0), deg_to_rad(65.0))
	elif wid == "shotgun":
		_cam_rec_pitch_v += 1.45
		_cam_rec_yaw_v += randf_range(-0.42, 0.42)
		_cam_rec_roll_v += randf_range(-0.48, 0.48)
		_cam_rec_fov_v += 38.0
		_pitch = clampf(_pitch + recoil * 0.55, deg_to_rad(-45.0), deg_to_rad(65.0))
	else: # aksu
		_cam_rec_pitch_v += 0.36
		_cam_rec_yaw_v += randf_range(-0.24, 0.24)
		_cam_rec_roll_v += randf_range(-0.22, 0.22)
		_cam_rec_fov_v += 14.0
		_pitch = clampf(_pitch + recoil * 0.40, deg_to_rad(-45.0), deg_to_rad(65.0))
		_yaw += randf_range(-recoil * 0.18, recoil * 0.18)

	_recoil_bloom = minf(0.085, _recoil_bloom + recoil * 0.42)
	_shake_strength = maxf(_shake_strength, recoil * 1.95)

	if wid == "shotgun":
		var flat_fwd := Vector3(cam_fwd.x, 0.0, cam_fwd.z)
		if flat_fwd.length_squared() > 0.001:
			velocity -= flat_fwd.normalized() * 1.85


func _toggle_cover() -> void:
	if _in_cover:
		_in_cover = false
		_cover_peek_blend = 0.0
		GameManager.set_interaction_prompt("cover_hint", "", false, 3)
		return
	if not is_on_floor() or _action_anim_timer > 0.0:
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var origin := global_position + Vector3(0.0, 0.9, 0.0)
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw)).normalized()
	# Ищем ближайшее укрытие: сначала перед камерой, затем веером 360° (стена, машина, забор)
	var dirs: Array[Vector3] = [fwd]
	for k in range(8):
		var a := float(k) * (TAU / 8.0)
		dirs.append(Vector3(cos(a), 0.0, sin(a)))
	var best_hit: Dictionary = {}
	var best_dist := 3.6
	for d in dirs:
		var q := PhysicsRayQueryParameters3D.create(origin, origin + d * 3.5, 1 | 4)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		n.y = 0.0
		if n.length_squared() < 0.05:
			continue
		var dist_h := origin.distance_to(hit["position"] as Vector3)
		if dist_h < best_dist:
			best_dist = dist_h
			best_hit = hit
			if d == fwd and dist_h <= 2.6:
				break
	if best_hit.is_empty():
		GameManager.notify("Подойдите ближе к стене или машине и нажмите [C]")
		return
	var n_best: Vector3 = best_hit["normal"]
	n_best.y = 0.0
	_cover_normal = n_best.normalized()
	var hit_pt: Vector3 = best_hit["position"]
	var snap_pos := Vector3(hit_pt.x + _cover_normal.x * 0.56, global_position.y, hit_pt.z + _cover_normal.z * 0.56)
	global_position = global_position.lerp(snap_pos, 0.85)
	_in_cover = true
	_cover_peek_blend = 0.0
	_skid_timer = 0.0
	_pivot_turn_timer = 0.0
	_play_sfx("footstep_asphalt", global_position, -8.0, 0.9)


func _update_weapon_mechanics(delta: float) -> void:
	# Ход затворов Slide/Bolt, затворная задержка, пружинная отдача ствола и анимации перезарядки
	# полностью выполняются внутри модульных сцен WeaponRig!
	_recoil_kick_pitch = _cam_rec_pitch
	_recoil_kick_yaw = _cam_rec_yaw
	_slide_kick = move_toward(_slide_kick, 0.0, delta * 9.5)


func get_live_crosshair_pos() -> Vector2:
	if not is_instance_valid(_camera) or get_viewport() == null:
		return Vector2.ZERO
	var vp_center := get_viewport().get_visible_rect().size * 0.5
	var wid := GameManager.current_weapon_id
	if wid == "fists" or (is_in_car and not is_drive_by_passenger):
		return vp_center

	# Камера уже несёт пружинную отдачу (_cam_rec_pitch/_yaw), поэтому луч из камеры и дула совпадает с центром!
	var cam_origin := _camera.global_position
	var cam_fwd := -_camera.global_transform.basis.z
	var space := get_world_3d().direct_space_state
	var target_pt := cam_origin + cam_fwd * 60.0
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(cam_origin, cam_origin + cam_fwd * 60.0, 1 | 4 | 8)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			target_pt = hit["position"]

	if _camera.is_position_behind(target_pt):
		return vp_center
	var proj := _camera.unproject_position(target_pt)
	var max_dev := 96.0
	var off := proj - vp_center
	if off.length() > max_dev:
		off = off.normalized() * max_dev
	return vp_center + off


func _perform_melee(data: Dictionary) -> void:
	_fire_cooldown = float(data["fire_rate"])
	_shoot_anim_timer = 0.42
	_melee_combo_index = (_melee_combo_index % 3) + 1
	_melee_combo_reset_timer = 1.1
	_combat_ready_timer = 3.2
	_current_anim = ""
	_visual_root.rotation.y = _yaw
	_refresh_weapon_visibility()
	_play_sfx("melee_swing", global_position)

	var fwd := -_visual_root.global_transform.basis.z
	var center := global_position + Vector3(0.0, 1.15, 0.0) + fwd * 1.15
	var space := get_world_3d().direct_space_state
	var shape_q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.35
	shape_q.shape = sphere
	shape_q.transform = Transform3D(Basis.IDENTITY, center)
	shape_q.collision_mask = 4 | 8
	shape_q.exclude = [get_rid()]

	var results := space.intersect_shape(shape_q, 12)
	var seen_ids: Dictionary = {}
	var candidates: Array[Dictionary] = []
	for res in results:
		var col: Object = res.get("collider")
		var target := _resolve_damage_target(col)
		if target == null or not target.has_method("take_damage"):
			continue
		if target is NpcQuest or target.is_in_group("quest_npc") or target.is_in_group("quest_npcs"):
			continue
		if bool(target.get("is_dead")):
			continue
		var tid := target.get_instance_id()
		if seen_ids.has(tid):
			continue
		seen_ids[tid] = true

		var prio := 2
		if target.is_in_group("enemies") or target.is_in_group("police"):
			prio = 0
		elif target.is_in_group("npc"):
			prio = 1
		elif target.is_in_group("vehicles"):
			prio = 3
		var d2 := global_position.distance_squared_to((target as Node3D).global_position) if target is Node3D else 999.0
		candidates.append({"target": target, "col": col, "prio": prio, "d2": d2})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := int(a["prio"])
		var pb := int(b["prio"])
		if pa != pb:
			return pa < pb
		return float(a["d2"]) < float(b["d2"])
	)

	var hit_any := false
	var any_kill := false
	var hit_count := 0
	var max_hits := 1
	if not candidates.is_empty() and int(candidates[0]["prio"]) == 0:
		max_hits = 2
	var vfx := VfxManager.get_or_create(get_tree())
	for cand in candidates:
		if max_hits == 2 and int(cand["prio"]) != 0 and hit_count > 0:
			break
		var target: Node = cand["target"]
		var col: Object = cand["col"]
		hit_any = true
		hit_count += 1
		var melee_mult := float(GameManager.get_hero_profile().get("melee_damage_mult", 1.0))
		var killed: bool = bool(target.call("take_damage", float(data["damage"]) * melee_mult, global_position, fwd))
		if killed:
			any_kill = true
		if vfx != null and target is Node3D:
			vfx.spawn_impact((target as Node3D).global_position + Vector3(0.0, 1.1, 0.0), -fwd, _classify_surface(col))
		if hit_count >= max_hits:
			break

	if hit_any:
		GameManager.hitmarker_triggered.emit(any_kill)
		_shake_strength = 0.08
		_play_sfx("melee_hit", center)


func _start_reload() -> void:
	if _is_reloading or is_in_car:
		return
	var wid := GameManager.current_weapon_id
	if wid == "fists":
		return
	var data: Dictionary = GameManager.WEAPON_DATA.get(wid, {})
	var clip_size: int = int(data.get("clip_size", 0))
	var wstate: Dictionary = GameManager.owned_weapons.get(wid, {})
	var clip: int = int(wstate.get("clip", 0))
	var reserve: int = int(wstate.get("reserve", 0))
	if clip >= clip_size or reserve <= 0:
		return
	var was_empty := (clip <= 0)
	var needed := mini(clip_size - clip, reserve)
	_is_reloading = true
	_shotgun_shells_ejected = false
	var rig := _weapon_nodes.get(wid) as Node3D
	if is_instance_valid(rig) and rig.has_method("start_reload"):
		_reload_total_dur = float(rig.call("start_reload", was_empty, needed))
	else:
		_reload_total_dur = float(data.get("reload_empty_time" if was_empty else "reload_time", 1.35))
		_play_sfx("reload", global_position)
	_reload_timer = _reload_total_dur


func _cancel_active_reload() -> void:
	if _is_reloading:
		_is_reloading = false
		_reload_timer = 0.0
	for wid in _weapon_nodes.keys():
		if wid == "_hand_anchor":
			continue
		var rig := _weapon_nodes[wid] as Node3D
		if is_instance_valid(rig) and rig.has_method("cancel_reload"):
			rig.call("cancel_reload")


func _finish_reload() -> void:
	_is_reloading = false
	var wid := GameManager.current_weapon_id
	var data: Dictionary = GameManager.WEAPON_DATA.get(wid, {})
	var clip_size: int = int(data.get("clip_size", 0))
	var wstate: Dictionary = GameManager.owned_weapons.get(wid, {})
	var clip: int = int(wstate.get("clip", 0))
	var reserve: int = int(wstate.get("reserve", 0))
	var needed := mini(clip_size - clip, reserve)
	wstate["clip"] = clip + needed
	wstate["reserve"] = reserve - needed
	var rig := _weapon_nodes.get(wid) as Node3D
	if is_instance_valid(rig) and rig.has_method("set_slide_locked"):
		rig.call("set_slide_locked", false)
	GameManager.ammo_changed.emit(wid, wstate["clip"], wstate["reserve"])


func _switch_weapon_slot(slot: int) -> void:
	var prev_wid := GameManager.current_weapon_id
	_cancel_active_reload()
	if GameManager.select_weapon_by_slot(slot) and GameManager.current_weapon_id != prev_wid:
		_play_sfx("weapon_switch", global_position)


func _cycle_weapon(dir: int) -> void:
	var slots: Array[int] = []
	for wid in GameManager.WEAPON_DATA.keys():
		if GameManager.owned_weapons.get(wid, {}).get("owned", false):
			slots.append(int(GameManager.WEAPON_DATA[wid]["slot"]))
	slots.sort()
	if slots.size() <= 1:
		return
	var cur_slot := int(GameManager.WEAPON_DATA[GameManager.current_weapon_id]["slot"])
	var idx := slots.find(cur_slot)
	var next_idx := wrapi(idx + dir, 0, slots.size())
	_switch_weapon_slot(slots[next_idx])


func _on_weapon_changed(_slot: int, wid: String, clip: int, _reserve: int) -> void:
	# Отменяем любую текущую перезарядку даже при смене оружия через колесо [Tab]/[Q]!
	_cancel_active_reload()
	var rig := _weapon_nodes.get(wid) as Node3D
	if is_instance_valid(rig) and rig.has_method("set_slide_locked"):
		rig.call("set_slide_locked", clip <= 0)
	if is_instance_valid(_weapon_pose_mod) and wid != "fists" and wid != "":
		_weapon_pose_mod.trigger_equip()
	_refresh_weapon_visibility()


func _refresh_weapon_visibility() -> void:
	var active_wid := GameManager.current_weapon_id
	for wid in _weapon_nodes.keys():
		if wid == "_hand_anchor":
			continue
		var node := _weapon_nodes[wid] as Node3D
		if not is_instance_valid(node):
			continue
		if (is_in_car and not is_drive_by_passenger) or _cutscene_hide_weapon:
			node.visible = false
		else:
			node.visible = (wid == active_wid)


func _get_muzzle_pos(wid: String) -> Vector3:
	var m := _muzzle_points.get(wid) as Node3D
	if is_instance_valid(m):
		return m.global_position
	return global_position + Vector3(0.0, 1.38, 0.0) - _visual_root.global_transform.basis.z * 0.55


func _classify_surface(collider: Object) -> String:
	if collider is Node:
		var n := collider as Node
		if n.is_in_group("npc") or n.get_parent() and n.get_parent().is_in_group("npc"):
			return "blood"
		if n.is_in_group("vehicles") or n is VehicleBody3D or n.is_in_group("traffic"):
			return "metal"
	return "concrete"


func _resolve_damage_target(collider: Object) -> Node:
	if not (collider is Node):
		return null
	var curr := collider as Node
	while curr != null:
		if curr.has_method("take_damage"):
			return curr
		curr = curr.get_parent()
	return null


func _try_enter_nearest_car() -> void:
	var best_car: CarBase = null
	var best_dist := ENTER_CAR_RADIUS
	for node in get_tree().get_nodes_in_group("vehicles"):
		if not (node is CarBase):
			continue
		var car := node as CarBase
		if car.is_destroyed:
			continue
		var d := global_position.distance_to(car.global_position)
		if d < best_dist:
			best_dist = d
			best_car = car

	if best_car != null:
		enter_car(best_car)
		return

	# Угон любой ближайшей машины трафика (TrafficCar -> CarBase)!
	var best_traffic: TrafficCar = null
	var best_t_dist := ENTER_CAR_RADIUS + 0.4
	for node in get_tree().get_nodes_in_group("traffic"):
		if not (node is TrafficCar):
			continue
		var tc := node as TrafficCar
		if not tc.can_be_hijacked():
			continue
		var d := global_position.distance_to(tc.global_position)
		if d < best_t_dist:
			best_t_dist = d
			best_traffic = tc

	if best_traffic != null:
		var hijacked := best_traffic.convert_to_drivable_car()
		if is_instance_valid(hijacked):
			enter_car(hijacked)


func enter_car(best_car: CarBase, instant: bool = false) -> void:
	if not is_instance_valid(best_car) or best_car.is_destroyed or _car_transitioning:
		return
	_clear_car_prompt()
	_cancel_active_reload()
	_in_cover = false
	_cover_peek_blend = 0.0
	_action_anim_timer = 0.0
	_action_anim_name = ""
	_shoot_anim_timer = 0.0
	_recoil_bloom = 0.0
	if is_instance_valid(_weapon_pose_mod):
		_weapon_pose_mod.pose_enabled = false

	# Плавная GTA-посадка без прыжка через крышу и разворота задом наперёд:
	# 1) подходим к водительской двери, 2) открываем дверь + Car_Enter_L,
	# 3) синхронно приводим global_transform к seat_xf и _visual_root к (0,-0.52,0) / rot Y=PI
	if not instant and not GameManager.in_cutscene and _anim_ctrl != null and _anim_ctrl.has_state("Car_Enter_L"):
		_car_transitioning = true
		collision_layer = 0
		collision_mask = 0
		_col_shape.disabled = true
		velocity = Vector3.ZERO
		_refresh_weapon_visibility()
		var init_seat := best_car.get_driver_seat_transform()
		var start_pos := global_position
		var car_left := best_car.global_transform.basis.x
		car_left.y = 0.0
		car_left = car_left.normalized() if car_left.length_squared() > 0.001 else Vector3.RIGHT
		var door_pos := Vector3(init_seat.origin.x, best_car.global_position.y, init_seat.origin.z) + car_left * 1.12
		var start_vr_yaw := _visual_root.rotation.y
		var start_vr_pos := _visual_root.position
		var start_basis := global_transform.basis.orthonormalized()
		var start_q := Quaternion(start_basis)

		# Если игрок не прямо у двери, быстро и плавно подшагиваем к двери (0.16с)
		if start_pos.distance_to(door_pos) > 0.35 and start_pos.distance_to(door_pos) < 5.5:
			_play_anim("Walk", 0.08)
			var to_door := door_pos - start_pos
			to_door.y = 0.0
			var approach_yaw := atan2(-to_door.x, -to_door.z) if to_door.length_squared() > 0.01 else start_vr_yaw
			var tw_step := create_tween().set_parallel(true)
			tw_step.tween_property(self, "global_position", door_pos, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw_step.tween_method(func(a: float) -> void:
				if is_instance_valid(_visual_root):
					_visual_root.rotation.y = lerp_angle(start_vr_yaw, approach_yaw, a)
			, 0.0, 1.0, 0.14)
			await tw_step.finished
			if not is_instance_valid(best_car) or best_car.is_destroyed or _is_dead:
				_car_transitioning = false
				if is_instance_valid(_col_shape):
					_col_shape.disabled = false
				return
			start_pos = global_position
			start_vr_yaw = _visual_root.rotation.y
			start_q = Quaternion(global_transform.basis.orthonormalized())

		best_car.open_driver_door(true)
		_play_anim("Car_Enter_L", 0.08)
		var tw := create_tween()
		tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(best_car) or not is_instance_valid(_visual_root):
				return
			var live_seat := best_car.get_driver_seat_transform()
			var smooth_t := t * t * (3.0 - 2.0 * t)
			var seat_q := Quaternion(live_seat.basis.orthonormalized())
			var cur_q := start_q.slerp(seat_q, smooth_t)
			global_transform = Transform3D(Basis(cur_q), start_pos.lerp(live_seat.origin, smooth_t))
			_visual_root.position = start_vr_pos.lerp(Vector3(0.0, -0.06, -0.04), smooth_t)
			_visual_root.rotation = Vector3(0.0, lerp_angle(start_vr_yaw, PI, smooth_t), 0.0)
			_visual_root.scale = Vector3.ONE.lerp(Vector3.ONE * 0.92, smooth_t)
		, 0.0, 1.0, 0.42)
		await tw.finished
		_car_transitioning = false
		if not is_instance_valid(best_car) or best_car.is_destroyed or _is_dead:
			collision_layer = 2
			collision_mask = 13
			if is_instance_valid(_col_shape):
				_col_shape.disabled = false
			_visual_root.position = Vector3.ZERO
			_visual_root.scale = Vector3.ONE
			global_position = start_pos
			return
	else:
		collision_layer = 0
		collision_mask = 0
		_col_shape.disabled = true
		velocity = Vector3.ZERO
		best_car.open_driver_door(true)
		global_transform = best_car.get_driver_seat_transform()
		_visual_root.position = Vector3(0.0, -0.06, -0.04)
		_visual_root.rotation = Vector3(0.0, PI, 0.0)
		_visual_root.scale = Vector3.ONE * 0.92

	is_in_car = true
	current_car = best_car
	process_physics_priority = 10
	best_car.set_player_driving(true)
	_play_anim("Drive_Idle", 0.14)
	_camera.current = false
	GameManager.current_car = best_car
	GameManager.player_entered_car.emit(best_car)
	_refresh_weapon_visibility()


func _exit_current_car() -> void:
	if not is_instance_valid(current_car):
		force_exit_car()
		return
	var car := current_car
	var car_cam_yaw: Variant = car.get("_cam_yaw")
	if typeof(car_cam_yaw) == TYPE_FLOAT:
		_yaw = float(car_cam_yaw)
	car.open_driver_door(true)
	car.set_player_driving(false)

	var exit_pos := _find_safe_car_exit(car)
	is_in_car = false
	current_car = null
	_reset_after_car_exit(exit_pos)
	if not GameManager.in_cutscene and _anim_ctrl != null and _anim_ctrl.has_state("Car_Exit_L"):
		_action_anim_name = "Car_Exit_L"
		_action_anim_timer = 0.36
		_play_anim("Car_Exit_L", 0.08)
	GameManager.current_car = null
	GameManager.player_exited_car.emit(car)
	_refresh_weapon_visibility()


func force_exit_car() -> void:
	var old_car := current_car
	var exit_pos := global_position
	if is_instance_valid(old_car):
		var car_cam_yaw: Variant = old_car.get("_cam_yaw")
		if typeof(car_cam_yaw) == TYPE_FLOAT:
			_yaw = float(car_cam_yaw)
		old_car.set_player_driving(false)
		exit_pos = _find_safe_car_exit(old_car)
	is_in_car = false
	current_car = null
	_reset_after_car_exit(exit_pos)
	GameManager.current_car = null
	if is_instance_valid(old_car):
		GameManager.player_exited_car.emit(old_car)
	_refresh_weapon_visibility()


func _reset_after_car_exit(exit_pos: Vector3) -> void:
	process_physics_priority = 0
	global_transform = Transform3D(Basis.IDENTITY, exit_pos)
	velocity = Vector3.ZERO
	if is_nan(_pitch):
		_pitch = -0.18
	_pitch = clampf(_pitch, deg_to_rad(-35.0), deg_to_rad(35.0))
	_visual_root.position = Vector3.ZERO
	_visual_root.rotation = Vector3(0.0, _yaw, 0.0)
	_visual_root.scale = Vector3.ONE
	_action_anim_timer = 0.0
	_action_anim_name = ""
	_shoot_anim_timer = 0.0
	_hit_react_timer = 0.0
	_combat_ready_timer = 0.0
	_land_anim_timer = 0.0
	_air_min_vel_y = 0.0
	_idle_timer = 0.0
	_idle_variant = "Idle"
	_melee_combo_index = 0
	_melee_combo_reset_timer = 0.0
	_is_reloading = false
	_recoil_bloom = 0.0
	_footstep_timer = 0.0
	_was_on_floor = true
	collision_layer = 2
	collision_mask = 13
	_col_shape.disabled = false
	_was_moving = false
	_was_sprinting_fast = false
	_is_sprinting_now = false
	_skid_timer = 0.0
	_pivot_turn_timer = 0.0
	_walk_start_timer = 0.0
	_walk_stop_timer = 0.0
	_bank_roll = 0.0
	_forward_lean = 0.0
	_cam_lag_offset = Vector3.ZERO
	_cam_lag_vel = Vector3.ZERO
	_cam_bob_weight = 0.0
	_cam_land_dip = 0.0
	_cam_land_dip_v = 0.0
	_cam_roll = 0.0
	_cam_sprint_blend = 0.0
	_cam_sprint_burst = 0.0
	sprint_cam_intensity = 0.0
	_car_transitioning = false
	_cam_shoulder_smooth = CAM_SHOULDER_EXPLORE
	_cam_pivot.position = Vector3(0.0, CAM_PIVOT_HEIGHT, 0.0)
	_cam_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	_spring_arm.margin = CAM_SPRING_MARGIN
	_spring_arm.spring_length = CAM_LEN_EXPLORE
	_spring_arm.position = Vector3(CAM_SHOULDER_EXPLORE, 0.0, 0.0)
	_camera.fov = CAM_FOV_EXPLORE
	_camera.h_offset = 0.0
	_camera.v_offset = 0.0
	_camera.current = true
	if GameManager.game_started and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _find_safe_car_exit(car: CarBase) -> Vector3:
	var space := get_world_3d().direct_space_state
	var excl: Array[RID] = [get_rid(), car.get_rid()]
	var left_dir := car.global_transform.basis.x
	left_dir.y = 0.0
	if left_dir.length_squared() < 0.001:
		left_dir = Vector3.RIGHT
	else:
		left_dir = left_dir.normalized()
	var fwd_dir := -car.global_transform.basis.z
	fwd_dir.y = 0.0
	if fwd_dir.length_squared() < 0.001:
		fwd_dir = Vector3.FORWARD
	else:
		fwd_dir = fwd_dir.normalized()

	var offsets := [left_dir * 2.55, -left_dir * 2.55, -fwd_dir * 3.0, fwd_dir * 3.0, Vector3.UP * 2.4]
	var check_heights := [0.4, 1.15]
	for off in offsets:
		var blocked := false
		for h in check_heights:
			var from_pt := car.global_position + Vector3(0.0, h, 0.0)
			var to_pt := from_pt + (off as Vector3)
			var q := PhysicsRayQueryParameters3D.create(from_pt, to_pt, 1 | 4)
			q.exclude = excl
			if not space.intersect_ray(q).is_empty():
				blocked = true
				break
		if not blocked:
			var cand_top := car.global_position + (off as Vector3) + Vector3(0.0, 1.15, 0.0)
			var down_q := PhysicsRayQueryParameters3D.create(cand_top, cand_top + Vector3.DOWN * 3.5, 1)
			down_q.exclude = excl
			var down_hit := space.intersect_ray(down_q)
			if not down_hit.is_empty():
				return (down_hit["position"] as Vector3) + Vector3(0.0, 0.08, 0.0)
			return car.global_position + (off as Vector3) + Vector3(0.0, 0.15, 0.0)
	return car.global_position + Vector3(0.0, 2.2, 0.0)


func _update_car_prompt() -> void:
	var prompt_text := ""
	for node in get_tree().get_nodes_in_group("vehicles"):
		if node is CarBase and not (node as CarBase).is_destroyed:
			if global_position.distance_to((node as CarBase).global_position) <= ENTER_CAR_RADIUS:
				prompt_text = "[E] Сесть в машину"
				break
	if prompt_text == "":
		for node in get_tree().get_nodes_in_group("traffic"):
			if node is TrafficCar and (node as TrafficCar).can_be_hijacked():
				if global_position.distance_to((node as TrafficCar).global_position) <= ENTER_CAR_RADIUS + 0.4:
					prompt_text = "[E] Угнать автомобиль"
					break
	if prompt_text != "":
		_car_prompt_shown = true
		GameManager.set_interaction_prompt("player_car", prompt_text, true, 5)
	elif _car_prompt_shown:
		_clear_car_prompt()


func _clear_car_prompt() -> void:
	if _car_prompt_shown:
		_car_prompt_shown = false
		GameManager.set_interaction_prompt("player_car", "", false, 5)


func play_action_anim(anim_name: String, duration: float) -> void:
	_action_anim_name = anim_name
	_action_anim_timer = duration
	_play_anim(anim_name)


func reset_action_anim() -> void:
	_action_anim_timer = 0.0
	_action_anim_name = ""
	cutscene_actor_driven = false
	_cutscene_hide_weapon = false
	if _anim_ctrl != null and _anim_ctrl.is_ready():
		_anim_ctrl.set_bypass(false)
	if is_instance_valid(_visual_root):
		_visual_root.visible = true
	_refresh_weapon_visibility()


func set_cutscene_driven(active: bool, hide_weapon: bool = true) -> void:
	cutscene_actor_driven = active
	_cutscene_hide_weapon = active and hide_weapon
	if _anim_ctrl != null and _anim_ctrl.is_ready():
		_anim_ctrl.set_bypass(active)
	if is_instance_valid(_weapon_pose_mod) and active:
		_weapon_pose_mod.pose_enabled = false
	_refresh_weapon_visibility()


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
	_play_anim(anim_name, blend, speed)


func get_cutscene_skeleton() -> Skeleton3D:
	return _skeleton


func _get_footstep_sfx() -> String:
	var p := global_position
	var space := get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 0.35, 0.0), p + Vector3(0.0, -1.2, 0.0), 1)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit.get("collider") is Node:
			var cname := ((hit["collider"] as Node).name).to_lower()
			if "grass" in cname or "park" in cname or "mud" in cname or "hill" in cname or "nagorny" in cname:
				return "footstep_grass"
			if "bridge" in cname or "road" in cname or "asphalt" in cname or "sidewalk" in cname:
				return "footstep_asphalt"

	# Проверка дорог, тротуаров и площадей через единый BarnaulMapLayout
	if BarnaulMapLayout.is_on_new_bridge(p) or BarnaulMapLayout.is_on_roadway(Vector2(p.x, p.z), 3.6):
		return "footstep_asphalt"
	for rb in BarnaulMapLayout.ROUNDABOUTS:
		if Vector2(p.x, p.z).distance_to(rb["center"] as Vector2) <= float(rb["radius"]) + 12.0:
			return "footstep_asphalt"

	# Парки, Нагорный парк, Змеиногорский тракт и газоны вне асфальта
	var dist_name := BarnaulMapLayout.get_district_name(p)
	if "Нагорный" in dist_name or "Змеиногорский" in dist_name or "Правый" in dist_name:
		return "footstep_grass"
	if p.y > 0.35:
		return "footstep_grass"
	for pk in BarnaulMapLayout.PARKS:
		var c: Vector2 = pk["center"]
		var sz: Vector2 = pk["size"]
		if Rect2(c - sz * 0.5, sz).has_point(Vector2(p.x, p.z)):
			return "footstep_grass"
	return "footstep_asphalt"


func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO, _hit_dir: Vector3 = Vector3.ZERO) -> bool:
	if _is_dead or GameManager.in_cutscene:
		return false
	var final_dmg := amount
	if _in_cover and not Input.is_action_pressed("aim"):
		final_dmg *= 0.35
	GameManager.damage_player(final_dmg, from_pos)
	_hit_react_timer = 0.25
	if _current_anim == "Hit_React":
		_current_anim = ""
	_shake_strength = maxf(_shake_strength, 0.24)
	_play_sfx("player_hurt", global_position)
	return GameManager.hp <= 0.0


func _on_player_died() -> void:
	_is_dead = true
	_car_transitioning = false
	_in_cover = false
	_cover_peek_blend = 0.0
	GameManager.set_interaction_prompt("cover_hint", "", false, 3)
	if is_drive_by_passenger:
		exit_drive_by_passenger(false)
	elif is_in_car:
		force_exit_car()
	_play_anim("Death")
	_death_anim_played = true


func revive_at(pos: Vector3) -> void:
	_car_transitioning = false
	if is_drive_by_passenger:
		exit_drive_by_passenger(false)
	elif is_in_car:
		force_exit_car()
	process_physics_priority = 0
	_is_dead = false
	_death_anim_played = false
	_in_cover = false
	_cover_peek_blend = 0.0
	GameManager.set_interaction_prompt("cover_hint", "", false, 3)
	_current_anim = ""
	_hit_react_timer = 0.0
	_combat_ready_timer = 0.0
	_land_anim_timer = 0.0
	_air_min_vel_y = 0.0
	_idle_timer = 0.0
	_idle_variant = "Idle"
	_melee_combo_index = 0
	_melee_combo_reset_timer = 0.0
	_action_anim_timer = 0.0
	_action_anim_name = ""
	_shoot_anim_timer = 0.0
	_is_reloading = false
	_was_moving = false
	_was_sprinting_fast = false
	_is_sprinting_now = false
	_skid_timer = 0.0
	_pivot_turn_timer = 0.0
	_walk_start_timer = 0.0
	_walk_stop_timer = 0.0
	_bank_roll = 0.0
	_forward_lean = 0.0
	_cam_lag_offset = Vector3.ZERO
	_cam_lag_vel = Vector3.ZERO
	_cam_bob_weight = 0.0
	_cam_land_dip = 0.0
	_cam_land_dip_v = 0.0
	_cam_roll = 0.0
	_cam_sprint_blend = 0.0
	_cam_sprint_burst = 0.0
	sprint_cam_intensity = 0.0
	_car_transitioning = false
	_cam_shoulder_smooth = CAM_SHOULDER_EXPLORE
	if is_instance_valid(_visual_root):
		_visual_root.position = Vector3.ZERO
		_visual_root.rotation = Vector3(0.0, _yaw, 0.0)
	if is_instance_valid(_cam_pivot):
		_cam_pivot.position = Vector3(0.0, CAM_PIVOT_HEIGHT, 0.0)
		_cam_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	if is_instance_valid(_spring_arm):
		_spring_arm.spring_length = CAM_LEN_EXPLORE
		_spring_arm.position = Vector3(CAM_SHOULDER_EXPLORE, 0.0, 0.0)
	if is_instance_valid(_camera):
		_camera.fov = CAM_FOV_EXPLORE
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
	velocity = Vector3.ZERO
	global_transform = Transform3D(Basis.IDENTITY, pos)
	collision_layer = 2
	collision_mask = 13
	if is_instance_valid(_col_shape):
		_col_shape.disabled = false
	_play_anim("Idle")


func _resolve_anim_name(anim_name: String) -> String:
	if not is_instance_valid(_anim_player):
		return ""
	if _anim_player.has_animation(anim_name):
		return anim_name
	var fallbacks := {
		"Idle_LookAround": "Idle",
		"Idle_HandsInPockets": "Idle",
		"Idle_CombatReady": "Idle",
		"Jog": "Walk",
		"Sprint": "Run",
		"Fall_Loop": "Jump",
		"Land_Soft": "Idle",
		"Land_Heavy": "Idle",
		"Punch_Combo_1": "Melee_Swing",
		"Punch_Combo_2": "Melee_Swing",
		"Punch_Combo_3": "Melee_Swing",
		"Block_Guard": "Idle",
		"Walk_Start": "Walk",
		"Walk_Stop": "Walk",
		"Sprint_Stop_Skid": "Run",
		"Turn_Left_90": "Idle",
		"Turn_Right_90": "Idle",
		"Turn_180_Pivot": "Idle",
		"Phone_Call": "Idle",
		"Interact_Grab": "Idle",
	}
	var fb: String = fallbacks.get(anim_name, "")
	if fb != "" and _anim_player.has_animation(fb):
		return fb
	return ""


func _play_anim(anim_name: String, blend: float = 0.18, speed: float = 1.0) -> void:
	if _death_anim_played:
		return
	if not is_instance_valid(_anim_player):
		return
	if _anim_ctrl != null and _anim_ctrl.is_ready():
		if GameManager.in_cutscene or cutscene_actor_driven:
			_anim_ctrl.set_bypass(true)
		else:
			_anim_ctrl.set_bypass(false)
			var resolved_st := _resolve_anim_name(anim_name)
			if resolved_st != "" and _anim_ctrl.has_state(resolved_st):
				if resolved_st == "Hit_React" and _current_anim == "Hit_React":
					return
				var restart := resolved_st in [
					"Punch_Combo_1", "Punch_Combo_2", "Punch_Combo_3",
					"Hit_React", "Jump", "Car_Enter_L", "Car_Exit_L",
					"Sprint_Stop_Skid", "Turn_180_Pivot", "Land_Soft", "Land_Heavy"
				]
				_anim_ctrl.set_override_state(resolved_st, restart)
				_current_anim = resolved_st
				return
			elif resolved_st == "Idle":
				_anim_ctrl.update_locomotion(0.0, Vector2.ZERO, false, 1.0, 0.033)
				_current_anim = "loco"
				return

	var resolved := _resolve_anim_name(anim_name)
	if resolved == "":
		return
	if resolved == "Hit_React" and _current_anim == "Hit_React":
		return
	if _current_anim == resolved and _anim_player.is_playing():
		_anim_player.speed_scale = speed
		return
	_current_anim = resolved
	_anim_player.speed_scale = speed
	_anim_player.play(resolved, blend, 1.0)


func _notify_nearby_danger(pos: Vector3) -> void:
	for ped in get_tree().get_nodes_in_group("pedestrians"):
		if is_instance_valid(ped) and ped.has_method("notify_danger"):
			ped.call("notify_danger", pos)


func _get_all_descendants(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	for c in node.get_children():
		result.append(c)
		result.append_array(_get_all_descendants(c))
	return result


func _play_sfx(sfx_name: String, pos: Vector3 = Vector3.ZERO, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm == null:
		return
	if pos != Vector3.ZERO and vm.has_method("play_sfx_3d"):
		vm.call("play_sfx_3d", sfx_name, pos, volume_db, pitch)
	elif vm.has_method("play_sfx"):
		vm.call("play_sfx", sfx_name, volume_db, pitch)
