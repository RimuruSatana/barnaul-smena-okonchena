class_name CutsceneGestureModifier
extends SkeletonModifier3D
## Процедурный слой живой жестикуляции и отслеживания взгляда поверх базовых анимаций humanoid_rig.glb.
## Все углы задаются в анатомических пределах в пространстве персонажа (+X вправо, +Y вверх, -Z вперёд),
## плавно интерполируются и преобразуются в локальные кватернионы костей без вывихов и рывков.

@export var enabled: bool = false

# Режимы: "idle_alive", "listen_nod", "talk_explain", "talk_emphatic", "talk_calm",
# "point_right", "point_left", "crossed_arms", "shrug", "hand_over",
# "hands_up_nervous", "combat_tense", "drive_driver",
# "drive_passenger_talk", "drive_passenger_listen", "tram_window"
var gesture_mode: String = "idle_alive"
var gesture_intensity: float = 1.0
var is_speaking: bool = false

# Отслеживание взгляда и направление указания в мировых координатах
var look_target_enabled: bool = false
var look_target_world: Vector3 = Vector3.ZERO
var look_weight: float = 0.85

var point_target_enabled: bool = false
var point_target_world: Vector3 = Vector3.ZERO

# Специальные параметры для сцены в автомобиле (финал на мосту)
var driver_glance_to_passenger: bool = false
var vehicle_steer_hint: float = 0.0

var _time: float = 0.0
var _phase_seed: float = 0.0
var _master_weight: float = 0.0
var _smooth_look_yaw: float = 0.0
var _smooth_look_pitch: float = 0.0
var _smooth_speak: float = 0.0
var _smooth_pose: Dictionary = {} # bone_name -> Vector3(pitch, yaw, roll) in char space or elbow bend
var _bone_cache: Dictionary = {}  # bone_name -> int
var _cached_skel_id: int = 0


func _ready() -> void:
	_phase_seed = randf_range(0.0, TAU)


func configure(
	mode: String,
	speaking: bool = false,
	look_target: Vector3 = Vector3.ZERO,
	use_look: bool = false,
	intensity: float = 1.0
) -> void:
	enabled = true
	gesture_mode = mode if mode != "" else "idle_alive"
	is_speaking = speaking
	gesture_intensity = clampf(intensity, 0.2, 1.5)
	look_target_enabled = use_look
	if use_look:
		look_target_world = look_target


func set_point_target(world_pos: Vector3, active: bool = true) -> void:
	point_target_enabled = active
	point_target_world = world_pos


func disable_modifier() -> void:
	enabled = false
	look_target_enabled = false
	point_target_enabled = false
	is_speaking = false
	driver_glance_to_passenger = false


func _process(delta: float) -> void:
	_time += delta
	var target_w := 1.0 if enabled else 0.0
	_master_weight = lerpf(_master_weight, target_w, clampf(delta * 5.5, 0.0, 1.0))
	var target_sp := 1.0 if (enabled and is_speaking) else 0.0
	_smooth_speak = lerpf(_smooth_speak, target_sp, clampf(delta * 6.0, 0.0, 1.0))


func _ensure_bone_cache(skel: Skeleton3D) -> void:
	var sid := skel.get_instance_id()
	if sid == _cached_skel_id and not _bone_cache.is_empty():
		return
	_cached_skel_id = sid
	_bone_cache.clear()
	for bname in [
		"Hips", "Spine", "Chest", "Neck", "Head",
		"UpperArm_L", "Forearm_L", "Hand_L",
		"UpperArm_R", "Forearm_R", "Hand_R"
	]:
		_bone_cache[bname] = skel.find_bone(bname)


func _bidx(bname: String) -> int:
	return int(_bone_cache.get(bname, -1))


func _process_modification() -> void:
	if _master_weight <= 0.002:
		return
	var skel := get_skeleton()
	if skel == null:
		return
	_ensure_bone_cache(skel)

	var dt := clampf(get_process_delta_time(), 0.001, 0.05)
	var t := _time + _phase_seed
	var w := _master_weight
	var inten := gesture_intensity

	# 1. Вычисляем желаемый поворот взгляда к цели в локальном пространстве скелета (-Z = вперёд, +X = вправо, +Y = вверх)
	var desired_yaw := 0.0
	var desired_pitch := 0.0
	if look_target_enabled:
		var head_idx := _bidx("Head")
		var head_world := skel.global_position + Vector3(0.0, 1.62, 0.0)
		if head_idx != -1:
			head_world = skel.global_transform * skel.get_bone_global_pose(head_idx).origin
		var to_t_world := look_target_world - head_world
		if to_t_world.length_squared() > 0.01:
			var local_dir := (skel.global_transform.basis.inverse() * to_t_world).normalized()
			# В пространстве скелета персонаж смотрит в -Z; поворот влево (+Y yaw) смещает -Z к -X
			desired_yaw = clampf(atan2(-local_dir.x, -local_dir.z), -0.92, 0.92)
			var horiz := sqrt(local_dir.x * local_dir.x + local_dir.z * local_dir.z)
			desired_pitch = clampf(atan2(local_dir.y, maxf(0.05, horiz)), -0.34, 0.34)
	elif gesture_mode == "drive_driver":
		# Водитель смотрит в основном на дорогу, но регулярно коротко переводит взгляд на пассажира справа (-Y yaw)
		var glance_cycle := sin(t * 0.85)
		var glance_pulse := smoothstep(0.35, 0.85, glance_cycle)
		var base_glance := 0.72 if driver_glance_to_passenger else 0.36
		var glance_strength := clampf(base_glance * glance_pulse + (0.24 if driver_glance_to_passenger else 0.0), 0.0, 1.0)
		desired_yaw = -0.44 * glance_strength + sin(t * 0.45) * 0.04
		desired_pitch = -0.02 + sin(t * 1.6) * 0.015
	elif gesture_mode == "drive_passenger_talk" or gesture_mode == "drive_passenger_listen":
		# Пассажир сидит справа, слегка развёрнут влево (+Y yaw) к водителю Олегу, иногда бросая взгляд вперёд на мост
		var road_peek := smoothstep(0.62, 0.95, sin(t * 0.52 + 1.1))
		var base_turn := 0.44 if gesture_mode == "drive_passenger_talk" else 0.36
		desired_yaw = lerpf(base_turn, 0.08, road_peek * 0.65)
		desired_pitch = 0.02

	_smooth_look_yaw = lerpf(_smooth_look_yaw, desired_yaw, clampf(dt * 4.8, 0.0, 1.0))
	_smooth_look_pitch = lerpf(_smooth_look_pitch, desired_pitch, clampf(dt * 4.8, 0.0, 1.0))

	# 2. Вычисляем целевые дельты костей (pitch_X, yaw_Y, roll_Z) в пространстве персонажа
	var targets := _compute_gesture_targets(t, inten, skel)

	# Распределяем отслеживание взгляда анатомично: Chest (22%) -> Neck (28%) -> Head (50%)
	var chest_look := Vector3(_smooth_look_pitch * 0.14, _smooth_look_yaw * 0.22, 0.0)
	var neck_look := Vector3(_smooth_look_pitch * 0.30, _smooth_look_yaw * 0.28, 0.0)
	var head_look := Vector3(_smooth_look_pitch * 0.56, _smooth_look_yaw * 0.50, 0.0)

	targets["Chest"] = (targets.get("Chest", Vector3.ZERO) as Vector3) + chest_look * look_weight
	targets["Neck"] = (targets.get("Neck", Vector3.ZERO) as Vector3) + neck_look * look_weight
	targets["Head"] = (targets.get("Head", Vector3.ZERO) as Vector3) + head_look * look_weight

	# 3. Плавное сглаживание по каждой кости (без рывков при смене реплик и жестов!)
	var smooth_rate := clampf(dt * 6.5, 0.0, 1.0)
	var ordered_bones := [
		"Hips", "Spine", "Chest", "Neck", "Head",
		"UpperArm_L", "Forearm_L", "Hand_L",
		"UpperArm_R", "Forearm_R", "Hand_R"
	]
	for bname in ordered_bones:
		var goal_v: Vector3 = targets.get(bname, Vector3.ZERO)
		var prev_v: Vector3 = _smooth_pose.get(bname, Vector3.ZERO)
		var cur_v := prev_v.lerp(goal_v, smooth_rate)
		_smooth_pose[bname] = cur_v

		if cur_v.length_squared() < 0.00001:
			continue
		var idx := _bidx(bname)
		if idx == -1:
			continue
		if bname == "Forearm_L" or bname == "Forearm_R":
			# Для предплечий применяем сгибание строго вокруг локальной оси локтя (+X = анатомическое сгибание вперёд)
			_apply_elbow_local_delta(skel, idx, cur_v, w)
		else:
			_apply_char_space_delta(skel, idx, cur_v, w)


func _compute_gesture_targets(t: float, inten: float, skel: Skeleton3D) -> Dictionary:
	var breath := sin(t * 1.85)
	var sway := sin(t * 0.78)
	var beat1 := sin(t * 2.8)
	var beat2 := sin(t * 4.3 + 0.9)
	var accent := maxf(0.0, sin(t * 2.15 + 0.4))

	# Базовое живое дыхание и перенос веса (работает мягко почти везде)
	var res := {
		"Hips": Vector3(0.0, sway * 0.025, sway * 0.018),
		"Spine": Vector3(breath * 0.018, -sway * 0.015, -sway * 0.012),
		"Chest": Vector3(breath * 0.022, 0.0, 0.0),
		"Neck": Vector3(0.0, 0.0, 0.0),
		"Head": Vector3(breath * 0.012, 0.0, sin(t * 0.62) * 0.025),
		"UpperArm_L": Vector3.ZERO,
		"Forearm_L": Vector3.ZERO,
		"Hand_L": Vector3.ZERO,
		"UpperArm_R": Vector3.ZERO,
		"Forearm_R": Vector3.ZERO,
		"Hand_R": Vector3.ZERO,
	}

	match gesture_mode:
		"listen_nod":
			# Естественный периодический двойной кивок слушающего и лёгкий наклон головы
			var nod_cycle := fmod(t * 0.42, 1.0)
			var nod := 0.0
			if nod_cycle < 0.28:
				nod = -sin((nod_cycle / 0.28) * PI) * 0.14 * inten
			elif nod_cycle < 0.46:
				nod = -sin(((nod_cycle - 0.28) / 0.18) * PI) * 0.08 * inten
			res["Hips"] = Vector3(0.0, sway * 0.04, sway * 0.024)
			res["Chest"] = Vector3(-0.02 + breath * 0.02, -sway * 0.025, 0.0)
			res["Head"] = Vector3(nod, sin(t * 0.55) * 0.04, sin(t * 0.48) * 0.055)
			res["UpperArm_L"] = Vector3(0.05 + breath * 0.02, 0.0, -0.04)
			res["UpperArm_R"] = Vector3(0.04 - breath * 0.02, 0.0, 0.04)

		"talk_explain":
			var sp := lerpf(0.35, 1.0, _smooth_speak) * inten
			var r_lift := (0.22 + 0.16 * maxf(0.0, beat1)) * sp
			var l_lift := (0.14 + 0.14 * maxf(0.0, -beat1)) * sp
			var nod := (-0.08 * accent + 0.03 * beat2) * sp
			res["Hips"] = Vector3(0.0, sway * 0.045, sway * 0.02)
			res["Spine"] = Vector3(-0.03 * sp, beat1 * 0.04 * sp, 0.0)
			res["Chest"] = Vector3(-0.04 * sp + breath * 0.02, beat1 * 0.06 * sp, sway * 0.02)
			res["Head"] = Vector3(nod, beat1 * 0.07 * sp, sin(t * 1.4) * 0.05 * sp)
			res["UpperArm_R"] = Vector3(r_lift, 0.08 * sp, 0.14 * sp)
			res["Forearm_R"] = Vector3(0.36 * sp + 0.18 * maxf(0.0, beat2) * sp, 0.0, -0.10 * sp)
			res["UpperArm_L"] = Vector3(l_lift, -0.06 * sp, -0.12 * sp)
			res["Forearm_L"] = Vector3(0.28 * sp + 0.14 * maxf(0.0, -beat2) * sp, 0.0, 0.08 * sp)

		"talk_emphatic":
			var sp := lerpf(0.45, 1.15, _smooth_speak) * inten
			var chop := maxf(0.0, sin(t * 3.4))
			res["Hips"] = Vector3(0.0, sway * 0.05, sway * 0.025)
			res["Spine"] = Vector3(-0.06 * sp, beat1 * 0.06 * sp, 0.0)
			res["Chest"] = Vector3(-0.08 * sp, beat1 * 0.09 * sp, -sway * 0.02)
			res["Head"] = Vector3((-0.11 * chop + 0.04) * sp, sin(t * 2.5) * 0.10 * sp, sin(t * 1.9) * 0.06 * sp)
			res["UpperArm_R"] = Vector3((0.36 + 0.22 * chop) * sp, 0.10 * sp, 0.18 * sp)
			res["Forearm_R"] = Vector3((0.46 + 0.22 * chop) * sp, 0.0, -0.12 * sp)
			res["UpperArm_L"] = Vector3((0.28 + 0.18 * maxf(0.0, -beat1)) * sp, -0.10 * sp, -0.16 * sp)
			res["Forearm_L"] = Vector3((0.40 + 0.18 * maxf(0.0, beat2)) * sp, 0.0, 0.12 * sp)

		"talk_calm":
			var sp := lerpf(0.3, 0.85, _smooth_speak) * inten
			res["Hips"] = Vector3(0.0, sway * 0.035, sway * 0.02)
			res["Chest"] = Vector3(breath * 0.025, beat1 * 0.035 * sp, 0.0)
			res["Head"] = Vector3(-0.05 * accent * sp, sin(t * 1.1) * 0.06 * sp, sin(t * 0.7) * 0.045)
			res["UpperArm_R"] = Vector3((0.18 + 0.10 * maxf(0.0, beat1)) * sp, 0.04 * sp, 0.08 * sp)
			res["Forearm_R"] = Vector3((0.32 + 0.12 * maxf(0.0, beat2)) * sp, 0.0, -0.06 * sp)
			res["UpperArm_L"] = Vector3(0.06 * sp, 0.0, -0.04 * sp)
			res["Forearm_L"] = Vector3(0.14 * sp, 0.0, 0.04 * sp)

		"point_right", "point_left":
			var use_right := (gesture_mode == "point_right")
			var point_yaw := 0.0
			if point_target_enabled:
				var p_local := (skel.global_transform.basis.inverse() * (point_target_world - skel.global_position))
				point_yaw = clampf(atan2(-p_local.x, -p_local.z), -0.85, 0.85)
			else:
				point_yaw = -0.35 if use_right else 0.35
			# Лёгкое подрагивание руки-указания + короткий взгляд в сторону указания
			var wave := sin(t * 2.4) * 0.06 * inten
			var glance := smoothstep(0.15, 0.65, sin(t * 1.25))
			res["Spine"] = Vector3(-0.04, point_yaw * 0.18, 0.0)
			res["Chest"] = Vector3(-0.05, point_yaw * 0.28, 0.0)
			res["Head"] = Vector3(-0.03 * accent, point_yaw * 0.32 * glance, 0.0)
			if use_right:
				res["UpperArm_R"] = Vector3(0.76 + wave, 0.0, clampf(-point_yaw * 0.45, -0.18, 0.42))
				res["Forearm_R"] = Vector3(0.14 + wave * 0.5, 0.0, 0.0)
				res["UpperArm_L"] = Vector3(0.08, 0.0, -0.06)
				res["Forearm_L"] = Vector3(0.16, 0.0, 0.0)
			else:
				res["UpperArm_L"] = Vector3(0.76 + wave, 0.0, clampf(-point_yaw * 0.45, -0.42, 0.18))
				res["Forearm_L"] = Vector3(0.14 + wave * 0.5, 0.0, 0.0)
				res["UpperArm_R"] = Vector3(0.08, 0.0, 0.06)
				res["Forearm_R"] = Vector3(0.16, 0.0, 0.0)

		"crossed_arms":
			# Спокойная уверенная поза со скрещёнными на груди руками
			res["Hips"] = Vector3(0.0, sway * 0.035, sway * 0.025)
			res["Spine"] = Vector3(0.02, -sway * 0.02, 0.0)
			res["Chest"] = Vector3(0.03 + breath * 0.02, 0.0, 0.0)
			res["Head"] = Vector3(-0.03 * accent, sin(t * 0.6) * 0.05, 0.05 * sway)
			res["UpperArm_L"] = Vector3(0.36, 0.32, 0.16)
			res["Forearm_L"] = Vector3(1.12, 0.0, 0.42)
			res["UpperArm_R"] = Vector3(0.32, -0.32, -0.16)
			res["Forearm_R"] = Vector3(1.18, 0.0, -0.44)

		"shrug":
			var lift := (0.65 + 0.35 * sin(t * 2.2)) * inten
			res["Chest"] = Vector3(0.04 * lift, 0.0, 0.0)
			res["Head"] = Vector3(0.04 * lift, sin(t * 1.8) * 0.08, 0.11 * lift)
			res["UpperArm_L"] = Vector3(0.22 * lift, -0.18 * lift, -0.26 * lift)
			res["Forearm_L"] = Vector3(0.72 * lift, 0.0, -0.18 * lift)
			res["UpperArm_R"] = Vector3(0.22 * lift, 0.18 * lift, 0.26 * lift)
			res["Forearm_R"] = Vector3(0.72 * lift, 0.0, 0.18 * lift)

		"hand_over":
			var reach := (0.72 + 0.14 * sin(t * 2.0)) * inten
			res["Spine"] = Vector3(-0.05 * reach, 0.06, 0.0)
			res["Chest"] = Vector3(-0.06 * reach, 0.08, 0.0)
			res["Head"] = Vector3(-0.06 * reach, 0.0, 0.0)
			res["UpperArm_R"] = Vector3(0.56 * reach, -0.12, -0.10)
			res["Forearm_R"] = Vector3(0.42 * reach, 0.0, 0.0)
			res["UpperArm_L"] = Vector3(0.14, 0.0, -0.06)
			res["Forearm_L"] = Vector3(0.24, 0.0, 0.0)

		"hands_up_nervous":
			var tremble := sin(t * 7.5) * 0.025
			res["Chest"] = Vector3(0.03 + breath * 0.03, sin(t * 1.4) * 0.04, tremble)
			res["Head"] = Vector3(0.02 + sin(t * 2.6) * 0.04, sin(t * 1.55) * 0.24, tremble * 1.4)
			res["UpperArm_L"] = Vector3(tremble, 0.0, tremble)
			res["UpperArm_R"] = Vector3(-tremble, 0.0, -tremble)

		"combat_tense":
			res["Hips"] = Vector3(-0.03, 0.0, sway * 0.015)
			res["Spine"] = Vector3(-0.05, 0.0, 0.0)
			res["Chest"] = Vector3(-0.06 + breath * 0.025, 0.0, 0.0)
			res["Head"] = Vector3(-0.04, sin(t * 1.2) * 0.04, 0.0)
			res["UpperArm_R"] = Vector3(0.24 + 0.08 * accent, 0.0, 0.10)
			res["Forearm_R"] = Vector3(0.36 + 0.10 * accent, 0.0, 0.0)
			res["UpperArm_L"] = Vector3(0.20, 0.0, -0.10)
			res["Forearm_L"] = Vector3(0.32, 0.0, 0.0)

		"drive_driver":
			# Олег за рулём ВАЗ-2109 поверх Drive_Idle: руки на руле + микроподруливание и дорожная вибрация
			var road_vib := sin(t * 9.5) * 0.008 + cos(t * 15.0) * 0.005
			var steer_micro := sin(t * 1.35) * 0.04 + vehicle_steer_hint * 0.18
			res["Hips"] = Vector3(road_vib, 0.0, 0.0)
			res["Spine"] = Vector3(road_vib * 0.8 + breath * 0.015, 0.0, -steer_micro * 0.15)
			res["Chest"] = Vector3(breath * 0.018, steer_micro * 0.12, -steer_micro * 0.18)
			res["Head"] = Vector3((-0.06 * accent if is_speaking else 0.0) + road_vib, 0.0, -steer_micro * 0.12)
			# Лёгкие корректировки на руле (не отрывая рук от баранки!)
			res["UpperArm_L"] = Vector3(steer_micro * 0.25, 0.0, 0.0)
			res["UpperArm_R"] = Vector3(-steer_micro * 0.25, 0.0, 0.0)

		"drive_passenger_talk", "drive_passenger_listen":
			# Дядя Коля на переднем пассажирском сиденье поверх Car_Passenger_Idle
			var talking := (gesture_mode == "drive_passenger_talk")
			var sp := (1.0 if talking else 0.25) * inten
			var road_vib := sin(t * 9.2 + 0.7) * 0.009
			res["Hips"] = Vector3(road_vib, 0.0, 0.0)
			res["Spine"] = Vector3(-0.02 + road_vib * 0.8, 0.10, 0.0)
			res["Chest"] = Vector3(-0.03 + breath * 0.02, 0.16 + beat1 * 0.05 * sp, 0.0)
			res["Head"] = Vector3((-0.08 * accent if talking else -0.05 * maxf(0.0, sin(t * 1.3))), beat1 * 0.06 * sp, sin(t * 1.1) * 0.045)
			if talking:
				# Экспрессивные жесты руками в салоне (указание на мост/багажник, радостные взмахи)
				res["UpperArm_L"] = Vector3(0.24 + 0.18 * maxf(0.0, beat1), 0.10, 0.08)
				res["Forearm_L"] = Vector3(0.28 + 0.18 * maxf(0.0, beat2), 0.0, 0.08)
				res["UpperArm_R"] = Vector3(0.18 + 0.15 * maxf(0.0, -beat1), -0.08, -0.06)
				res["Forearm_R"] = Vector3(0.22 + 0.14 * maxf(0.0, -beat2), 0.0, -0.06)
			else:
				res["UpperArm_L"] = Vector3(0.04, 0.0, 0.04)
				res["UpperArm_R"] = Vector3(0.03, 0.0, -0.04)

		_:
			# "idle_alive"
			res["Hips"] = Vector3(0.0, sway * 0.03, sway * 0.02)
			res["Chest"] = Vector3(breath * 0.025, -sway * 0.018, 0.0)
			res["Head"] = Vector3(breath * 0.015, sin(t * 0.52) * 0.04, sin(t * 0.44) * 0.03)

	return res


func _apply_char_space_delta(skel: Skeleton3D, bone_idx: int, char_euler: Vector3, weight: float) -> void:
	var q_char := Quaternion.from_euler(char_euler * weight)
	var parent_idx := skel.get_bone_parent(bone_idx)
	var q_local := skel.get_bone_pose_rotation(bone_idx)
	if parent_idx == -1:
		skel.set_bone_pose_rotation(bone_idx, (q_char * q_local).normalized())
		return
	var q_parent_glob := skel.get_bone_global_pose(parent_idx).basis.get_rotation_quaternion()
	var q_new_local := (q_parent_glob.inverse() * q_char * q_parent_glob * q_local).normalized()
	skel.set_bone_pose_rotation(bone_idx, q_new_local)


func _apply_elbow_local_delta(skel: Skeleton3D, bone_idx: int, delta_euler: Vector3, weight: float) -> void:
	# Локальное сгибание локтя строго вперёд (+X) без вывиха назад; Z — мягкий поворот кисти/предплечья
	var bend_x := clampf(delta_euler.x * weight, -0.35, 1.45)
	var roll_z := clampf(delta_euler.z * weight, -0.55, 0.55)
	var q_local := skel.get_bone_pose_rotation(bone_idx)
	var q_delta := Quaternion.from_euler(Vector3(bend_x, 0.0, roll_z))
	skel.set_bone_pose_rotation(bone_idx, (q_local * q_delta).normalized())
