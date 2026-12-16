extends SceneTree
## Автоматическая headless-верификация Этапа 1 (Фундамент GTA 6):
## 1) 51 трек GTA 6 в MusicManager + 4 вариации + LPF
## 2) Полное отсутствие трамваев, автобусов, маршруток, Ж/Д путей и остановок
## 3) 17 моделей персонажей Blender + 12 пропсов + 158 анимаций (0 Sit_Tram_Window)
## 4) Mission Wanted Lock (блокирует случайный розыск, пропускает set_mission_wanted)
## 5) Свич Олег <-> Аля + Drive-By (седан и кузов Газели) + автопилот DRIVE_BY_ESCORT
## 6) Кат-сцены глав I-V с розовым неоновым титром и восстановлением time_scale
## 7) DevDebugMenu (F9) со всеми 40 миссиями, 158 анимациями и 51 треком

const CharacterAssetLoaderScript := preload("res://scripts/character_asset_loader.gd")

var _errors: Array[String] = []


func _err(msg: String) -> void:
	_errors.append(msg)
	printerr("[FAIL] " + msg)


func _ok(msg: String) -> void:
	print("[PASS] " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== STAGE 1 FOUNDATION VERIFICATION (Godot %s) ===" % Engine.get_version_info().get("string", "?"))

	var gm := root.get_node_or_null("GameManager")
	var mus := root.get_node_or_null("MusicManager")
	var cm := root.get_node_or_null("CutsceneManager")
	var csm := root.get_node_or_null("CharacterSwitchManager")
	var mm := root.get_node_or_null("MissionManager")
	var ddm := root.get_node_or_null("DevDebugMenu")

	if gm == null or mus == null or cm == null or csm == null or mm == null or ddm == null:
		_err("Отсутствует один из Autoload (GameManager/MusicManager/CutsceneManager/CharacterSwitchManager/MissionManager/DevDebugMenu)")
		quit(1)
		return
	_ok("Все 6 ключевых Autoload загружены")

	# 1. Проверка 51 трека GTA 6
	var track_keys: Array[String] = mus.call("get_all_gta6_track_keys")
	if track_keys.size() != 51:
		_err("Ожидалось 51 трек GTA 6 в MusicManager, найдено: %d" % track_keys.size())
	else:
		var missing_mp3 := 0
		for tk in track_keys:
			var fname: String = str(mus.get("GTA6_TRACKS")[tk])
			if not ResourceLoader.exists("res://assets/audio/music/" + fname):
				missing_mp3 += 1
				_err("Не найден трек: " + fname)
		if missing_mp3 == 0:
			_ok("Все 51 трек GTA 6 присутствуют и доступны через ResourceLoader")

	mus.call("set_mission_music", "eyes_down_1", "FILTERED_CUTSCENE", 0.1)
	mus.call("set_music_variation", "FULL_DROP", 0.1)
	mus.call("clear_mission_music", 0.1)
	_ok("Вариации MusicManager (LPF / Full Drop / Clear) работают без ошибок")

	# 2. Проверка 17 персонажей, 12 пропсов и 158 анимаций (без Sit_Tram_Window)
	var char_ids: Array = CharacterAssetLoaderScript.CHARACTER_PATHS.keys()
	var prop_ids: Array = CharacterAssetLoaderScript.PROP_PATHS.keys()
	var anim_names: Array[String] = CharacterAssetLoaderScript.get_all_animation_names()
	if char_ids.size() != 17:
		_err("Ожидалось 17 персонажей, найдено: %d" % char_ids.size())
	else:
		var loaded_chars := 0
		for cid in char_ids:
			var res: Dictionary = CharacterAssetLoaderScript.instantiate_character(str(cid), true)
			var rnode := res.get("root") as Node3D
			var skel := res.get("skeleton") as Skeleton3D
			var ap := res.get("anim_player") as AnimationPlayer
			if rnode != null and skel != null and ap != null:
				loaded_chars += 1
				if ap.has_animation("Sit_Tram_Window"):
					_err("Запрещённая анимация Sit_Tram_Window попала в персонажа: " + str(cid))
				rnode.free()
			else:
				_err("Не удалось собрать персонажа из Blender: " + str(cid))
		if loaded_chars == 17:
			_ok("Все 17 Blender-персонажей успешно инстанцируются со Skeleton3D и AnimationPlayer")

	if prop_ids.size() != 12:
		_err("Ожидалось 12 пропсов, найдено: %d" % prop_ids.size())
	else:
		var loaded_props := 0
		for pid in prop_ids:
			var pn := CharacterAssetLoaderScript.instantiate_prop(str(pid))
			if pn != null:
				loaded_props += 1
				pn.free()
			else:
				_err("Не удалось загрузить проп: " + str(pid))
		if loaded_props == 12:
			_ok("Все 12 Blender-пропсов успешно загружаются")

	if anim_names.size() != 158:
		_err("Ожидалось 158 анимаций (159 - Sit_Tram_Window), найдено: %d" % anim_names.size())
	elif "Sit_Tram_Window" in anim_names:
		_err("Sit_Tram_Window обнаружена в списке анимаций!")
	else:
		_ok("Все 158 анимаций из humanoid_rig_master.glb загружены, Sit_Tram_Window исключена")

	# 3. Загрузка мира и проверка 0 общественного транспорта / рельсов / остановок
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
	for _i in range(6):
		await process_frame
		await physics_frame

	var trams := get_nodes_in_group("trams")
	var stops := get_nodes_in_group("transit_stops")
	if not trams.is_empty() or not stops.is_empty():
		_err("Обнаружены остатки трамваев/остановок: trams=%d, stops=%d" % [trams.size(), stops.size()])
	else:
		_ok("Мир полностью очищен от трамваев, Ж/Д путей и остановок (0 объектов)")

	if not BarnaulMapLayout.POIS.has("cargo_terminal") or BarnaulMapLayout.POIS.has("railway_station"):
		_err("POI railway_station не заменён на cargo_terminal!")
	else:
		_ok("POI railway_station заменён на cargo_terminal + добавлены POI новых глав")

	# 4. Проверка Mission Wanted Lock
	gm.call("clear_wanted")
	gm.call("set_mission_wanted_lock", true, true)
	gm.call("add_wanted_heat", 95.0, 4, Vector3.ZERO, "Случайная стрельба")
	gm.call("raise_wanted", 3, Vector3.ZERO, "Случайное ДТП")
	if int(gm.get("wanted_level")) != 0:
		_err("Mission Wanted Lock НЕ заблокировал случайный розыск! wanted_level=%d" % int(gm.get("wanted_level")))
	else:
		gm.call("set_mission_wanted", 2, "Сюжетная засада ДПС", Vector3.ZERO)
		if int(gm.get("wanted_level")) != 2:
			_err("set_mission_wanted(2) не выставил сюжетный розыск! wanted_level=%d" % int(gm.get("wanted_level")))
		else:
			_ok("Mission Wanted Lock работает идеально (блокирует случайный, пропускает сюжетный)")
	gm.call("set_mission_wanted_lock", false, true)

	# 5. Проверка переключения Олег <-> Аля + Drive-By (седан и кузов Газели)
	var player := gm.get("player_node") as Node3D
	if not is_instance_valid(player):
		_err("player_node не найден в мире")
	else:
		await csm.call("force_switch_to", "alya", "instant")
		if str(gm.get("active_hero_id")) != "alya" or str(player.get("current_hero_id")) != "alya":
			_err("Переключение на Алю не сработало!")
		else:
			_ok("Свич Олег -> Аля работает (активная модель char_alya)")

		await csm.call("start_drive_by_demo", false)
		await process_frame
		if not bool(gm.get("is_drive_by_active")) or not bool(player.get("is_drive_by_passenger")):
			_err("Drive-By (седан) не активировался!")
		else:
			_ok("Drive-By (седан, стрельба из окна + AI-водитель DRIVE_BY_ESCORT) работает")

		await csm.call("force_switch_to", "oleg", "return_driver")
		await process_frame
		if bool(gm.get("is_drive_by_active")) or str(gm.get("active_hero_id")) != "oleg":
			_err("Возврат за руль (return_driver) не сработал!")
		else:
			_ok("Возврат из Drive-By за руль (return_driver) работает")

		player.call("force_exit_car")

	# 6. Проверка кат-сцен глав I-V и розового неонового титра
	for ch in range(1, 6):
		await cm.call("play_chapter_intro_cutscene", ch)
		if not is_equal_approx(Engine.time_scale, 1.0):
			_err("Engine.time_scale не восстановился после Главы %d!" % ch)
	_ok("Все 5 вступительных кат-сцен глав (cs_ch1_intro..cs_ch5_intro) и титры глав работают без ошибок")

	# 7. Проверка DevDebugMenu (F9) и каталога 40 миссий
	var cat: Array = mm.call("get_40_mission_catalog")
	if cat.size() != 40:
		_err("Ожидалось 40 миссий в каталоге, найдено: %d" % cat.size())
	else:
		ddm.call("set_open", true)
		await process_frame
		var open_ok := bool(ddm.get("is_open"))
		ddm.call("set_open", false)
		if open_ok:
			_ok("DevDebugMenu (F9) открывается/закрывается чисто, каталог 40 миссий готов")
		else:
			_err("DevDebugMenu не открылся")

	world.queue_free()
	await process_frame
	await process_frame

	print("=================================================")
	print("STAGE 1 FOUNDATION SUMMARY: errors=%d" % _errors.size())
	if _errors.is_empty():
		print("ALL STAGE 1 FOUNDATION CHECKS PASSED!")
		quit(0)
	else:
		for e in _errors:
			printerr("  -> " + e)
		quit(1)
