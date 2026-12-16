class_name Chapter4Missions
extends RefCounted
## Глава IV «ОСАДА ЦЕНТРА» (Миссии 25–32) для «Барнаул: Смена окончена» (стиль GTA 6).
## Реализует слежку на авто (M25), хейст с реальным 3D-подвалом под «Семёркой» и свич-механикой (M26),
## засаду ОМОНа у ЦУМа и ссору героев (M27), стелс в ОП №2 за Алю (M28), бой у Оби (M29),
## оборону рампы «Ленты» (M30), таран кордона на Змеиногорском тракте (M31) и финал на Вилле Силикона (M32).

var _mm: Node = null
var _mission_id: int = 0
var _step: int = 0
var _token: int = 0
var _busy: bool = false

var _entities: Array[Node] = []
var _enemies: Array[Node] = []
var _chaser_cars: Array[CarBase] = []
var _mission_car: CarBase = null
var _target_car: CarBase = null
var _extra_targets: Array[Node3D] = []

var _interact_pos: Vector3 = Vector3.ZERO
var _interact_active: bool = false
var _interact_prompt: String = ""
var _interact_triggered: bool = false

var _suspicion: float = 0.0
var _tail_progress: float = 0.0
var _holdout_timer: float = 0.0
var _wave_idx: int = 0
var _barriers_left: int = 0


func setup(mission_manager: Node) -> void:
	_mm = mission_manager


func is_handling(mission_id: int) -> bool:
	return mission_id >= 25 and mission_id <= 32


func cleanup() -> void:
	_token += 1
	_busy = false
	_interact_active = false
	_interact_triggered = false
	if GameManager.in_cutscene:
		CutsceneManager.skip_cutscene()
	Engine.time_scale = 1.0
	GameManager.set_interaction_prompt("ch4_mission", "", false, 9)
	for e in _entities:
		if is_instance_valid(e):
			e.queue_free()
	_entities.clear()
	_enemies.clear()
	_chaser_cars.clear()
	_extra_targets.clear()
	_mission_car = null
	_target_car = null
	_suspicion = 0.0
	_tail_progress = 0.0
	_holdout_timer = 0.0
	_wave_idx = 0
	_barriers_left = 0

	var sb := _get_seven_basement()
	if sb != null:
		if bool(sb.get("is_player_inside")):
			sb.call("exit_basement", false)
		sb.call("reset_vault_door")


func start_mission(mission_id: int, run_token: int) -> void:
	cleanup()
	_mission_id = mission_id
	_token = run_token
	_step = 0
	_busy = false

	GameManager.set_mission_wanted_lock(true, true)
	GameManager.hero_switch_locked = not (mission_id == 26 or mission_id == 29 or mission_id == 32)
	if is_instance_valid(GameManager.safehouse_node) and bool(GameManager.safehouse_node.get("is_player_inside")):
		GameManager.safehouse_node.call("exit_safehouse", GameManager.player_node, true)

	match mission_id:
		25: _start_m25()
		26: _start_m26()
		27: _start_m27()
		28: _start_m28()
		29: _start_m29()
		30: _start_m30()
		31: _start_m31()
		32: _start_m32()


func jump_stage(stage_idx: int) -> void:
	if GameManager.in_cutscene:
		CutsceneManager.skip_cutscene()
	_busy = false
	match _mission_id:
		25:
			if stage_idx >= 3:
				_m25_outro(BarnaulMapLayout.POIS["tsum"])
			elif stage_idx >= 1 and is_instance_valid(_target_car):
				_tail_progress = 1.0
		26:
			var sb := _get_seven_basement()
			if stage_idx >= 3:
				if sb != null and bool(sb.get("is_player_inside")):
					sb.call("exit_basement", true)
				_m26_outro(BarnaulMapLayout.POIS["yarche_center"])
			elif stage_idx == 2:
				_enemies.clear()
				_step = 5
				_set_interact(BarnaulMapLayout.POIS["seven"] + Vector3(-10.0, 0.0, 12.0), "[E] Отключить магнитный замок хранилища")
				_interact_triggered = true
		27:
			if stage_idx >= 3:
				_m27_outro(BarnaulMapLayout.POIS["old_town_client"])
			elif stage_idx >= 1:
				_enemies.clear()
		28:
			if stage_idx >= 3:
				_m28_outro(BarnaulMapLayout.POIS["oktyabrya"])
			elif stage_idx >= 1 and is_instance_valid(_target_car):
				_place_player_on_foot(_target_car.global_position + Vector3(-2.5, 0.0, 0.0), true)
		29:
			if stage_idx >= 3:
				_m29_outro(BarnaulMapLayout.POIS["riverfront"])
			elif stage_idx >= 1:
				_enemies.clear()
		30:
			if stage_idx >= 3:
				_m30_outro(BarnaulMapLayout.POIS["sto_2"])
			elif stage_idx >= 1:
				_holdout_timer = 0.0
				_enemies.clear()
		31:
			if stage_idx >= 3:
				_m31_outro(BarnaulMapLayout.POIS["sto_2"])
			elif stage_idx >= 1:
				_barriers_left = 0
				_enemies.clear()
		32:
			if stage_idx >= 3:
				_m32_betrayal_and_escape(BarnaulMapLayout.POIS["villa"])
			elif stage_idx >= 1:
				_enemies.clear()


func handle_unhandled_input(event: InputEvent) -> bool:
	if not _interact_active or _busy:
		return false
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		if _player_pos().distance_to(_interact_pos) <= 4.6:
			_interact_triggered = true
			return true
	return false


func process(delta: float) -> void:
	if _busy or _mission_id == 0:
		return
	if _interact_active:
		var dist := _player_pos().distance_to(_interact_pos)
		GameManager.set_interaction_prompt("ch4_mission", _interact_prompt, dist <= 4.6, 9)

	match _mission_id:
		25: _tick_m25(delta)
		26: _tick_m26(delta)
		27: _tick_m27(delta)
		28: _tick_m28(delta)
		29: _tick_m29(delta)
		30: _tick_m30(delta)
		31: _tick_m31(delta)
		32: _tick_m32(delta)


# ==============================================================================
# МИССИЯ 25: «КОФЕ С МАЙОРОМ» [Аля] — Скрытая слежка (Розыск ВЫКЛ)
# ==============================================================================
func _start_m25() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("alya")
	var cafe := _safe_pos(BarnaulMapLayout.POIS["grilnitsa"], 3.0)
	_set_time_weather(15.5, "CLEAR")
	_place_player_on_foot(cafe + Vector3(-3.0, 0.0, 2.0), true)

	await CutsceneManager.play_chapter_intro_cutscene(4)
	if _token != tok:
		return

	await CutsceneManager.play_story_beat(
		"cs_ch4_m25_entry",
		cafe,
		[{"id": "shchukin", "npc_id": "shchukin_suit", "name": "Майор Щукин", "offset": Vector3(1.6, 0.0, -1.2), "anim": "Coffee_Sip_Nod", "prop": "coffee_cup", "bone": "Hand_R"}],
		[
			{"spk": "Щукин", "txt": "По «Семёрке» и ЦУМу работают его инкассаторы. Хрома закрыли, но схема дышит. Надо проследить за фургоном — без стрельбы.", "actor_id": "shchukin"},
			{"spk": "Аля", "txt": "Поняла, товарищ майор. Я сяду ему на хвост — близко не подъеду, не спугну."},
		],
		"Coffee_Sip_Nod", "coffee_cup", "my_only_vice", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return

	_mission_car = _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", cafe + Vector3(-12.0, 0.0, 8.0), BarnaulMapLayout.POIS["tsum"], Color(0.86, 0.24, 0.56))
	_target_car = _spawn_car_on_road("res://scenes/entities/car_gazelle.tscn", cafe + Vector3(18.0, 0.0, -24.0), BarnaulMapLayout.POIS["tsum"], Color(0.14, 0.14, 0.16))
	if is_instance_valid(_target_car):
		_target_car.max_hp = 500.0
		_target_car.hp = 500.0
		_set_car_route(_target_car, BarnaulMapLayout.POIS["tsum"])
	_suspicion = 0.0
	_tail_progress = 0.0
	_busy = false
	_step = 1
	_set_obj("4.1 Кофе с майором", "Сядьте в авто и незаметно проследите за фургоном (дистанция 20–65 м)", _target_car.global_position if is_instance_valid(_target_car) else cafe)


func _tick_m25(delta: float) -> void:
	var tsum := _safe_pos(BarnaulMapLayout.POIS["tsum"], 3.0)
	if _step == 1:
		if not is_instance_valid(_target_car) or _target_car.is_destroyed:
			GameManager.notify("Фургон уничтожен или потерян! Перезапускаем маршрут...")
			_target_car = _spawn_car_on_road("res://scenes/entities/car_gazelle.tscn", _player_pos() + Vector3(0.0, 0.0, -35.0), tsum, Color(0.14, 0.14, 0.16))
			if is_instance_valid(_target_car):
				_set_car_route(_target_car, tsum)
			return
		var tpos := _target_car.global_position
		var dist := _player_pos().distance_to(tpos)
		if dist < 17.0:
			_suspicion = minf(100.0, _suspicion + 22.0 * delta)
		elif dist > 95.0:
			_suspicion = minf(100.0, _suspicion + 10.0 * delta)
		else:
			_suspicion = maxf(0.0, _suspicion - 15.0 * delta)
			_tail_progress = minf(1.0, _tail_progress + delta * 0.045)

		if _suspicion >= 99.0:
			_suspicion = 35.0
			GameManager.notify("Вы чуть не выдали себя! Держите дистанцию 20–65 м")
			_target_car.ai_drive_by_speed_kmh = 40.0
		else:
			_target_car.ai_drive_by_speed_kmh = 50.0

		var dist_to_tsum := tpos.distance_to(tsum)
		var pct := int(clampf(maxf(_tail_progress, 1.0 - dist_to_tsum / 440.0), 0.0, 1.0) * 100.0)
		_set_obj("4.1 Кофе с майором", "Слежка за инкассатором (%d%%) • Подозрение: %d%% (держите 20–65 м)" % [pct, int(_suspicion)], tpos)

		if dist_to_tsum <= 36.0 or _tail_progress >= 1.0:
			_target_car.set_ai_route(PackedVector3Array())
			_target_car.ai_mode = "IDLE"
			var photo_spot := tsum + Vector3(-10.0, 0.0, 14.0)
			_step = 2
			_set_interact(photo_spot, "[E] Припарковаться и сфотографировать вход у ЦУМа")
			_set_obj("4.1 Кофе с майором", "Подъезжайте к обзорной точке у ЦУМа и сделайте снимок [E]", photo_spot)
	elif _step == 2:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			_m25_outro(tsum)


func _m25_outro(tsum: Vector3) -> void:
	var tok := _token
	_busy = true
	MusicManager.set_mission_music("my_only_vice", MusicManager.VAR_DUCKED_DIALOGUE, 0.6)
	await CutsceneManager.play_story_beat(
		"cs_ch4_m25_outro",
		tsum + Vector3(-8.0, 0.0, 12.0),
		[],
		[
			{"spk": "Аля", "txt": "Лица сняла, номера фургона тоже. Щукин получил всё на блюдце — теперь пора брать кассу под «Семёркой» самим.", "player_anim": "Makeup_Spy_Snap"},
		],
		"Makeup_Spy_Snap", "phone", "my_only_vice", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(11000)


# ==============================================================================
# МИССИЯ 26: «ПОДВАЛ ПОД „СЕМЁРКОЙ“» [Олег ↔ Аля] — Подземный 3D-хейст + 3★
# ==============================================================================
func _start_m26() -> void:
	var tok := _token
	_busy = true
	_set_time_weather(22.5, "CLEAR")
	await _ensure_hero("oleg")
	GameManager.hero_switch_locked = false
	var seven := _safe_pos(BarnaulMapLayout.POIS["seven"], 3.0)
	var yarche := _safe_pos(BarnaulMapLayout.POIS["yarche_center"], 3.0)
	_place_player_on_foot(seven + Vector3(-4.0, 0.0, 3.0), true)

	await CutsceneManager.play_story_beat(
		"cs_ch4_m26_entry",
		seven,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.5, 0.0, 0.6), "anim": "Laptop_Hacking_Van", "prop": "laptop", "bone": "Hand_L"}],
		[
			{"spk": "Аля", "txt": "Связь через гарнитуру стабильная. Олег, ты спускаешься в подвал под «Семёркой», я глушу камеры и жду снаружи в фургоне.", "actor_id": "alya"},
			{"spk": "Олег", "txt": "Главное — сними магнитный блок на сервере. Пошёл вниз."},
		],
		"Adjust_Earpiece", "", "eyes_down_4", MusicManager.VAR_FILTERED_CUTSCENE
	)
	if _token != tok:
		return

	_mission_car = _spawn_car_on_road("res://scenes/entities/car_gazelle.tscn", seven + Vector3(-11.0, 0.0, 12.0), yarche, Color(0.16, 0.17, 0.22))
	CharacterSwitchManager.place_partner_for_mission("alya", seven + Vector3(-9.5, 0.0, 10.5), "free")

	var sb := _get_seven_basement()
	if sb != null:
		sb.call("reset_vault_door")
		await sb.call("enter_basement", false)
		if _token != tok:
			return
		# Спавним охрану внутри 3D-подвала под Семёркой!
		var origin: Vector3 = sb.get("BASEMENT_ORIGIN") as Vector3
		for off in [Vector3(-3.0, 0.0, 1.5), Vector3(-1.5, 0.0, -3.5), Vector3(1.5, 0.0, 2.5), Vector3(1.8, 0.0, -4.5)]:
			_spawn_enemy(origin + off, "guard", "pm", 125.0)
		var term_pos := origin + (sb.get("VAULT_CONSOLE_LOCAL") as Vector3)
		_step = 1
		_set_interact(term_pos, "[E] Подключить обход к серверу охраны")
		_set_obj("4.2 Подвал под «Семёркой»", "Зачистите охрану подвала и доберитесь до серверной стойки", term_pos)
	else:
		_step = 3
		_set_obj("4.2 Подвал под «Семёркой»", "Подвал недоступен — прорывайтесь к «Ярче»", yarche)
	_busy = false


func _tick_m26(_delta: float) -> void:
	var sb := _get_seven_basement()
	var origin: Vector3 = (sb.get("BASEMENT_ORIGIN") as Vector3) if sb != null else Vector3(846.0, -125.0, 120.0)
	var seven := _safe_pos(BarnaulMapLayout.POIS["seven"], 3.0)
	var yarche := _safe_pos(BarnaulMapLayout.POIS["yarche_center"], 3.0)

	if _step == 1:
		if _interact_triggered and _alive_enemies() == 0:
			_interact_triggered = false
			_clear_interact()
			_m26_switch_to_alya(seven)
		elif _interact_triggered:
			_interact_triggered = false
			GameManager.notify("Сначала добейте охрану в зале подвала!")
	elif _step == 2:
		# Этап за Алю снаружи фургона: отбиться от 3 патрульных и открыть замок сейфа!
		if _alive_enemies() == 0:
			var van_term := (_mission_car.global_position + Vector3(-2.0, 0.0, 1.5)) if is_instance_valid(_mission_car) else (seven + Vector3(-10.0, 0.0, 12.0))
			_step = 3
			_set_interact(van_term, "[E] Отключить магнитный замок хранилища")
			_set_obj("4.2 Подвал под «Семёркой»", "Отключите магнитный замок хранилища с ноутбука в фургоне [E]", van_term)
	elif _step == 3:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			_m26_back_to_oleg_vault(origin)
	elif _step == 4:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			if sb != null:
				sb.call("open_vault_door", false)
			var vm := _mm.get_node_or_null("/root/VoiceManager")
			if vm != null and vm.has_method("play_sfx"):
				vm.call("play_sfx", "explosion", -2.0)
			GameManager.notify("Дверь хранилища выбита! Забирайте золото и общак!")
			# 3 охранника выбегают изнутри/сбоку
			_spawn_enemy(origin + Vector3(7.5, 0.0, 2.5), "bandit", "aksu", 130.0)
			_spawn_enemy(origin + Vector3(7.5, 0.0, -2.5), "bandit", "pm", 120.0)
			_spawn_enemy(origin + Vector3(9.5, 0.0, 0.0), "omon", "shotgun", 150.0)
			var loot_pos := origin + (sb.get("VAULT_LOOT_LOCAL") as Vector3 if sb != null else Vector3(7.8, 0.0, 0.0))
			_step = 5
			_set_interact(loot_pos, "[E] Забрать золотые слитки и наличные")
			_set_obj("4.2 Подвал под «Семёркой»", "Заберите золото из открытой камеры хранилища [E]", loot_pos)
	elif _step == 5:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			MusicManager.set_mission_music("eyes_down_5", MusicManager.VAR_FULL_DROP, 0.45)
			GameManager.add_money(8500)
			GameManager.notify("Золото в сумке (+8 500 ₽ авансом)! Выходим по лестнице на улицу!")
			var exit_pos := origin + (sb.get("INSIDE_EXIT_DOOR") as Vector3 if sb != null else Vector3(-10.0, 0.0, 5.2))
			_step = 6
			_set_interact(exit_pos, "[E] Выйти с добычей в переулок (3★)")
			_set_obj("4.2 Подвал под «Семёркой»", "Поднимайтесь по лестнице к выходу из подвала [E]", exit_pos)
	elif _step == 6:
		if _interact_triggered or (sb != null and not bool(sb.get("is_player_inside"))):
			_interact_triggered = false
			_clear_interact()
			if sb != null and bool(sb.get("is_player_inside")):
				await sb.call("exit_basement", false)
			CharacterSwitchManager.place_partner_for_mission("alya", seven + Vector3(2.2, 0.2, 2.0), "follow")
			GameManager.set_mission_wanted(3, "Ограбление хранилища «Семёрки»", seven)
			_step = 7
			_set_obj("4.2 Подвал под «Семёркой»", "Уходите в фургоне от 3★ полиции к «Ярче» в Центре!", yarche)
	elif _step == 7:
		if _player_pos().distance_to(yarche) <= 28.0 and (GameManager.wanted_level == 0 or _player_pos().distance_to(yarche) <= 18.0):
			_m26_outro(yarche)


func _m26_switch_to_alya(seven: Vector3) -> void:
	var tok := _token
	_busy = true
	await CharacterSwitchManager.force_switch_to("alya", "instant")
	if _token != tok:
		return
	var van_pos := _mission_car.global_position if is_instance_valid(_mission_car) else (seven + Vector3(-11.0, 0.0, 12.0))
	_place_player_on_foot(van_pos + Vector3(-2.5, 0.0, 0.0), true)
	for off in [Vector3(9.0, 0.0, 5.0), Vector3(-9.0, 0.0, 6.0), Vector3(5.0, 0.0, -8.0)]:
		_spawn_enemy(van_pos + off, "bandit", "pm", 110.0)
	_busy = false
	_step = 2
	_set_obj("4.2 Подвал под «Семёркой»", "Аля: устраните подошедших к фургону боевиков!", van_pos)


func _m26_back_to_oleg_vault(origin: Vector3) -> void:
	var tok := _token
	_busy = true
	await CharacterSwitchManager.force_switch_to("oleg", "instant")
	if _token != tok:
		return
	var sb := _get_seven_basement()
	var player := GameManager.player_node
	if is_instance_valid(player) and sb != null:
		player.global_position = origin + Vector3(-2.0, 0.25, 0.0)
		var ir: Node3D = sb.get("_interior_root") as Node3D
		if is_instance_valid(ir):
			ir.visible = true
	_busy = false
	var door_pos := origin + Vector3(3.4, 0.0, 0.0)
	_step = 4
	_set_interact(door_pos, "[E] Подорвать стальную дверь хранилища")
	_set_obj("4.2 Подвал под «Семёркой»", "Олег: установите заряд на дверь хранилища [E]", door_pos)


func _m26_outro(yarche: Vector3) -> void:
	var tok := _token
	_busy = true
	GameManager.clear_wanted()
	await CutsceneManager.play_story_beat(
		"cs_ch4_m26_outro",
		yarche,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.5, 0.0, -0.8), "anim": "Lean_Out_Joy_Scream"}],
		[
			{"spk": "Аля", "txt": "Мы реально вынесли золотой резерв Силикона из-под самого носа его людей! Барнаул спит, а мы летим по Ленина!", "actor_id": "alya"},
			{"spk": "Олег", "txt": "Не расслабляйся. Щукин просил на встречу с Мариной у ЦУМа — едем проверять.", "player_anim": "Idle_CombatReady"},
		],
		"Idle_CombatReady", "", "eyes_down_5", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(16500)


# ==============================================================================
# МИССИЯ 27: «ЗАКАЗ У ЦУМА» [Олег → Аля] — Засада ОМОНа 4★ и Ссора
# ==============================================================================
func _start_m27() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	var tsum := _safe_pos(BarnaulMapLayout.POIS["tsum"], 3.5)
	_set_time_weather(19.0, "RAIN")
	_place_player_on_foot(tsum + Vector3(0.0, 0.0, 8.0), true)

	await CutsceneManager.play_story_beat(
		"cs_ch4_m27_entry",
		tsum,
		[{"id": "marina", "npc_id": "marina", "name": "Тётя Марина", "offset": Vector3(1.2, 0.0, -1.6), "anim": "Whisper_Urgent_Pass", "prop": "folder_docs", "bone": "Hand_R"},
		 {"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(-1.5, 0.0, -0.4), "anim": "Idle"}],
		[
			{"spk": "Тётя Марина", "txt": "Ребята, уходите быстрее... Сделки не будет, здесь весь отдел полиции и ОМОН!", "actor_id": "marina"},
			{"spk": "Олег", "txt": "Это подстава! Аля, держи периметр — прорываемся!", "player_anim": "Pistol_Cock_Check"},
		],
		"Pistol_Cock_Check", "", "precinct_2", MusicManager.VAR_FULL_DROP
	)
	if _token != tok:
		return

	CharacterSwitchManager.place_partner_for_mission("alya", tsum + Vector3(-2.4, 0.2, 2.0), "follow")
	GameManager.set_mission_wanted(4, "Засада ОМОНа и ОП №2 у ЦУМа", tsum)
	for off in [Vector3(10.0, 0.0, 4.0), Vector3(-10.0, 0.0, 5.0), Vector3(6.0, 0.0, -9.0), Vector3(-7.0, 0.0, -8.0), Vector3(14.0, 0.0, -2.0), Vector3(-14.0, 0.0, -2.0)]:
		_spawn_enemy(tsum + off, "omon" if off.x > 0 else "dps", "aksu" if off.x > 0 else "shotgun", 135.0)
	_busy = false
	_step = 1
	_set_obj("4.3 Заказ у ЦУМа", "Прорвитесь сквозь засаду ОМОНа и ДПС (4★)!", tsum)


func _tick_m27(_delta: float) -> void:
	var tsum := _safe_pos(BarnaulMapLayout.POIS["tsum"], 3.0)
	var alley := _safe_pos(BarnaulMapLayout.POIS["old_town_client"], 3.0)
	if _step == 1:
		var alive := _alive_enemies()
		_set_obj("4.3 Заказ у ЦУМа", "Пробейте кольцо у ЦУМа (осталось бойцов: %d)" % alive, tsum)
		if alive == 0:
			await _ensure_hero("alya")
			_mission_car = _spawn_car_on_road("res://scenes/entities/car_police.tscn", tsum + Vector3(4.0, 0.0, 14.0), alley, Color(0.95, 0.95, 0.98))
			CharacterSwitchManager.place_partner_for_mission("oleg", tsum + Vector3(2.0, 0.2, 12.0), "follow")
			_step = 2
			_set_obj("4.3 Заказ у ЦУМа", "Аля: угоните патрульную машину ДПС и уходите в переулок Старого города!", alley)
	elif _step == 2:
		if _player_pos().distance_to(alley) <= 26.0:
			_m27_outro(alley)


func _m27_outro(alley: Vector3) -> void:
	var tok := _token
	_busy = true
	GameManager.clear_wanted()
	await _ensure_hero("alya")
	await CutsceneManager.play_story_beat(
		"cs_ch4_m27_outro",
		alley,
		[{"id": "oleg", "npc_id": "oleg", "name": "Олег", "offset": Vector3(-1.4, 0.0, -1.2), "anim": "Stand_Shocked_Silence"}],
		[
			{"spk": "Аля", "txt": "Твой майор Щукин нас только что на бойню слил! Если бы не Марина — нас бы в асфальт укатали!", "player_anim": "Argue_Shove_Chest"},
			{"spk": "Олег", "txt": "...Значит, завтра мы сами заглянем к нему в отдел. Без предупреждения.", "actor_id": "oleg"},
		],
		"Storm_Out_Car", "", "wheelchair", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(15000)


# ==============================================================================
# МИССИЯ 28: «СВОЙ СРЕДИ ЧУЖИХ» [Аля] — Стелс в ОП №2 -> 3★ на авто Щукина
# ==============================================================================
func _start_m28() -> void:
	var tok := _token
	_busy = true
	_set_time_weather(23.2, "CLEAR")
	await _ensure_hero("alya")
	var pd := _safe_pos(BarnaulMapLayout.POIS["police_station"], 3.0)
	_place_player_on_foot(pd + Vector3(-26.0, 0.0, 22.0), true)

	await CutsceneManager.play_story_beat(
		"cs_ch4_m28_entry",
		pd + Vector3(-22.0, 0.0, 20.0),
		[],
		[
			{"spk": "Аля", "txt": "Форменная жилетка, кепка пониже. Машина майора Щукина стоит во дворе ОП №2 — забираю диктофон из-под панели и сваливаю.", "player_anim": "Put_On_Vest_Zip"},
		],
		"Walk_Confident_Disguise", "", "security_check", MusicManager.VAR_FILTERED_CUTSCENE
	)
	if _token != tok:
		return

	_target_car = _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", pd + Vector3(8.0, 0.0, -4.0), BarnaulMapLayout.POIS["oktyabrya"], Color(0.08, 0.09, 0.12))
	for off in [Vector3(-6.0, 0.0, 10.0), Vector3(12.0, 0.0, 8.0), Vector3(2.0, 0.0, -10.0)]:
		var cop := _spawn_enemy(pd + off, "dps", "pm", 110.0)
		if is_instance_valid(cop):
			cop.set("aggro_range", 11.5) # Можно тихо обойти со спины!
	_suspicion = 0.0
	_busy = false
	_step = 1
	var cpos := _target_car.global_position if is_instance_valid(_target_car) else pd
	_set_interact(cpos, "[E] Вскрыть машину Щукина и забрать диктофон")
	_set_obj("4.4 Свой среди чужих", "Тихо проберитесь к чёрному седану Щукина во дворе ОП №2 [E]", cpos)


func _tick_m28(delta: float) -> void:
	var oktyabrya := _safe_pos(BarnaulMapLayout.POIS["oktyabrya"], 3.0)
	if _step == 1:
		var cpos := _target_car.global_position if is_instance_valid(_target_car) else _interact_pos
		_interact_pos = cpos
		var spotted := false
		for cop in _enemies:
			if is_instance_valid(cop) and not bool(cop.get("is_dead")):
				if cop.global_position.distance_to(_player_pos()) < 9.5:
					spotted = true
					break
		_suspicion = clampf(_suspicion + (28.0 if spotted else -18.0) * delta, 0.0, 100.0)
		if _suspicion >= 99.0 and GameManager.wanted_level == 0:
			GameManager.set_mission_wanted(3, "Тревога на парковке ОП №2", cpos)
			MusicManager.set_mission_music("precinct_3", MusicManager.VAR_FULL_DROP, 0.5)
		_set_obj("4.4 Свой среди чужих", "Вскройте авто Щукина [E] • Тревога: %d%%" % int(_suspicion), cpos)
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("play_action_anim"):
				GameManager.player_node.call("play_action_anim", "Pick_Car_Lock", 1.2)
			GameManager.set_mission_wanted(3, "Угон машины майора Щукина", cpos)
			MusicManager.set_mission_music("precinct_3", MusicManager.VAR_FULL_DROP, 0.45)
			GameManager.notify("Диктофон у вас! Уходите на машине Щукина к пл. Октября!")
			_step = 2
			_set_obj("4.4 Свой среди чужих", "Вылетайте с парковки ОП №2 к площади Октября (3★)!", oktyabrya)
	elif _step == 2:
		if _player_pos().distance_to(oktyabrya) <= 32.0:
			_m28_outro(oktyabrya)


func _m28_outro(oktyabrya: Vector3) -> void:
	var tok := _token
	_busy = true
	GameManager.clear_wanted()
	await CutsceneManager.play_story_beat(
		"cs_ch4_m28_outro",
		oktyabrya,
		[],
		[
			{"spk": "Аля", "txt": "На плёнке голос Щукина и Силикона слово в слово! Пусть Олег сам послушает, кому верил.", "player_anim": "Idle"},
		],
		"Idle", "phone", "precinct_3", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(15500)


# ==============================================================================
# МИССИЯ 29: «ГРЯЗНЫЕ РАЗГОВОРЫ» [Олег ↔ Аля] — Пирс у Оби (Розыск ВЫКЛ)
# ==============================================================================
func _start_m29() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	GameManager.hero_switch_locked = false
	var pier := _safe_pos(BarnaulMapLayout.POIS["riverfront"], 3.0)
	_set_time_weather(21.0, "FOG")
	_place_player_on_foot(pier, true)

	await CutsceneManager.play_story_beat(
		"cs_ch4_m29_entry",
		pier,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.4, 0.0, -0.6), "anim": "Slam_Prop_Hood", "prop": "phone", "bone": "Hand_R"}],
		[
			{"spk": "Аля", "txt": "Слушай сам, Олег: Щукин продал наш с тобой маршрут Силикону ещё до «Марии-Два».", "actor_id": "alya"},
			{"spk": "Олег", "txt": "Ты была права... Смотри на въезд — к нам летят чистильщики Щукина!", "player_anim": "Nod_Regret_Respect"},
		],
		"Nod_Regret_Respect", "", "escort", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return

	CharacterSwitchManager.place_partner_for_mission("alya", pier + Vector3(2.2, 0.2, 1.5), "follow")
	MusicManager.set_mission_music("checked_out", MusicManager.VAR_FULL_DROP, 0.5)
	for idx in range(2):
		var c := _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", pier + Vector3(-28.0 - idx * 8.0, 0.0, 6.0 * idx), pier, Color(0.10, 0.10, 0.12))
		if c != null:
			_chaser_cars.append(c)
	for off in [Vector3(-12.0, 0.0, 4.0), Vector3(-14.0, 0.0, -4.0), Vector3(-8.0, 0.0, 7.0), Vector3(4.0, 0.0, -8.0), Vector3(-18.0, 0.0, 2.0), Vector3(6.0, 0.0, 7.0)]:
		_spawn_enemy(pier + off, "bandit", "aksu", 130.0)
	_busy = false
	_step = 1
	_set_obj("4.5 Грязные разговоры", "Уничтожьте киллеров Щукина на пирсе Речного вокзала!", pier)


func _tick_m29(_delta: float) -> void:
	var pier := _safe_pos(BarnaulMapLayout.POIS["riverfront"], 3.0)
	if _step == 1:
		# Сброс упавших к воде Оби в Обь!
		for en in _enemies:
			if is_instance_valid(en) and not bool(en.get("is_dead")) and en.global_position.x > pier.x + 22.0:
				en.call("take_damage", 999.0, _player_pos())
				GameManager.notify("Киллера сбросило с пирса в Обь!")
		var alive := _alive_enemies()
		_set_obj("4.5 Грязные разговоры", "Бой на набережной Оби (осталось киллеров: %d)" % alive, pier)
		if alive == 0:
			_m29_outro(pier)


func _m29_outro(pier: Vector3) -> void:
	var tok := _token
	_busy = true
	await CutsceneManager.play_story_beat(
		"cs_ch4_m29_outro",
		pier,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(0.95, 0.0, -0.3), "anim": "Brief_Embrace_Relief"}],
		[
			{"spk": "Олег", "txt": "Теперь работаем только вдвоём. Сегодня ночью берём виллу Силикона на Змеиногорском тракте.", "player_anim": "Brief_Embrace_Relief"},
			{"spk": "Аля", "txt": "Значит, заезжаем к Валерчику за стволами на задний двор «Ленты».", "actor_id": "alya"},
		],
		"Brief_Embrace_Relief", "", "checked_out", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(17000)


# ==============================================================================
# МИССИЯ 30: «ЛЕНТА ПОД ПРИЦЕЛОМ» [Олег → Аля] — Оборона рампы + 3★ ОМОН
# ==============================================================================
func _start_m30() -> void:
	var tok := _token
	_busy = true
	_set_time_weather(1.2, "CLEAR")
	await _ensure_hero("oleg")
	var ramp := _safe_pos(BarnaulMapLayout.POIS["lenta_back_exit"], 3.0)
	_place_player_on_foot(ramp, true)
	GameManager.grant_weapon("shotgun", 28)
	GameManager.grant_weapon("aksu", 90)
	GameManager.max_hp = maxf(GameManager.max_hp, 145.0)
	GameManager.set_hp(GameManager.max_hp)

	await CutsceneManager.play_story_beat(
		"cs_ch4_m30_entry",
		ramp,
		[{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "offset": Vector3(1.8, 0.0, -1.0), "anim": "Push_Cart_Ammo"},
		 {"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(-1.8, 0.0, -0.6), "anim": "Idle_CombatReady"}],
		[
			{"spk": "Валерчик", "txt": "Броня и ящики на рампе! Хватайте — ой, бля, светошумовые! ОМОН заходит с правого проезда!", "actor_id": "valerchik"},
			{"spk": "Олег", "txt": "Аля, прикрываем погрузку, пока груз не в кузове!", "player_anim": "Tap_Armor_Vest"},
		],
		"Tap_Armor_Vest", "", "from_the_vault", MusicManager.VAR_FULL_DROP
	)
	if _token != tok:
		return

	CharacterSwitchManager.place_partner_for_mission("alya", ramp + Vector3(-2.5, 0.2, 2.0), "follow")
	_mission_car = _spawn_car_on_road("res://scenes/entities/car_gazelle.tscn", ramp + Vector3(8.0, 0.0, 4.0), BarnaulMapLayout.POIS["sto_2"], Color(0.18, 0.22, 0.20))
	GameManager.set_mission_wanted(3, "Облава ОМОНа у рампы «Ленты»", ramp)
	_holdout_timer = 45.0
	_wave_idx = 0
	_m30_spawn_wave(ramp)
	_busy = false
	_step = 1


func _m30_spawn_wave(ramp: Vector3) -> void:
	_wave_idx += 1
	for off in [Vector3(-12.0, 0.0, 6.0), Vector3(-14.0, 0.0, -6.0), Vector3(10.0, 0.0, 10.0), Vector3(0.0, 0.0, -14.0)]:
		_spawn_enemy(ramp + off, "omon", "aksu" if off.x < 0 else "shotgun", 135.0)


func _tick_m30(delta: float) -> void:
	var ramp := _safe_pos(BarnaulMapLayout.POIS["lenta_back_exit"], 3.0)
	var sto2 := _safe_pos(BarnaulMapLayout.POIS["sto_2"], 3.0)
	if _step == 1:
		_holdout_timer = maxf(0.0, _holdout_timer - delta)
		if _alive_enemies() == 0 and _holdout_timer > 6.0 and _wave_idx < 3:
			_m30_spawn_wave(ramp)
		_set_obj("4.6 Лента под прицелом", "Удерживайте рампу «Ленты» (%d сек • ОМОН: %d)" % [int(ceilf(_holdout_timer)), _alive_enemies()], ramp)
		if _holdout_timer <= 0.0:
			_m30_switch_breakout(sto2)
	elif _step == 2:
		if _player_pos().distance_to(sto2) <= 30.0:
			_m30_outro(sto2)


func _m30_switch_breakout(sto2: Vector3) -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("alya")
	if _token != tok:
		return
	var rpos := _safe_pos(BarnaulMapLayout.POIS["lenta_back_exit"], 3.0)
	CharacterSwitchManager.place_partner_for_mission("oleg", rpos + Vector3(4.0, 0.2, 2.0), "follow")
	GameManager.notify("Груз в кузове! Аля — на прорыв по тракту к СТО №2!")
	_busy = false
	_step = 2
	_set_obj("4.6 Лента под прицелом", "Прорывайтесь через задний выезд к СТО №2 на тракте!", sto2)


func _m30_outro(sto2: Vector3) -> void:
	var tok := _token
	_busy = true
	GameManager.clear_wanted()
	await CutsceneManager.play_story_beat(
		"cs_ch4_m30_outro",
		sto2,
		[{"id": "oleg", "npc_id": "oleg", "name": "Олег", "offset": Vector3(1.5, 0.0, -0.8), "anim": "Tap_Armor_Vest"}],
		[
			{"spk": "Валерчик (рация)", "txt": "Я чист и налётчики отстали. Но берите виллу сегодня ночью — завтра в Барнаул введут план «Крепость»!"},
			{"spk": "Аля", "txt": "Пора расчистить блокпост на Змеиногорском тракте. Завожу таранный внедорожник.", "player_anim": "Idle_CombatReady"},
		],
		"Idle_CombatReady", "", "from_the_vault", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(18000)


# ==============================================================================
# МИССИЯ 31: «ВОРОТА НА ТРАКТЕ» [Аля] — Таран кордона на тракте (Розыск ВЫКЛ)
# ==============================================================================
func _start_m31() -> void:
	var tok := _token
	_busy = true
	_set_time_weather(2.4, "CLEAR")
	await _ensure_hero("alya")
	var start_pt := _safe_pos(BarnaulMapLayout.POIS["trakt_start"], 3.0)
	var sto2 := _safe_pos(BarnaulMapLayout.POIS["sto_2"], 3.0)
	_place_player_on_foot(start_pt, true)

	await CutsceneManager.play_story_beat(
		"cs_ch4_m31_entry",
		start_pt,
		[{"id": "oleg", "npc_id": "oleg", "name": "Олег", "offset": Vector3(1.5, 0.0, -0.8), "anim": "Check_Dashboard_Switches"}],
		[
			{"spk": "Олег", "txt": "Усиленный кенгурятник выдержит любые ворота. Снеси все три кордона и глушилки связи по пути к вилле!", "actor_id": "oleg"},
			{"spk": "Аля", "txt": "Газ в пол. Пусть они молятся, что успеют отпрыгнуть.", "player_anim": "Check_Dashboard_Switches"},
		],
		"Check_Dashboard_Switches", "", "pilot_pete", MusicManager.VAR_FULL_DROP
	)
	if _token != tok:
		return

	_mission_car = _spawn_car_on_road("res://scenes/entities/car_suv.tscn", start_pt + Vector3(0.0, 0.0, 8.0), sto2, Color(0.14, 0.16, 0.19))
	if is_instance_valid(_mission_car):
		_mission_car.armor_level = 3
		_mission_car.max_hp = 540.0
		_mission_car.hp = 540.0
	_spawn_barrier_nodes(start_pt, sto2)
	_busy = false
	_step = 1
	_set_obj("4.7 Ворота на тракте", "Снесите %d кордона/глушилки на таранном внедорожнике!" % _barriers_left, start_pt.lerp(sto2, 0.5))


func _spawn_barrier_nodes(a: Vector3, b: Vector3) -> void:
	var world := GameManager.world_node
	if not is_instance_valid(world):
		return
	_extra_targets.clear()
	for idx in range(3):
		var frac := 0.25 + float(idx) * 0.28
		var p := _safe_pos(a.lerp(b, frac), 2.5)
		var bar := Node3D.new()
		bar.name = "TraktBarrier_%d" % idx
		var mesh_inst := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(8.5, 1.35, 0.65)
		mesh_inst.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.96, 0.34, 0.18)
		mat.emission_enabled = true
		mat.emission = Color(0.95, 0.25, 0.55)
		mat.emission_energy_multiplier = 1.6
		mesh_inst.material_override = mat
		mesh_inst.position = Vector3(0.0, 0.7, 0.0)
		bar.add_child(mesh_inst)
		world.add_child(bar)
		bar.global_position = p
		_entities.append(bar)
		_extra_targets.append(bar)
		_spawn_enemy(p + Vector3(-3.5, 0.0, 2.0), "bandit", "pm", 100.0)
		_spawn_enemy(p + Vector3(3.5, 0.0, 2.0), "guard", "aksu", 115.0)
	_barriers_left = _extra_targets.size()


func _tick_m31(_delta: float) -> void:
	var sto2 := _safe_pos(BarnaulMapLayout.POIS["sto_2"], 3.0)
	if _step == 1:
		var ppos := _player_pos()
		var first_bar: Node3D = null
		for b in _extra_targets:
			if is_instance_valid(b):
				if ppos.distance_to(b.global_position) <= 6.8:
					var vm := _mm.get_node_or_null("/root/VoiceManager")
					if vm != null and vm.has_method("play_sfx"):
						vm.call("play_sfx", "crash", -3.0)
					b.queue_free()
					_barriers_left = maxi(0, _barriers_left - 1)
					MusicManager.set_mission_music("speedboat_sunset", MusicManager.VAR_FULL_DROP, 0.5)
					GameManager.notify("Шлагбаум и глушилка снесены! Осталось: %d" % _barriers_left)
				elif first_bar == null:
					first_bar = b
		if is_instance_valid(first_bar):
			_set_obj("4.7 Ворота на тракте", "Протараньте кордоны и глушилки (осталось: %d)" % _barriers_left, first_bar.global_position)
		else:
			_step = 2
			_set_obj("4.7 Ворота на тракте", "Тракт чист! Догоняйте к сосновому въезду на виллу (СТО №2)", sto2)
	elif _step == 2:
		if _player_pos().distance_to(sto2) <= 30.0:
			_m31_outro(sto2)


func _m31_outro(sto2: Vector3) -> void:
	var tok := _token
	_busy = true
	await CutsceneManager.play_story_beat(
		"cs_ch4_m31_outro",
		sto2,
		[],
		[
			{"spk": "Аля", "txt": "Блокпост горит, связь лежит. Впереди сосновый бор и огни виллы Силикона. Пора заканчивать эту смену.", "player_anim": "Idle"},
		],
		"Idle", "", "speedboat_sunset", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(16500)


# ==============================================================================
# МИССИЯ 32: «ШТУРМ ВИЛЛЫ» (Финал Главы IV) [Олег ↔ Аля] -> Предательство и 4★
# ==============================================================================
func _start_m32() -> void:
	var tok := _token
	_busy = true
	_set_time_weather(3.0, "STORM")
	await _ensure_hero("oleg")
	GameManager.hero_switch_locked = false
	var villa := _safe_pos(BarnaulMapLayout.POIS["villa"], 3.5)
	_place_player_on_foot(villa + Vector3(-12.0, 0.0, 14.0), true)

	await CutsceneManager.play_story_beat(
		"cs_ch4_m32_entry",
		villa + Vector3(-8.0, 0.0, 10.0),
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.5, 0.0, -0.5), "anim": "Vault_Stone_Wall"}],
		[
			{"spk": "Олег", "txt": "Я иду через парадный двор к главному входу. Ты заходишь с террасы и снимаешь снайперов.", "player_anim": "Vault_Stone_Wall"},
			{"spk": "Аля", "txt": "Прикрой себя, Соколов. Сегодня Силикон никуда не уйдёт.", "actor_id": "alya"},
		],
		"Vault_Stone_Wall", "", "penthouse_1", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return

	CharacterSwitchManager.place_partner_for_mission("alya", villa + Vector3(-4.0, 0.2, 8.0), "follow")
	MusicManager.set_mission_music("penthouse_2", MusicManager.VAR_FULL_DROP, 0.6)
	for off in [Vector3(4.0, 0.0, 6.0), Vector3(-6.0, 0.0, 2.0), Vector3(8.0, 0.0, -2.0), Vector3(-2.0, 0.0, -6.0), Vector3(10.0, 0.0, 4.0)]:
		_spawn_enemy(villa + off, "guard", "aksu", 145.0)
	_busy = false
	_step = 1
	_set_obj("4.8 Штурм виллы", "Этап 1 (Олег): прорвите внешний двор виллы Силикона!", villa)


func _tick_m32(_delta: float) -> void:
	var villa := _safe_pos(BarnaulMapLayout.POIS["villa"], 3.5)
	var escape_forest := _safe_pos(BarnaulMapLayout.POIS["sto_2"], 3.0)
	if _step == 1:
		var alive := _alive_enemies()
		_set_obj("4.8 Штурм виллы", "Этап 1 (Олег): зачистите двор виллы (%d осталось)" % alive, villa)
		if alive == 0:
			_m32_stage2_alya(villa)
	elif _step == 2:
		var alive := _alive_enemies()
		_set_obj("4.8 Штурм виллы", "Этап 2 (Аля): снимите охрану верхней террасы (%d осталось)" % alive, villa + Vector3(8.0, 0.0, -8.0))
		if alive == 0:
			_m32_stage3_final_hall(villa)
	elif _step == 3:
		var alive := _alive_enemies()
		_set_obj("4.8 Штурм виллы", "Этап 3: добейте личную охрану у входа в гостиную (%d осталось)" % alive, villa)
		if alive == 0:
			_m32_betrayal_and_escape(villa)
	elif _step == 4:
		if _player_pos().distance_to(escape_forest) <= 34.0:
			_m32_outro(escape_forest)


func _m32_stage2_alya(villa: Vector3) -> void:
	var tok := _token
	_busy = true
	await CharacterSwitchManager.force_switch_to("alya", "instant")
	if _token != tok:
		return
	var flank := _safe_pos(villa + Vector3(12.0, 0.0, -8.0), 2.5)
	_place_player_on_foot(flank, true)
	CharacterSwitchManager.place_partner_for_mission("oleg", villa + Vector3(-2.0, 0.2, 4.0), "follow")
	for off in [Vector3(4.0, 0.0, -6.0), Vector3(-4.0, 0.0, -9.0), Vector3(10.0, 0.0, -10.0), Vector3(0.0, 0.0, -12.0)]:
		_spawn_enemy(villa + off, "bandit", "aksu", 145.0)
	GameManager.notify("Свич на Алю! Фланговая зачистка террасы виллы!")
	_busy = false
	_step = 2


func _m32_stage3_final_hall(villa: Vector3) -> void:
	var tok := _token
	_busy = true
	await CharacterSwitchManager.force_switch_to("oleg", "instant")
	if _token != tok:
		return
	for off in [Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 0.0), Vector3(0.0, 0.0, 4.0), Vector3(6.0, 0.0, -4.0)]:
		_spawn_enemy(villa + off, "omon", "shotgun" if off.x >= 0 else "aksu", 160.0)
	_busy = false
	_step = 3


func _m32_betrayal_and_escape(villa: Vector3) -> void:
	var tok := _token
	_busy = true
	var sto2 := _safe_pos(BarnaulMapLayout.POIS["sto_2"], 3.0)
	await CutsceneManager.play_story_beat(
		"cs_ch4_m32_betrayal",
		villa,
		[
			{"id": "silikon", "npc_id": "silikon", "name": "Силикон", "offset": Vector3(0.0, 0.0, -2.5), "anim": "Step_Back_Scared", "prop": "folder_docs", "bone": "Hand_R"},
			{"id": "shchukin", "npc_id": "shchukin_uniform", "name": "Майор Щукин", "offset": Vector3(2.4, 0.0, -2.2), "anim": "Shoot_Execution_Cold"},
			{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(-1.4, 0.0, -0.4), "anim": "Dive_Through_Glass_Sync"},
		],
		[
			{"spk": "Силикон", "txt": "Подождите, ребята! Кейс ваш, берите всё, только не стреляйте!", "actor_id": "silikon"},
			{"spk": "Щукин", "txt": "Заткнись, Артур. *ВЫСТРЕЛ* Кейс забираю я. Бойцы — задержать этих убийц!", "actor_id": "shchukin"},
			{"spk": "Аля", "txt": "ОН УБИЛ ЕГО! ОЛЕГ, В ОКНО — В ЛЕС, ЖИВО!!", "actor_id": "alya"},
		],
		"Dive_Through_Glass_Sync", "", "penthouse_3", MusicManager.VAR_FULL_DROP
	)
	if _token != tok:
		return

	_mission_car = _spawn_car_on_road("res://scenes/entities/car_suv.tscn", villa + Vector3(-8.0, 0.0, 18.0), sto2, Color(0.12, 0.14, 0.18))
	CharacterSwitchManager.place_partner_for_mission("alya", villa + Vector3(-5.0, 0.2, 16.0), "follow")
	GameManager.set_mission_wanted(4, "Предательство Щукина на Вилле (4★)", villa)
	_busy = false
	_step = 4
	_set_obj("4.8 Штурм виллы", "Уходите в лес от спецназа Щукина (4★) к точке сбора у СТО №2!", sto2)


func _m32_outro(sto2: Vector3) -> void:
	var tok := _token
	_busy = true
	GameManager.clear_wanted()
	GameManager.mission_banner_requested.emit("ГЛАВА IV ПРОЙДЕНА", "«ОСАДА ЦЕНТРА» • Силикон мёртв, главный враг — майор Щукин!", false)
	_complete_current_mission(35000)


# ==============================================================================
# ХЕЛПЕРЫ ГЛАВЫ IV
# ==============================================================================
func _get_seven_basement() -> Node:
	var world := GameManager.world_node
	if is_instance_valid(world):
		var sb := world.get_node_or_null("SevenBasement")
		if is_instance_valid(sb):
			return sb
	return null


func _complete_current_mission(reward: int) -> void:
	var completed_id := _mission_id
	cleanup()
	GameManager.add_money(reward)
	GameManager.hero_switch_locked = false
	GameManager.set_mission_wanted_lock(false, true)
	MusicManager.clear_mission_music(1.0)
	_mission_id = 0
	if _mm != null and _mm.has_method("on_modular_mission_completed"):
		_mm.call("on_modular_mission_completed", completed_id, reward)


func _ensure_hero(hero_id: String) -> void:
	if GameManager.active_hero_id != hero_id:
		await CharacterSwitchManager.force_switch_to(hero_id, "instant")


func _safe_pos(pos: Vector3, min_clear: float = 2.8) -> Vector3:
	if pos == Vector3.ZERO or pos.y < -20.0:
		return pos
	if is_instance_valid(_mm) and _mm.has_method("get_safe_world_pos"):
		return _mm.call("get_safe_world_pos", pos, min_clear) as Vector3
	return pos


func _place_player_on_foot(pos: Vector3, force_snap: bool = false) -> void:
	pos = _safe_pos(pos, 2.6)
	var p := GameManager.player_node
	if not is_instance_valid(p):
		return
	if p.has_method("force_exit_car") and bool(p.get("is_in_car")):
		p.call("force_exit_car")
	var flat_dist := Vector2(p.global_position.x - pos.x, p.global_position.z - pos.z).length()
	if force_snap or flat_dist > 26.0:
		p.global_position = pos + Vector3(0.0, 0.22, 0.0)


func _player_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node.global_position
	return Vector3.ZERO


func _set_obj(title: String, desc: String, pos: Vector3) -> void:
	var target_pos := _safe_pos(pos, 2.6) if pos != Vector3.ZERO else Vector3.ZERO
	GameManager.set_mission_objective(title, desc, target_pos, pos != Vector3.ZERO)


func _set_interact(pos: Vector3, prompt: String) -> void:
	_interact_pos = _safe_pos(pos, 2.6)
	_interact_prompt = prompt
	_interact_active = true
	_interact_triggered = false


func _clear_interact() -> void:
	_interact_active = false
	_interact_triggered = false
	GameManager.set_interaction_prompt("ch4_mission", "", false, 9)


func _set_time_weather(hour_val: float, weather_id: String) -> void:
	var wm := _mm.get_node_or_null("/root/WeatherManager")
	if wm != null:
		if wm.has_method("set_time_of_day"):
			wm.call("set_time_of_day", hour_val)
		if wm.has_method("set_weather_by_name"):
			wm.call("set_weather_by_name", weather_id, 0.8)


func _spawn_car_on_road(scene_path: String, near_pos: Vector3, face_toward: Vector3, paint: Color) -> CarBase:
	var world := GameManager.world_node
	if not is_instance_valid(world) or not ResourceLoader.exists(scene_path):
		return null
	var pk := load(scene_path) as PackedScene
	if pk == null:
		return null
	var car := pk.instantiate() as CarBase
	if car == null:
		return null
	car.is_player_home_car = false
	var spawn_pos := near_pos + Vector3(0.0, 0.58, 0.0)
	var yaw_deg := 0.0
	if world.has_method("get_road_graph"):
		var rg := world.call("get_road_graph") as RoadGraph
		if rg != null:
			var rp := rg.get_nearest_road_point(near_pos)
			spawn_pos = Vector3(rp.x, rp.y + 0.58, rp.z)
			var dir := face_toward - rp
			if dir.length_squared() > 0.1:
				yaw_deg = rad_to_deg(atan2(dir.x, dir.z))
	car.default_paint_color = paint
	world.add_child(car)
	car.teleport_to(spawn_pos, yaw_deg)
	_entities.append(car)
	return car


func _set_car_route(car: CarBase, dest: Vector3) -> void:
	if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
		var rg := GameManager.world_node.call("get_road_graph") as RoadGraph
		if rg != null:
			var route := rg.find_smoothed_path(rg.get_nearest_road_point(car.global_position), dest, 3.2)
			if route.size() >= 2:
				car.set_ai_route(route)


func _spawn_enemy(pos: Vector3, enemy_type: String, weapon: String, hp_val: float) -> Node3D:
	var world := GameManager.world_node
	var pk := load("res://scenes/entities/npc_enemy.tscn") as PackedScene
	if not is_instance_valid(world) or pk == null:
		return null
	var en := pk.instantiate() as Node3D
	en.set("enemy_type", enemy_type)
	en.set("equipped_weapon", weapon)
	en.set("max_hp", hp_val)
	en.set("aggro_range", 44.0)
	pos = _safe_pos(pos, 2.2)
	world.add_child(en)
	en.global_position = pos + Vector3(0.0, 0.30, 0.0)
	_entities.append(en)
	_enemies.append(en)
	return en


func _alive_enemies() -> int:
	var alive := 0
	for e in _enemies:
		if is_instance_valid(e) and not bool(e.get("is_dead")):
			alive += 1
	return alive
