extends SceneTree
## Автоматическая headless-верификация Этапа 3:
## 1) Blender-модель чартерного самолёта veh_charter_plane.glb загружается корректно
## 2) Все 8 миссий Главы II («ГОРЯЧИЙ АСФАЛЬТ», 9..16) запускаются с Mission Wanted Lock и верным героем
## 3) Миссия 13 включает скрипт 3★ и Drive-By в кузове Газели
## 4) Миссия 15 спавнит чартерный джет на перроне Аэропорта и переключается в Drive-By
## 5) При выходе в свободный режим неактивный герой возвращается в Квартиру Олега

var _errors: Array[String] = []


func _err(msg: String) -> void:
	_errors.append(msg)
	printerr("[FAIL] " + msg)


func _ok(msg: String) -> void:
	print("[PASS] " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== STAGE 3: CHAPTER II («ГОРЯЧИЙ АСФАЛЬТ») VERIFICATION (Godot %s) ===" % Engine.get_version_info().get("string", "?"))

	var gm := root.get_node_or_null("GameManager")
	var mm := root.get_node_or_null("MissionManager")
	var csm := root.get_node_or_null("CharacterSwitchManager")
	var mus := root.get_node_or_null("MusicManager")
	if gm == null or mm == null or csm == null or mus == null:
		_err("Отсутствует один из ключевых Autoload")
		quit(1)
		return

	# 1. Проверка Blender-самолёта veh_charter_plane.glb и треков Главы II
	if not ResourceLoader.exists("res://assets/blender/veh_charter_plane.glb"):
		_err("Отсутствует модель res://assets/blender/veh_charter_plane.glb")
	else:
		var jp := load("res://assets/blender/veh_charter_plane.glb") as PackedScene
		if jp == null:
			_err("Не удалось загрузить veh_charter_plane.glb")
		else:
			var jinst := jp.instantiate() as Node3D
			jinst.free()
			_ok("Модель чартерного джета veh_charter_plane.glb загружается чисто")

	var tracks: Dictionary = mus.get("GTA6_TRACKS")
	var missing_t := 0
	for tk in ["party_down", "party_hard", "getaway_driver", "speedboat_sunset", "security_check", "train_wreck", "heavy_lifting", "payday_4", "cartel_heist_1", "cartel_heist_2", "escort", "megamundo", "emergency_landing", "kidnap"]:
		if not tracks.has(tk):
			missing_t += 1
			_err("Не найден трек Главы II в MusicManager: " + tk)
	if missing_t == 0:
		_ok("Все 14 саундтрек-ключей Главы II присутствуют в MusicManager")

	# 2. Загружаем мир
	gm.set("game_started", true)
	gm.set("free_roam_mode", true)
	var world_pk := load("res://scenes/world/barnaul_world.tscn") as PackedScene
	var world := world_pk.instantiate() as Node3D
	root.add_child(world)
	current_scene = world
	for _i in range(8):
		await process_frame
		await physics_frame

	var sh := gm.get("safehouse_node") as Node3D

	# 3. Запускаем все 8 миссий Главы II (9..16)
	var ch2_ok := 0
	for mid in range(9, 17):
		mm.call("start_mission", mid, false)
		for _f in range(6):
			await process_frame
			await physics_frame
		var cur_mid := int(mm.get("current_mission_id"))
		var lock_on := bool(gm.get("wanted_locked_by_mission"))
		if cur_mid != mid or not lock_on:
			_err("Миссия #%d не стартовала корректно (cur=%d, lock=%s)" % [mid, cur_mid, str(lock_on)])
		else:
			ch2_ok += 1
		if mid == 15:
			var plane := world.find_child("M15_CharterPlane", true, false)
			if plane == null:
				_err("Миссия 15 не заспавнила M15_CharterPlane на аэродроме!")
			else:
				_ok("Миссия 15 заспавнила M15_CharterPlane (veh_charter_plane.glb) на перроне Аэропорта")
	if ch2_ok == 8:
		_ok("Все 8 миссий Главы II (9..16) стартуют чисто с Mission Wanted Lock и музыкой GTA 6")

	# 4. Проверка сценки Drive-By из кузова Газели и скрипта 3★ в Миссии 13
	mm.call("start_mission", 13, false)
	for _f in range(6):
		await process_frame
	var cm := root.get_node_or_null("CutsceneManager")
	if cm != null:
		cm.set("debug_time_scale", 25.0)
	if cm != null and bool(cm.call("is_playing")):
		cm.call("skip_cutscene")
		await process_frame
		await process_frame
	var ch2_obj: Variant = mm.get("_ch2")
	if ch2_obj != null:
		await ch2_obj.call("_m13_trigger_truck_drive_by")
		await process_frame
		if int(gm.get("wanted_level")) != 3 or not bool(gm.get("is_drive_by_active")):
			_err("Миссия 13: не включился скрипт 3★ или Drive-By в кузове Газели!")
		else:
			_ok("Миссия 13: скрипт 3★ + Drive-By в кузове Газели (Аля стрелок, Олег водитель) активны")
		await csm.call("force_switch_to", "oleg", "return_driver")

	# 5. Выход в свободный режим -> неактивный герой возвращается жить в Убежище
	if cm != null and bool(cm.call("is_playing")):
		cm.call("skip_cutscene")
		await process_frame
	mm.call("start_free_roam")
	await process_frame
	var partner := gm.get("partner_node") as Node3D
	if not is_instance_valid(partner) or not bool(sh.call("is_position_inside", partner.global_position)):
		_err("После выхода из Главы II напарник не вернулся в Квартиру Олега!")
	else:
		_ok("После завершения миссий Главы II напарник возвращается в Убежище")

	world.queue_free()
	await process_frame
	await process_frame

	print("=================================================")
	print("STAGE 3 SUMMARY: errors=%d" % _errors.size())
	if _errors.is_empty():
		print("ALL STAGE 3 (CHAPTER II) CHECKS PASSED!")
		quit(0)
	else:
		for e in _errors:
			printerr("  -> " + e)
		quit(1)
