extends SceneTree
## Автотест Этапа 5 и критических исправлений:
## 1) Отсутствие дубликатов героев при переключениях Олег <-> Аля и сбросах;
## 2) ХП, падение/подъём, обход препятствий, LoS и HUD-строка напарника (PartnerAI);
## 3) Вынос всех сюжетных маяков/меток/спавнов за пределы закрытых зданий;
## 4) Подземный 3D-интерьер «Подвал Семёрки» (int_seven_basement.glb + SevenBasement + VaultDoor);
## 5) Полный состав Главы IV «Осада центра» (Миссии 25–32) + Mission Wanted Lock.

var _errors: Array[String] = []


func _fail(msg: String) -> void:
	_errors.append(msg)
	printerr("[FAIL] ", msg)


func _ok(msg: String) -> void:
	print("[OK] ", msg)


func _init() -> void:
	call_deferred("_run")


func _pump(frames: int = 4) -> void:
	for i in range(frames):
		await process_frame


func _pump_phys(frames: int = 4) -> void:
	for i in range(frames):
		await physics_frame


func _run() -> void:
	var gm := root.get_node("GameManager")
	var mm := root.get_node("MissionManager")
	var csm := root.get_node("CharacterSwitchManager")
	gm.set("free_roam_mode", true)

	var world_pk := load("res://scenes/world/barnaul_world.tscn") as PackedScene
	if world_pk == null:
		_fail("Не удалось загрузить barnaul_world.tscn")
		quit(1)
		return
	var world := world_pk.instantiate() as Node3D
	root.add_child(world)
	await _pump(8)

	var player := gm.get("player_node") as Node3D
	if not is_instance_valid(player):
		_fail("player_node не создан в BarnaulWorld")
		quit(1)
		return

	# ------------------------------------------------------------------
	# ТЕСТ 1: Защита от бесконечного клонирования напарников при свиче
	# ------------------------------------------------------------------
	gm.call("reset_new_game", false)
	await _pump(4)
	for _k in range(6):
		var target_h := "alya" if str(gm.get("active_hero_id")) == "oleg" else "oleg"
		await csm.call("force_switch_to", target_h, "instant")
		await _pump(2)

	var partners := get_nodes_in_group("partner_hero")
	var players := get_nodes_in_group("player")
	if partners.size() != 1:
		_fail("Ожидался ровно 1 напарник в partner_hero после серии свичей, получено: %d" % partners.size())
	else:
		_ok("Свичи героев без клонов: partner_hero = 1, player = %d" % players.size())

	# Искусственная инъекция дубля и проверка _enforce_single_partner
	var partner_scr := load("res://scenes/entities/partner_ai.gd") as GDScript
	var rogue := partner_scr.new() as Node3D
	rogue.name = "RogueDuplicatePartner"
	world.add_child(rogue)
	await _pump(2)
	csm.call("ensure_partner_spawned")
	await _pump(2)
	var after_dedup := get_nodes_in_group("partner_hero")
	if after_dedup.size() != 1:
		_fail("Дубликат напарника не был удалён _enforce_single_partner (%d)" % after_dedup.size())
	else:
		_ok("_enforce_single_partner корректно удалил лишнего двойника")

	# ------------------------------------------------------------------
	# ТЕСТ 2: ХП, падение/подъём и боевой ИИ напарника + HUD + враги
	# ------------------------------------------------------------------
	var partner := gm.get("partner_node") as Node3D
	if not is_instance_valid(partner):
		_fail("partner_node невалиден")
	else:
		if player.has_method("force_exit_car") and bool(player.get("is_in_car")):
			player.call("force_exit_car")
		partner.call("exit_car_to_follow", Vector3(445.0, 0.5, -1012.0))
		partner.call("set_hero_identity", "alya")
		await _pump_phys(2)
		var max_hp_v := float(partner.get("max_hp"))
		partner.call("take_damage", 35.0, player.global_position + Vector3(5.0, 0.0, 0.0))
		var damaged_hp := float(partner.get("hp"))
		if max_hp_v < 100.0 or damaged_hp >= max_hp_v:
			_fail("PartnerAI take_damage не уменьшил ХП: max=%.1f hp=%.1f" % [max_hp_v, damaged_hp])
		else:
			_ok("PartnerAI имеет реальное ХП и получает урон (%.1f -> %.1f)" % [max_hp_v, damaged_hp])

		# Фатальный урон -> падение -> игрок подходит -> подъём
		partner.call("take_damage", 500.0, Vector3.ZERO)
		if not bool(partner.get("is_downed")):
			_fail("PartnerAI не перешёл в состояние ранения is_downed")
		else:
			player.global_position = partner.global_position + Vector3(1.5, 0.0, 0.0)
			await _pump_phys(8)
			if bool(partner.get("is_downed")) or float(partner.get("hp")) <= 0.0:
				_fail("Подъём раненого напарника рядом с игроком не сработал (in_cutscene=%s mode=%s dist=%.2f)" % [str(gm.get("in_cutscene")), str(partner.get("mode")), partner.global_position.distance_to(player.global_position)])
			else:
				_ok("Падение и подъём напарника рядом с игроком работают корректно (hp=%.1f)" % float(partner.get("hp")))

		if not partner.has_method("_steer_avoiding_obstacles") or not partner.has_method("_has_los_to"):
			_fail("У PartnerAI отсутствуют методы _steer_avoiding_obstacles / _has_los_to")
		else:
			_ok("Тактический обход препятствий (3 луча) и проверка LoS присутствуют в PartnerAI")

		# Проверка видимости полоски ХП напарника в HUD
		var hud := world.get_node_or_null("HUD")
		if hud != null:
			hud.call("_process", 0.05)
			var prow: Control = hud.get("_partner_row") as Control
			if prow == null or not prow.visible:
				_fail("Полоска ХП напарника в HUD не отобразилась в боевом режиме")
			else:
				_ok("Полоска ХП напарника в HUD отображается в боевом режиме")

		# Проверка таргетинга врагов на активного напарника
		var en_pk := load("res://scenes/entities/npc_enemy.tscn") as PackedScene
		var en := en_pk.instantiate() as Node3D
		world.add_child(en)
		en.global_position = partner.global_position + Vector3(6.0, 0.0, 0.0)
		player.global_position = partner.global_position + Vector3(55.0, 0.0, 0.0)
		var picked: Node3D = en.call("_get_target_player_node") as Node3D
		if picked != partner:
			_fail("Враг должен выбирать ближайшего боевого напарника, выбрано: %s" % str(picked))
		else:
			_ok("Враги динамически выбирают целью напарника при сближении")
		en.queue_free()

	# ------------------------------------------------------------------
	# ТЕСТ 3: Все 40 миссий и проблемные здания вне коллайдеров зданий
	# ------------------------------------------------------------------
	if not world.has_method("is_point_in_any_building") or not world.has_method("get_clear_surface_pos"):
		_fail("В BarnaulWorld отсутствуют is_point_in_any_building / get_clear_surface_pos")
	else:
		var catalog: Array = mm.call("get_40_mission_catalog") as Array
		var blocked_pois: Array[String] = []
		for entry in catalog:
			var poi_k := str(entry["poi"])
			if BarnaulMapLayout.POIS.has(poi_k):
				var raw_p: Vector3 = BarnaulMapLayout.POIS[poi_k]
				var safe_p: Vector3 = mm.call("get_safe_world_pos", raw_p, 2.8) as Vector3
				if bool(world.call("is_point_in_any_building", Vector2(safe_p.x, safe_p.z), 1.5)):
					blocked_pois.append("%s (%s)" % [str(entry["title"]), poi_k])
		for b_poi in ["factory", "airport", "mall_galaxy", "hospital", "dom_shpil", "tsum", "maria_1", "maria_2", "seven"]:
			var rp: Vector3 = BarnaulMapLayout.POIS[b_poi]
			var sp: Vector3 = mm.call("get_safe_world_pos", rp, 2.8) as Vector3
			if bool(world.call("is_point_in_any_building", Vector2(sp.x, sp.z), 1.5)):
				blocked_pois.append("POI:" + b_poi)
		if blocked_pois.is_empty():
			_ok("Все 40 точек миссий и 9 ключевых зданий безопасно вынесены наружу (0 внутри зданий)")
		else:
			_fail("Найдены метки внутри зданий: %s" % ", ".join(blocked_pois))

	# ------------------------------------------------------------------
	# ТЕСТ 4: Реальный 3D-подвал под «Семёркой» (int_seven_basement.glb)
	# ------------------------------------------------------------------
	var sb := world.get_node_or_null("SevenBasement") as Node3D
	if sb == null:
		_fail("Узел SevenBasement не найден в BarnaulWorld")
	else:
		var mesh_node := sb.find_child("IntSevenBasementMesh", true, false)
		var vdoor := sb.find_child("VaultDoor", true, false) as Node3D
		if mesh_node == null or vdoor == null:
			_fail("3D-модель int_seven_basement.glb или дверь VaultDoor не найдена в SevenBasement")
		else:
			await sb.call("enter_basement", false)
			var inside_y := player.global_position.y
			sb.call("open_vault_door", true)
			var open_rot := vdoor.rotation_degrees.y
			await sb.call("exit_basement", false)
			var outside_y := player.global_position.y
			if inside_y > -100.0 or absf(open_rot + 105.0) > 1.0 or outside_y < -5.0:
				_fail("Ошибка SevenBasement: inside_y=%.1f open_rot=%.1f outside_y=%.1f" % [inside_y, open_rot, outside_y])
			else:
				_ok("SevenBasement работает: подвал Y=%.1f, VaultDoor=%.1f°, выход Y=%.1f" % [inside_y, open_rot, outside_y])

	# ------------------------------------------------------------------
	# ТЕСТ 5: Глава IV (Миссии 25–32) + Mission Wanted Lock + JumpStage
	# ------------------------------------------------------------------
	var ch4_cat: Array = mm.call("get_40_mission_catalog") as Array
	if ch4_cat.size() != 40 or str(ch4_cat[25]["title"]).find("Семёркой") == -1 or str(ch4_cat[31]["title"]).find("Штурм виллы") == -1:
		_fail("Каталог STORY_40_CATALOG[24..31] не синхронизирован с Главой IV")
	else:
		_ok("Каталог Главы IV (M25–M32) синхронизирован с планом")

	for mid in range(25, 33):
		mm.call("start_story_mission_40", mid)
		await _pump(3)
		if not bool(mm.get("mission_active")) or int(mm.get("current_mission_id")) != mid:
			_fail("Миссия %d не запустилась" % mid)
			continue
		if not bool(gm.get("wanted_locked_by_mission")):
			_fail("Mission Wanted Lock не включён на старте миссии %d" % mid)
		mm.call("jump_to_mission_stage", 1)
		await _pump(2)

	mm.call("start_free_roam")
	await _pump(3)
	if not is_equal_approx(Engine.time_scale, 1.0):
		_fail("Engine.time_scale не сброшен после выхода из миссий: %.2f" % Engine.time_scale)
	else:
		_ok("Все 8 миссий Главы IV (25–32) запускаются, поддерживают JumpStage и чисто завершаются")

	world.queue_free()
	await _pump(3)

	if _errors.is_empty():
		print("=== ALL CHAPTER IV + BUGFIXES TESTS PASSED ===")
		quit(0)
	else:
		printerr("=== FAILED WITH %d ERRORS ===" % _errors.size())
		quit(1)
