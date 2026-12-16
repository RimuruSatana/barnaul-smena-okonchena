class_name WeaponRig
extends Node3D
## Модульный 3D-риг огнестрельного оружия (ПМ, Обрез БМ-16, АКС-74У).
## Обеспечивает:
##  - стандартные маркеры Muzzle (-Z вперёд), EjectionPort (+X вправо-вверх), LeftHandGrip;
##  - пружинную физическую отдачу самого ствола (kickback + muzzle climb + roll + sway);
##  - подвижный затвор Slide / Bolt (+ затворная задержка на пустом магазине для ПМ);
##  - собственные CoD-анимации тактической и пустой перезарядки в AnimationPlayer с Method Call Tracks;
##  - синхронизированные фазы для рук персонажа (WeaponPoseModifier), сброс магазинов и вылет гильз.

@export var weapon_id: String = "pm"
@export var weapon_class: String = "pistol" # "pistol", "shotgun", "rifle"
@export var reload_duration_tactical: float = 1.35
@export var reload_duration_empty: float = 1.55
@export var has_slide_lock: bool = false
@export var slide_travel: float = 0.044
@export var is_break_action: bool = false

# Калиброванные параметры пружинной отдачи ствола
@export var recoil_kick_back: float = 0.032
@export var recoil_kick_up: float = 0.010
@export var recoil_pitch_deg: float = 11.0
@export var recoil_yaw_deg: float = 1.8
@export var recoil_roll_deg: float = 2.6
@export var recoil_stiffness: float = 210.0
@export var recoil_damping: float = 19.0

# Позиция и поворот корня модели внутри WeaponRig (анимируются перезарядкой + пружиной отдачи)
var _anim_pivot: Node3D = null
var _recoil_pivot: Node3D = null
var _model_root: Node3D = null
var _muzzle: Marker3D = null
var _ejection_port: Marker3D = null
var _left_hand_grip: Marker3D = null
var _slide_node: Node3D = null
var _bolt_node: Node3D = null
var _magazine_node: Node3D = null
var _barrels_pivot: Node3D = null
var _shell_l: Node3D = null
var _shell_r: Node3D = null
var _anim_player: AnimationPlayer = null

# Базовые локальные трансформы подвижных частей (для чистого сброса/отдачи)
var _slide_base_pos: Vector3 = Vector3.ZERO
var _bolt_base_pos: Vector3 = Vector3.ZERO
var _bolt_base_rot: Vector3 = Vector3.ZERO
var _mag_base_pos: Vector3 = Vector3.ZERO
var _mag_base_rot: Vector3 = Vector3.ZERO
var _barrels_base_rot: Vector3 = Vector3.ZERO
var _muzzle_base_xf: Transform3D = Transform3D.IDENTITY
var _ejection_base_xf: Transform3D = Transform3D.IDENTITY
var _left_grip_base_pos: Vector3 = Vector3.ZERO
var _left_grip_barrels_local: Vector3 = Vector3(0.0, -0.030, -0.085)

# Пружинная физика отдачи ствола
var _rec_pos: Vector3 = Vector3.ZERO
var _rec_vel: Vector3 = Vector3.ZERO
var _rec_rot_deg: Vector3 = Vector3.ZERO
var _rec_rot_vel: Vector3 = Vector3.ZERO

# Механика затвора (выстрел + затворная задержка)
var _slide_amount: float = 0.0
var _slide_locked_back: bool = false
var _reload_anim_controls_bolt: bool = false

# Состояние перезарядки (читается WeaponPoseModifier для точной синхронизации рук!)
var is_reloading: bool = false
var reload_is_empty: bool = false
var reload_shells_to_load: int = 2
var reload_progress: float = 0.0
var reload_phase: String = "none" # "cant", "mag_out", "mag_fetch", "mag_in", "bolt_rack", "breech_open", "shell_1", "shell_2", "breech_close", "recover"
var left_hand_ik_weight: float = 1.0 # 1.0 = жёстко держит LeftHandGrip; 0.0 = свободна для перезарядки
var _reload_elapsed: float = 0.0
var _reload_total_dur: float = 1.35
var _owner_is_player: bool = false
var _shotgun_eject_count: int = 2


func _ready() -> void:
	_anim_pivot = get_node_or_null("AnimPivot") as Node3D
	if _anim_pivot == null:
		_anim_pivot = Node3D.new()
		_anim_pivot.name = "AnimPivot"
		add_child(_anim_pivot)

	_recoil_pivot = _anim_pivot.get_node_or_null("RecoilPivot") as Node3D
	if _recoil_pivot == null:
		_recoil_pivot = Node3D.new()
		_recoil_pivot.name = "RecoilPivot"
		_anim_pivot.add_child(_recoil_pivot)

	_model_root = _recoil_pivot.get_node_or_null("ModelRoot") as Node3D
	_muzzle = get_node_or_null("Muzzle") as Marker3D
	_ejection_port = get_node_or_null("EjectionPort") as Marker3D
	_left_hand_grip = get_node_or_null("LeftHandGrip") as Marker3D
	if is_instance_valid(_muzzle):
		_muzzle_base_xf = _muzzle.transform
	if is_instance_valid(_ejection_port):
		_ejection_base_xf = _ejection_port.transform
	if is_instance_valid(_left_hand_grip):
		_left_grip_base_pos = _left_hand_grip.position

	# Ищем подвижные узлы внутри загруженной GLB-модели или в сцене
	_slide_node = find_child("Slide", true, false) as Node3D
	_bolt_node = find_child("Bolt", true, false) as Node3D
	_magazine_node = find_child("Magazine", true, false) as Node3D
	_barrels_pivot = find_child("Barrels_Pivot", true, false) as Node3D

	# Для переломного обреза БМ-16 создаём аккуратный анимируемый верхний рычаг запирания (Bolt) и 2 видимых патрона в казённике
	if is_break_action and _recoil_pivot != null:
		if _bolt_node == null:
			_bolt_node = _build_shotgun_break_latch()
			_recoil_pivot.add_child(_bolt_node)
		if is_instance_valid(_barrels_pivot):
			_build_shotgun_chamber_shells()
			if is_instance_valid(_left_hand_grip):
				# Пересчитываем локальную точку цевья относительно шарнира Barrels_Pivot
				_left_grip_barrels_local = _left_hand_grip.position - _barrels_pivot.position

	if is_instance_valid(_slide_node):
		_slide_base_pos = _slide_node.position
	if is_instance_valid(_bolt_node):
		_bolt_base_pos = _bolt_node.position
		_bolt_base_rot = _bolt_node.rotation_degrees
	if is_instance_valid(_magazine_node):
		_mag_base_pos = _magazine_node.position
		_mag_base_rot = _magazine_node.rotation_degrees
	if is_instance_valid(_barrels_pivot):
		_barrels_base_rot = _barrels_pivot.rotation_degrees

	_anim_player = get_node_or_null("WeaponAnimPlayer") as AnimationPlayer
	if _anim_player == null:
		_anim_player = AnimationPlayer.new()
		_anim_player.name = "WeaponAnimPlayer"
		add_child(_anim_player)

	_build_weapon_animations()


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.001, 0.05)

	# 1. Пружинная физика отдачи самого ствола (2-й порядок: упругий толчок и плавный возврат)
	var acc_p := -recoil_stiffness * _rec_pos - recoil_damping * _rec_vel
	_rec_vel += acc_p * dt
	_rec_pos += _rec_vel * dt
	if _rec_pos.length_squared() < 0.000001 and _rec_vel.length_squared() < 0.000001:
		_rec_pos = Vector3.ZERO
		_rec_vel = Vector3.ZERO

	var acc_r := -recoil_stiffness * _rec_rot_deg - recoil_damping * _rec_rot_vel
	_rec_rot_vel += acc_r * dt
	_rec_rot_deg += _rec_rot_vel * dt
	if _rec_rot_deg.length_squared() < 0.001 and _rec_rot_vel.length_squared() < 0.001:
		_rec_rot_deg = Vector3.ZERO
		_rec_rot_vel = Vector3.ZERO

	if is_instance_valid(_recoil_pivot):
		_recoil_pivot.position = _rec_pos
		_recoil_pivot.rotation_degrees = _rec_rot_deg

	# 2. Пружинный возврат затвора Slide / Bolt (если перезарядка не управляет им напрямую)
	if not _reload_anim_controls_bolt:
		var target_slide := 1.0 if (has_slide_lock and _slide_locked_back) else 0.0
		var return_speed := 15.5 if weapon_id == "aksu" else 13.5
		_slide_amount = move_toward(_slide_amount, target_slide, dt * return_speed)
		_apply_slide_offset(_slide_amount)

	# 3. Прогресс перезарядки и синхронизация LeftHandGrip с переломным цевьём
	if is_reloading:
		_reload_elapsed += dt
		reload_progress = clampf(_reload_elapsed / maxf(0.1, _reload_total_dur), 0.0, 1.0)
		_update_reload_phase()
		if _reload_elapsed >= _reload_total_dur:
			_finish_reload_visuals()
	else:
		reload_progress = 0.0
		reload_phase = "none"
		left_hand_ik_weight = lerpf(left_hand_ik_weight, 1.0, clampf(dt * 12.0, 0.0, 1.0))

	# Синхронизируем маркеры Muzzle, EjectionPort и LeftHandGrip с отдачей, наклоном перезарядки и переломом стволов
	var dyn_xf := Transform3D.IDENTITY
	if is_instance_valid(_anim_pivot):
		dyn_xf = dyn_xf * _anim_pivot.transform
	if is_instance_valid(_recoil_pivot):
		dyn_xf = dyn_xf * _recoil_pivot.transform

	if is_instance_valid(_muzzle):
		_muzzle.transform = dyn_xf * _muzzle_base_xf
	if is_instance_valid(_ejection_port):
		_ejection_port.transform = dyn_xf * _ejection_base_xf
	if is_instance_valid(_left_hand_grip):
		if is_break_action and is_instance_valid(_barrels_pivot):
			_left_hand_grip.position = dyn_xf * (_barrels_pivot.transform * _left_grip_barrels_local)
		else:
			_left_hand_grip.position = dyn_xf * _left_grip_base_pos


func _apply_slide_offset(amount: float) -> void:
	if is_instance_valid(_slide_node):
		_slide_node.position = _slide_base_pos + Vector3(0.0, 0.0, amount * slide_travel)
	if not is_break_action and is_instance_valid(_bolt_node):
		_bolt_node.position = _bolt_base_pos + Vector3(0.0, 0.0, amount * slide_travel)


func set_owner_is_player(is_plr: bool) -> void:
	_owner_is_player = is_plr


func get_muzzle_marker() -> Marker3D:
	return _muzzle


func get_ejection_port_marker() -> Marker3D:
	return _ejection_port


func get_left_hand_grip_marker() -> Marker3D:
	return _left_hand_grip


func get_bolt_or_slide_node() -> Node3D:
	if is_instance_valid(_slide_node):
		return _slide_node
	if is_instance_valid(_bolt_node):
		return _bolt_node
	return _barrels_pivot


func get_muzzle_world_pos() -> Vector3:
	if is_instance_valid(_muzzle):
		return _muzzle.global_position
	return global_position - global_transform.basis.z * 0.35


func get_muzzle_forward() -> Vector3:
	if is_instance_valid(_muzzle):
		return (-_muzzle.global_transform.basis.z).normalized()
	return (-global_transform.basis.z).normalized()


func get_ejection_world_transform() -> Transform3D:
	if is_instance_valid(_ejection_port):
		return _ejection_port.global_transform
	return global_transform


func get_left_grip_local_pos() -> Vector3:
	## Возвращает актуальную локальную позицию LeftHandGrip в системе координат самого WeaponRig
	## (с учётом текущей отдачи, наклона перезарядки и угла перелома цевья — для 0-lag аналитического IK левой руки!)
	var dyn_xf := Transform3D.IDENTITY
	if is_instance_valid(_anim_pivot):
		dyn_xf = dyn_xf * _anim_pivot.transform
	if is_instance_valid(_recoil_pivot):
		dyn_xf = dyn_xf * _recoil_pivot.transform
	if is_break_action and is_instance_valid(_barrels_pivot):
		return dyn_xf * (_barrels_pivot.transform * _left_grip_barrels_local)
	return dyn_xf * _left_grip_base_pos


func get_mag_local_pos() -> Vector3:
	var dyn_xf := Transform3D.IDENTITY
	if is_instance_valid(_anim_pivot):
		dyn_xf = dyn_xf * _anim_pivot.transform
	if is_instance_valid(_recoil_pivot):
		dyn_xf = dyn_xf * _recoil_pivot.transform
	if is_instance_valid(_magazine_node):
		var mag_off := Vector3(0.0, -0.06, -0.01) if weapon_id == "pm" else Vector3(0.0, -0.08, -0.14)
		return dyn_xf * (_magazine_node.transform * mag_off)
	return dyn_xf * Vector3(0.0, -0.08, -0.10)


func get_bolt_handle_local_pos() -> Vector3:
	var dyn_xf := Transform3D.IDENTITY
	if is_instance_valid(_anim_pivot):
		dyn_xf = dyn_xf * _anim_pivot.transform
	if is_instance_valid(_recoil_pivot):
		dyn_xf = dyn_xf * _recoil_pivot.transform
	if weapon_id == "pm" and is_instance_valid(_slide_node):
		return dyn_xf * (_slide_node.position + Vector3(-0.015, 0.030, -0.055))
	if weapon_id == "aksu" and is_instance_valid(_bolt_node):
		return dyn_xf * (_bolt_node.position + Vector3(0.032, 0.032, -0.135))
	return dyn_xf * Vector3(0.0, 0.028, -0.105)


func get_reload_duration(was_empty: bool, missing_shells: int = 2) -> float:
	if is_break_action:
		return reload_duration_empty if (was_empty or missing_shells >= 2) else reload_duration_tactical
	return reload_duration_empty if was_empty else reload_duration_tactical


func set_slide_locked(locked: bool) -> void:
	_slide_locked_back = locked and has_slide_lock
	if _slide_locked_back:
		_slide_amount = 1.0
		_apply_slide_offset(1.0)
	elif not is_reloading:
		_slide_amount = 0.0
		_apply_slide_offset(0.0)


func trigger_fire(clip_remaining: int, spawn_vfx: bool = true) -> void:
	## Вызывается при каждом выстреле: пружинный пинок ствола, ход затвора, вспышка, дым и выброс гильзы.
	_slide_locked_back = has_slide_lock and (clip_remaining <= 0)
	if not is_break_action:
		_slide_amount = 1.0
		_apply_slide_offset(1.0)

	# Импульс пружинной отдачи ствола (+ лёгкая естественная вариативность)
	var yaw_sign := randf_range(-1.0, 1.0)
	var roll_sign := randf_range(-1.0, 1.0)
	_rec_vel += Vector3(
		randf_range(-0.04, 0.04) * recoil_kick_back * 10.0,
		recoil_kick_up * 16.0,
		recoil_kick_back * 24.0
	)
	_rec_rot_vel += Vector3(
		recoil_pitch_deg * 21.0,
		yaw_sign * recoil_yaw_deg * 16.0,
		roll_sign * recoil_roll_deg * 18.0
	)

	if not spawn_vfx:
		return

	var vfx := VfxManager.get_or_create(get_tree())
	if vfx == null:
		return
	var m_pos := get_muzzle_world_pos()
	var m_fwd := get_muzzle_forward()
	vfx.spawn_muzzle_flash(m_pos, m_fwd, weapon_id)
	if vfx.has_method("spawn_muzzle_smoke"):
		vfx.call("spawn_muzzle_smoke", m_pos, m_fwd, weapon_id)

	# ПМ и АКС-74У выбрасывают гильзу при каждом выстреле строго из EjectionPort
	if not is_break_action and is_instance_valid(_ejection_port):
		var ej_xf := _ejection_port.global_transform
		var ej_right := ej_xf.basis.x.normalized()
		var ej_up := ej_xf.basis.y.normalized()
		var ej_back := ej_xf.basis.z.normalized()
		vfx.spawn_shell_casing(ej_xf.origin, ej_right, weapon_id, ej_up, ej_back)


func start_reload(was_empty: bool, missing_shells: int = 2) -> float:
	cancel_reload()
	is_reloading = true
	reload_is_empty = was_empty
	reload_shells_to_load = clampi(missing_shells, 1, 2)
	_shotgun_eject_count = reload_shells_to_load
	_reload_elapsed = 0.0
	reload_progress = 0.0
	_reload_anim_controls_bolt = true

	var anim_name := "reload_empty" if (was_empty or (is_break_action and reload_shells_to_load >= 2)) else "reload_tactical"
	_reload_total_dur = get_reload_duration(was_empty, reload_shells_to_load)

	if is_instance_valid(_anim_player) and _anim_player.has_animation(anim_name):
		var alen := _anim_player.get_animation(anim_name).length
		_reload_total_dur = maxf(0.5, alen)
		_anim_player.stop()
		_anim_player.play(anim_name, 0.0)
	_update_reload_phase()
	return _reload_total_dur


func cancel_reload() -> void:
	is_reloading = false
	reload_progress = 0.0
	reload_phase = "none"
	_reload_anim_controls_bolt = false
	left_hand_ik_weight = 1.0
	if is_instance_valid(_anim_player):
		_anim_player.stop()
	_reset_parts_to_rest()


func _finish_reload_visuals() -> void:
	is_reloading = false
	reload_progress = 0.0
	reload_phase = "none"
	_reload_anim_controls_bolt = false
	_slide_locked_back = false
	_slide_amount = 0.0
	left_hand_ik_weight = 1.0
	_reset_parts_to_rest()


func _reset_parts_to_rest() -> void:
	if is_instance_valid(_anim_pivot):
		_anim_pivot.position = Vector3.ZERO
		_anim_pivot.rotation_degrees = Vector3.ZERO
	if is_instance_valid(_magazine_node):
		_magazine_node.visible = true
		_magazine_node.position = _mag_base_pos
		_magazine_node.rotation_degrees = _mag_base_rot
	if is_instance_valid(_barrels_pivot):
		_barrels_pivot.rotation_degrees = _barrels_base_rot
	if is_instance_valid(_bolt_node):
		_bolt_node.position = _bolt_base_pos
		_bolt_node.rotation_degrees = _bolt_base_rot
	if is_instance_valid(_slide_node):
		_slide_node.position = _slide_base_pos + Vector3(0.0, 0.0, (slide_travel if _slide_locked_back else 0.0))
	if is_instance_valid(_shell_l):
		_shell_l.visible = false
	if is_instance_valid(_shell_r):
		_shell_r.visible = false


func _update_reload_phase() -> void:
	var p := reload_progress
	match weapon_id:
		"pm":
			if p < 0.14:
				reload_phase = "cant"
				left_hand_ik_weight = lerpf(1.0, 0.15, p / 0.14)
			elif p < 0.34:
				reload_phase = "mag_out"
				left_hand_ik_weight = 0.0
			elif p < 0.56:
				reload_phase = "mag_fetch"
				left_hand_ik_weight = 0.0
			elif p < 0.72:
				reload_phase = "mag_in"
				left_hand_ik_weight = 0.0
			elif p < 0.90:
				reload_phase = "bolt_rack"
				left_hand_ik_weight = 0.0
			else:
				reload_phase = "recover"
				left_hand_ik_weight = clampf((p - 0.90) / 0.10, 0.0, 1.0)
		"shotgun":
			if p < 0.18:
				reload_phase = "breech_open"
				left_hand_ik_weight = lerpf(1.0, 0.25, p / 0.18)
			elif p < 0.34:
				reload_phase = "eject_shells"
				left_hand_ik_weight = 0.0
			elif p < 0.56:
				reload_phase = "shell_1"
				left_hand_ik_weight = 0.0
			elif p < 0.76 and (reload_is_empty or reload_shells_to_load >= 2):
				reload_phase = "shell_2"
				left_hand_ik_weight = 0.0
			elif p < 0.90:
				reload_phase = "breech_close"
				left_hand_ik_weight = clampf((p - 0.76) / 0.14, 0.0, 0.85)
			else:
				reload_phase = "recover"
				left_hand_ik_weight = clampf(0.85 + (p - 0.90) * 1.5, 0.0, 1.0)
		_:
			# АКС-74У: тактический наклон -> выбивание магазина -> новый магазин -> взвод затвора
			if p < 0.13:
				reload_phase = "cant"
				left_hand_ik_weight = lerpf(1.0, 0.0, p / 0.13)
			elif p < 0.32:
				reload_phase = "mag_out"
				left_hand_ik_weight = 0.0
			elif p < 0.52:
				reload_phase = "mag_fetch"
				left_hand_ik_weight = 0.0
			elif p < 0.68:
				reload_phase = "mag_in"
				left_hand_ik_weight = 0.0
			elif p < 0.88:
				reload_phase = "bolt_rack"
				left_hand_ik_weight = 0.0
			else:
				reload_phase = "recover"
				left_hand_ik_weight = clampf((p - 0.88) / 0.12, 0.0, 1.0)


# ==============================================================================
# КОЛЛБЭКИ METHOD CALL TRACK ИЗ ANIMATIONPLAYER (ТОЧНЫЕ ЗВУКИ, СБРОС МАГАЗИНА И ГИЛЬЗ)
# ==============================================================================
func _cb_sfx(sfx_name: String, volume_db: float, pitch: float) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm == null:
		return
	var vol := volume_db if _owner_is_player else (volume_db - 4.0)
	if vm.has_method("play_sfx_3d"):
		vm.call("play_sfx_3d", sfx_name, global_position, vol, pitch)
	elif vm.has_method("play_sfx"):
		vm.call("play_sfx", sfx_name, vol, pitch)


func _cb_jolt(kick_y: float, kick_z: float, pitch_deg: float, roll_deg: float) -> void:
	## Ощутимый физический импульс в оружие при хлопке магазина / захлопывании ствола / ударе затвора!
	_rec_vel += Vector3(0.0, kick_y * 14.0, kick_z * 14.0)
	_rec_rot_vel += Vector3(pitch_deg * 15.0, 0.0, roll_deg * 15.0)


func _cb_drop_empty_magazine() -> void:
	if not is_instance_valid(_magazine_node):
		return
	var vfx := VfxManager.get_or_create(get_tree())
	if vfx != null and vfx.has_method("spawn_dropped_magazine"):
		var mag_xf := _magazine_node.global_transform
		var drop_dir := (-global_transform.basis.y * 1.4 - global_transform.basis.x * 0.45 + global_transform.basis.z * 0.35)
		vfx.call("spawn_dropped_magazine", mag_xf, drop_dir, weapon_id)


func _cb_eject_shotgun_shells() -> void:
	var vfx := VfxManager.get_or_create(get_tree())
	if vfx == null or not is_instance_valid(_ejection_port):
		return
	var ej_xf := _ejection_port.global_transform
	var ej_right := ej_xf.basis.x.normalized()
	var ej_up := ej_xf.basis.y.normalized()
	var ej_back := ej_xf.basis.z.normalized()
	var cnt := clampi(_shotgun_eject_count, 1, 2)
	for i in range(cnt):
		var side_off := ej_right * (-0.015 if i == 0 else 0.015)
		vfx.spawn_shell_casing(ej_xf.origin + side_off, ej_right * 0.35 + ej_back * 0.95, "shotgun", ej_up, ej_back)


func _cb_release_slide_lock() -> void:
	_slide_locked_back = false


# ==============================================================================
# ПРОЦЕДУРНАЯ ПОСТРОЙКА ДЕТАЛЕЙ ОБРЕЗА БМ-16 (РЫЧАГ ЗАПИРАНИЯ И ПАТРОНЫ В КАЗЁННИКЕ)
# ==============================================================================
func _build_shotgun_break_latch() -> Node3D:
	var latch := Node3D.new()
	latch.name = "Bolt"
	latch.position = Vector3(0.0, 0.040, -0.055)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.012, 0.008, 0.042)
	mi.mesh = box
	mi.position = Vector3(0.0, 0.0, 0.016)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.19, 0.21)
	mat.metallic = 0.85
	mat.roughness = 0.32
	mi.material_override = mat
	latch.add_child(mi)
	return latch


func _build_shotgun_chamber_shells() -> void:
	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.76, 0.11, 0.09)
	red_mat.roughness = 0.45
	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.86, 0.68, 0.22)
	brass_mat.metallic = 0.90
	brass_mat.roughness = 0.26

	for idx in range(2):
		var sh := Node3D.new()
		sh.name = "ChamberShellL" if idx == 0 else "ChamberShellR"
		sh.position = Vector3(-0.013 if idx == 0 else 0.013, 0.014, 0.045)
		sh.visible = false
		var body := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0095
		cm.bottom_radius = 0.0095
		cm.height = 0.048
		cm.radial_segments = 8
		body.mesh = cm
		body.rotation_degrees.x = 90.0
		body.material_override = red_mat
		sh.add_child(body)

		var rim := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.0108
		rm.bottom_radius = 0.0108
		rm.height = 0.012
		rm.radial_segments = 8
		rim.mesh = rm
		rim.position = Vector3(0.0, 0.0, 0.022)
		rim.rotation_degrees.x = 90.0
		rim.material_override = brass_mat
		sh.add_child(rim)

		_barrels_pivot.add_child(sh)
		if idx == 0:
			_shell_l = sh
		else:
			_shell_r = sh


# ==============================================================================
# ГЕНЕРАЦИЯ УНИКАЛЬНЫХ ТАКТИЧЕСКИХ АНИМАЦИЙ ПЕРЕЗАРЯДКИ В СТИЛЕ CALL OF DUTY
# ==============================================================================
func _build_weapon_animations() -> void:
	if not is_instance_valid(_anim_player):
		return
	var lib := AnimationLibrary.new()
	match weapon_id:
		"pm":
			lib.add_animation("reload_tactical", _make_pm_reload_anim(false))
			lib.add_animation("reload_empty", _make_pm_reload_anim(true))
		"shotgun":
			lib.add_animation("reload_tactical", _make_shotgun_reload_anim(false))
			lib.add_animation("reload_empty", _make_shotgun_reload_anim(true))
		_:
			lib.add_animation("reload_tactical", _make_aksu_reload_anim(false))
			lib.add_animation("reload_empty", _make_aksu_reload_anim(true))

	if _anim_player.has_animation_library(""):
		_anim_player.remove_animation_library("")
	_anim_player.add_animation_library("", lib)


func _rel_path(node: Node) -> NodePath:
	return get_path_to(node)


func _add_v3_track(anim: Animation, path_str: String, keys: Array) -> void:
	var tr := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(tr, NodePath(path_str))
	anim.track_set_interpolation_type(tr, Animation.INTERPOLATION_CUBIC)
	for k in keys:
		anim.track_insert_key(tr, float(k[0]), k[1], float(k[2]) if k.size() > 2 else 1.0)


func _add_bool_track(anim: Animation, path_str: String, keys: Array) -> void:
	var tr := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(tr, NodePath(path_str))
	anim.value_track_set_update_mode(tr, Animation.UPDATE_DISCRETE)
	for k in keys:
		anim.track_insert_key(tr, float(k[0]), bool(k[1]))


func _add_method_events(anim: Animation, events: Array) -> void:
	var tr := anim.add_track(Animation.TYPE_METHOD)
	anim.track_set_path(tr, NodePath("."))
	for ev in events:
		anim.track_insert_key(tr, float(ev[0]), {"method": str(ev[1]), "args": ev[2]})


func _make_pm_reload_anim(is_empty: bool) -> Animation:
	## Пистолет ПМ: хлёсткий тактический наклон -> сброс магазина (падение при пустом!) -> хлопок нового -> передёргивание/сброс затвора!
	var dur := reload_duration_empty if is_empty else reload_duration_tactical
	var anim := Animation.new()
	anim.length = dur
	anim.loop_mode = Animation.LOOP_NONE

	var ap_p := str(_rel_path(_anim_pivot))
	# Резкий, весомый наклон пистолета с микро-хлопком на вставке и сбросе затвора
	_add_v3_track(anim, ap_p + ":rotation_degrees", [
		[0.00, Vector3(0.0, 0.0, 0.0)],
		[0.14, Vector3(24.0, -14.0, 38.0)],      # быстрый разворот рукояти к левой руке
		[0.24, Vector3(28.0, -16.0, 44.0)],      # лёгкий встрях при сбросе магазина
		[0.54, Vector3(22.0, -12.0, 36.0)],      # удержание перед приёмом нового магазина
		[0.72, Vector3(24.0, -10.0, 32.0)],      # момент захода магазина
		[0.80, Vector3(31.0, -11.0, 34.0)],      # резкий хлопок ладонью снизу!
		[0.92, Vector3(14.0, -6.0, 22.0)],       # перевод к затвору
		[1.08 if not is_empty else 1.12, Vector3(18.0, -8.0, 26.0)], # рывок затвора
		[1.22 if not is_empty else 1.28, Vector3(8.0, -2.0, 8.0)],   # срыв затвора вперёд
		[dur, Vector3(0.0, 0.0, 0.0)],
	])
	_add_v3_track(anim, ap_p + ":position", [
		[0.00, Vector3.ZERO],
		[0.16, Vector3(-0.025, 0.032, 0.035)],
		[0.74, Vector3(-0.022, 0.024, 0.030)],
		[0.80, Vector3(-0.020, 0.044, 0.024)],   # подброс от хлопка магазина!
		[1.10, Vector3(-0.012, 0.026, 0.045)],   # оттяжка при взводе затвора
		[1.26, Vector3(-0.006, 0.012, 0.012)],
		[dur, Vector3.ZERO],
	])

	if is_instance_valid(_magazine_node):
		var mp := str(_rel_path(_magazine_node))
		if is_empty:
			# Пустой магазин сбрасывается (спавнит физический падающий магазин!), затем снизу влетает новый!
			_add_bool_track(anim, mp + ":visible", [
				[0.00, true],
				[0.24, false],
				[0.56, true],
			])
			_add_v3_track(anim, mp + ":position", [
				[0.00, _mag_base_pos],
				[0.18, _mag_base_pos],
				[0.24, _mag_base_pos + Vector3(0.0, -0.055, 0.012)],
				[0.56, _mag_base_pos + Vector3(0.0, -0.22, 0.045)],
				[0.74, _mag_base_pos + Vector3(0.0, -0.032, 0.006)],
				[0.80, _mag_base_pos],
				[dur, _mag_base_pos],
			])
		else:
			# Тактическая смена: левая рука вытягивает и меняет магазин
			_add_bool_track(anim, mp + ":visible", [[0.00, true]])
			_add_v3_track(anim, mp + ":position", [
				[0.00, _mag_base_pos],
				[0.18, _mag_base_pos],
				[0.34, _mag_base_pos + Vector3(0.0, -0.20, 0.04)],
				[0.54, _mag_base_pos + Vector3(0.0, -0.24, 0.05)],
				[0.72, _mag_base_pos + Vector3(0.0, -0.028, 0.006)],
				[0.79, _mag_base_pos],
				[dur, _mag_base_pos],
			])

	if is_instance_valid(_slide_node):
		var sp := str(_rel_path(_slide_node))
		var back_pos := _slide_base_pos + Vector3(0.0, 0.0, slide_travel)
		if is_empty:
			# Затвор уже стоит на затворной задержке с начала перезарядки и резко срывается вперёд!
			_add_v3_track(anim, sp + ":position", [
				[0.00, back_pos],
				[1.08, back_pos],
				[1.14, back_pos + Vector3(0.0, 0.0, 0.005)],
				[1.22, _slide_base_pos],
				[dur, _slide_base_pos],
			])
		else:
			# Тактическая досылка/проверка затвора
			_add_v3_track(anim, sp + ":position", [
				[0.00, _slide_base_pos],
				[0.94, _slide_base_pos],
				[1.06, back_pos],
				[1.14, back_pos],
				[1.22, _slide_base_pos],
				[dur, _slide_base_pos],
			])

	var events: Array = [
		[0.18, "_cb_sfx", ["empty_click", -5.0, 1.38]],
		[0.24, "_cb_sfx", ["weapon_switch", -6.5, 1.24]],
		[0.78, "_cb_sfx", ["reload", -3.0, 1.12]],
		[0.79, "_cb_sfx", ["empty_click", -4.5, 0.82]],
		[0.79, "_cb_jolt", [0.024, -0.008, 5.5, 2.0]],
		[1.04 if not is_empty else 1.12, "_cb_sfx", ["weapon_switch", -4.0, 1.05]],
		[1.18 if not is_empty else 1.20, "_cb_sfx", ["empty_click", -2.5, 0.92]],
		[1.19 if not is_empty else 1.21, "_cb_jolt", [-0.010, -0.022, -4.0, -1.5]],
		[1.22, "_cb_release_slide_lock", []],
	]
	if is_empty:
		events.append([0.23, "_cb_drop_empty_magazine", []])
	_add_method_events(anim, events)
	return anim


func _make_aksu_reload_anim(is_empty: bool) -> Animation:
	## АКС-74У (Call of Duty Modern Warfare style): резкий наклон -> выдёргивание/сброс бакелитового рожка -> вставка с зацепом -> хлёсткий взвод затвора!
	var dur := reload_duration_empty if is_empty else reload_duration_tactical
	var anim := Animation.new()
	anim.length = dur
	anim.loop_mode = Animation.LOOP_NONE

	var ap_p := str(_rel_path(_anim_pivot))
	_add_v3_track(anim, ap_p + ":rotation_degrees", [
		[0.00, Vector3(0.0, 0.0, 0.0)],
		[0.16, Vector3(18.0, 10.0, -38.0)],      # хлёсткий наклон ствола влево-вверх
		[0.32, Vector3(24.0, 12.0, -44.0)],      # рывок от выдёргивания рожка
		[0.64, Vector3(16.0, 8.0, -34.0)],       # ожидание нового рожка
		[0.92, Vector3(14.0, 6.0, -30.0)],       # зацеп переднего зуба
		[1.02, Vector3(22.0, 9.0, -26.0)],       # мощный щелчок защёлки!
		[1.18, Vector3(10.0, -8.0, 26.0)],       # поворот окном затвора к левой руке!
		[1.36, Vector3(16.0, -12.0, 32.0)],      # натяг рукоятки затвора назад
		[1.50, Vector3(6.0, -4.0, 12.0)],        # удар затвора вперёд!
		[dur, Vector3(0.0, 0.0, 0.0)],
	])
	_add_v3_track(anim, ap_p + ":position", [
		[0.00, Vector3.ZERO],
		[0.18, Vector3(-0.032, 0.028, 0.042)],
		[0.94, Vector3(-0.030, 0.022, 0.038)],
		[1.02, Vector3(-0.026, 0.044, 0.030)],   # подброс от плотного примыкания магазина
		[1.36, Vector3(-0.015, 0.020, 0.068)],   # отдача назад при взводе затвора
		[1.52, Vector3(-0.008, 0.010, 0.015)],
		[dur, Vector3.ZERO],
	])

	if is_instance_valid(_magazine_node):
		var mp := str(_rel_path(_magazine_node))
		if is_empty:
			_add_bool_track(anim, mp + ":visible", [
				[0.00, true],
				[0.36, false],
				[0.68, true],
			])
			_add_v3_track(anim, mp + ":position", [
				[0.00, _mag_base_pos],
				[0.22, _mag_base_pos],
				[0.35, _mag_base_pos + Vector3(0.0, -0.09, -0.05)],
				[0.68, _mag_base_pos + Vector3(-0.04, -0.28, -0.06)],
				[0.92, _mag_base_pos + Vector3(0.0, -0.035, -0.025)],
				[1.02, _mag_base_pos],
				[dur, _mag_base_pos],
			])
			_add_v3_track(anim, mp + ":rotation_degrees", [
				[0.00, _mag_base_rot],
				[0.22, _mag_base_rot],
				[0.35, _mag_base_rot + Vector3(32.0, 0.0, 0.0)], # качок вперёд как у настоящего АК!
				[0.68, _mag_base_rot + Vector3(26.0, 0.0, 0.0)],
				[0.92, _mag_base_rot + Vector3(20.0, 0.0, 0.0)],
				[1.02, _mag_base_rot],
				[dur, _mag_base_rot],
			])
		else:
			_add_bool_track(anim, mp + ":visible", [[0.00, true]])
			_add_v3_track(anim, mp + ":position", [
				[0.00, _mag_base_pos],
				[0.22, _mag_base_pos],
				[0.42, _mag_base_pos + Vector3(-0.03, -0.25, -0.06)],
				[0.66, _mag_base_pos + Vector3(-0.04, -0.27, -0.05)],
				[0.92, _mag_base_pos + Vector3(0.0, -0.032, -0.022)],
				[1.01, _mag_base_pos],
				[dur, _mag_base_pos],
			])
			_add_v3_track(anim, mp + ":rotation_degrees", [
				[0.00, _mag_base_rot],
				[0.22, _mag_base_rot],
				[0.38, _mag_base_rot + Vector3(28.0, 0.0, 0.0)],
				[0.88, _mag_base_rot + Vector3(22.0, 0.0, 0.0)],
				[1.01, _mag_base_rot],
				[dur, _mag_base_rot],
			])

	if is_instance_valid(_bolt_node):
		var bp := str(_rel_path(_bolt_node))
		var bolt_back := _bolt_base_pos + Vector3(0.0, 0.0, 0.068)
		_add_v3_track(anim, bp + ":position", [
			[0.00, _bolt_base_pos],
			[1.22, _bolt_base_pos],
			[1.36, bolt_back],
			[1.44, bolt_back],
			[1.51, _bolt_base_pos],
			[dur, _bolt_base_pos],
		])

	var events: Array = [
		[0.22, "_cb_sfx", ["empty_click", -4.5, 1.18]],
		[0.30, "_cb_sfx", ["weapon_switch", -5.0, 1.14]],
		[0.98, "_cb_sfx", ["reload", -2.0, 0.94]],
		[1.01, "_cb_sfx", ["empty_click", -3.0, 0.72]],
		[1.01, "_cb_jolt", [0.028, -0.010, 6.5, -3.5]],
		[1.26, "_cb_sfx", ["weapon_switch", -3.0, 0.84]],
		[1.48, "_cb_sfx", ["reload", -2.5, 1.24]],
		[1.50, "_cb_jolt", [-0.012, -0.032, -5.0, 3.0]],
	]
	if is_empty:
		events.append([0.34, "_cb_drop_empty_magazine", []])
	_add_method_events(anim, events)
	return anim


func _make_shotgun_reload_anim(load_two: bool) -> Animation:
	## Обрез БМ-16: щелчок верхнего рычага -> резкий перелом стволов (-52°) -> выброс гильз -> поштучная вставка патронов -> хлёсткое захлопывание!
	var dur := reload_duration_empty if load_two else reload_duration_tactical
	var anim := Animation.new()
	anim.length = dur
	anim.loop_mode = Animation.LOOP_NONE

	var ap_p := str(_rel_path(_anim_pivot))
	if load_two:
		_add_v3_track(anim, ap_p + ":rotation_degrees", [
			[0.00, Vector3(0.0, 0.0, 0.0)],
			[0.18, Vector3(-16.0, 8.0, 14.0)],      # взмах вниз для перелома стволов
			[0.36, Vector3(24.0, 12.0, 22.0)],      # вздёргивание казённика — гильзы летят назад!
			[0.72, Vector3(16.0, 10.0, 18.0)],      # патрон 1
			[0.82, Vector3(20.0, 10.0, 20.0)],      # толчок от вставки 1-го патрона
			[1.14, Vector3(16.0, 10.0, 18.0)],      # патрон 2
			[1.26, Vector3(21.0, 11.0, 19.0)],      # толчок от вставки 2-го патрона
			[1.56, Vector3(-12.0, 2.0, 4.0)],       # резкий взмах на захлопывание!
			[1.70, Vector3(6.0, 0.0, 0.0)],         # отдача от захлопывания колодки
			[dur, Vector3(0.0, 0.0, 0.0)],
		])
		_add_v3_track(anim, ap_p + ":position", [
			[0.00, Vector3.ZERO],
			[0.24, Vector3(-0.025, 0.015, 0.030)],
			[0.38, Vector3(-0.025, 0.048, 0.045)],
			[1.30, Vector3(-0.022, 0.032, 0.036)],
			[1.62, Vector3(-0.008, 0.018, 0.012)],
			[dur, Vector3.ZERO],
		])
	else:
		_add_v3_track(anim, ap_p + ":rotation_degrees", [
			[0.00, Vector3(0.0, 0.0, 0.0)],
			[0.18, Vector3(-16.0, 8.0, 14.0)],
			[0.36, Vector3(24.0, 12.0, 22.0)],
			[0.82, Vector3(18.0, 10.0, 18.0)],
			[0.94, Vector3(22.0, 11.0, 19.0)],
			[1.24, Vector3(-12.0, 2.0, 4.0)],
			[1.36, Vector3(6.0, 0.0, 0.0)],
			[dur, Vector3(0.0, 0.0, 0.0)],
		])
		_add_v3_track(anim, ap_p + ":position", [
			[0.00, Vector3.ZERO],
			[0.36, Vector3(-0.024, 0.044, 0.042)],
			[1.26, Vector3(-0.008, 0.016, 0.012)],
			[dur, Vector3.ZERO],
		])

	if is_instance_valid(_barrels_pivot):
		var bp := str(_rel_path(_barrels_pivot))
		var close_t := 1.54 if load_two else 1.20
		var shut_t := 1.66 if load_two else 1.32
		_add_v3_track(anim, bp + ":rotation_degrees", [
			[0.00, _barrels_base_rot],
			[0.14, _barrels_base_rot],
			[0.32, _barrels_base_rot + Vector3(-52.0, 0.0, 0.0)],
			[close_t, _barrels_base_rot + Vector3(-50.0, 0.0, 0.0)],
			[shut_t, _barrels_base_rot],
			[dur, _barrels_base_rot],
		])

	if is_instance_valid(_bolt_node):
		var lp := str(_rel_path(_bolt_node))
		var shut_t := 1.66 if load_two else 1.32
		_add_v3_track(anim, lp + ":rotation_degrees", [
			[0.00, _bolt_base_rot],
			[0.12, _bolt_base_rot + Vector3(0.0, -34.0, 0.0)], # рычаг открыт вправо
			[shut_t - 0.04, _bolt_base_rot + Vector3(0.0, -28.0, 0.0)],
			[shut_t + 0.04, _bolt_base_rot],                   # защёлкивается обратно!
			[dur, _bolt_base_rot],
		])

	# Видимое поштучное докидывание красных патронов 12 калибра прямо в патронники!
	if is_instance_valid(_shell_l):
		var slp := str(_rel_path(_shell_l))
		var t_in := 0.78 if load_two else 0.86
		_add_bool_track(anim, slp + ":visible", [
			[0.00, false],
			[0.54, true],
			[t_in + 0.14, false],
		])
		_add_v3_track(anim, slp + ":position", [
			[0.54, Vector3(-0.013, 0.014, 0.115)],
			[t_in, Vector3(-0.013, 0.014, -0.018)],
		])
	if is_instance_valid(_shell_r):
		var srp := str(_rel_path(_shell_r))
		if load_two:
			_add_bool_track(anim, srp + ":visible", [
				[0.00, false],
				[0.98, true],
				[1.38, false],
			])
			_add_v3_track(anim, srp + ":position", [
				[0.98, Vector3(0.013, 0.014, 0.115)],
				[1.24, Vector3(0.013, 0.014, -0.018)],
			])
		else:
			_add_bool_track(anim, srp + ":visible", [[0.00, false]])

	var events: Array = [
		[0.12, "_cb_sfx", ["empty_click", -3.5, 0.88]],
		[0.20, "_cb_sfx", ["weapon_switch", -3.0, 0.78]],
		[0.34, "_cb_eject_shotgun_shells", []],
		[0.35, "_cb_sfx", ["shell_casing", -5.0, 0.82]],
	]
	if load_two:
		events.append_array([
			[0.76, "_cb_sfx", ["empty_click", -3.5, 1.10]],
			[0.78, "_cb_jolt", [0.016, -0.014, 4.0, 1.5]],
			[1.22, "_cb_sfx", ["empty_click", -3.5, 1.18]],
			[1.24, "_cb_jolt", [0.016, -0.014, 4.2, -1.5]],
			[1.64, "_cb_sfx", ["reload", -1.5, 0.76]],
			[1.65, "_cb_sfx", ["weapon_switch", -2.5, 0.68]],
			[1.65, "_cb_jolt", [0.032, -0.025, 8.5, 0.0]],
		])
	else:
		events.append_array([
			[0.84, "_cb_sfx", ["empty_click", -3.5, 1.12]],
			[0.86, "_cb_jolt", [0.016, -0.014, 4.0, 1.5]],
			[1.30, "_cb_sfx", ["reload", -1.5, 0.76]],
			[1.31, "_cb_sfx", ["weapon_switch", -2.5, 0.68]],
			[1.31, "_cb_jolt", [0.032, -0.025, 8.5, 0.0]],
		])
	_add_method_events(anim, events)
	return anim
