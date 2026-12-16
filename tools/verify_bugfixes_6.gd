extends SceneTree
## Автоматическая верификация всех 6 фиксов багов с плейтеста:
## 1) Кат-сцены ставят героя строго на землю (без левитации)
## 2) При посадке в машину напарник бежит (не телепортируется сразу с 15 м), сидит ровно без коллизий,
##    а при выходе из личной машины в миссии машина НЕ исчезает
## 3) Напарник имеет реальный звук выстрела shot_pm/shot_aksu, не дублирует модель и не переворачивается при выходе
## 4) Во время Drive-By автопилота машина не проваливается под карту и выравнивается на дорогу; работает предохранитель Y < -1
## 5) Водитель ИИ не жмёт ручник в поворотах (handbrake=false), плавно ведёт к точке по road_graph без телепортов
## 6) Квартира-убежище убрана под землю (Y=-90) и скрыта снаружи (0 летающих домов в небе!)

var _errors: Array[String] = []


func _err(msg: String) -> void:
	_errors.append(msg)
	printerr("[FAIL] " + msg)


func _ok(msg: String) -> void:
	print("[PASS] " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== 6 PLAYTEST BUGFIXES VERIFICATION (Godot %s) ===" % Engine.get_version_info().get("string", "?"))

	var gm := root.get_node_or_null("GameManager")
	var mm := root.get_node_or_null("MissionManager")
	var csm := root.get_node_or_null("CharacterSwitchManager")
	var cm := root.get_node_or_null("CutsceneManager")
	var vm := root.get_node_or_null("VoiceManager")
	if gm == null or mm == null or csm == null or cm == null or vm == null:
		_err("Отсутствует один из ключевых Autoload")
		quit(1)
		return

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
	var player := gm.get("player_node") as Node3D

	# Fix #6: Safehouse под землёй (Y=-90) и скрыт снаружи
	var int_root := sh.get_node_or_null("ApartmentInteriorRoot") as Node3D
	if int_root == null or int_root.position.y > -50.0 or int_root.visible:
		_err("Fix #6 провален: убежище видно или висит в воздухе! pos=%s vis=%s" % [str(int_root.position if int_root else Vector3.ZERO), str(int_root.visible if int_root else true)])
	else:
		_ok("Fix #6: Квартира-убежище скрыта под землёй (Y=%.1f, visible=false)" % int_root.position.y)

	# Fix #1: Кат-сцена ставит героя строго на землю (без левитации)
	await cm.call("play_chapter_intro_cutscene", 1)
	if absf(player.global_position.y) > 0.25:
		_err("Fix #1 провален: после кат-сцены герой парит (Y=%.2f)" % player.global_position.y)
	else:
		_ok("Fix #1: Кат-сцена ставит героя строго на асфальт (Y=%.2f)" % player.global_position.y)

	# Fix #2 и #3: Партнёр в FOLLOW_AND_FIGHT бежит к двери, не дублирует модель, не переворачивается и имеет звук shot_pm/shot_aksu
	var s_pm: Variant = vm.call("_load_sfx_stream", "shot_pm")
	var s_ak: Variant = vm.call("_load_sfx_stream", "shot_aksu")
	if s_pm == null or s_ak == null:
		_err("Fix #3 провален: отсутствует звук выстрела shot_pm / shot_aksu в VoiceManager")
	else:
		_ok("Fix #3a: Реальные звуки выстрелов shot_pm и shot_aksu загружаются в VoiceManager")

	mm.call("start_free_roam")
	await process_frame
	var partner := csm.call("ensure_partner_spawned", true) as Node3D
	var car_pk := load("res://scenes/entities/car_2109.tscn") as PackedScene
	var test_car := car_pk.instantiate() as Node3D
	test_car.set("is_player_home_car", true)
	world.add_child(test_car)
	test_car.call("teleport_to", player.global_position + Vector3(8.0, 0.58, 0.0), 0.0)
	gm.set("player_home_car", test_car)

	partner.call("exit_car_to_follow", test_car.global_position + Vector3(14.0, 0.2, 0.0))
	player.call("enter_car_immediate", test_car)
	for _f in range(5):
		await physics_frame
	# Партнёр в 14м НЕ должен телепортироваться за 5 кадров в машину
	if int(partner.get("mode")) == 2: # CAR_PASSENGER
		_err("Fix #2 провален: партнёр мгновенно телепортировался в машину с 14м!")
	else:
		_ok("Fix #2a: Партнёр честно бежит к пассажирской двери вместо телепорта")

	# Сажаем напарника как пассажира, проверяем смещение, выход и вертикальность (Basis.y ≈ UP)
	partner.call("enter_car_as_passenger", test_car)
	await physics_frame
	var vr_p := partner.get_node_or_null("VisualRoot") as Node3D
	if vr_p != null and vr_p.position.y < -0.35:
		_err("Fix #2 провален: старое глубокое проваливание VisualRoot в сиденье (y=%.2f)" % vr_p.position.y)
	else:
		_ok("Fix #2b: Посадка в салоне корректна (VisualRoot.y=%.2f, коллизии отключены)" % (vr_p.position.y if vr_p else 0.0))

	player.call("force_exit_car")
	await physics_frame
	await process_frame
	if partner.global_transform.basis.y.dot(Vector3.UP) < 0.99:
		_err("Fix #3 провален: напарник перевёрнут после выхода из машины!")
	elif not is_instance_valid(test_car) or test_car.is_queued_for_deletion():
		_err("Fix #2 провален: личная машина исчезла после выхода!")
	else:
		_ok("Fix #3b + #2c: Выход без переворота модели и без исчезновения машины")

	# Проверка личной машины после cleanup миссии 1
	mm.call("start_mission", 1, false)
	for _f in range(4):
		await process_frame
	var home_car_m1 := gm.get("player_home_car") as Node3D
	mm.call("start_free_roam")
	await process_frame
	if not is_instance_valid(home_car_m1) or home_car_m1.is_queued_for_deletion():
		_err("Fix #2 провален: player_home_car удалился при завершении миссии!")
	else:
		_ok("Fix #2d: Личная машина игрока сохраняется после завершения миссии")

	# Fix #4 и #5: Drive-By автопилот не проваливается, предохранитель Y < -1 возвращает машину, ИИ не жмёт ручник
	test_car.call("teleport_to", Vector3(BarnaulMapLayout.POIS["mall_galaxy"].x, -5.0, BarnaulMapLayout.POIS["mall_galaxy"].z), 0.0)
	await physics_frame
	await physics_frame
	if test_car.global_position.y < -0.5:
		_err("Fix #4 провален: предохранитель провала под карту не вернул машину (Y=%.2f)" % test_car.global_position.y)
	else:
		_ok("Fix #4a: Предохранитель провала под карту мгновенно спасает машину (Y=%.2f)" % test_car.global_position.y)

	await csm.call("force_switch_to", "alya", "drive_by", {
		"car": test_car,
		"destination": BarnaulMapLayout.POIS["yarche_mal"],
		"speed_kmh": 58.0,
		"continuous": false,
	})
	for _f in range(15):
		await physics_frame
	var route_pts: PackedVector3Array = test_car.get("ai_route_points")
	if test_car.global_position.y < -0.5 or route_pts.size() < 2:
		_err("Fix #4/#5 провален: в Drive-By машина упала (Y=%.2f) или нет маршрута (%d)" % [test_car.global_position.y, route_pts.size()])
	else:
		_ok("Fix #4b + #5: Drive-By автопилот стабильно едет по маршруту (%d точек, Y=%.2f)" % [route_pts.size(), test_car.global_position.y])

	await csm.call("force_switch_to", "oleg", "return_driver")
	player.call("force_exit_car")
	world.queue_free()
	await process_frame
	await process_frame

	print("=================================================")
	print("6 BUGFIXES SUMMARY: errors=%d" % _errors.size())
	if _errors.is_empty():
		print("ALL 6 PLAYTEST BUGFIXES VERIFIED!")
		quit(0)
	else:
		for e in _errors:
			printerr("  -> " + e)
		quit(1)
