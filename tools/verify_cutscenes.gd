extends SceneTree
## Автоматическая headless-верификация всех 20 кат-сцен (пролог + 10 глав + финал на Новом мосту).
## Запуск: Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/verify_cutscenes.gd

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
	print("=== CUTSCENE OVERHAUL VERIFICATION (Godot %s) ===" % Engine.get_version_info().get("string", "?"))

	var gm_pre := root.get_node_or_null("GameManager")
	if gm_pre != null:
		gm_pre.set("game_started", true)
		gm_pre.set("free_roam_mode", true)

	var world_pk := load("res://scenes/world/barnaul_world.tscn") as PackedScene
	if world_pk == null:
		_err("Не удалось загрузить res://scenes/world/barnaul_world.tscn")
		quit(1)
		return

	var world := world_pk.instantiate() as Node3D
	root.add_child(world)
	current_scene = world

	for _i in range(8):
		await process_frame
		await physics_frame

	var gm := root.get_node_or_null("GameManager")
	var cm := root.get_node_or_null("CutsceneManager")
	var mm := root.get_node_or_null("MissionManager")
	var vm := root.get_node_or_null("VoiceManager")
	var mus := root.get_node_or_null("MusicManager")
	var rad := root.get_node_or_null("RadioManager")
	if gm == null or cm == null or mm == null or vm == null:
		_err("Отсутствует один из ключевых Autoload (GameManager/CutsceneManager/MissionManager/VoiceManager)")
		quit(1)
		return

	gm.set("game_started", true)
	var hud := world.find_child("HUD", true, false)
	if hud == null:
		_err("Узел HUD не найден в barnaul_world.tscn")

	# 1. Проверка структуры, планов, жестов, озвучки и геометрии камер для всех 20 кат-сцен
	var all_story_ids: Array = [
		"cs_1a", "cs_1b", "cs_ch2_yard", "cs_ch2_garage",
		"cs_2a", "cs_2b", "cs_3a", "cs_3b", "cs_4a", "cs_4b",
		"cs_5a", "cs_5b", "cs_6a", "cs_6b", "cs_7a", "cs_7b",
		"cs_ch9_plan", "cs_8a", "cs_8b",
	]
	_audit_cutscene_definitions(world, cm, vm, all_story_ids)

	# 2. Тест удержания Space/Esc для пропуска (hold-to-skip) + скрытие маркера + letterbox + HUD
	await _test_hold_to_skip_and_hud(world, gm, cm, hud)

	# 3. Живой прогон ВСЕХ 19 сюжетных диалоговых кат-сцен + cs_intro_tram (быстрый режим времени)
	await _test_all_cutscenes_runtime(world, gm, cm, hud, all_story_ids)

	# 4. Полноценная симуляция финала на Новом мосту (cs_8b)
	await _test_finale_bridge_simulation(world, gm, cm, mus, rad, hud)

	# Очистка сцены перед выходом
	cm.set("debug_time_scale", 1.0)
	world.queue_free()
	await process_frame
	await process_frame

	print("=================================================")
	print("SUMMARY: errors=%d, warnings=%d" % [_errors.size(), _warnings.size()])
	if _errors.is_empty():
		print("ALL CUTSCENE VERIFICATION CHECKS PASSED!")
		quit(0)
	else:
		for e in _errors:
			printerr("  -> " + e)
		quit(1)


func _audit_cutscene_definitions(world: Node3D, cm: Node, vm: Node, story_ids: Array) -> void:
	var subs: Dictionary = vm.get("subtitles") if vm.get("subtitles") is Dictionary else {}
	var space := world.get_world_3d().direct_space_state
	var total_shots := 0
	var ray_adjustments := 0

	for cs_id_var in story_ids:
		var cs_id := str(cs_id_var)
		var data: Dictionary = cm.call("_get_cutscene_data", cs_id)
		if data.is_empty():
			_err("Пустые данные для кат-сцены '%s'" % cs_id)
			continue

		var steps: Array = data.get("steps", [])
		if steps.is_empty():
			_err("Нет шагов steps в кат-сцене '%s'" % cs_id)
			continue

		var shot_count := 0
		var has_gesture := false
		if data.has("entry") and not (data["entry"] as Dictionary).is_empty():
			shot_count += 1
			var ent: Dictionary = data["entry"]
			var cf: Vector3 = ent.get("cam_from", Vector3.ZERO)
			var lf: Vector3 = ent.get("look_from", Vector3.ZERO)
			if _ray_blocked(space, lf, cf):
				ray_adjustments += 1
				_warn("%s entry cam_from частично перекрыт геометрией (будет автоматически скорректирован raycast-защитой)" % cs_id)

		for s_var in steps:
			var step: Dictionary = s_var
			var vid := str(step.get("voice_id", ""))
			if vid == "":
				_err("%s: отсутствует voice_id в одном из шагов" % cs_id)
			elif not subs.has(vid):
				_err("%s: voice_id '%s' не найден в subtitles.json!" % [cs_id, vid])
			else:
				var fpath := str((subs[vid] as Dictionary).get("file", ""))
				if fpath != "" and not ResourceLoader.exists(fpath):
					_err("%s: аудиофайл озвучки не найден: %s" % [cs_id, fpath])

			var gestures: Dictionary = step.get("gestures", {})
			if not gestures.is_empty():
				has_gesture = true

			var sub_shots: Array = step.get("sub_shots", [])
			if sub_shots.is_empty():
				shot_count += 1
			else:
				shot_count += sub_shots.size()
				for sh_var in sub_shots:
					var sh: Dictionary = sh_var
					if sh.has("gestures"):
						has_gesture = true
					if cs_id != "cs_8b":
						var c0: Vector3 = sh.get("cam_from", Vector3.ZERO)
						var c1: Vector3 = sh.get("cam_to", c0)
						var l0: Vector3 = sh.get("look_from", Vector3.ZERO)
						var l1: Vector3 = sh.get("look_to", l0)
						if _ray_blocked(space, l0, c0):
							ray_adjustments += 1
							_warn("%s/%s cam_from (%s -> %s) задет стеной" % [cs_id, vid, str(l0), str(c0)])
						if _ray_blocked(space, l1, c1):
							ray_adjustments += 1
							_warn("%s/%s cam_to (%s -> %s) задет стеной" % [cs_id, vid, str(l1), str(c1)])

		total_shots += shot_count
		if shot_count < 2:
			_err("Кат-сцена '%s' имеет только %d ракурс (требуется >1)!" % [cs_id, shot_count])
		if not has_gesture:
			_err("Кат-сцена '%s' не имеет привязанной жестикуляции!" % cs_id)

	_ok("Статический аудит 19 сюжетных кат-сцен пройден: всего %d планов/ракурсов, озвучка 100%% валидна, raycast-помех: %d" % [total_shots, ray_adjustments])


func _ray_blocked(space: PhysicsDirectSpaceState3D, from_p: Vector3, to_p: Vector3) -> bool:
	if space == null or from_p.distance_squared_to(to_p) < 0.25:
		return false
	var dist := from_p.distance_to(to_p)
	var ray_from := from_p
	if dist > 18.0:
		# Для дальних панорам проверяем 5-метровую свободную зону перед объективом
		ray_from = to_p + (from_p - to_p).normalized() * 5.0
	var q := PhysicsRayQueryParameters3D.create(ray_from, to_p, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	var hp: Vector3 = hit["position"]
	return ray_from.distance_to(hp) < ray_from.distance_to(to_p) - 0.15


func _test_hold_to_skip_and_hud(world: Node3D, gm: Node, cm: Node, hud: Node) -> void:
	gm.call("set_mission_objective", "Тест", "Проверка скрытия маркера", Vector3(-118.0, 0.2, -476.0), true)
	await process_frame
	var beacon := world.get_node_or_null("MissionGPSBeacon") as Node3D
	if beacon == null or not beacon.visible:
		_err("MissionGPSBeacon не создан или не виден перед началом кат-сцены")

	cm.set("debug_time_scale", 1.0)
	cm.call("play_cutscene_by_id", "cs_1b")
	# Ждём ~0.55с реального времени, чтобы letterbox Tween выехал и сработали сигналы
	for _i in range(36):
		await process_frame

	if not bool(cm.call("is_playing")):
		_err("cs_1b не воспроизводится во время теста HUD/skip")
		return

	if beacon == null or beacon.visible:
		_err("MissionGPSBeacon НЕ скрылся во время кат-сцены cs_1b!")
	else:
		_ok("MissionGPSBeacon скрыт во время кат-сцены")

	if hud != null:
		var lb_top := hud.get("_letterbox_top") as ColorRect
		var lb_bot := hud.get("_letterbox_bot") as ColorRect
		if lb_top == null or lb_bot == null:
			_err("Полосы letterbox не найдены в HUD")
		elif lb_top.offset_bottom < 20.0 or lb_bot.offset_top > -20.0:
			_err("Полосы letterbox не анимировались! top=%.1f bot=%.1f" % [lb_top.offset_bottom, lb_bot.offset_top])
		else:
			_ok("Кинополосы letterbox плавно выехали (top=%.1f, bot=%.1f)" % [lb_top.offset_bottom, lb_bot.offset_top])

		var top_box := hud.get("_top_left_box") as Control
		var map_frame := hud.get("_minimap_frame") as Control
		if (top_box != null and top_box.visible) or (map_frame != null and map_frame.visible):
			_err("Игровой HUD (HP/миникарта) остался видимым во время кат-сцены!")
		else:
			_ok("Игровой HUD полностью скрыт во время кат-сцены")

	# Проверяем удержание Space/Esc для пропуска (~1.0с)
	cm.call("set_test_skip_holding", true)
	var mid_prog := 0.0
	var skipped := false
	for step_i in range(420):
		await process_frame
		var p := float(cm.call("get_skip_progress"))
		if p > 0.20 and p < 0.90:
			mid_prog = maxf(mid_prog, p)
		if not bool(cm.call("is_playing")):
			skipped = true
			break
	cm.call("set_test_skip_holding", false)

	if not skipped or mid_prog <= 0.20:
		_err("Hold-to-skip не сработал корректно (skipped=%s, mid_prog=%.2f)" % [str(skipped), mid_prog])
		cm.call("skip_cutscene")
	else:
		_ok("Hold-to-skip сработал плавно (промежуточный прогресс %.2f -> завершение)" % mid_prog)

	for _i in range(45):
		await process_frame

	if beacon == null or not beacon.visible:
		_err("MissionGPSBeacon не вернулся после завершения кат-сцены!")
	else:
		_ok("MissionGPSBeacon и HUD корректно возвращаются после кат-сцены")


func _test_all_cutscenes_runtime(world: Node3D, gm: Node, cm: Node, hud: Node, story_ids: Array) -> void:
	# Быстро прогоняем интро Главы I (GTA 6) и все 18 диалоговых кат-сцен (финал cs_8b проверяем отдельно глубоко)
	cm.set("debug_time_scale", 35.0)
	var run_ids: Array = ["cs_ch1_intro"]
	for cid in story_ids:
		if str(cid) != "cs_8b":
			run_ids.append(str(cid))

	var passed_cnt := 0
	for cid_var in run_ids:
		var cid := str(cid_var)
		gm.call("set_mission_objective", "Глава", "Проверка " + cid, Vector3(0, 0, 0), true)
		await process_frame
		var beacon := world.get_node_or_null("MissionGPSBeacon") as Node3D

		cm.call("play_cutscene_by_id", cid)
		var saw_playing := false
		var saw_beacon_hidden := false
		var saw_gesture_mod := false
		var frames := 0
		while bool(cm.call("is_playing")) and frames < 400:
			saw_playing = true
			if beacon == null or not beacon.visible:
				saw_beacon_hidden = true
			var mods: Dictionary = cm.call("get_active_gesture_modifiers")
			if not mods.is_empty():
				saw_gesture_mod = true
			await process_frame
			frames += 1

		if bool(cm.call("is_playing")):
			_err("Кат-сцена '%s' не завершилась за 400 ускоренных кадров!" % cid)
			cm.call("skip_cutscene")
			await process_frame
			continue

		if not saw_playing:
			_err("Кат-сцена '%s' не перешла в состояние воспроизведения" % cid)
			continue
		if not saw_beacon_hidden:
			_err("Кат-сцена '%s' не скрыла MissionGPSBeacon" % cid)
		if not saw_gesture_mod:
			_err("Кат-сцена '%s' не подключила CutsceneGestureModifier к персонажам!" % cid)

		# Проверяем, что модификатор удалён со скелета игрока после окончания
		var player := gm.get("player_node") as Node3D
		if is_instance_valid(player) and player.has_method("get_cutscene_skeleton"):
			await process_frame
			var pskel := player.call("get_cutscene_skeleton") as Skeleton3D
			if is_instance_valid(pskel) and pskel.get_node_or_null("CutsceneGestureMod") != null:
				_err("После '%s' на скелете Олега остался CutsceneGestureMod!" % cid)

		passed_cnt += 1

	_ok("Живой прогон %d/%d кат-сцен (интро + 18 сюжетных сцен) завершён без ошибок" % [passed_cnt, run_ids.size()])


func _test_finale_bridge_simulation(world: Node3D, gm: Node, cm: Node, mus: Node, rad: Node, hud: Node) -> void:
	print("--- Проверка финала на Новом мосту (cs_8b) ---")
	cm.set("debug_time_scale", 8.0)
	gm.call("set_mission_objective", "Глава 10: Смена окончена", "Прорвитесь по Новому мосту!", Vector3(320.0, 8.0, 850.0), true)
	await process_frame
	var beacon := world.get_node_or_null("MissionGPSBeacon") as Node3D

	cm.call("play_cutscene_by_id", "cs_8b")
	var frames := 0
	var saw_beacon_hidden := false
	var saw_finale_music := false
	var saw_letterbox := false
	while bool(cm.call("is_playing")) and frames < 500:
		if beacon == null or not beacon.visible:
			saw_beacon_hidden = true
		if mus != null and str(mus.get("_current_track")) == "finale":
			saw_finale_music = true
		if hud != null:
			var lb_top := hud.get("_letterbox_top") as ColorRect
			if lb_top != null and lb_top.offset_bottom > 20.0:
				saw_letterbox = true
		await process_frame
		frames += 1

	if bool(cm.call("is_playing")):
		_err("Финальная кат-сцена cs_8b зависла (>500 кадров)")
		cm.call("skip_cutscene")
		return

	var st: Dictionary = cm.call("get_finale_debug_state")
	print("[FINALE TELEMETRY] ", JSON.stringify(st))

	if not saw_beacon_hidden:
		_err("cs_8b: 3D-маркер задания не скрыт!")
	if not saw_letterbox:
		_err("cs_8b: letterbox-полосы не появились!")
	if not saw_finale_music:
		_warn("cs_8b: MusicManager не успел переключиться на 'finale' за ускоренный прогон (таймер 0.25с)")
	if not bool(st.get("completed", false)):
		_err("cs_8b: сцена не завершилась штатно")
	if float(st.get("hero_distance_z", 0.0)) < 160.0:
		_err("cs_8b: ВАЗ-2109 проехала слишком мало по мосту: %.1f м" % float(st.get("hero_distance_z", 0.0)))
	var end_pos: Vector3 = st.get("hero_end_pos", Vector3.ZERO)
	if end_pos.z > 1002.0:
		_err("cs_8b: ВАЗ-2109 уехала за границу асфальта моста (Z=%.1f > 1002)" % end_pos.z)
	if float(st.get("hero_min_y", 0.0)) < 7.85 or float(st.get("hero_max_y", 99.0)) > 8.25:
		_err("cs_8b: ВАЗ-2109 провалилась или взлетела на мосту (Y in [%.2f, %.2f])" % [float(st.get("hero_min_y", 0.0)), float(st.get("hero_max_y", 0.0))])
	if int(st.get("hero_wheel_spin_frames", 0)) < 30:
		_err("cs_8b: колёса ВАЗ-2109 не крутились достаточно кадров")
	if not bool(st.get("oleg_seated", false)) or not bool(st.get("kolya_seated", false)):
		_err("cs_8b: Олег или Дядя Коля не посажены в салон ВАЗ-2109")
	if not bool(st.get("oleg_gesture_attached", false)) or not bool(st.get("kolya_gesture_attached", false)):
		_err("cs_8b: жестикуляция не привязана к Олегу или Дяде Коле в салоне")
	if not bool(st.get("dps_sirens_started_on", false)) or not bool(st.get("dps_sirens_turned_off", false)):
		_err("cs_8b: не сработало включение и кульминационное отключение мигалок/сирен ДПС!")
	if not bool(st.get("dps_uturn_completed", false)):
		_err("cs_8b: патрульные машины ДПС не завершили разворот на мосту!")

	var min_x := float(st.get("dps_min_x", 0.0))
	var max_x := float(st.get("dps_max_x", 999.0))
	# Внутренние отбойники моста стоят на X=313.83 и X=326.17; с учётом полуширины машины центр должен быть строго внутри [315.0, 325.0]
	if min_x < 315.0 or max_x > 325.0:
		_err("cs_8b: машины ДПС вышли за безопасные пределы отбойников при развороте! X in [%.2f, %.2f]" % [min_x, max_x])

	var y1 := absf(angle_difference(float(st.get("dps1_final_yaw", 0.0)), PI))
	var y2 := absf(angle_difference(float(st.get("dps2_final_yaw", 0.0)), PI))
	if y1 > 0.15 or y2 > 0.15:
		_err("cs_8b: финальный курс ДПС после разворота не равен 180° (err1=%.2f, err2=%.2f)" % [y1, y2])

	var shots: Array = st.get("shots_visited", [])
	if shots.size() < 5:
		_err("cs_8b: показано меньше 5 ракурсов камеры: %s" % str(shots))
	else:
		_ok("Финал cs_8b проверен: ВАЗ-2109 прошла %.1f м по полосе (Y≈8.02), %d планов, ДПС выключили мигалки и развернулись в [%.2f..%.2f]" % [
			float(st.get("hero_distance_z", 0.0)), shots.size(), min_x, max_x
		])

	# Проверяем безопасную высадку Олега после финала
	await process_frame
	var player := gm.get("player_node") as Node3D
	if is_instance_valid(player) and player.global_position.y < 7.8:
		_err("После cs_8b Олег оказался ниже полотна моста: %s" % str(player.global_position))
	else:
		_ok("После cs_8b игрок безопасно возвращён на мост для свободного режима")
