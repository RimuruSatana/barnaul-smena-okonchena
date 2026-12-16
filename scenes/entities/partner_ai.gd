class_name PartnerAI
extends CharacterBody3D
## ИИ-напарник (неактивный протагонист: Аля при игре за Олега, Олег при игре за Алю).
## Умеет:
##  - сопровождать игрока и прикрывать в бою (стрельба, укрытия, перезарядка);
##  - садиться пассажиром в машину игрока или брать руль в режиме Drive-By (DRIVE_BY_ESCORT);
##  - разыгрывать живые бытовые сценки (Smoke_Lean, Phone_Check_Idle, Sit_Hood_Relaxed, Wipe_Hands_Rag)
##    в точках ожидания перед плавным переключением персонажа GTA 6.

const WeaponPoseModScript := preload("res://scripts/weapon_pose_modifier.gd")
const HumanoidAnimCtrlScript := preload("res://scripts/humanoid_anim_controller.gd")
const CharacterAssetLoaderScript := preload("res://scripts/character_asset_loader.gd")
const WEAPON_SCENES := {
	"pm": "res://scenes/weapons/weapon_pm.tscn",
	"shotgun": "res://scenes/weapons/weapon_shotgun.tscn",
	"aksu": "res://scenes/weapons/weapon_aksu.tscn",
}
const GRAVITY := 18.0
const LIVING_IDLE_ANIMS := {
	"oleg": ["Smoke_Lean", "Wipe_Hands_Rag", "Idle_HandsInPockets", "Phone_Check_Idle", "Drink_Thermos"],
	"alya": ["Phone_Check_Idle", "Sit_Hood_Relaxed", "Lean_Car_Door", "Idle_Alya", "Smoke_Lean"],
}

signal hp_changed(hero_id: String, hp_val: float, max_hp_val: float, downed: bool)

enum PartnerMode { FOLLOW_AND_FIGHT, LIVING_IDLE, CAR_PASSENGER, DRIVE_BY_DRIVER, SAFEHOUSE_LIFE }

var hero_id: String = "alya"
var mode: int = PartnerMode.FOLLOW_AND_FIGHT
var equipped_weapon: String = "pm"
var assigned_car: CarBase = null
var living_anim: String = "Phone_Check_Idle"

var max_hp: float = 120.0
var hp: float = 120.0
var is_downed: bool = false
var _downed_timer: float = 0.0
var _regen_delay: float = 0.0
var _hit_react_timer: float = 0.0
var _combat_bark_cd: float = 0.0
var _tactical_angle: float = 2.25
var _tactical_rethink_t: float = 0.0
var _strafe_sign: float = 1.0
var _safehouse_ref: Node3D = null
var _safehouse_spots: Array[Dictionary] = []
var _safehouse_spot_idx: int = -1
var _safehouse_timer: float = 0.0
var _safehouse_walking: bool = false
var _safehouse_target_pos: Vector3 = Vector3.ZERO
var _safehouse_face_pos: Vector3 = Vector3.ZERO

var _col_shape: CollisionShape3D
var _visual_root: Node3D
var _model_root: Node3D
var _skeleton: Skeleton3D
var _anim_player: AnimationPlayer
var _anim_ctrl: HumanoidAnimCtrlScript
var _hand_attachment: BoneAttachment3D
var _weapon_pose_mod: WeaponPoseModScript
var _weapon_nodes: Dictionary = {}
var _muzzle_points: Dictionary = {}

var _fire_cd: float = 0.45
var _clip_ammo: int = 8
var _reload_timer: float = 0.0
var _current_anim: String = ""
var _shoot_timer: float = 0.0
var _repath_timer: float = 0.0
var _hold_prop_attach: BoneAttachment3D = null


func _ready() -> void:
	if not is_in_group("partner_hero"):
		add_to_group("partner_hero")
	collision_layer = 8
	collision_mask = 1 | 4

	_col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, 0.88, 0.0)
	add_child(_col_shape)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	set_hero_identity(hero_id)


func set_hp_from_state(val: float) -> void:
	max_hp = 135.0 if hero_id == "oleg" else 115.0
	hp = clampf(val, 15.0, max_hp)
	is_downed = false
	_downed_timer = 0.0
	hp_changed.emit(hero_id, hp, max_hp, false)


func revive_partner(heal_ratio: float = 0.60) -> void:
	is_downed = false
	_downed_timer = 0.0
	hp = clampf(max_hp * heal_ratio, 35.0, max_hp)
	_hit_react_timer = 0.0
	hp_changed.emit(hero_id, hp, max_hp, false)
	var pname := "Аля" if hero_id == "alya" else "Олег"
	GameManager.notify("%s снова в строю!" % pname)


func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO, _hit_dir: Vector3 = Vector3.ZERO) -> bool:
	if GameManager.in_cutscene or mode != PartnerMode.FOLLOW_AND_FIGHT or is_downed:
		return false
	var resist := 0.80 if hero_id == "oleg" else 0.90
	hp = maxf(0.0, hp - amount * resist)
	_regen_delay = 5.5
	_hit_react_timer = 0.28
	if from_pos != Vector3.ZERO and is_instance_valid(_visual_root):
		var away := global_position - from_pos
		away.y = 0.0
		if away.length_squared() > 0.05:
			_visual_root.rotation.y = atan2(away.x, away.z)
	if hp <= 0.0:
		is_downed = true
		_downed_timer = 9.0
		_reload_timer = 0.0
		var pname := "Аля" if hero_id == "alya" else "Олег"
		GameManager.notify("%s тяжело ранен(а)! Подойдите [2.5м] для поднятия!" % pname)
		hp_changed.emit(hero_id, 0.0, max_hp, true)
		return true
	hp_changed.emit(hero_id, hp, max_hp, false)
	return false


func _sync_best_weapon() -> void:
	var best := "pm"
	if bool(GameManager.owned_weapons.get("aksu", {}).get("owned", false)):
		best = "aksu"
	elif bool(GameManager.owned_weapons.get("shotgun", {}).get("owned", false)):
		best = "shotgun"
	if equipped_weapon != best:
		equipped_weapon = best
		_clip_ammo = 24 if equipped_weapon == "aksu" else (6 if equipped_weapon == "shotgun" else 10)
		_refresh_weapon_vis()


func set_hero_identity(new_hero_id: String) -> void:
	hero_id = "alya" if new_hero_id == "alya" else "oleg"
	_clear_hold_prop()
	# Немедленно удаляем старую модель через remove_child + queue_free, чтобы не было дубликатов/путаницы скелета!
	if is_instance_valid(_visual_root):
		for ch in _visual_root.get_children():
			_visual_root.remove_child(ch)
			ch.queue_free()
	_model_root = null
	_skeleton = null
	_anim_player = null
	_anim_ctrl = null
	_hand_attachment = null
	_weapon_pose_mod = null
	_weapon_nodes.clear()
	_muzzle_points.clear()
	_current_anim = ""
	# Всегда держим корпус вертикальным (защита от переворота модели!)
	global_transform = Transform3D(Basis.IDENTITY, global_position)
	if is_instance_valid(_visual_root):
		_visual_root.position = Vector3.ZERO
		_visual_root.rotation = Vector3.ZERO
		_visual_root.scale = Vector3.ONE

	var bundle := CharacterAssetLoaderScript.instantiate_character(hero_id, true)
	_model_root = bundle["root"] as Node3D
	_skeleton = bundle["skeleton"] as Skeleton3D
	_anim_player = bundle["anim_player"] as AnimationPlayer
	if is_instance_valid(_model_root):
		_visual_root.add_child(_model_root)
	if is_instance_valid(_anim_player):
		_anim_ctrl = HumanoidAnimCtrlScript.new() as HumanoidAnimCtrlScript
		_anim_ctrl.setup(_anim_player)
	if is_instance_valid(_skeleton):
		_hand_attachment = BoneAttachment3D.new()
		_hand_attachment.name = "HandR_Attachment"
		_hand_attachment.bone_name = "Hand_R"
		_skeleton.add_child(_hand_attachment)

		_weapon_pose_mod = WeaponPoseModScript.new() as WeaponPoseModScript
		_weapon_pose_mod.name = "PartnerWeaponPoseMod"
		_skeleton.add_child(_weapon_pose_mod)
		_attach_weapons()

	max_hp = 135.0 if hero_id == "oleg" else 115.0
	if hp <= 0.0 or hp > max_hp:
		hp = max_hp
	_sync_best_weapon()
	_refresh_weapon_vis()


func _attach_weapons() -> void:
	if not is_instance_valid(_hand_attachment):
		return
	for wid in WEAPON_SCENES.keys():
		var path: String = WEAPON_SCENES[wid]
		if not ResourceLoader.exists(path):
			continue
		var pk := load(path) as PackedScene
		if pk == null:
			continue
		var rig := pk.instantiate() as Node3D
		if rig == null:
			continue
		rig.name = "PartnerWeapon_" + wid
		rig.position = Vector3(0.0, 0.056, 0.018)
		rig.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_hand_attachment.add_child(rig)
		_weapon_nodes[wid] = rig
		var m := rig.get_node_or_null("Muzzle") as Marker3D
		if m != null:
			_muzzle_points[wid] = m


func _refresh_weapon_vis() -> void:
	var show_w := (mode == PartnerMode.FOLLOW_AND_FIGHT) and equipped_weapon != "none" and equipped_weapon != "fists"
	for wid in _weapon_nodes.keys():
		var n := _weapon_nodes[wid] as Node3D
		if is_instance_valid(n):
			n.visible = show_w and (str(wid) == equipped_weapon)


func enter_living_idle(custom_anim: String = "") -> void:
	mode = PartnerMode.LIVING_IDLE
	assigned_car = null
	_col_shape.disabled = false
	var pool: Array = LIVING_IDLE_ANIMS.get(hero_id, ["Idle"])
	living_anim = custom_anim if custom_anim != "" else str(pool[randi() % pool.size()])
	_clear_hold_prop()
	if is_instance_valid(_skeleton):
		if living_anim == "Phone_Check_Idle" or living_anim == "Phone_Call":
			_hold_prop_attach = CharacterAssetLoaderScript.attach_prop_to_bone(_skeleton, "Hand_R", "phone", Vector3(0.0, 0.05, 0.02))
		elif living_anim == "Smoke_Lean":
			_hold_prop_attach = CharacterAssetLoaderScript.attach_prop_to_bone(_skeleton, "Hand_R", "cigarette", Vector3(0.0, 0.06, 0.01))
		elif living_anim == "Drink_Thermos":
			_hold_prop_attach = CharacterAssetLoaderScript.attach_prop_to_bone(_skeleton, "Hand_R", "thermos", Vector3(0.0, 0.05, 0.02))
		elif living_anim == "Wipe_Hands_Rag":
			_hold_prop_attach = CharacterAssetLoaderScript.attach_prop_to_bone(_skeleton, "Hand_R", "wrench", Vector3(0.0, 0.05, 0.02))
	_refresh_weapon_vis()
	play_anim(living_anim, 0.20)


func enter_safehouse_life(safehouse: Node3D) -> void:
	## Переводит неактивного героя в полноценную жизнь внутри квартиры-убежища:
	## он сам гуляет по комнатам, пьёт кофе на кухне, сидит с телефоном, курит на балконе и работает за ноутбуком!
	_clear_hold_prop()
	mode = PartnerMode.SAFEHOUSE_LIFE
	assigned_car = null
	_col_shape.disabled = false
	_visual_root.position = Vector3.ZERO
	_visual_root.rotation = Vector3.ZERO
	_visual_root.scale = Vector3.ONE
	_safehouse_ref = safehouse
	_safehouse_spots = safehouse.call("get_activity_spots") if is_instance_valid(safehouse) and safehouse.has_method("get_activity_spots") else []
	_refresh_weapon_vis()
	if not _safehouse_spots.is_empty():
		var ppos_sh: Vector3 = GameManager.player_node.global_position if is_instance_valid(GameManager.player_node) else Vector3(9999, 9999, 9999)
		var candidate_indices: Array[int] = []
		for idx_s in range(_safehouse_spots.size()):
			var s_pos: Vector3 = _safehouse_spots[idx_s]["pos"] as Vector3
			if s_pos.distance_to(ppos_sh) >= 2.5:
				candidate_indices.append(idx_s)
		if candidate_indices.is_empty():
			_safehouse_spot_idx = randi() % _safehouse_spots.size()
		else:
			_safehouse_spot_idx = candidate_indices[randi() % candidate_indices.size()]
		var sp: Dictionary = _safehouse_spots[_safehouse_spot_idx]
		global_position = (sp["pos"] as Vector3)
		_safehouse_target_pos = global_position
		_safehouse_face_pos = sp["face"] as Vector3
		_safehouse_walking = false
		_safehouse_timer = randf_range(12.0, 20.0)
		_apply_safehouse_spot_pose(sp)
	else:
		play_anim("Idle", 0.18)


func _apply_safehouse_spot_pose(sp: Dictionary) -> void:
	_clear_hold_prop()
	living_anim = str(sp.get("anim", "Phone_Check_Idle"))
	var prop_id := str(sp.get("prop", ""))
	if prop_id != "" and is_instance_valid(_skeleton):
		_hold_prop_attach = CharacterAssetLoaderScript.attach_prop_to_bone(_skeleton, "Hand_R", prop_id, Vector3(0.0, 0.05, 0.02))
	var to_face := _safehouse_face_pos - global_position
	to_face.y = 0.0
	if to_face.length_squared() > 0.01:
		_visual_root.rotation.y = atan2(-to_face.x, -to_face.z)
	play_anim(living_anim, 0.20)


func enter_car_as_passenger(car: CarBase) -> void:
	_clear_hold_prop()
	mode = PartnerMode.CAR_PASSENGER
	assigned_car = car
	# Полностью отключаем физику напарника ДО посадки в салон, чтобы VehicleBody3D не выбивало под карту!
	collision_layer = 0
	collision_mask = 0
	if is_instance_valid(_col_shape):
		_col_shape.disabled = true
	velocity = Vector3.ZERO
	_refresh_weapon_vis()
	play_anim("Car_Passenger_Idle", 0.14)


func enter_car_as_drive_by_driver(car: CarBase) -> void:
	_clear_hold_prop()
	mode = PartnerMode.DRIVE_BY_DRIVER
	assigned_car = car
	collision_layer = 0
	collision_mask = 0
	if is_instance_valid(_col_shape):
		_col_shape.disabled = true
	velocity = Vector3.ZERO
	_refresh_weapon_vis()
	play_anim("Drive_Intense_Grit", 0.14)


func exit_car_to_follow(exit_pos: Vector3) -> void:
	_clear_hold_prop()
	mode = PartnerMode.FOLLOW_AND_FIGHT
	assigned_car = null
	# Сначала выносим наружу с вертикальным Basis.IDENTITY (никогда не переворачивается!), затем включаем коллизию!
	global_transform = Transform3D(Basis.IDENTITY, exit_pos)
	velocity = Vector3.ZERO
	_visual_root.position = Vector3.ZERO
	_visual_root.rotation = Vector3.ZERO
	_visual_root.scale = Vector3.ONE
	collision_layer = 8
	collision_mask = 15
	if is_instance_valid(_col_shape):
		_col_shape.disabled = false
	_refresh_weapon_vis()
	play_anim("Idle", 0.18)


func _clear_hold_prop() -> void:
	if is_instance_valid(_hold_prop_attach):
		_hold_prop_attach.queue_free()
	_hold_prop_attach = null


func play_anim(anim_name: String, blend: float = 0.16) -> void:
	if not is_instance_valid(_anim_player):
		return
	var resolved := anim_name
	if not _anim_player.has_animation(resolved):
		resolved = "Idle_Alya" if (hero_id == "alya" and _anim_player.has_animation("Idle_Alya")) else "Idle"
	if _anim_ctrl != null and _anim_ctrl.is_ready():
		_anim_ctrl.set_bypass(true)
	if _current_anim != resolved or not _anim_player.is_playing():
		_current_anim = resolved
		_anim_player.play(resolved, blend)


func _physics_process(delta: float) -> void:
	if GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	if _fire_cd > 0.0:
		_fire_cd -= delta
	if _shoot_timer > 0.0:
		_shoot_timer -= delta

	match mode:
		PartnerMode.DRIVE_BY_DRIVER:
			if not is_instance_valid(assigned_car):
				exit_car_to_follow(global_position + Vector3(2.8, 0.2, 0.0))
				return
			global_transform = assigned_car.get_driver_seat_transform()
			_visual_root.position = Vector3(0.0, -0.06, -0.04)
			_visual_root.rotation = Vector3(0.0, PI, 0.0)
			_visual_root.scale = Vector3.ONE * 0.92
			if is_instance_valid(_weapon_pose_mod):
				_weapon_pose_mod.pose_enabled = false
			play_anim("Drive_Intense_Grit", 0.15)
			return

		PartnerMode.CAR_PASSENGER:
			if not is_instance_valid(assigned_car):
				exit_car_to_follow(global_position + Vector3(2.8, 0.2, 0.0))
				return
			if not is_instance_valid(GameManager.current_car) and not GameManager.is_drive_by_active:
				var exit_p := assigned_car.global_position - assigned_car.global_transform.basis.x * 2.8 + Vector3(0.0, 0.2, 0.0)
				exit_car_to_follow(exit_p)
				return
			global_transform = assigned_car.get_passenger_seat_transform()
			_visual_root.position = Vector3(0.0, -0.06, -0.04)
			_visual_root.rotation = Vector3(0.0, PI, 0.0)
			_visual_root.scale = Vector3.ONE * 0.92
			if is_instance_valid(_weapon_pose_mod):
				_weapon_pose_mod.pose_enabled = false
			play_anim("Car_Passenger_Idle", 0.15)
			return

		PartnerMode.SAFEHOUSE_LIFE:
			if not is_on_floor():
				velocity.y -= GRAVITY * delta
			else:
				velocity.y = 0.0
			if is_instance_valid(_weapon_pose_mod):
				_weapon_pose_mod.pose_enabled = false
			if _safehouse_walking:
				var to_t := _safehouse_target_pos - global_position
				to_t.y = 0.0
				var dist := to_t.length()
				if dist <= 0.28:
					_safehouse_walking = false
					velocity.x = 0.0
					velocity.z = 0.0
					_safehouse_timer = randf_range(14.0, 22.0)
					if _safehouse_spot_idx >= 0 and _safehouse_spot_idx < _safehouse_spots.size():
						_apply_safehouse_spot_pose(_safehouse_spots[_safehouse_spot_idx])
				else:
					var dir := to_t / dist
					velocity.x = dir.x * 1.55
					velocity.z = dir.z * 1.55
					_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-dir.x, -dir.z), clampf(delta * 7.0, 0.0, 1.0))
					play_anim("Walk_Alya" if hero_id == "alya" else "Walk", 0.18)
			else:
				velocity.x = 0.0
				velocity.z = 0.0
				_safehouse_timer -= delta
				if _safehouse_timer <= 0.0 and _safehouse_spots.size() >= 2:
					var next_idx := (_safehouse_spot_idx + 1 + (randi() % (_safehouse_spots.size() - 1))) % _safehouse_spots.size()
					_safehouse_spot_idx = next_idx
					var sp: Dictionary = _safehouse_spots[next_idx]
					_safehouse_target_pos = sp["pos"] as Vector3
					_safehouse_face_pos = sp["face"] as Vector3
					_clear_hold_prop()
					_safehouse_walking = true
			move_and_slide()
			return

		PartnerMode.LIVING_IDLE:
			if not is_on_floor():
				velocity.y -= GRAVITY * delta
			velocity.x = 0.0
			velocity.z = 0.0
			move_and_slide()
			if is_instance_valid(_weapon_pose_mod):
				_weapon_pose_mod.pose_enabled = false
			play_anim(living_anim, 0.2)
			return

		PartnerMode.FOLLOW_AND_FIGHT:
			_tick_follow_and_fight(delta)


func _tick_follow_and_fight(delta: float) -> void:
	_sync_best_weapon()
	if _combat_bark_cd > 0.0:
		_combat_bark_cd -= delta
	if _regen_delay > 0.0:
		_regen_delay -= delta
	elif not is_downed and hp < max_hp:
		hp = minf(max_hp, hp + 5.5 * delta)
		hp_changed.emit(hero_id, hp, max_hp, false)
	if _hit_react_timer > 0.0:
		_hit_react_timer -= delta

	var player := GameManager.player_node
	var ppos := player.global_position if is_instance_valid(player) else global_position

	# Нокдаун: ждёт помощи игрока рядом (<=2.6м) или сам поднимается через 9 с
	if is_downed:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, 10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, 10.0 * delta))
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0.0
		move_and_slide()
		if is_instance_valid(_weapon_pose_mod):
			_weapon_pose_mod.pose_enabled = false
		play_anim("Crouch_Idle", 0.16)
		_downed_timer -= delta
		if (is_instance_valid(player) and global_position.distance_to(ppos) <= 2.6) or _downed_timer <= 0.0:
			revive_partner(0.65)
		return

	# Если игрок сел в машину — обходим препятствия и бежим к пассажирской двери!
	if is_instance_valid(GameManager.current_car) and not GameManager.is_drive_by_active:
		var car := GameManager.current_car as CarBase
		if car != null:
			var door_pos := car.get_passenger_seat_transform().origin - car.global_transform.basis.x * 1.55
			var dist_door := Vector2(global_position.x - door_pos.x, global_position.z - door_pos.z).length()
			if dist_door <= 2.6:
				enter_car_as_passenger(car)
				return
			if dist_door <= 36.0:
				if not is_on_floor():
					velocity.y -= GRAVITY * delta
				else:
					velocity.y = 0.0
				var dir_d := door_pos - global_position
				dir_d.y = 0.0
				if dir_d.length_squared() > 0.02:
					dir_d = _steer_avoiding_obstacles(dir_d.normalized())
					velocity.x = lerpf(velocity.x, dir_d.x * 6.8, minf(1.0, 9.0 * delta))
					velocity.z = lerpf(velocity.z, dir_d.z * 6.8, minf(1.0, 9.0 * delta))
					_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-dir_d.x, -dir_d.z), minf(1.0, 10.0 * delta))
				move_and_slide()
				play_anim("Run", 0.14)
				return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	var target_enemy := _pick_best_enemy(44.0)
	var has_enemy := is_instance_valid(target_enemy)
	var has_los := has_enemy and _has_los_to(target_enemy)
	var dist_p := global_position.distance_to(ppos)

	# Если отстали слишком далеко (> 70 м) — переносимся в тактическую точку за спиной (не внутрь игрока!)
	if dist_p > 70.0 and is_instance_valid(player):
		var behind := ppos + player.global_transform.basis.z * 4.5 + player.global_transform.basis.x * 2.5
		global_position = Vector3(behind.x, ppos.y + 0.2, behind.z)
		dist_p = 4.8

	_tactical_rethink_t -= delta
	if _tactical_rethink_t <= 0.0:
		_tactical_rethink_t = randf_range(1.6, 2.6)
		_strafe_sign = -1.0 if randf() < 0.5 else 1.0
		_tactical_angle = _strafe_sign * randf_range(1.65, 2.55)

	# Расчёт умной позиции ведомого (держим фланг 3.8..5.5 м, не перекрываем прицел игрока)
	var move_goal := global_position
	var desired_speed := 0.0
	if dist_p > 15.0:
		move_goal = ppos + Vector3(cos(_tactical_angle) * 4.2, 0.0, sin(_tactical_angle) * 4.2)
		desired_speed = 6.9
	elif has_enemy:
		var enemy_pos := target_enemy.global_position
		var dist_e := global_position.distance_to(enemy_pos)
		var to_e := enemy_pos - global_position
		to_e.y = 0.0
		var e_fwd := to_e.normalized() if to_e.length_squared() > 0.04 else Vector3.FORWARD
		var e_right := Vector3(-e_fwd.z, 0.0, e_fwd.x)
		if not has_los:
			# Обходим угол/стену чтобы поймать линию огня
			move_goal = global_position + (e_right * _strafe_sign * 4.2 + e_fwd * 2.2)
			desired_speed = 4.8
		elif dist_e < 7.5:
			# Отступаем на дистанцию, чтобы не лезть в упор под дробовик
			move_goal = global_position + (-e_fwd * 4.0 + e_right * _strafe_sign * 2.5)
			desired_speed = 4.2
		elif dist_e > 20.0:
			move_goal = global_position + (e_fwd * 4.0 + e_right * _strafe_sign * 3.0)
			desired_speed = 5.4
		else:
			# Живой тактический стрейф в перестрелке
			move_goal = global_position + e_right * _strafe_sign * 3.2
			desired_speed = 2.6
	elif dist_p > 5.2 or dist_p < 2.4:
		var p_yaw := float(player.get("_yaw")) if is_instance_valid(player) and player.get("_yaw") != null else 0.0
		var p_back := Vector3(sin(p_yaw), 0.0, cos(p_yaw))
		var p_side := Vector3(p_back.z, 0.0, -p_back.x) * _strafe_sign
		move_goal = ppos + p_back * 3.6 + p_side * 2.4
		desired_speed = 6.0 if dist_p > 9.0 else 3.6

	var moving := false
	if desired_speed > 0.1:
		var dir := move_goal - global_position
		dir.y = 0.0
		if dir.length_squared() > 0.25:
			dir = _steer_avoiding_obstacles(dir.normalized())
			velocity.x = lerpf(velocity.x, dir.x * desired_speed, minf(1.0, 8.5 * delta))
			velocity.z = lerpf(velocity.z, dir.z * desired_speed, minf(1.0, 8.5 * delta))
			if not has_enemy:
				_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-dir.x, -dir.z), minf(1.0, 10.0 * delta))
			moving = true
	if not moving:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, 10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, 10.0 * delta))

	move_and_slide()

	if _reload_timer > 0.0:
		_reload_timer -= delta
		if is_instance_valid(_weapon_pose_mod):
			_weapon_pose_mod.pose_enabled = false
		play_anim("Crouch_Idle", 0.14)
		if _reload_timer <= 0.0:
			_clip_ammo = 24 if equipped_weapon == "aksu" else (6 if equipped_weapon == "shotgun" else 10)
		return

	if has_enemy:
		var to_e2 := target_enemy.global_position - global_position
		to_e2.y = 0.0
		if to_e2.length_squared() > 0.05:
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-to_e2.x, -to_e2.z), minf(1.0, 14.0 * delta))
		if has_los and _fire_cd <= 0.0:
			_shoot_enemy(target_enemy)

	if is_instance_valid(_weapon_pose_mod):
		_weapon_pose_mod.pose_enabled = has_enemy and equipped_weapon != "none"
		_weapon_pose_mod.weapon_id = equipped_weapon
		_weapon_pose_mod.weapon_rig = _weapon_nodes.get(equipped_weapon, null) as Node3D
		_weapon_pose_mod.aiming = has_enemy and has_los
		_weapon_pose_mod.firing_recent = _shoot_timer > 0.0

	if _hit_react_timer > 0.0:
		play_anim("Hit_React", 0.08)
	elif moving:
		var spd_now := Vector2(velocity.x, velocity.z).length()
		var walk_a := "Walk_Alya" if (hero_id == "alya" and _anim_player != null and _anim_player.has_animation("Walk_Alya")) else "Walk"
		play_anim("Run" if spd_now > 4.6 else walk_a, 0.15)
	else:
		var idle_a := "Idle_CombatReady" if has_enemy else ("Idle_Alya" if hero_id == "alya" else "Idle")
		play_anim(idle_a, 0.18)


func _steer_avoiding_obstacles(desired_dir: Vector3) -> Vector3:
	if not is_inside_tree() or get_world_3d() == null or desired_dir.length_squared() < 0.01:
		return desired_dir
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0.0, 0.95, 0.0)
	var excl: Array[RID] = [get_rid()]
	var q_c := PhysicsRayQueryParameters3D.create(origin, origin + desired_dir * 2.2, 1 | 4)
	q_c.exclude = excl
	if space.intersect_ray(q_c).is_empty():
		return desired_dir
	var left_d := desired_dir.rotated(Vector3.UP, deg_to_rad(42.0))
	var right_d := desired_dir.rotated(Vector3.UP, deg_to_rad(-42.0))
	var q_l := PhysicsRayQueryParameters3D.create(origin, origin + left_d * 2.4, 1 | 4)
	q_l.exclude = excl
	var q_r := PhysicsRayQueryParameters3D.create(origin, origin + right_d * 2.4, 1 | 4)
	q_r.exclude = excl
	var hit_l := space.intersect_ray(q_l)
	var hit_r := space.intersect_ray(q_r)
	if hit_l.is_empty():
		return left_d
	if hit_r.is_empty():
		return right_d
	var dl := origin.distance_squared_to(hit_l["position"] as Vector3)
	var dr := origin.distance_squared_to(hit_r["position"] as Vector3)
	return left_d if dl >= dr else right_d


func _has_los_to(target: Node3D) -> bool:
	if not is_instance_valid(target) or get_world_3d() == null:
		return false
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 1.42, 0.0)
	var to := target.global_position + Vector3(0.0, 1.15, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 8)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var col: Object = hit["collider"]
	return col == target or (col is Node and ((col as Node) == target or target.is_ancestor_of(col as Node)))


func _pick_best_enemy(max_dist: float) -> Node3D:
	var best: Node3D = null
	var best_score := -9999.0
	for n in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(n) or not (n is Node3D) or bool(n.get("is_dead")):
			continue
		var e := n as Node3D
		var d := global_position.distance_to(e.global_position)
		if d > max_dist:
			continue
		var score := max_dist - d
		if _has_los_to(e):
			score += 22.0
		if score > best_score:
			best_score = score
			best = e
	return best


func _find_nearest_enemy(max_dist: float) -> Node3D:
	var best: Node3D = null
	var best_sq := max_dist * max_dist
	for n in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(n) or not (n is Node3D) or bool(n.get("is_dead")):
			continue
		var d_sq := global_position.distance_squared_to((n as Node3D).global_position)
		if d_sq < best_sq:
			best_sq = d_sq
			best = n as Node3D
	return best


func _shoot_enemy(target: Node3D) -> void:
	if _clip_ammo <= 0:
		_reload_timer = 1.45
		return
	_clip_ammo -= 1
	_fire_cd = 0.18 if equipped_weapon == "aksu" else 0.48
	_shoot_timer = 0.25

	var muzzle := _muzzle_points.get(equipped_weapon, null) as Marker3D
	var from := muzzle.global_position if is_instance_valid(muzzle) else (global_position + Vector3(0.0, 1.42, 0.0))
	var to := target.global_position + Vector3(randf_range(-0.22, 0.22), 1.15, randf_range(-0.22, 0.22))

	var space := get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4 | 8 | 32)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		var end_pt: Vector3 = hit["position"] if not hit.is_empty() else to
		var vfx := VfxManager.get_or_create(get_tree())
		if vfx != null and vfx.has_method("spawn_tracer"):
			vfx.call("spawn_tracer", from, end_pt)
		if not hit.is_empty():
			var col: Object = hit["collider"]
			if col != null and col.has_method("take_damage"):
				col.call("take_damage", 16.0 if equipped_weapon == "aksu" else 22.0, from, (end_pt - from).normalized())

	var rig := _weapon_nodes.get(equipped_weapon, null) as Node3D
	if is_instance_valid(rig) and rig.has_method("trigger_fire"):
		rig.call("trigger_fire", _clip_ammo, false)

	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx_3d"):
		var sfx_id := "shot_aksu" if equipped_weapon == "aksu" else ("shot_shotgun" if equipped_weapon == "shotgun" else "shot_pm")
		vm.call("play_sfx_3d", sfx_id, from, -3.5, randf_range(0.96, 1.05))
