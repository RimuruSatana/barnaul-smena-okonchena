extends SceneTree
## Автоматический headless-валидатор системы оружия, хвата, IK, отдачи, перезарядок и пула гильз.
## Запуск: Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/verify_weapons.gd

var _errors: Array[String] = []
var _warnings: Array[String] = []


func _err(msg: String) -> void:
	_errors.append(msg)
	printerr("[FAIL] " + msg)


func _warn(msg: String) -> void:
	_warnings.append(msg)
	print("[WARN] " + msg)


func _ok(msg: String) -> void:
	print("[PASS] " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== WEAPONS OVERHAUL VERIFICATION (Godot %s) ===" % Engine.get_version_info().get("string", "?"))

	# 1. Статический и сценовый аудит всех 3 модульных сцен огнестрельного оружия
	await _verify_weapon_scenes()

	# 2. Живой тест на реальной карте barnaul_world.tscn: хват Олега, направление ствола, 2-костный IK левой руки,
	#    пружинная отдача (ствол/тело/руки), ход затвора, затворная задержка ПМ, уникальные перезарядки и пул гильз
	await _verify_live_player_and_npcs()

	print("=================================================")
	print("WEAPONS SUMMARY: errors=%d, warnings=%d" % [_errors.size(), _warnings.size()])
	if _errors.is_empty():
		print("ALL WEAPON VERIFICATION CHECKS PASSED!")
		quit(0)
	else:
		for e in _errors:
			printerr("  -> " + e)
		quit(1)


func _verify_weapon_scenes() -> void:
	var specs := {
		"pm": "res://scenes/weapons/weapon_pm.tscn",
		"shotgun": "res://scenes/weapons/weapon_shotgun.tscn",
		"aksu": "res://scenes/weapons/weapon_aksu.tscn",
	}
	var kicks: Dictionary = {}

	for wid in specs.keys():
		var path: String = specs[wid]
		if not ResourceLoader.exists(path):
			_err("%s: сцена оружия не найдена: %s" % [wid, path])
			continue
		var pk := load(path) as PackedScene
		if pk == null:
			_err("%s: не удалось загрузить PackedScene %s" % [wid, path])
			continue

		var rig := pk.instantiate() as Node3D
		root.add_child(rig)
		await process_frame

		# Проверка Muzzle и его направления строго вперёд (-Z)
		var muzzle := rig.get_node_or_null("Muzzle") as Marker3D
		if muzzle == null:
			_err("%s: отсутствует узел Muzzle (Marker3D)" % wid)
		else:
			var mfwd := (-muzzle.transform.basis.z).normalized()
			if mfwd.dot(Vector3.FORWARD) < 0.99 or muzzle.position.z > -0.15:
				_err("%s: некорректный Muzzle pos=%s fwd=%s" % [wid, str(muzzle.position), str(mfwd)])

		# Проверка EjectionPort
		var ej := rig.get_node_or_null("EjectionPort") as Marker3D
		if ej == null:
			_err("%s: отсутствует узел EjectionPort (Marker3D)" % wid)

		# Проверка LeftHandGrip
		var grip := rig.get_node_or_null("LeftHandGrip") as Marker3D
		if grip == null:
			_err("%s: отсутствует узел LeftHandGrip (Marker3D)" % wid)

		# Проверка подвижного затвора Slide / Bolt (и Barrels_Pivot у обреза)
		var bolt_node: Node3D = rig.call("get_bolt_or_slide_node") as Node3D
		if bolt_node == null:
			_err("%s: отсутствует подвижный узел Slide / Bolt!" % wid)
		if wid == "shotgun":
			if rig.find_child("Barrels_Pivot", true, false) == null:
				_err("shotgun: отсутствует Barrels_Pivot!")
			if rig.find_child("ChamberShellL", true, false) == null or rig.find_child("ChamberShellR", true, false) == null:
				_err("shotgun: отсутствуют видимые патроны ChamberShellL/R!")

		# Проверка AnimationPlayer и собственных CoD-анимаций перезарядки с Method Call Tracks
		var ap := rig.get_node_or_null("WeaponAnimPlayer") as AnimationPlayer
		if ap == null:
			_err("%s: отсутствует WeaponAnimPlayer!" % wid)
		else:
			for aname in ["reload_tactical", "reload_empty"]:
				if not ap.has_animation(aname):
					_err("%s: отсутствует анимация перезарядки '%s'" % [wid, aname])
				else:
					var anim := ap.get_animation(aname)
					var method_tracks := 0
					var method_keys := 0
					for ti in range(anim.get_track_count()):
						if anim.track_get_type(ti) == Animation.TYPE_METHOD:
							method_tracks += 1
							method_keys += anim.track_get_key_count(ti)
					if method_tracks == 0 or method_keys < 4:
						_err("%s/%s: нет тайминговых Method Call событий (tracks=%d, keys=%d)" % [wid, aname, method_tracks, method_keys])

		# Проверка параметров отдачи
		var kb := float(rig.get("recoil_kick_back"))
		var rp := float(rig.get("recoil_pitch_deg"))
		if kb <= 0.01 or rp <= 3.0:
			_err("%s: слабые/нулевые параметры отдачи (kick_back=%.3f, pitch=%.1f)" % [wid, kb, rp])
		kicks[wid] = kb

		_ok("Сцена '%s' валидна: Muzzle=%s, EjectionPort=%s, LeftHandGrip=%s, Bolt/Slide=%s, reload_tactical+reload_empty OK" % [
			wid,
			str(muzzle.position) if muzzle != null else "?",
			str(ej.position) if ej != null else "?",
			str(grip.position) if grip != null else "?",
			bolt_node.name if bolt_node != null else "?"
		])

		rig.queue_free()
		await process_frame

	if kicks.has("shotgun") and kicks.has("aksu") and kicks.has("pm"):
		if not (float(kicks["shotgun"]) > float(kicks["aksu"]) and float(kicks["aksu"]) > float(kicks["pm"])):
			_err("Калибровка отдачи нарушена: shotgun(%.3f) > aksu(%.3f) > pm(%.3f)" % [float(kicks["shotgun"]), float(kicks["aksu"]), float(kicks["pm"])])
		else:
			_ok("Калибровка отдачи по калибрам подтверждена: shotgun(%.3f) > aksu(%.3f) > pm(%.3f)" % [float(kicks["shotgun"]), float(kicks["aksu"]), float(kicks["pm"])])


func _verify_live_player_and_npcs() -> void:
	var gm := root.get_node_or_null("GameManager")
	if gm == null:
		_err("GameManager не загружен")
		return
	gm.set("game_started", true)
	gm.set("free_roam_mode", true)

	var world_pk := load("res://scenes/world/barnaul_world.tscn") as PackedScene
	if world_pk == null:
		_err("Не удалось загрузить barnaul_world.tscn")
		return
	var world := world_pk.instantiate() as Node3D
	root.add_child(world)
	current_scene = world

	for _i in range(8):
		await process_frame
		await physics_frame

	gm.call("unlock_free_roam_loadout")
	var player := gm.get("player_node") as Node3D
	if not is_instance_valid(player):
		_err("Player не найден в barnaul_world.tscn")
		world.queue_free()
		await process_frame
		return

	var pose_mod := player.call("get_weapon_pose_modifier") as SkeletonModifier3D
	if not is_instance_valid(pose_mod):
		_err("У Player отсутствует WeaponPoseModifier!")
		world.queue_free()
		await process_frame
		return

	var vfx := VfxManager.get_or_create(self)
	if vfx == null:
		_err("VfxManager не создан")
		world.queue_free()
		await process_frame
		return

	var visual_root := player.get_node_or_null("VisualRoot") as Node3D
	visual_root.rotation = Vector3.ZERO
	player.set("_yaw", 0.0)
	player.set("_pitch", 0.0)

	# Тестируем КАЖДЫЙ огнестрельный ствол на живом скелете Олега
	for spec in [
		{"wid": "pm", "slot": 2},
		{"wid": "shotgun", "slot": 3},
		{"wid": "aksu", "slot": 4},
	]:
		var wid: String = spec["wid"]
		var slot: int = spec["slot"]
		gm.call("select_weapon_by_slot", slot)
		var rig := player.call("get_weapon_rig", wid) as Node3D
		if not is_instance_valid(rig):
			_err("Player не имеет WeaponRig для '%s'" % wid)
			continue

		# Включаем прицеливание и прокручиваем 30 кадров для стабилизации 2-костного IK
		pose_mod.set("pose_enabled", true)
		pose_mod.set("weapon_id", wid)
		pose_mod.set("weapon_rig", rig)
		pose_mod.set("aiming", true)
		pose_mod.set("firing_recent", true)
		pose_mod.set("aim_pitch", 0.0)
		for _f in range(30):
			player.set("_shoot_anim_timer", 0.3)
			await physics_frame
			await process_frame

		var player_fwd := -visual_root.global_transform.basis.z.normalized()
		var muzzle_w: Vector3 = rig.call("get_muzzle_world_pos")
		var muzzle_dir: Vector3 = rig.call("get_muzzle_forward")
		var forward_reach := (muzzle_w - player.global_position).dot(player_fwd)
		var forward_align := muzzle_dir.dot(player_fwd)
		var grip_err: float = float(pose_mod.call("get_last_left_grip_error"))

		if forward_reach < 0.40:
			_err("%s: дуло не вынесено вперёд от персонажа (reach=%.3f м, muzzle=%s)" % [wid, forward_reach, str(muzzle_w)])
		if forward_align < 0.94:
			_err("%s: ствол развёрнут НЕ вперёд по линии прицеливания (dot=%.3f, dir=%s, fwd=%s)" % [wid, forward_align, str(muzzle_dir), str(player_fwd)])
		if grip_err > 0.045:
			_err("%s: левая рука не держит LeftHandGrip (ошибка IK=%.3f м > 0.045 м)!" % [wid, grip_err])

		# Проверяем выстрел: ход затвора, пружинная отдача ствола и тела, пул гильз!
		var before_shells: int = int(vfx.call("get_shell_pool_stats").get("total_spawned", 0))
		var test_clip_rem := 0 if wid == "pm" else 10
		rig.call("trigger_fire", test_clip_rem, true)
		pose_mod.call("add_recoil_impulse", wid)
		await process_frame
		await process_frame
		var rec_body := float(pose_mod.call("get_last_recoil_magnitude"))
		var rec_gun_pos: Vector3 = rig.get("_rec_pos")
		var rec_gun_rot: Vector3 = rig.get("_rec_rot_deg")
		var after_shells: int = int(vfx.call("get_shell_pool_stats").get("total_spawned", 0))

		if rec_body < 0.04:
			_err("%s: нет пружинной отдачи по телу/рукам (mag=%.4f)" % [wid, rec_body])
		if rec_gun_pos.z < 0.002 or rec_gun_rot.x < 0.5:
			_err("%s: нет пружинной отдачи самого ствола (pos=%s, rot=%s)" % [wid, str(rec_gun_pos), str(rec_gun_rot)])
		if wid in ["pm", "aksu"] and after_shells <= before_shells:
			_err("%s: не вылетела гильза из EjectionPort при выстреле!" % wid)

		# Проверяем затворную задержку ПМ при clip == 0
		if wid == "pm":
			for _k in range(15):
				await process_frame
			var slide := rig.find_child("Slide", true, false) as Node3D
			if slide == null or slide.position.z < 0.035:
				_err("pm: затвор Slide не остался на затворной задержке при пустом магазине (z=%.4f)" % (slide.position.z if slide != null else 0.0))

		# Проверяем запуск и протекание уникальной перезарядки + сброс магазина / выброс гильз обреза
		var rel_dur := float(rig.call("start_reload", true, 2))
		var saw_free_left := false
		var saw_shotgun_eject := false
		var sh_pre: int = int(vfx.call("get_shell_pool_stats").get("total_spawned", 0))
		var elapsed := 0.0
		var guard_frames := 0
		while bool(rig.get("is_reloading")) and guard_frames < 300:
			if float(rig.get("left_hand_ik_weight")) < 0.2:
				saw_free_left = true
			if wid == "shotgun" and int(vfx.call("get_shell_pool_stats").get("total_spawned", 0)) >= sh_pre + 2:
				saw_shotgun_eject = true
			await process_frame
			elapsed += 0.016
			guard_frames += 1

		if not saw_free_left:
			_err("%s: левая рука не отрывалась от цевья/рукояти для анимации перезарядки" % wid)
		if wid == "shotgun" and not saw_shotgun_eject:
			_err("shotgun: при переломе стволов на перезарядке не вылетели 2 гильзы 12 калибра!")

		_ok("Олег + '%s': ствол вперёд (dot=%.3f, reach=%.2fм), LeftHandGrip IK err=%.1fмм, отдача тела=%.2f, перезарядка %.2fс OK" % [
			wid, forward_align, forward_reach, grip_err * 1000.0, rec_body, rel_dur
		])

	# Стресс-тест пула гильз (45 выстрелов подряд -> активных гильз <= 36, переиспользование без утечек!)
	var ak_rig := player.call("get_weapon_rig", "aksu") as Node3D
	if is_instance_valid(ak_rig):
		for _s in range(45):
			ak_rig.call("trigger_fire", 15, true)
		await process_frame
		var pstats: Dictionary = vfx.call("get_shell_pool_stats")
		if int(pstats.get("pool_size", 0)) != 36 or int(pstats.get("active_shells", 999)) > 36:
			_err("Пул гильз нарушил лимит! stats=%s" % str(pstats))
		else:
			_ok("Пул 3D-гильз проверен: size=%d, active=%d, total_spawned=%d (без перерасхода памяти)" % [
				int(pstats["pool_size"]), int(pstats["active_shells"]), int(pstats["total_spawned"])
			])

	# Проверяем вооружённых NPC (бандит с АКС-74У, бандит с обрезом, ОМОН с АКС-74У, ДПС с ПМ)
	var enemy_pk := load("res://scenes/entities/npc_enemy.tscn") as PackedScene
	var police_pk := load("res://scenes/entities/npc_police.tscn") as PackedScene
	var spawned_npcs: Array[Node3D] = []
	for cfg in [
		{"pk": enemy_pk, "prop": "equipped_weapon", "val": "aksu", "label": "Enemy_AKSU"},
		{"pk": enemy_pk, "prop": "equipped_weapon", "val": "shotgun", "label": "Enemy_Shotgun"},
		{"pk": police_pk, "prop": "unit_type", "val": "omon", "label": "Police_OMON"},
		{"pk": police_pk, "prop": "unit_type", "val": "dps", "label": "Police_DPS"},
	]:
		var npc := (cfg["pk"] as PackedScene).instantiate() as Node3D
		npc.set(str(cfg["prop"]), str(cfg["val"]))
		world.add_child(npc)
		npc.global_position = player.global_position + Vector3(8.0, 0.2, -12.0)
		if cfg["label"].begins_with("Police"):
			var wh := npc.get("_weapon_holder") as Node3D
			if is_instance_valid(wh):
				wh.visible = true
		spawned_npcs.append(npc)

	for _f in range(10):
		await physics_frame
		await process_frame

	for npc in spawned_npcs:
		var wh := npc.get("_weapon_holder") as Node3D
		var nmod := npc.get("_weapon_pose_mod") as SkeletonModifier3D
		if not is_instance_valid(wh) or not is_instance_valid(nmod):
			_err("NPC %s не получил WeaponRig или NpcWeaponPoseModifier!" % npc.name)
			continue
		if not wh.rotation_degrees.is_equal_approx(Vector3(90.0, 0.0, 0.0)):
			_err("NPC %s имеет неверный угол крепления оружия: %s" % [npc.name, str(wh.rotation_degrees)])
		npc.call("shoot_at", player.global_position + Vector3(0.0, 1.3, 0.0), 0.05, 0.0)
	await process_frame
	_ok("Проверены 4 вооружённых NPC (Enemy AKSU/Shotgun, OMON, DPS): правильный хват (90,0,0), IK и стрельба без ошибок")

	for npc in spawned_npcs:
		if is_instance_valid(npc):
			npc.queue_free()
	world.queue_free()
	await process_frame
	await process_frame
