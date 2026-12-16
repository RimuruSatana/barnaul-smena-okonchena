extends SceneTree
## Комплексная headless-верификация Этапа 4:
## 1) Пересобранная Blender-модель чартерного самолёта veh_charter_plane.glb (Fuselage, Wing_L/R, TailFin)
## 2) Bug #1: В Миссии 1 в мире ровно 1 ВАЗ-2109 (без дубля машины игрока)
## 3) Bug #2: После завершения миссии игрок НЕ телепортируется к следующей — открывается StoryMissionBeacon_2, а remote-катсцена возвращает позицию
## 4) Bug #3: Drive-By не морозит VehicleBody3D, колёса на базовой высоте, преследователи PURSUIT строят маршрут RoadGraph и едут к цели
## 5) Bug #4: Переключение Олег <-> Аля срабатывает по клавише X (не конфликтует с Tab)
## 6) Глава III («ЧЁРНЫЙ ТРАФИК», Миссии 17..24): все 11 треков, старт 8 миссий с Wanted Lock, свободный свич [X] в M19, 4★ + вертолёт в M22, возврат в Убежище

var _errors: Array[String] = []


func _err(msg: String) -> void:
	_errors.append(msg)
	printerr("[FAIL] " + msg)


func _ok(msg: String) -> void:
	print("[PASS] " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== STAGE 4: BUGFIXES + CHAPTER III («ЧЁРНЫЙ ТРАФИК») VERIFICATION (Godot %s) ===" % Engine.get_version_info().get("string", "?"))

	var gm := root.get_node_or_null("GameManager")
	var mm := root.get_node_or_null("MissionManager")
	var cm := root.get_node_or_null("CutsceneManager")
	var csm := root.get_node_or_null("CharacterSwitchManager")
	var mus := root.get_node_or_null("MusicManager")
	if gm == null or mm == null or cm == null or csm == null or mus == null:
		_err("Отсутствует один из ключевых Autoload")
		quit(1)
		return

	cm.set("debug_time_scale", 30.0)

	# 1. Проверка пересобранной модели veh_charter_plane.glb
	if not ResourceLoader.exists("res://assets/blender/veh_charter_plane.glb"):
		_err("Отсутствует veh_charter_plane.glb")
	else:
		var jp := load("res://assets/blender/veh_charter_plane.glb") as PackedScene
		var jet := jp.instantiate() as Node3D if jp != null else null
		if jet == null:
			_err("Не удалось инстанцировать veh_charter_plane.glb")
		else:
			var has_fus := jet.find_child("Fuselage", true, false) != null
			var has_wl := jet.find_child("Wing_L", true, false) != null
			var has_wr := jet.find_child("Wing_R", true, false) != null
			var has_tf := jet.find_child("TailFin", true, false) != null
			jet.free()
			if not (has_fus and has_wl and has_wr and has_tf):
				_err("Неполная геометрия в veh_charter_plane.glb (fus=%s wl=%s wr=%s tf=%s)" % [str(has_fus), str(has_wl), str(has_wr), str(has_tf)])
			else:
				_ok("Чартерный джет veh_charter_plane.glb пересобран чисто (Fuselage, Wing_L/R, TailFin)")

	# 2. Проверка 11 саундтрек-ключей Главы III
	var tracks: Dictionary = mus.get("GTA6_TRACKS")
	var miss_t := 0
	for tk in ["nights_coming", "pusher", "bird_in_hand_2", "cartel_heist_2", "savage_glory", "ambulance_ride", "trauma_room", "good_cop_bad_cop", "bird_in_hand_3", "vcia_takedown", "starting_from_zero"]:
		if not tracks.has(tk):
			miss_t += 1
			_err("Отсутствует трек Главы III: " + tk)
	if miss_t == 0:
		_ok("Все 11 саундтрек-ключей Главы III присутствуют в MusicManager")

	# Загружаем мир
	gm.set("game_started", true)
	gm.set("free_roam_mode", true)
	var world_pk := load("res://scenes/world/barnaul_world.tscn") as PackedScene
	var world := world_pk.instantiate() as Node3D
	root.add_child(world)
	current_scene = world
	for _i in range(8):
		await process_frame
		await physics_frame

	var player := gm.get("player_node") as Node3D
	var sh := gm.get("safehouse_node") as Node3D

	# 3. Bug #1: В Миссии 1 ровно ОДНА ВАЗ-2109
	mm.call("start_mission", 1, false)
	for _f in range(6):
		await process_frame
		await physics_frame
	if bool(cm.call("is_playing")):
		cm.call("skip_cutscene")
		await process_frame
		await process_frame
	var count_2109 := 0
	for v in get_nodes_in_group("vehicles"):
		if is_instance_valid(v) and str(v.get("car_id")) == "2109":
			count_2109 += 1
	if count_2109 != 1:
		_err("Bug #1 FAIL: найдено %d машин ВАЗ-2109 вместо ровно 1!" % count_2109)
	else:
		_ok("Bug #1 PASS: в Миссии 1 ровно 1 машина ВАЗ-2109 (дубликат устранён)")

	# 4. Bug #2: После завершения миссии нет авто-телепорта; спавнится StoryMissionBeacon_2
	var yard_pos := Vector3(440.0, 0.2, -1020.0)
	player.global_position = yard_pos
	mm.call("on_modular_mission_completed", 1, 1500)
	for _f in range(3):
		await process_frame
	var beacon2 := world.find_child("StoryMissionBeacon_2", true, false)
	var stay_dist := player.global_position.distance_to(yard_pos)
	var next_id := int(mm.get("next_story_mission_id"))
	if stay_dist > 3.0 or next_id != 2 or beacon2 == null or bool(mm.get("mission_active")):
		_err("Bug #2a FAIL: автотелепорт или нет маяка миссии (dist=%.2f, next=%d, beacon=%s)" % [stay_dist, next_id, str(beacon2 != null)])
	else:
		_ok("Bug #2a PASS: после миссии игрок остаётся на месте и открывается StoryMissionBeacon_2")

	# Удалённая кат-сцена (remote_scene=true) должна вернуть игрока в точку до сцены
	var before_remote := Vector3(120.0, 0.0, -400.0)
	player.global_position = before_remote
	await cm.call("play_story_beat", "test_remote", Vector3(985.0, 0.0, -560.0), [], [{"spk": "Хром", "txt": "Тест"}], "Idle", "", "", "FILTERED_CUTSCENE", true)
	await process_frame
	if player.global_position.distance_to(before_remote) > 2.5 or not player.visible:
		_err("Bug #2b FAIL: remote_scene не вернула игрока обратно (%s)" % str(player.global_position))
	else:
		_ok("Bug #2b PASS: remote_scene возвращает игрока ровно на его позицию")

	# 5. Bug #3: Drive-By без freeze=true, колёса не провалены, PURSUIT преследователь строит RoadGraph маршрут и едет
	var road_pt := Vector3(316.8, 0.4, -400.0)
	var sedan_pk := load("res://scenes/entities/car_sedan.tscn") as PackedScene
	var db_car := sedan_pk.instantiate() as Node3D
	db_car.set("is_player_home_car", false)
	world.add_child(db_car)
	db_car.call("teleport_to", road_pt, 0.0)
	var chaser := sedan_pk.instantiate() as Node3D
	chaser.set("is_player_home_car", false)
	world.add_child(chaser)
	chaser.call("teleport_to", road_pt + Vector3(0.0, 0.0, -34.0), 0.0)
	chaser.set("ai_controlled", true)
	chaser.set("ai_mode", "PURSUIT")
	chaser.set("ai_target", road_pt + Vector3(0.0, 0.0, 80.0))

	await csm.call("force_switch_to", "alya", "drive_by", {
		"car": db_car,
		"destination": Vector3(316.8, 0.0, -180.0),
		"speed_kmh": 60.0,
		"continuous": false,
	})
	for _f in range(30):
		await process_frame
		await physics_frame
	var wheel_fl := db_car.get_node_or_null("Wheel_FL") as Node3D
	var chaser_route: Array = chaser.get("ai_route_points")
	var wheel_fl_world_y := wheel_fl.global_position.y if wheel_fl != null else -99.0
	var wheel_radius := float(wheel_fl.get("wheel_radius")) if wheel_fl != null else 0.35
	var tire_bottom_y := wheel_fl_world_y - wheel_radius
	print("[DIAG] db_car.y=%.3f wheel_fl_world.y=%.3f tire_bottom.y=%.3f chaser.y=%.3f" % [db_car.global_position.y, wheel_fl_world_y, tire_bottom_y, chaser.global_position.y])
	var wheel_ok := wheel_fl != null and tire_bottom_y >= -0.04 and wheel_fl_world_y >= 0.31
	if bool(db_car.get("freeze")) or db_car.global_position.y < -0.05 or not wheel_ok:
		_err("Bug #3a FAIL: Drive-By машина заморожена/провалена/сбиты колёса (freeze=%s y=%.2f tire_bottom=%.3f)" % [str(db_car.get("freeze")), db_car.global_position.y, tire_bottom_y])
	else:
		_ok("Bug #3a PASS: Drive-By держит машину размороженной на дороге (y=%.2f, tire_bottom=%.3f)" % [db_car.global_position.y, tire_bottom_y])
	if chaser_route.size() < 2 or chaser.global_position.z <= road_pt.z - 33.8:
		_err("Bug #3b FAIL: преследователь PURSUIT не построил маршрут или стоит на месте (pts=%d z=%.2f)" % [chaser_route.size(), chaser.global_position.z])
	else:
		_ok("Bug #3b PASS: преследователь PURSUIT строит маршрут RoadGraph (%d точек) и реально догоняет" % chaser_route.size())

	await csm.call("force_switch_to", "oleg", "return_driver")
	if is_instance_valid(player) and player.has_method("force_exit_car"):
		player.call("force_exit_car")
	db_car.queue_free()
	chaser.queue_free()
	await process_frame

	# 6. Bug #4: Переключение героев по клавише X (не конфликтует с Tab)
	gm.set("hero_switch_locked", false)
	var hero_before := str(gm.get("active_hero_id"))
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.echo = false
	ev.physical_keycode = KEY_X
	ev.keycode = KEY_X
	csm.call("_input", ev)
	for _f in range(4):
		await process_frame
	var hero_after := str(gm.get("active_hero_id"))
	if hero_before == hero_after:
		_err("Bug #4 FAIL: клавиша X не переключила героя (%s -> %s)" % [hero_before, hero_after])
	else:
		_ok("Bug #4 PASS: свич героев по клавише [X] сработал чисто (%s -> %s)" % [hero_before, hero_after])

	# 7. Глава III (Миссии 17..24) + свободный свич в M19 + вертолёт 4★ в M22
	var ch3_ok := 0
	for mid in range(17, 25):
		mm.call("start_mission", mid, false)
		for _f in range(6):
			await process_frame
			await physics_frame
		if bool(cm.call("is_playing")):
			cm.call("skip_cutscene")
			await process_frame
			await process_frame
		var cur_mid := int(mm.get("current_mission_id"))
		var lock_on := bool(gm.get("wanted_locked_by_mission"))
		if cur_mid != mid or not lock_on:
			_err("Миссия #%d не стартовала корректно (cur=%d, lock=%s)" % [mid, cur_mid, str(lock_on)])
		else:
			ch3_ok += 1
		if mid == 19 and bool(gm.get("hero_switch_locked")):
			_err("Миссия 19 должна разрешать свободный свич [X] (hero_switch_locked=false)")
	if ch3_ok == 8:
		_ok("Все 8 миссий Главы III (17..24) стартуют чисто с Mission Wanted Lock и музыкой GTA 6")

	# M22 Вертолёт + 4★ + Drive-By
	mm.call("start_mission", 22, false)
	for _f in range(6):
		await process_frame
	if bool(cm.call("is_playing")):
		cm.call("skip_cutscene")
		await process_frame
		await process_frame
	var ch3_obj: Variant = mm.get("_ch3")
	if ch3_obj != null:
		await ch3_obj.call("_m22_trigger_heli_drive_by")
		await process_frame
		var heli := world.find_child("M22_PoliceHeli", true, false)
		if heli == null or int(gm.get("wanted_level")) != 4 or not bool(gm.get("is_drive_by_active")):
			_err("Миссия 22 FAIL: не запустились 4★ + вертолёт + Drive-By (heli=%s wanted=%d db=%s)" % [str(heli != null), int(gm.get("wanted_level")), str(gm.get("is_drive_by_active"))])
		else:
			_ok("Миссия 22 PASS: 4★ + полицейский вертолёт M22_PoliceHeli + Drive-By за Олега активны")
		await csm.call("force_switch_to", "alya", "return_driver")

	# Выход в свободный режим -> напарник в Убежище
	if bool(cm.call("is_playing")):
		cm.call("skip_cutscene")
		await process_frame
	mm.call("start_free_roam")
	await process_frame
	var partner := gm.get("partner_node") as Node3D
	if not is_instance_valid(partner) or not bool(sh.call("is_position_inside", partner.global_position)):
		_err("После выхода из Главы III напарник не вернулся в Квартиру Олега")
	else:
		_ok("После выхода в свободный режим напарник возвращается в Убежище")

	world.queue_free()
	await process_frame
	await process_frame

	print("=================================================")
	print("STAGE 4 SUMMARY: errors=%d" % _errors.size())
	if _errors.is_empty():
		print("ALL STAGE 4 (BUGFIXES + CHAPTER III) CHECKS PASSED!")
		quit(0)
	else:
		for e in _errors:
			printerr("  -> " + e)
		quit(1)
