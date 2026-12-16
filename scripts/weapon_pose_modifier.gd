class_name WeaponPoseModifier
extends SkeletonModifier3D
## Процедурный боевой слой поверх humanoid_rig.glb (Call of Duty-уровень хвата, двуручного IK, укрытий и пружинной отдачи).
## Работает на скелетах и Игрока, и вооружённых NPC:
##  - сохраняет живую анимацию ног (Walk/Jog/Run/Sprint) при прицеливании, стрельбе и перезарядке;
##  - ставит правую руку с оружием точно в плечо (АКС/обрез) или в боевой хват (ПМ) строго по линии прицеливания;
##  - привязывает левую руку через 2-костный аналитический IK напрямую к LeftHandGrip БЕЗ 1-кадрового лага;
##  - анимирует левую руку синхронно с уникальной перезарядкой каждого ствола (сброс/подача магазина, докидывание патронов, взвод затвора);
##  - передаёт физическую пружинную отдачу по кистям, рукам, плечам, корпусу и голове.

const HAND_MOUNT_POS := Vector3(0.0, 0.056, 0.018)
const HAND_MOUNT_ROT_DEG := Vector3(90.0, 0.0, 0.0)
const HAND_PALM_LEN := 0.054

# Входные параметры (обновляются каждый кадр из player.gd или npc_base.gd)
var pose_enabled: bool = false
var weapon_id: String = "pm"
var weapon_rig: Node3D = null
var aiming: bool = false
var firing_recent: bool = false
var aim_pitch: float = 0.0
var move_speed_norm: float = 0.0
var is_sprinting: bool = false
var in_cover: bool = false
var cover_peek_blend: float = 0.0
var cover_peek_side: float = 1.0 # -1 влево, +1 вправо
var look_yaw_vel: float = 0.0
var look_pitch_vel: float = 0.0

# Сглаженные веса состояний
var _master_weight: float = 0.0
var _aim_blend: float = 0.0
var _sprint_blend: float = 0.0
var _cover_blend: float = 0.0
var _equip_blend: float = 1.0
var _sway_yaw: float = 0.0
var _sway_pitch: float = 0.0
var _smooth_pitch: float = 0.0
var _smooth_peek_side: float = 1.0
var _smooth_peek_blend: float = 0.0
var _time: float = 0.0
var _walk_phase: float = 0.0

# 2-й порядок пружинной отдачи по рукам, плечам и корпусу
var _rec_stiff: float = 210.0
var _rec_damp: float = 18.0
var _rec_torso_pitch: float = 0.0
var _rec_torso_pitch_v: float = 0.0
var _rec_torso_yaw: float = 0.0
var _rec_torso_yaw_v: float = 0.0
var _rec_hand_back: float = 0.0
var _rec_hand_back_v: float = 0.0
var _rec_hand_rise: float = 0.0
var _rec_hand_rise_v: float = 0.0
var _rec_muzzle_pitch: float = 0.0
var _rec_muzzle_pitch_v: float = 0.0
var _rec_hand_roll: float = 0.0
var _rec_hand_roll_v: float = 0.0
var _rec_shudder: float = 0.0
var _rec_shudder_v: float = 0.0

# Кэш костей и длин конечностей
var _cached_skel_id: int = 0
var _b: Dictionary = {}
var _arm_l1_r: float = 0.261
var _arm_l2_r: float = 0.240
var _arm_l1_l: float = 0.261
var _arm_l2_l: float = 0.240
var _mount_xf: Transform3D = Transform3D.IDENTITY

# Телеметрия для автопроверки (verify_weapons.gd)
var _last_left_grip_error: float = 0.0
var _last_barrel_dir_skel: Vector3 = Vector3.FORWARD
var _last_recoil_magnitude: float = 0.0


func _ready() -> void:
	var rad := Vector3(deg_to_rad(HAND_MOUNT_ROT_DEG.x), deg_to_rad(HAND_MOUNT_ROT_DEG.y), deg_to_rad(HAND_MOUNT_ROT_DEG.z))
	_mount_xf = Transform3D(Basis.from_euler(rad), HAND_MOUNT_POS)


func trigger_equip() -> void:
	_equip_blend = 0.0


func add_recoil_impulse(wid: String) -> void:
	## Передаёт ощутимый пружинный импульс в руки, плечи и грудную клетку в зависимости от калибра!
	var s_yaw := randf_range(-1.0, 1.0)
	var s_roll := randf_range(-1.0, 1.0)
	match wid:
		"pm":
			_rec_stiff = 225.0
			_rec_damp = 19.5
			_rec_torso_pitch_v += 0.65
			_rec_torso_yaw_v += s_yaw * 0.40
			_rec_hand_back_v += 0.62
			_rec_hand_rise_v += 0.44
			_rec_muzzle_pitch_v += 2.65
			_rec_hand_roll_v += s_roll * 1.15
			_rec_shudder_v += 0.35
		"shotgun":
			_rec_stiff = 138.0
			_rec_damp = 13.5
			_rec_torso_pitch_v += 2.55
			_rec_torso_yaw_v += 1.15 + s_yaw * 0.55
			_rec_hand_back_v += 1.65
			_rec_hand_rise_v += 0.92
			_rec_muzzle_pitch_v += 4.60
			_rec_hand_roll_v += s_roll * 2.40
			_rec_shudder_v += 0.95
		_:
			# АКС-74У — чёткая ритмичная дрожь и толчки в плечо на очереди!
			_rec_stiff = 240.0
			_rec_damp = 19.0
			_rec_torso_pitch_v += 1.05
			_rec_torso_yaw_v += s_yaw * 0.72
			_rec_hand_back_v += 0.92
			_rec_hand_rise_v += 0.48
			_rec_muzzle_pitch_v += 2.05
			_rec_hand_roll_v += s_roll * 1.65
			_rec_shudder_v += 0.75


func get_last_left_grip_error() -> float:
	return _last_left_grip_error


func get_last_barrel_dir_skel() -> Vector3:
	return _last_barrel_dir_skel


func get_last_recoil_magnitude() -> float:
	return _last_recoil_magnitude


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.001, 0.05)
	_time += dt
	if move_speed_norm > 0.08:
		_walk_phase += dt * lerpf(6.2, 10.5, clampf(move_speed_norm, 0.0, 1.0))

	var target_master := 1.0 if (pose_enabled and weapon_id != "fists" and weapon_id != "") else 0.0
	_master_weight = lerpf(_master_weight, target_master, clampf(dt * 14.0, 0.0, 1.0))

	var reloading := is_instance_valid(weapon_rig) and bool(weapon_rig.get("is_reloading"))
	var target_aim := 1.0 if (aiming or firing_recent or reloading) else 0.0
	_aim_blend = lerpf(_aim_blend, target_aim, clampf(dt * 12.0, 0.0, 1.0))

	var target_sprint := 1.0 if (is_sprinting and not aiming and not firing_recent and not reloading and not in_cover) else 0.0
	_sprint_blend = lerpf(_sprint_blend, target_sprint, clampf(dt * 10.0, 0.0, 1.0))

	var target_cover := 1.0 if in_cover else 0.0
	_cover_blend = lerpf(_cover_blend, target_cover, clampf(dt * 11.0, 0.0, 1.0))
	_smooth_peek_blend = lerpf(_smooth_peek_blend, cover_peek_blend, clampf(dt * 11.0, 0.0, 1.0))
	_smooth_peek_side = lerpf(_smooth_peek_side, cover_peek_side, clampf(dt * 10.0, 0.0, 1.0))

	var goal_pitch := clampf(aim_pitch, -0.72, 0.72) if (aiming or firing_recent) else clampf(aim_pitch * 0.35, -0.30, 0.30)
	_smooth_pitch = lerpf(_smooth_pitch, goal_pitch, clampf(dt * 14.0, 0.0, 1.0))

	# Плавное доставание оружия (equip_blend) и инерционное запаздывание ствола при повороте мыши (weapon sway)
	_equip_blend = move_toward(_equip_blend, 1.0, dt * 4.2)
	var sway_scale := lerpf(1.0, 0.38, _aim_blend)
	var target_sway_yaw := clampf(-look_yaw_vel * 0.022 * sway_scale, -0.10, 0.10)
	var target_sway_pitch := clampf(-look_pitch_vel * 0.018 * sway_scale, -0.07, 0.07)
	_sway_yaw = lerpf(_sway_yaw, target_sway_yaw, clampf(dt * 11.0, 0.0, 1.0))
	_sway_pitch = lerpf(_sway_pitch, target_sway_pitch, clampf(dt * 11.0, 0.0, 1.0))

	# Интегрируем пружины отдачи (2-й порядок, затухающий возврат)
	_step_spring_pair(dt)


func _step_spring_pair(dt: float) -> void:
	var k := _rec_stiff
	var d := _rec_damp

	_rec_torso_pitch_v += (-k * _rec_torso_pitch - d * _rec_torso_pitch_v) * dt
	_rec_torso_pitch = clampf(_rec_torso_pitch + _rec_torso_pitch_v * dt, -0.15, 0.32)

	_rec_torso_yaw_v += (-k * _rec_torso_yaw - d * _rec_torso_yaw_v) * dt
	_rec_torso_yaw = clampf(_rec_torso_yaw + _rec_torso_yaw_v * dt, -0.22, 0.22)

	_rec_hand_back_v += (-k * _rec_hand_back - d * _rec_hand_back_v) * dt
	_rec_hand_back = clampf(_rec_hand_back + _rec_hand_back_v * dt, -0.04, 0.14)

	_rec_hand_rise_v += (-k * _rec_hand_rise - d * _rec_hand_rise_v) * dt
	_rec_hand_rise = clampf(_rec_hand_rise + _rec_hand_rise_v * dt, -0.04, 0.10)

	_rec_muzzle_pitch_v += (-k * _rec_muzzle_pitch - d * _rec_muzzle_pitch_v) * dt
	_rec_muzzle_pitch = clampf(_rec_muzzle_pitch + _rec_muzzle_pitch_v * dt, -0.15, 0.45)

	_rec_hand_roll_v += (-k * _rec_hand_roll - d * _rec_hand_roll_v) * dt
	_rec_hand_roll = clampf(_rec_hand_roll + _rec_hand_roll_v * dt, -0.35, 0.35)

	_rec_shudder_v += (-340.0 * _rec_shudder - 22.0 * _rec_shudder_v) * dt
	_rec_shudder = clampf(_rec_shudder + _rec_shudder_v * dt, -0.05, 0.08)

	_last_recoil_magnitude = absf(_rec_torso_pitch) + absf(_rec_hand_back) * 4.0 + absf(_rec_muzzle_pitch)


func _ensure_bones(skel: Skeleton3D) -> void:
	var sid := skel.get_instance_id()
	if sid == _cached_skel_id and not _b.is_empty():
		return
	_cached_skel_id = sid
	_b.clear()
	for bname in [
		"Hips", "Spine", "Chest", "Neck", "Head",
		"UpperArm_R", "Forearm_R", "Hand_R",
		"UpperArm_L", "Forearm_L", "Hand_L",
		"Thigh_L", "Shin_L", "Foot_L",
		"Thigh_R", "Shin_R", "Foot_R"
	]:
		_b[bname] = skel.find_bone(bname)
	var fa_r := int(_b.get("Forearm_R", -1))
	var ha_r := int(_b.get("Hand_R", -1))
	var fa_l := int(_b.get("Forearm_L", -1))
	var ha_l := int(_b.get("Hand_L", -1))
	if fa_r != -1:
		_arm_l1_r = maxf(0.18, skel.get_bone_rest(fa_r).origin.length())
	if ha_r != -1:
		_arm_l2_r = maxf(0.16, skel.get_bone_rest(ha_r).origin.length())
	if fa_l != -1:
		_arm_l1_l = maxf(0.18, skel.get_bone_rest(fa_l).origin.length())
	if ha_l != -1:
		_arm_l2_l = maxf(0.16, skel.get_bone_rest(ha_l).origin.length())


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	_ensure_bones(skel)

	# Даже если в руках кулаки, в укрытии применяем аккуратный боевой присед
	if _cover_blend > 0.01:
		_apply_cover_crouch(skel)

	if _master_weight <= 0.004:
		return

	var w := _master_weight
	var reloading := is_instance_valid(weapon_rig) and bool(weapon_rig.get("is_reloading"))
	var reload_phase := str(weapon_rig.get("reload_phase")) if reloading else "none"
	var reload_prog := float(weapon_rig.get("reload_progress")) if reloading else 0.0
	var left_ik_w := float(weapon_rig.get("left_hand_ik_weight")) if is_instance_valid(weapon_rig) else 1.0

	# 1. Верхняя часть корпуса (Spine / Chest / Neck / Head): правильная боковая стойка стрелка
	# (отрицательный yaw поворачивает левое плечо ВПЕРЁД к цевью, а правое плечо НАЗАД — в упор приклада!)
	var crouch_lean := _cover_blend * (1.0 - _smooth_peek_blend) * 0.18
	var peek_roll := _cover_blend * _smooth_peek_blend * (-_smooth_peek_side * 0.24)
	var stance_yaw := 0.0
	if weapon_id == "aksu":
		stance_yaw = lerpf(-0.18, -0.34, _aim_blend)
	elif weapon_id == "shotgun":
		stance_yaw = lerpf(-0.14, -0.28, _aim_blend)
	else:
		stance_yaw = lerpf(-0.08, -0.16, _aim_blend)

	var shudder_jit := sin(_time * 52.0) * _rec_shudder
	var pitch_total := _smooth_pitch + _rec_torso_pitch + shudder_jit * 0.35 - crouch_lean

	_add_char_rot(skel, int(_b["Spine"]), Vector3(pitch_total * 0.36, stance_yaw * 0.35 + _rec_torso_yaw * 0.4, peek_roll * 0.45), w)
	_add_char_rot(skel, int(_b["Chest"]), Vector3(pitch_total * 0.64, stance_yaw * 0.65 + _rec_torso_yaw * 0.6, peek_roll * 0.55 + shudder_jit * 0.4), w)
	# Голова компенсирует разворот корпуса и удерживает взгляд ровно на цели!
	_add_char_rot(skel, int(_b["Neck"]), Vector3(-_rec_torso_pitch * 0.35, -stance_yaw * 0.45, -peek_roll * 0.35), w)
	_add_char_rot(skel, int(_b["Head"]), Vector3(-_rec_torso_pitch * 0.55 + _smooth_pitch * 0.25, -stance_yaw * 0.55, -peek_roll * 0.35), w)

	# 2. Правая рука: расчёт точной позиции кисти и направления ствола в пространстве скелета
	var chest_pos := skel.get_bone_global_pose(int(_b["Chest"])).origin
	var shoulder_r_pos := skel.get_bone_global_pose(int(_b["UpperArm_R"])).origin
	var shoulder_pivot := Vector3(shoulder_r_pos.x * 0.72, shoulder_r_pos.y - 0.03, shoulder_r_pos.z - 0.04)

	var ready_wrist := Vector3.ZERO
	var aim_wrist := Vector3.ZERO
	var sprint_wrist := Vector3.ZERO
	var ready_euler := Vector3.ZERO
	var sprint_euler := Vector3.ZERO

	match weapon_id:
		"pm":
			# Уверенный двуручный пистолетный хват (Weaver/isosceles) в прицеле + тактический low-ready в движении
			aim_wrist = Vector3(0.052, 1.355, -0.395)
			ready_wrist = Vector3(0.105, 1.160, -0.310)
			sprint_wrist = Vector3(0.125, 1.120, -0.265)
			ready_euler = Vector3(deg_to_rad(-22.0), deg_to_rad(14.0), deg_to_rad(6.0))
			sprint_euler = Vector3(deg_to_rad(-34.0), deg_to_rad(28.0), deg_to_rad(14.0))
		"shotgun":
			# Обрез БМ-16: плотная прикладка, левая ладонь жёстко на деревянном цевье LeftHandGrip
			aim_wrist = Vector3(0.088, 1.298, -0.215)
			ready_wrist = Vector3(0.110, 1.150, -0.230)
			sprint_wrist = Vector3(0.092, 1.130, -0.215)
			ready_euler = Vector3(deg_to_rad(-18.0), deg_to_rad(24.0), deg_to_rad(-6.0))
			sprint_euler = Vector3(deg_to_rad(-14.0), deg_to_rad(44.0), deg_to_rad(-14.0))
		_:
			# АКС-74У: приклад плотно у правого плеча, левая ладонь жёстко держит деревянное цевьё!
			aim_wrist = Vector3(0.080, 1.312, -0.185)
			ready_wrist = Vector3(0.105, 1.160, -0.220)
			sprint_wrist = Vector3(0.085, 1.145, -0.205)
			ready_euler = Vector3(deg_to_rad(-16.0), deg_to_rad(28.0), deg_to_rad(-8.0))
			sprint_euler = Vector3(deg_to_rad(-12.0), deg_to_rad(48.0), deg_to_rad(-18.0))

	# Смещение высоты если персонаж в укрытии присел (привязано к реальному положению Chest!)
	var chest_delta := chest_pos - Vector3(0.0, 1.21, 0.0)
	var base_wrist := ready_wrist.lerp(sprint_wrist, _sprint_blend).lerp(aim_wrist, _aim_blend)
	var base_euler := ready_euler.lerp(sprint_euler, _sprint_blend).lerp(Vector3.ZERO, _aim_blend)

	# Лёгкое живое дыхание, динамический размах на беге/спринте и плавное доставание оружия
	var bob_scale := lerpf(1.0, 0.20, _aim_blend)
	var sprint_mult := lerpf(1.0, 1.85, _sprint_blend)
	var breath := sin(_time * 1.9) * 0.006 * bob_scale
	var walk_x := cos(_walk_phase) * 0.018 * move_speed_norm * bob_scale * sprint_mult
	var walk_y := absf(sin(_walk_phase)) * 0.016 * move_speed_norm * bob_scale * sprint_mult
	var equip_drop := pow(1.0 - clampf(_equip_blend, 0.0, 1.0), 2.0)
	var equip_wrist_off := Vector3(0.06 * equip_drop, -0.22 * equip_drop, 0.09 * equip_drop)
	var sway_wrist_off := Vector3(_sway_yaw * 0.16, _sway_pitch * 0.12, 0.0)

	# При перезарядке подводим правую руку чуть ближе к центру груди для выразительной работы обеих рук
	var rel_wrist_off := Vector3.ZERO
	if reloading:
		var rel_w := sin(clampf(reload_prog, 0.0, 1.0) * PI)
		rel_wrist_off = Vector3(-0.045 * rel_w, -0.025 * rel_w, 0.042 * rel_w)

	# Применяем физическую пружинную отдачу к положению правой кисти!
	var recoil_wrist_off := Vector3(
		shudder_jit * 0.25,
		_rec_hand_rise + shudder_jit * 0.2,
		_rec_hand_back
	)

	# Вращаем позицию кисти вокруг плечевого шарнира на угол прицела aim_pitch
	var rel_from_sh := (base_wrist + chest_delta + Vector3(walk_x, breath + walk_y, 0.0) + equip_wrist_off + sway_wrist_off + rel_wrist_off + recoil_wrist_off) - shoulder_pivot
	var pitch_basis := Basis(Vector3.RIGHT, _smooth_pitch)
	var wrist_r_target := shoulder_pivot + pitch_basis * rel_from_sh

	# Сдвигаем оружие чуть наружу при выглядывании из-за угла укрытия
	if _cover_blend > 0.01 and _smooth_peek_blend > 0.01:
		wrist_r_target.x += _smooth_peek_side * 0.14 * _cover_blend * _smooth_peek_blend

	# Точная ориентация правой кисти (ствол строго вдоль aim_pitch + sway + доставание + пружинная отдача!)
	var sprint_roll_bob := sin(_walk_phase) * 0.075 * _sprint_blend * bob_scale
	var aim_euler := Vector3(
		_smooth_pitch + base_euler.x + _rec_muzzle_pitch + _sway_pitch - equip_drop * 0.55,
		base_euler.y + _rec_torso_yaw * 0.55 + _sway_yaw + equip_drop * 0.35,
		base_euler.z + _rec_hand_roll + peek_roll * 0.45 + sprint_roll_bob - _sway_yaw * 0.45
	)
	var aim_rot := Basis.from_euler(aim_euler)
	var barrel_dir := (aim_rot * Vector3(0.0, 0.0, -1.0)).normalized()
	var weapon_up := (aim_rot * Vector3(0.0, 1.0, 0.0)).normalized()
	_last_barrel_dir_skel = barrel_dir

	# 2-костный аналитический IK правой руки (UpperArm_R -> Forearm_R) + точная ориентация Hand_R!
	var pole_r := shoulder_r_pos + Vector3(0.36, -0.44, 0.24)
	_solve_arm_ik(skel, int(_b["UpperArm_R"]), int(_b["Forearm_R"]), int(_b["Hand_R"]), _arm_l1_r, _arm_l2_r, wrist_r_target, pole_r, w)
	_set_hand_r_aim_basis(skel, int(_b["Hand_R"]), barrel_dir, weapon_up, w)

	# 3. Левая рука (0-LAG аналитический IK прямо к LeftHandGrip или к активной фазе CoD-перезарядки!)
	var hand_r_glob := skel.get_bone_global_pose(int(_b["Hand_R"]))
	var weapon_skel_xf := hand_r_glob * _mount_xf

	var grip_local := Vector3(0.0, 0.0, -0.22)
	if is_instance_valid(weapon_rig) and weapon_rig.has_method("get_left_grip_local_pos"):
		grip_local = weapon_rig.call("get_left_grip_local_pos") as Vector3
	elif weapon_id == "pm":
		grip_local = Vector3(-0.024, -0.042, -0.008)
	elif weapon_id == "shotgun":
		grip_local = Vector3(0.0, -0.018, -0.195)
	else:
		grip_local = Vector3(0.0, 0.004, -0.268)

	var grip_skel_pos := weapon_skel_xf * grip_local
	var shoulder_l_pos := skel.get_bone_global_pose(int(_b["UpperArm_L"])).origin

	# Конвертируем целевую точку ладони в точку запястья Hand_L (отступаем на длину ладони к плечу/влево-вниз)
	var approach_l := (grip_skel_pos - (shoulder_l_pos + Vector3(-0.06, -0.24, 0.08))).normalized()
	var grip_wrist_l := grip_skel_pos - approach_l * HAND_PALM_LEN

	var target_wrist_l := grip_wrist_l
	if reloading and left_ik_w < 0.99:
		var rel_palm_l := _compute_reload_left_palm_target(weapon_skel_xf, chest_pos, reload_phase, reload_prog)
		var rel_app := (rel_palm_l - (shoulder_l_pos + Vector3(-0.08, -0.22, 0.10))).normalized()
		var rel_wrist_l := rel_palm_l - rel_app * HAND_PALM_LEN
		target_wrist_l = rel_wrist_l.lerp(grip_wrist_l, clampf(left_ik_w, 0.0, 1.0))

	var pole_l := shoulder_l_pos + Vector3(-0.36, -0.45, 0.20)
	_solve_arm_ik(skel, int(_b["UpperArm_L"]), int(_b["Forearm_L"]), int(_b["Hand_L"]), _arm_l1_l, _arm_l2_l, target_wrist_l, pole_l, w)
	_orient_hand_l_to_target(skel, int(_b["Hand_L"]), grip_skel_pos if left_ik_w > 0.5 else target_wrist_l + Vector3(0.05, 0.02, -0.05), weapon_up, w)

	# Замеряем реальную точность контакта левой ладони с LeftHandGrip (для валидатора!)
	var hand_l_glob := skel.get_bone_global_pose(int(_b["Hand_L"]))
	var hand_l_palm := hand_l_glob.origin + hand_l_glob.basis.y.normalized() * HAND_PALM_LEN
	_last_left_grip_error = hand_l_palm.distance_to(grip_skel_pos)


func _compute_reload_left_palm_target(weapon_skel_xf: Transform3D, chest_pos: Vector3, phase: String, prog: float) -> Vector3:
	var pouch_pos := Vector3(-0.20, chest_pos.y - 0.34, -0.08)
	var mag_pos := weapon_skel_xf * Vector3(0.0, -0.08, -0.10)
	if is_instance_valid(weapon_rig) and weapon_rig.has_method("get_mag_local_pos"):
		mag_pos = weapon_skel_xf * (weapon_rig.call("get_mag_local_pos") as Vector3)
	var bolt_pos := weapon_skel_xf * Vector3(0.02, 0.03, -0.12)
	if is_instance_valid(weapon_rig) and weapon_rig.has_method("get_bolt_handle_local_pos"):
		bolt_pos = weapon_skel_xf * (weapon_rig.call("get_bolt_handle_local_pos") as Vector3)

	match phase:
		"cant", "mag_out":
			return mag_pos
		"mag_fetch":
			# Плавная дуга: рука опускается к подсумку на поясе и выхватывает свежий магазин!
			var u := clampf((prog - 0.32) / 0.22, 0.0, 1.0)
			if u < 0.5:
				return mag_pos.lerp(pouch_pos, u * 2.0)
			return pouch_pos.lerp(mag_pos + Vector3(0.0, -0.08, 0.0), (u - 0.5) * 2.0)
		"mag_in":
			return mag_pos + Vector3(0.0, 0.012, 0.0)
		"bolt_rack":
			return bolt_pos
		"breech_open", "eject_shells":
			return weapon_skel_xf * Vector3(0.0, -0.03, -0.14)
		"shell_1":
			var u := clampf((prog - 0.34) / 0.22, 0.0, 1.0)
			var breech := weapon_skel_xf * Vector3(-0.013, 0.028, -0.095)
			return pouch_pos.lerp(breech, smoothstep(0.0, 1.0, u))
		"shell_2":
			var u := clampf((prog - 0.56) / 0.20, 0.0, 1.0)
			var breech := weapon_skel_xf * Vector3(0.013, 0.028, -0.095)
			if u < 0.35:
				return breech.lerp(pouch_pos, u / 0.35)
			return pouch_pos.lerp(breech, (u - 0.35) / 0.65)
		"breech_close":
			return weapon_skel_xf * Vector3(0.0, -0.02, -0.20)
		_:
			return mag_pos


func _apply_cover_crouch(skel: Skeleton3D) -> void:
	## Тактический присед в укрытии без провала ног под асфальт (опускает Hips и анатомически сгибает колени)
	var cw := _cover_blend * (1.0 - _smooth_peek_blend * 0.55)
	if cw <= 0.005:
		return
	var hips_idx := int(_b.get("Hips", -1))
	if hips_idx != -1:
		var hpos := skel.get_bone_pose_position(hips_idx)
		hpos.y -= 0.16 * cw
		skel.set_bone_pose_position(hips_idx, hpos)
	for side in ["L", "R"]:
		var thigh := int(_b.get("Thigh_" + side, -1))
		var shin := int(_b.get("Shin_" + side, -1))
		var foot := int(_b.get("Foot_" + side, -1))
		if thigh != -1:
			_add_char_rot(skel, thigh, Vector3(0.46, 0.0, 0.0), cw)
		if shin != -1:
			_add_char_rot(skel, shin, Vector3(-0.78, 0.0, 0.0), cw)
		if foot != -1:
			_add_char_rot(skel, foot, Vector3(0.32, 0.0, 0.0), cw)


func _solve_arm_ik(
	skel: Skeleton3D,
	upper_idx: int,
	forearm_idx: int,
	hand_idx: int,
	l1: float,
	l2: float,
	target_wrist: Vector3,
	pole_hint: Vector3,
	weight: float
) -> void:
	if upper_idx == -1 or forearm_idx == -1 or hand_idx == -1:
		return
	var shoulder_pos := skel.get_bone_global_pose(upper_idx).origin
	var to_t := target_wrist - shoulder_pos
	var dist := to_t.length()
	if dist < 0.04:
		return
	var max_reach := l1 + l2 - 0.008
	var clamped_d := clampf(dist, absf(l1 - l2) + 0.025, max_reach)
	var dir := to_t / dist

	var cos_a := clampf((l1 * l1 + clamped_d * clamped_d - l2 * l2) / maxf(0.0001, 2.0 * l1 * clamped_d), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))

	var pole_vec := pole_hint - shoulder_pos
	var bend_dir := pole_vec - dir * pole_vec.dot(dir)
	if bend_dir.length_squared() < 0.0001:
		bend_dir = Vector3(0.0, -1.0, 0.5)
	bend_dir = bend_dir.normalized()

	var elbow_pos := shoulder_pos + dir * (l1 * cos_a) + bend_dir * (l1 * sin_a)
	var wrist_pos := shoulder_pos + dir * clamped_d

	# Правая система кости (проверено по humanoid_rig.glb: +Y вдоль конечности, +Z внутренняя сторона локтя, +X вправо)
	var u_y := (elbow_pos - shoulder_pos).normalized()
	var u_x := u_y.cross(-bend_dir)
	if u_x.length_squared() < 0.0001:
		u_x = Vector3.RIGHT
	u_x = u_x.normalized()
	var u_z := u_x.cross(u_y).normalized()
	var upper_glob_basis := Basis(u_x, u_y, u_z).orthonormalized()

	_set_bone_global_rot(skel, upper_idx, upper_glob_basis.get_rotation_quaternion(), weight)

	var f_y := (wrist_pos - elbow_pos).normalized()
	var f_z := u_x.cross(f_y)
	if f_z.length_squared() < 0.0001:
		f_z = -bend_dir
	f_z = f_z.normalized()
	var f_x := f_y.cross(f_z).normalized()
	var forearm_glob_basis := Basis(f_x, f_y, f_z).orthonormalized()

	_set_bone_global_rot(skel, forearm_idx, forearm_glob_basis.get_rotation_quaternion(), weight)


func _set_hand_r_aim_basis(skel: Skeleton3D, hand_r_idx: int, barrel_dir: Vector3, weapon_up: Vector3, weight: float) -> void:
	if hand_r_idx == -1:
		return
	# С креплением WeaponRig (90, 0, 0) в Hand_R:
	# Hand_R +Y = barrel_dir (-Z оружия), Hand_R +Z = weapon_up (+Y оружия), Hand_R +X = barrel_dir × weapon_up (+X оружия)
	var h_y := barrel_dir.normalized()
	var h_x := h_y.cross(weapon_up)
	if h_x.length_squared() < 0.0001:
		h_x = Vector3.RIGHT
	h_x = h_x.normalized()
	var h_z := h_x.cross(h_y).normalized()
	var hand_basis := Basis(h_x, h_y, h_z).orthonormalized()
	_set_bone_global_rot(skel, hand_r_idx, hand_basis.get_rotation_quaternion(), weight)


func _orient_hand_l_to_target(skel: Skeleton3D, hand_l_idx: int, target_pos: Vector3, up_hint: Vector3, weight: float) -> void:
	if hand_l_idx == -1:
		return
	var wrist_pos := skel.get_bone_global_pose(hand_l_idx).origin
	var h_y := (target_pos - wrist_pos)
	if h_y.length_squared() < 0.0001:
		return
	h_y = h_y.normalized()
	var h_x := h_y.cross(up_hint)
	if h_x.length_squared() < 0.0001:
		h_x = Vector3.RIGHT
	h_x = h_x.normalized()
	var h_z := h_x.cross(h_y).normalized()
	var hand_basis := Basis(h_x, h_y, h_z).orthonormalized()
	_set_bone_global_rot(skel, hand_l_idx, hand_basis.get_rotation_quaternion(), weight)


func _set_bone_global_rot(skel: Skeleton3D, bone_idx: int, target_glob_q: Quaternion, weight: float) -> void:
	var parent_idx := skel.get_bone_parent(bone_idx)
	var desired_local: Quaternion
	if parent_idx == -1:
		desired_local = target_glob_q.normalized()
	else:
		var q_parent := skel.get_bone_global_pose(parent_idx).basis.get_rotation_quaternion()
		desired_local = (q_parent.inverse() * target_glob_q).normalized()
	var cur_local := skel.get_bone_pose_rotation(bone_idx)
	skel.set_bone_pose_rotation(bone_idx, cur_local.slerp(desired_local, clampf(weight, 0.0, 1.0)).normalized())


func _add_char_rot(skel: Skeleton3D, bone_idx: int, char_euler: Vector3, weight: float) -> void:
	if bone_idx == -1 or char_euler.length_squared() < 0.000001:
		return
	var q_char := Quaternion.from_euler(char_euler * weight)
	var parent_idx := skel.get_bone_parent(bone_idx)
	var q_local := skel.get_bone_pose_rotation(bone_idx)
	if parent_idx == -1:
		skel.set_bone_pose_rotation(bone_idx, (q_char * q_local).normalized())
		return
	var q_parent := skel.get_bone_global_pose(parent_idx).basis.get_rotation_quaternion()
	var q_new := (q_parent.inverse() * q_char * q_parent * q_local).normalized()
	skel.set_bone_pose_rotation(bone_idx, q_new)
