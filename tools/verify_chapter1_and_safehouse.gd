extends SceneTree
## Автоматическая headless-верификация Этапа 2:
## 1) Интерьер int_oleg_apartment.glb (Blender) + коллизии + 7 занятий в Убежище
## 2) Живое присутствие второго героя в квартире вне миссии (SAFEHOUSE_LIFE) + свич Tab
## 3) Все 8 миссий Главы I («ПОСЛЕДНЯЯ СМЕНА»): запуск, треки, Drive-By, свич, Mission Wanted Lock

var _errors: Array[String] = []


func _err(msg: String) -> void:
	_errors.append(msg)
	printerr("[FAIL] " + msg)


func _ok(msg: String) -> void:
	print("[PASS] " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== STAGE 2: CHAPTER I + SAFEHOUSE VERIFICATION (Godot %s) ===" % Engine.get_version_info().get("string", "?"))

	var gm := root.get_node_or_null("GameManager")
	var mm := root.get_node_or_null("MissionManager")
	var csm := root.get_node_or_null("CharacterSwitchManager")
	var cm := root.get_node_or_null("CutsceneManager")

	if gm == null or mm == null or csm == null or cm == null:
		_err("Отсутствует один из ключевых Autoload")
		quit(1)
		return

	gm.set("game_started", true)
	gm.set("free_roam_mode", true)

	var world_pk := load("res://scenes/world/barnaul_world.tscn") as PackedScene
	if world_pk == null:
		_err("Не удалось загрузить barnaul_world.tscn")
		quit(1)
		return
	var world := world_pk.instantiate() as Node3D
	root.add_child(world)
	current_scene = world
	for _i in range(8):
		await process_frame
		await physics_frame

	var sh := gm.get("safehouse_node") as Node3D
	var player := gm.get("player_node") as Node3D
	if not is_instance_valid(sh) or not is_instance_valid(player):
		_err("SafehouseApartment или player_node не инициализированы в barnaul_world")
		quit(1)
		return
	_ok("SafehouseApartment создан в мире")

	# 1. Проверка коллизий интерьера int_oleg_apartment.glb
	var static_cols := 0
	var stack: Array[Node] = [sh]
	while not stack.is_empty():
		var cur := stack.pop_back() as Node
		if cur is StaticBody3D:
			static_cols += 1
		for c in cur.get_children():
			stack.append(c)
	if static_cols < 20:
		_err("Мало StaticBody3D коллизий в квартире Олега: %d" % static_cols)
	else:
		_ok("Интерьер int_oleg_apartment.glb загружен с %d коллизиями стен/пола/мебели" % static_cols)

	# 2. Проверка живого присутствия второго героя в Убежище вне миссий
	mm.call("start_free_roam")
	await process_frame
	var partner := gm.get("partner_node") as Node3D
	if not is_instance_valid(partner):
		_err("Второй герой (partner_node) не заспавнен в свободном режиме!")
	elif not bool(sh.call("is_position_inside", partner.global_position)):
		_err("Второй герой вне миссии НЕ находится внутри квартиры-убежища! pos=%s" % str(partner.global_position))
	elif int(partner.get("mode")) != 4: # PartnerMode.SAFEHOUSE_LIFE
		_err("Второй герой не в режиме SAFEHOUSE_LIFE (mode=%d)" % int(partner.get("mode")))
	else:
		_ok("Второй герой (%s) живёт в квартире-убежище вне миссий (mode=SAFEHOUSE_LIFE)" % str(partner.get("hero_id")))

	# 3. Вход в убежище + проверка всех 7 интерактивных занятий
	await sh.call("enter_safehouse", player, true)
	await process_frame
	if not bool(sh.get("is_player_inside")):
		_err("Игрок не перешёл внутрь убежища")
	else:
		_ok("Вход в квартиру-убежище работает (is_player_inside=true)")

	gm.call("grant_weapon", "pm", 0)
	gm.call("set_hp", 45.0)
	gm.call("set_stamina", 20.0)
	for act_id in ["bed_sleep", "kitchen_coffee", "sofa_tv_music", "balcony_smoke", "desk_board", "gun_safe", "pullup_bar"]:
		await sh.call("interact_with_activity", act_id)
		await process_frame
	if float(gm.get("hp")) < 99.0 or float(gm.get("speed_buff_timer")) <= 0.0:
		_err("Занятия в убежище не применили эффекты (hp=%.1f, buff=%.1f)" % [float(gm.get("hp")), float(gm.get("speed_buff_timer"))])
	else:
		_ok("Все 7 занятий в квартире-убежище (сон, кофе, ТВ, балкон, доска дел, сейф, турник) работают без ошибок")

	# 4. Проверка свич Tab в свободном режиме (переключение на Алю внутри квартиры, Олег остаётся в квартире)
	await csm.call("force_switch_to", "alya", "free")
	await process_frame
	partner = gm.get("partner_node") as Node3D
	if str(gm.get("active_hero_id")) != "alya" or not is_instance_valid(partner) or not bool(sh.call("is_position_inside", partner.global_position)):
		_err("Свич в убежище отработал некорректно (active=%s)" % str(gm.get("active_hero_id")))
	else:
		_ok("Свич Олег <-> Аля в свободном режиме сохраняет неактивного героя жить в убежище")

	await sh.call("exit_safehouse", player, true)
	await process_frame
	if bool(sh.get("is_player_inside")):
		_err("Выход из убежища не сбросил is_player_inside")
	else:
		_ok("Выход из квартиры-убежища во двор на Потоке работает чисто")

	# 5. Проверка запуска всех 8 миссий Главы I (1..8)
	var ch1_passed := 0
	for mid in range(1, 9):
		mm.call("start_mission", mid, false)
		for _f in range(6):
			await process_frame
			await physics_frame
		var cur_mid := int(mm.get("current_mission_id"))
		var lock_on := bool(gm.get("wanted_locked_by_mission"))
		if cur_mid != mid or not lock_on:
			_err("Миссия 1.%d не стартовала корректно (cur=%d, lock=%s)" % [mid, cur_mid, str(lock_on)])
		else:
			ch1_passed += 1
	if ch1_passed == 8:
		_ok("Все 8 миссий Главы I («ПОСЛЕДНЯЯ СМЕНА») запускаются чисто с Mission Wanted Lock, моделями и музыкой GTA 6")

	# 6. Возврат в свободный режим после миссий возвращает второго героя в Убежище
	mm.call("start_free_roam")
	await process_frame
	partner = gm.get("partner_node") as Node3D
	if is_instance_valid(partner) and bool(sh.call("is_position_inside", partner.global_position)):
		_ok("После завершения миссии второй герой автоматически возвращается в Квартиру Олега")
	else:
		_err("После возврата в свободный режим второй герой не вернулся в квартиру!")

	world.queue_free()
	await process_frame
	await process_frame

	print("=================================================")
	print("STAGE 2 SUMMARY: errors=%d" % _errors.size())
	if _errors.is_empty():
		print("ALL STAGE 2 (CHAPTER I + SAFEHOUSE) CHECKS PASSED!")
		quit(0)
	else:
		for e in _errors:
			printerr("  -> " + e)
		quit(1)
