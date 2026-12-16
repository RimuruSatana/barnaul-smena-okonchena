class_name Chapter1Missions
extends RefCounted
## Глава I: «ПОСЛЕДНЯЯ СМЕНА» (Миссии 1–8) — полная реализация по docs/story_plan_40_missions.md.
## Все 8 миссий:
##  1. «Пропуск в мусорку» [Олег] — завод «Барнаулмаш» → угон 2109 → двор на Потоке (Розыск ВЫКЛ)
##  2. «Сосед по гаражу» [Олег] — Дядя Коля → седан должника → погоня коллекторов → СТО + тир ПМ (Розыск ВЫКЛ)
##  3. «Первый грязный рубль» [Олег] — налёт на «Марию-Два» → 2★ ДПС → перекраска на СТО
##  4. «Попутчица с „Галактики“» [Олег → Аля Авто-свич] — засада у «Галактики» → Drive-By Алей из окна → «Ярче» (Розыск ВЫКЛ)
##  5. «Запах палёного» [Аля → Олег Свич] — тайник в Мизюлинской роще → засада → свич на Олега с фланга (Розыск ВЫКЛ)
##  6. «Чужая касса» [Олег ↔ Аля Свободный свич] — парное ограбление «Марии-Два» (Ленинский) → 2★ → сцена с жвачкой
##  7. «Заводской металл» [Олег] — разведка с Семёнычем → подрыв авто с бумагами + угон «Газели» → сцена Хрома (Розыск ВЫКЛ)
##  8. «Прощай, Поток» (Финал Главы I) [Олег → Аля Авто-свич] — осада СТО → таран кордона → 3★ Drive-By с обрезом → Индустриальный

var _mm: Node = null # MissionManager
var _mission_id: int = 0
var _step: int = 0
var _busy: bool = false
var _token: int = 0

var _entities: Array[Node] = []
var _enemies: Array[Node3D] = []
var _chaser_cars: Array[CarBase] = []
var _mission_car: CarBase = null
var _secondary_car: CarBase = null
var _targets_left: int = 0
var _interact_pos: Vector3 = Vector3.ZERO
var _interact_active: bool = false
var _interact_prompt: String = ""
var _interact_triggered: bool = false
var _step_timer: float = 0.0
var _drive_by_started: bool = false
var _start_drive_pos: Vector3 = Vector3.ZERO


func setup(mission_manager: Node) -> void:
	_mm = mission_manager


func is_handling(mission_id: int) -> bool:
	return mission_id >= 1 and mission_id <= 8


func cleanup() -> void:
	_token += 1
	_busy = false
	_interact_active = false
	_interact_triggered = false
	_drive_by_started = false
	GameManager.set_interaction_prompt("ch1_mission", "", false, 9)
	for e in _entities:
		if is_instance_valid(e):
			e.queue_free()
	_entities.clear()
	_enemies.clear()
	_chaser_cars.clear()
	_mission_car = null
	_secondary_car = null


func start_mission(mission_id: int, run_token: int) -> void:
	cleanup()
	_mission_id = mission_id
	_token = run_token
	_step = 0
	_busy = false
	_drive_by_started = false

	# На всех миссиях случайный розыск заблокирован; скриптовые звёзды включаются через set_mission_wanted!
	GameManager.set_mission_wanted_lock(true, true)
	GameManager.hero_switch_locked = (mission_id != 6)
	# Если игрок был внутри квартиры-убежища — выводим во двор для старта миссии
	if is_instance_valid(GameManager.safehouse_node) and bool(GameManager.safehouse_node.get("is_player_inside")):
		GameManager.safehouse_node.call("exit_safehouse", GameManager.player_node, true)

	match mission_id:
		1: _start_m1()
		2: _start_m2()
		3: _start_m3()
		4: _start_m4()
		5: _start_m5()
		6: _start_m6()
		7: _start_m7()
		8: _start_m8()


func jump_stage(stage_idx: int) -> void:
	## Быстрый перескок этапов внутри миссий 1–8 из DevDebugMenu F9 (0=Entry, 1=Mid, 2=Combat, 3=Finale).
	if _mission_id < 1 or _mission_id > 8:
		return
	var target_s := clampi(stage_idx + 1, 1, 3)
	_step = target_s
	_busy = false
	if GameManager.has_mission_target and is_instance_valid(GameManager.player_node):
		var p := GameManager.player_node
		if is_instance_valid(GameManager.current_car) and GameManager.current_car.has_method("teleport_to"):
			GameManager.current_car.call("teleport_to", GameManager.mission_target_pos + Vector3(4.0, 0.8, 4.0), 0.0)
		else:
			p.global_position = GameManager.mission_target_pos + Vector3(3.0, 0.5, 3.0)
	if stage_idx >= 3:
		_complete_current_mission()


func handle_unhandled_input(event: InputEvent) -> bool:
	if not _interact_active or _busy or GameManager.in_cutscene or GameManager.ui_modal_open:
		return false
	if event.is_action_pressed("interact", false, true):
		var ppos := _player_pos()
		if ppos.distance_to(_interact_pos) <= 3.6:
			_interact_triggered = true
			return true
	return false


func process(delta: float) -> void:
	if _busy or GameManager.in_cutscene or _mission_id < 1 or _mission_id > 8:
		GameManager.set_interaction_prompt("ch1_mission", "", false, 9)
		return

	# Подсказка взаимодействия [E] на активной точке миссии
	if _interact_active and _player_pos().distance_to(_interact_pos) <= 3.6:
		GameManager.set_interaction_prompt("ch1_mission", _interact_prompt, true, 9)
	else:
		GameManager.set_interaction_prompt("ch1_mission", "", false, 9)

	# Обновляем цель преследования для машин-преследователей
	_update_chaser_targets()

	match _mission_id:
		1: _tick_m1(delta)
		2: _tick_m2(delta)
		3: _tick_m3(delta)
		4: _tick_m4(delta)
		5: _tick_m5(delta)
		6: _tick_m6(delta)
		7: _tick_m7(delta)
		8: _tick_m8(delta)


# ==============================================================================
# МИССИЯ 1: «ПРОПУСК В МУСОРКУ» [Олег] — Розыск ВЫКЛ
# ==============================================================================
func _start_m1() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	var sp := BarnaulMapLayout.POIS["oleg_spawn"]
	_place_player_on_foot(sp)
	await CutsceneManager.play_chapter_intro_cutscene(1)
	if _token != tok:
		return
	_busy = false

	# Используем уже существующую личную ВАЗ-2109 (не плодим дубликат!) и ставим её у ворот проходной
	if is_instance_valid(GameManager.player_home_car) and not GameManager.player_home_car.is_queued_for_deletion():
		_mission_car = GameManager.player_home_car as CarBase
		if _mission_car.has_method("repair_and_restore"):
			_mission_car.call("repair_and_restore")
		_mission_car.teleport_to(BarnaulMapLayout.POIS["home_car_spawn"], 90.0)
	else:
		_mission_car = _spawn_car("res://scenes/entities/car_2109.tscn", BarnaulMapLayout.POIS["home_car_spawn"], 90.0, Color(0.90, 0.90, 0.88), false)
	if _mission_car != null:
		_mission_car.is_player_home_car = true
		GameManager.player_home_car = _mission_car
	_set_interact(BarnaulMapLayout.POIS["home_car_spawn"], "[E] Завести «девятку» отвёрткой (Car_Hotwire)")
	_step = 1
	_set_obj("1.1 Пропуск в мусорку", "Подойдите к белой «девятке» у ворот завода и заведите её [E]", BarnaulMapLayout.POIS["home_car_spawn"])


func _tick_m1(_delta: float) -> void:
	if _step == 1:
		var entered_directly := is_instance_valid(_mission_car) and GameManager.current_car == _mission_car
		if _interact_triggered or entered_directly:
			_interact_triggered = false
			_clear_interact()
			_m1_trigger_guards_and_escape()
	elif _step == 2:
		var yard := BarnaulMapLayout.POIS["oleg_yard"]
		if _player_pos().distance_to(yard) <= 18.0:
			_m1_outro()


func _m1_trigger_guards_and_escape() -> void:
	var tok := _token
	_busy = true
	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("play_action_anim"):
		GameManager.player_node.call("play_action_anim", "Car_Hotwire", 1.2)
	MusicManager.set_mission_music("wake_up", MusicManager.VAR_DRIVING_TENSION, 0.5)
	var gate_pos := BarnaulMapLayout.POIS["home_car_spawn"] + Vector3(-6.0, 0.0, -5.0)
	_spawn_enemy(gate_pos, "guard", "none", 85.0)
	_spawn_enemy(gate_pos + Vector3(3.0, 0.0, 2.0), "guard", "none", 85.0)
	GameManager.notify("Охрана Силикона у ворот: «Эй, стой! Куда погнал?!»")
	if DisplayServer.get_name() != "headless":
		await _mm.get_tree().create_timer(0.8).timeout
	if _token != tok:
		return
	if is_instance_valid(_mission_car) and GameManager.current_car != _mission_car and is_instance_valid(GameManager.player_node):
		GameManager.player_node.call("enter_car_immediate", _mission_car)
	MusicManager.set_mission_music("starting_from_zero", MusicManager.VAR_FULL_DROP, 0.9)
	_busy = false
	_step = 2
	_set_obj("1.1 Пропуск в мусорку", "Вырвитесь с завода и доберитесь до дома на Потоке", BarnaulMapLayout.POIS["oleg_yard"])


func _m1_outro() -> void:
	var tok := _token
	_busy = true
	var yard := BarnaulMapLayout.POIS["oleg_yard"]
	_place_player_on_foot(yard)
	await CutsceneManager.play_story_beat(
		"cs_ch1_m1_outro",
		yard,
		[{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "offset": Vector3(2.2, 0.0, -1.6), "anim": "Pat_Shoulder", "prop": "hat_cap_kolya"}],
		[
			{"spk": "Дядя Коля", "txt": "Здорово, Олежа! Слышал, завод прикрыли... Поднимайся в квартиру, отдохни, а потом загляни во двор — есть халтура."},
			{"spk": "Олег", "txt": "Спасибо, Коль. В долгу не останусь."},
		],
		"Idle_Tired", "", "starting_from_zero", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	GameManager.notify("Открыто убежище: Квартира Олега на Потоке (вход [E] во дворе)!")
	_complete_current_mission(1500)


# ==============================================================================
# МИССИЯ 2: «СОСЕД ПО ГАРАЖУ» [Олег] — Розыск ВЫКЛ
# ==============================================================================
func _start_m2() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	var yard := BarnaulMapLayout.POIS["oleg_yard"]
	_place_player_on_foot(yard)
	await CutsceneManager.play_story_beat(
		"cs_ch1_m2_entry",
		yard,
		[{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "offset": Vector3(2.1, 0.0, -1.5), "anim": "Drink_Thermos", "prop": "thermos"}],
		[
			{"spk": "Дядя Коля", "txt": "Вон тот седан должник бросил. Перегони Валерчику на СТО «На Коленке» — он и заплатит, и железку отсыпет.", "actor_id": "kolya", "actor_anim": "Hand_Over_Keys"},
			{"spk": "Олег", "txt": "Понял. Если коллекторы на хвост сядут — оторвусь."},
		],
		"Idle", "keys", "good_cop_bad_cop", MusicManager.VAR_FILTERED_CUTSCENE
	)
	if _token != tok:
		return
	_mission_car = _spawn_car("res://scenes/entities/car_sedan.tscn", yard + Vector3(6.0, 0.65, 6.0), 0.0, Color(0.22, 0.36, 0.56))
	_busy = false
	_step = 1
	_set_obj("1.2 Сосед по гаражу", "Сядьте в седан должника и перегоните его на СТО Валерчика", _mission_car.global_position if _mission_car else BarnaulMapLayout.POIS["sto_1"])


func _tick_m2(_delta: float) -> void:
	var sto := BarnaulMapLayout.POIS["sto_1"]
	if _step == 1:
		if is_instance_valid(_mission_car) and GameManager.current_car == _mission_car:
			# Спавним 2 машины коллекторов позади на дороге Потока и сразу строим маршрут RoadGraph!
			MusicManager.set_mission_music("getaway_driver", MusicManager.VAR_FULL_DROP, 0.6)
			for i in range(2):
				var cp := _mission_car.global_position - _mission_car.global_transform.basis.z * (26.0 + float(i) * 14.0)
				var ch := _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", cp, _mission_car.global_position, Color(0.10, 0.10, 0.12))
				if ch != null:
					ch.ai_controlled = true
					ch.ai_mode = "PURSUIT"
					ch.ai_ram_mode = false
					ch.ai_target = _player_pos()
					_set_car_route(ch, _player_pos())
					_chaser_cars.append(ch)
			GameManager.notify("Коллекторы на хвосте! Гоните на СТО «На Коленке»!")
			_step = 2
			_set_obj("1.2 Сосед по гаражу", "Оторвитесь от коллекторов и доставьте седан на СТО", sto)
	elif _step == 2:
		if _player_pos().distance_to(sto) <= 18.0:
			_m2_shooting_range()
	elif _step == 3:
		if _targets_left <= 0:
			_complete_current_mission(2500)


func _m2_shooting_range() -> void:
	var tok := _token
	_busy = true
	var sto := BarnaulMapLayout.POIS["sto_1"]
	_place_player_on_foot(sto + Vector3(0.0, 0.4, 4.0))
	await CutsceneManager.play_story_beat(
		"cs_ch1_m2_valerchik",
		sto + Vector3(0.0, 0.0, 4.0),
		[{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "offset": Vector3(2.2, 0.0, -1.5), "anim": "Wipe_Hands_Rag", "prop": "wrench"}],
		[
			{"spk": "Валерчик", "txt": "Тачка битая, но пойдёт. Держи ПМ — без него на Потоке теперь никуда. Проверь ствол на бутылках за боксом!", "actor_id": "valerchik", "actor_anim": "Toss_Weapon_Hood"},
			{"spk": "Олег", "txt": "Давно в руках не держал. Сейчас пристреляюсь."},
		],
		"Idle", "", "good_cop_bad_cop", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	GameManager.grant_weapon("pm", 32)
	# Спавним 3 интерактивные мишени за СТО
	_targets_left = 3
	var base := sto + Vector3(12.0, 0.0, -4.0)
	for i in range(3):
		var tgt := _spawn_shooting_target(base + Vector3(float(i) * 2.2, 1.0, -6.0))
		if tgt != null:
			_entities.append(tgt)
	_busy = false
	_step = 3
	_set_obj("1.2 Сосед по гаражу", "Пристреляйте ПМ: сбейте 3 мишени за СТО (%d осталось)" % _targets_left, base + Vector3(2.2, 1.0, -6.0))


# ==============================================================================
# МИССИЯ 3: «ПЕРВЫЙ ГРЯЗНЫЙ РУБЛЬ» [Олег] — Скрипт: 2★ после кассы
# ==============================================================================
func _start_m3() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	if not bool(GameManager.owned_weapons.get("pm", {}).get("owned", false)):
		GameManager.grant_weapon("pm", 24)
	var maria := BarnaulMapLayout.POIS["maria_1"]
	var prep_pos := maria + Vector3(-28.0, 0.0, 14.0)
	_place_player_on_foot(prep_pos)
	await CutsceneManager.play_story_beat(
		"cs_ch1_m3_entry",
		prep_pos,
		[],
		[
			{"spk": "Олег", "txt": "«Мария-Два» на Потоке. Заходим быстро, берём кассу — и сразу в покраску к Валерчику, пока ДПС не перекрыли выезд.", "player_anim": "Pistol_Cock_Check"},
		],
		"Put_On_Mask", "", "eyes_down_1", MusicManager.VAR_FILTERED_CUTSCENE
	)
	if _token != tok:
		return
	if is_instance_valid(GameManager.player_home_car) and not GameManager.player_home_car.is_queued_for_deletion():
		_mission_car = GameManager.player_home_car as CarBase
		if _mission_car.global_position.distance_to(prep_pos) > 35.0:
			_mission_car.teleport_to(prep_pos + Vector3(4.5, 0.65, 2.0), 0.0)
	else:
		_mission_car = _spawn_car_on_road("res://scenes/entities/car_2109.tscn", prep_pos + Vector3(4.5, 0.0, 2.0), maria, Color(0.90, 0.90, 0.88), false)
		if _mission_car != null:
			_mission_car.is_player_home_car = true
			GameManager.player_home_car = _mission_car
	# Спавним кассира у входа «Марии-Два»
	_spawn_quest_actor("cashier", "Кассир", maria + Vector3(0.0, 0.0, 9.5), "Idle")
	_set_interact(maria + Vector3(0.0, 0.0, 9.2), "[E] Вскрыть кассу «Марии-Два» (Robbery_Crack)")
	_busy = false
	_step = 1
	_set_obj("1.3 Первый грязный рубль", "Зайдите в «Марию-Два» и вскройте кассу [E]", maria)


func _tick_m3(_delta: float) -> void:
	var maria := BarnaulMapLayout.POIS["maria_1"]
	var sto := BarnaulMapLayout.POIS["sto_1"]
	if _step == 1:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("play_action_anim"):
				GameManager.player_node.call("play_action_anim", "Robbery_Crack", 1.8)
			MusicManager.set_mission_music("eyes_down_2", MusicManager.VAR_FULL_DROP, 0.45)
			GameManager.add_money(2200)
			GameManager.set_mission_wanted(2, "Ограбление «Марии-Два»", maria)
			GameManager.notify("Касса взята! 2★ ДПС на хвосте — гоните на перекраску в СТО Валерчика!")
			_step = 2
			_set_obj("1.3 Первый грязный рубль", "Уйдите от ДПС и заедьте в бокс перекраски СТО «На Коленке»", sto)
	elif _step == 2:
		if _player_pos().distance_to(sto) <= 16.0:
			_m3_outro()


func _m3_outro() -> void:
	var tok := _token
	_busy = true
	var sto := BarnaulMapLayout.POIS["sto_1"]
	GameManager.clear_wanted()
	GameManager.clear_vehicle_trait()
	if is_instance_valid(GameManager.current_car) and GameManager.current_car.has_method("apply_tuning"):
		var t := GameManager.car_tuning.duplicate()
		t["color_index"] = (int(t.get("color_index", 0)) + 2) % GameManager.CAR_COLORS.size()
		GameManager.current_car.call("apply_tuning", t)
	await CutsceneManager.play_story_beat(
		"cs_ch1_m3_outro",
		sto,
		[{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "offset": Vector3(2.4, 0.0, -1.6), "anim": "Wave_Dismiss", "prop": "cigarette"}],
		[
			{"spk": "Валерчик", "txt": "Краска свежая, номера чистые. Полиция теперь проедет мимо. С тебя причитается, Олежа!"},
		],
		"Idle", "", "eyes_down_2", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(4000)


# ==============================================================================
# МИССИЯ 4: «ПОПУТЧИЦА С „ГАЛАКТИКИ“» [Олег → Аля Авто-свич Drive-By] — Розыск ВЫКЛ
# ==============================================================================
func _start_m4() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	if not bool(GameManager.owned_weapons.get("pm", {}).get("owned", false)):
		GameManager.grant_weapon("pm", 48)
	var gal := BarnaulMapLayout.POIS["mall_galaxy"]
	_place_player_on_foot(gal)
	await CutsceneManager.play_story_beat(
		"cs_ch1_m4_entry",
		gal,
		[
			{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(2.0, 0.0, -2.2), "anim": "Sprint"},
			{"id": "goon1", "kind": "enemy", "enemy_type": "bandit", "name": "Боевик", "offset": Vector3(5.2, 0.0, -5.0), "anim": "Pistol_Aim"},
		],
		[
			{"spk": "Аля", "txt": "Жми на газ, мужик! За мной люди Силикона — я у них жёсткий диск подрезала!"},
			{"spk": "Олег", "txt": "Прыгай в салон! В бардачке ПМ — прикрывай с окна, я вывожу!"},
		],
		"Smoke_Lean", "cigarette", "rafa", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	var yarche_dir := BarnaulMapLayout.POIS["yarche_mal"]
	_mission_car = _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", gal + Vector3(12.0, 0.0, 14.0), yarche_dir, Color(0.84, 0.20, 0.44))
	if _mission_car != null and is_instance_valid(GameManager.player_node):
		GameManager.player_node.call("enter_car_immediate", _mission_car)
		_start_drive_pos = _mission_car.global_position
	# Спавним 2 чёрных седана Силикона позади на ближайшей дороге
	for i in range(2):
		var cp := (_mission_car.global_position - _mission_car.global_transform.basis.z * (26.0 + float(i) * 14.0)) if is_instance_valid(_mission_car) else (gal + Vector3(-20.0 - float(i) * 14.0, 0.0, 12.0))
		var ch := _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", cp, _mission_car.global_position if is_instance_valid(_mission_car) else yarche_dir, Color(0.08, 0.08, 0.10))
		if ch != null:
			ch.ai_controlled = true
			ch.ai_mode = "PURSUIT"
			ch.ai_ram_mode = false
			ch.ai_target = _player_pos()
			_set_car_route(ch, _player_pos())
			_chaser_cars.append(ch)
	_busy = false
	_step = 1
	_set_obj("1.4 Попутчица с «Галактики»", "Вырвитесь с парковки «Галактики» — на хвосте седаны Силикона!", BarnaulMapLayout.POIS["yarche_mal"])


func _tick_m4(_delta: float) -> void:
	var yarche := BarnaulMapLayout.POIS["yarche_mal"]
	if _step == 1:
		# Через 35 м езды запускаем первый обязательный Drive-By Switch на Алю!
		if is_instance_valid(_mission_car) and _mission_car.global_position.distance_to(_start_drive_pos) >= 35.0 and not _drive_by_started:
			_drive_by_started = true
			_m4_trigger_drive_by()
	elif _step == 2:
		var chasers_alive := 0
		for c in _chaser_cars:
			if is_instance_valid(c) and not c.is_destroyed:
				chasers_alive += 1
		if chasers_alive == 0 or _player_pos().distance_to(yarche) <= 26.0:
			_m4_outro()


func _m4_trigger_drive_by() -> void:
	var tok := _token
	_busy = true
	MusicManager.set_mission_music("checked_out", MusicManager.VAR_FULL_DROP, 0.45)
	await CharacterSwitchManager.force_switch_to("alya", "drive_by", {
		"car": _mission_car,
		"destination": BarnaulMapLayout.POIS["yarche_mal"],
		"speed_kmh": 60.0,
		"continuous": false,
	})
	if _token != tok:
		return
	_step_timer = 0.0
	_busy = false
	_step = 2
	_set_obj("1.4 Попутчица с «Галактики»", "DRIVE-BY за Алю: отстреливайте преследователей из окна (Олег ведёт к «Ярче»)", BarnaulMapLayout.POIS["yarche_mal"])


func _m4_outro() -> void:
	var tok := _token
	_busy = true
	var yarche := BarnaulMapLayout.POIS["yarche_mal"]
	if GameManager.is_drive_by_active:
		await CharacterSwitchManager.force_switch_to("oleg", "return_driver")
	_place_player_on_foot(yarche)
	await CutsceneManager.play_story_beat(
		"cs_ch1_m4_outro",
		yarche,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(2.0, 0.0, -1.4), "anim": "Laugh_Catch_Breath"}],
		[
			{"spk": "Аля", "txt": "Ха! Вот это покатались, заводчанин! Я Аля. Если не струсишь — у нас с этим диском золотая жила."},
			{"spk": "Олег", "txt": "В крыле две дырки. Но стреляешь ты метко. Погнали на Поток, пока не накрыли."},
		],
		"Inspect_Bullet_Hole", "", "checked_out", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	GameManager.notify("Аля теперь играбельный герой [X] и живёт в вашей квартире на Потоке!")
	_complete_current_mission(5500)


# ==============================================================================
# МИССИЯ 5: «ЗАПАХ ПАЛЁНОГО» [Аля → Олег Свич] — Розыск ВЫКЛ
# ==============================================================================
func _start_m5() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("alya")
	var yard := BarnaulMapLayout.POIS["oleg_yard"]
	_place_player_on_foot(yard)
	_mission_car = _spawn_car("res://scenes/entities/car_sedan.tscn", yard + Vector3(6.0, 0.65, 5.0), 0.0, Color(0.84, 0.20, 0.44))
	MusicManager.set_mission_music("pineapples", MusicManager.VAR_DRIVING_TENSION, 0.7)
	CharacterSwitchManager.place_partner_for_mission("oleg", yard + Vector3(2.0, 0.2, 2.0), "follow")
	if _mission_car != null and is_instance_valid(GameManager.player_node):
		GameManager.player_node.call("enter_car_immediate", _mission_car)
		if is_instance_valid(GameManager.partner_node):
			GameManager.partner_node.call("enter_car_as_passenger", _mission_car)
	var miz := BarnaulMapLayout.POIS["miziulinskaya"]
	_set_interact(miz, "[E] Достать рюкзак с жёстким диском из тайника")
	_busy = false
	_step = 1
	_set_obj("1.5 Запах палёного", "За Алю: доезжайте до Мизюлинской рощи и заберите тайник с диском [E]", miz)


func _tick_m5(_delta: float) -> void:
	var miz := BarnaulMapLayout.POIS["miziulinskaya"]
	if _step == 1:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			_m5_ambush_and_switch()
	elif _step == 2:
		if _alive_enemies() == 0:
			_m5_outro()


func _m5_ambush_and_switch() -> void:
	var tok := _token
	_busy = true
	var miz := BarnaulMapLayout.POIS["miziulinskaya"]
	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("play_action_anim"):
		GameManager.player_node.call("play_action_anim", "Kneel_Grab_Bag", 1.2)
	MusicManager.set_mission_music("bird_in_hand_1", MusicManager.VAR_FULL_DROP, 0.5)
	for off in [
		Vector3(14.0, 0.0, 10.0),
		Vector3(18.0, 0.0, -4.0),
		Vector3(-15.0, 0.0, 12.0),
		Vector3(-12.0, 0.0, -14.0),
		Vector3(4.0, 0.0, -18.0),
	]:
		_spawn_enemy(miz + off, "bandit", "pm", 105.0)
	# Авто-свич на Олега с фланга, чтобы вытащить Алю из-под огня!
	GameManager.notify("Засада Силикона в роще! Переключение на Олега для флангового прорыва!")
	await CharacterSwitchManager.force_switch_to("oleg", "free", {"pos": miz + Vector3(-16.0, 0.3, -4.0)})
	if _token != tok:
		return
	if is_instance_valid(GameManager.partner_node):
		GameManager.partner_node.call("exit_car_to_follow", miz + Vector3(2.0, 0.2, 2.0))
	_busy = false
	_step = 2
	_set_obj("1.5 Запах палёного", "За Олега: уничтожьте засаду боевиков в роще и прикройте Алю", miz)


func _m5_outro() -> void:
	var tok := _token
	_busy = true
	var miz := BarnaulMapLayout.POIS["miziulinskaya"]
	await CutsceneManager.play_story_beat(
		"cs_ch1_m5_outro",
		miz,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.8, 0.0, -1.2), "anim": "Hug_Prop_Relieved"}],
		[
			{"spk": "Аля", "txt": "Диск целый! Там все точки инкассации Силикона. Вовремя ты с фланга зашёл, Соколов."},
			{"spk": "Олег", "txt": "Пора проверить первую точку. Поехали обратно на район."},
		],
		"Idle_CombatReady", "", "bird_in_hand_1", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(6500)


# ==============================================================================
# МИССИЯ 6: «ЧУЖАЯ КАССА» [Олег ↔ Аля Свободный свич] — Скрипт: 2★ на отходе
# ==============================================================================
func _start_m6() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	GameManager.hero_switch_locked = false # Свободный свич [X] всю миссию!
	var maria2 := BarnaulMapLayout.POIS["maria_2"]
	_place_player_on_foot(maria2 + Vector3(0.0, 0.3, 14.0))
	await CutsceneManager.play_story_beat(
		"cs_ch1_m6_entry",
		maria2 + Vector3(0.0, 0.0, 12.0),
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.5, 0.0, -0.5), "anim": "Check_Ammo_Sync"}],
		[
			{"spk": "Аля", "txt": "Крупная «Мария-Два» в Ленинском. Стволы проверили — ты держишь зал, я вскрываю сейф. Жми [X] когда хочешь поменяться!"},
			{"spk": "Олег", "txt": "Работаем чисто. Три минуты — и уходим."},
		],
		"Check_Ammo_Sync", "", "eyes_down_3", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	CharacterSwitchManager.place_partner_for_mission("alya", maria2 + Vector3(2.2, 0.2, 11.0), "follow")
	_mission_car = _spawn_car("res://scenes/entities/car_2109.tscn", maria2 + Vector3(8.0, 0.65, 16.0), 0.0, Color(0.90, 0.90, 0.88))
	for off in [Vector3(-4.0, 0.0, 10.0), Vector3(4.0, 0.0, 10.0), Vector3(-2.0, 0.0, 13.0), Vector3(3.0, 0.0, 13.5)]:
		_spawn_enemy(maria2 + off, "guard", "pm", 115.0)
	_busy = false
	_step = 1
	_set_obj("1.6 Чужая касса", "Зачистите охрану «Марии-Два» (свободный свич [X] Олег ↔ Аля)", maria2)


func _tick_m6(_delta: float) -> void:
	var maria2 := BarnaulMapLayout.POIS["maria_2"]
	var yard := BarnaulMapLayout.POIS["oleg_yard"]
	if _step == 1:
		if _alive_enemies() == 0:
			var safe_hack := maria2 + Vector3(-5.0, 0.0, 9.5)
			_set_interact(safe_hack, "[E] Взломать сейф в подсобке")
			_step = 2
			_set_obj("1.6 Чужая касса", "Взломайте сейф у служебного входа [E]", safe_hack)
	elif _step == 2:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("play_action_anim"):
				GameManager.player_node.call("play_action_anim", "Hack_Panel_Kneel", 1.8)
			MusicManager.set_mission_music("eyes_down_3", MusicManager.VAR_FULL_DROP, 0.45)
			GameManager.add_money(5000)
			GameManager.set_mission_wanted(2, "Ограбление сейфа «Марии-Два»", maria2)
			GameManager.notify("Сейф пуст, 2★ на хвосте! Уходите во двор на Потоке!")
			_step = 3
			_set_obj("1.6 Чужая касса", "Оторвитесь от полиции и вернитесь во двор на Потоке", yard)
	elif _step == 3:
		if _player_pos().distance_to(yard) <= 22.0:
			_m6_outro()


func _m6_outro() -> void:
	var tok := _token
	_busy = true
	GameManager.clear_wanted()
	var yard := BarnaulMapLayout.POIS["oleg_yard"]
	await CutsceneManager.play_story_beat(
		"cs_ch1_m6_outro",
		yard,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.7, 0.0, -1.2), "anim": "Sort_Cash_Lap"}],
		[
			{"spk": "Аля", "txt": "Пятьдесят косарей налом... А ты чего такой хмурый, Олежа?"},
			{"spk": "Олег", "txt": "Мы вскрыли сейф с охраной и полицией на хвосте, а ты ещё и пачку жвачки с кассы прихватила."},
			{"spk": "Аля", "txt": "Ну а что — свежий мятный вкус свободы! Привыкай, Соколов."},
		],
		"Drive_OneHand", "", "payday_4", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(9000)


# ==============================================================================
# МИССИЯ 7: «ЗАВОДСКОЙ МЕТАЛЛ» [Олег] — Розыск ВЫКЛ
# ==============================================================================
func _start_m7() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	var fac := BarnaulMapLayout.POIS["factory"]
	var scout_pos := fac + Vector3(-28.0, 0.0, 32.0)
	_place_player_on_foot(scout_pos)
	await CutsceneManager.play_story_beat(
		"cs_ch1_m7_entry",
		scout_pos,
		[{"id": "semyonych", "npc_id": "semyonych", "name": "Семёныч", "offset": Vector3(2.0, 0.0, -1.5), "anim": "Hand_Over_Map", "prop": "folder_docs"}],
		[
			{"spk": "Семёныч", "txt": "Вот схема погрузки, Олег... В «Газели» дорогие запчасти, а в чёрном седане рядом — их накладные. Только рабочих не трогай, прошу!"},
			{"spk": "Олег", "txt": "Обещаю, Семёныч. Сожжём бумаги и заберём железо."},
		],
		"Idle", "", "heavy_lifting", MusicManager.VAR_FILTERED_CUTSCENE
	)
	if _token != tok:
		return
	_mission_car = _spawn_car("res://scenes/entities/car_gazelle.tscn", fac + Vector3(8.0, 0.75, 22.0), 90.0, Color(0.86, 0.86, 0.84))
	_secondary_car = _spawn_car("res://scenes/entities/car_sedan.tscn", fac + Vector3(-4.0, 0.65, 22.0), 90.0, Color(0.10, 0.10, 0.12))
	if _secondary_car != null:
		_secondary_car.max_hp = 140.0
		_secondary_car.hp = 140.0
	for off in [Vector3(2.0, 0.0, 18.0), Vector3(12.0, 0.0, 18.0), Vector3(-6.0, 0.0, 18.0), Vector3(4.0, 0.0, 27.0), Vector3(-2.0, 0.0, 28.0)]:
		_spawn_enemy(fac + off, "bandit", "pm", 110.0)
	MusicManager.set_mission_music("heavy_lifting", MusicManager.VAR_FULL_DROP, 0.7)
	_busy = false
	_step = 1
	_set_obj("1.7 Заводской металл", "Уничтожьте чёрный седан с документами Силикона у проходной завода", fac + Vector3(-4.0, 0.65, 22.0))


func _tick_m7(_delta: float) -> void:
	var sto := BarnaulMapLayout.POIS["sto_1"]
	if _step == 1:
		var doc_destroyed := (not is_instance_valid(_secondary_car)) or _secondary_car.is_destroyed
		if doc_destroyed:
			GameManager.notify("Документы Силикона сгорели! Садитесь в грузовую «Газель» и везите к Валерчику!")
			_step = 2
			_set_obj("1.7 Заводской металл", "Сядьте в «Газель» с запчастями и доставьте её на СТО Валерчика", _mission_car.global_position if is_instance_valid(_mission_car) else sto)
	elif _step == 2:
		if is_instance_valid(_mission_car) and GameManager.current_car == _mission_car:
			_step = 3
			_set_obj("1.7 Заводской металл", "Доставьте гружёную «Газель» в бокс на СТО Валерчика", sto)
	elif _step == 3:
		if _player_pos().distance_to(sto) <= 18.0:
			_m7_outro()


func _m7_outro() -> void:
	var tok := _token
	_busy = true
	var base_pos := BarnaulMapLayout.POIS["silikon_base"]
	# Параллельная кино-сцена: Хром на промбазе в бешенстве разбивает телефон о стол!
	await CutsceneManager.play_story_beat(
		"cs_ch1_m7_khrom_rage",
		base_pos,
		[{"id": "khrom", "npc_id": "khrom", "name": "Хром", "offset": Vector3(0.0, 0.0, -2.5), "anim": "Phone_Angry_Listen", "prop": "phone"}],
		[
			{"spk": "Хром", "txt": "ЧТО?! Какой ещё заводчанин?! Сжёг накладные и угнал «Газель»?!", "actor_id": "khrom", "actor_anim": "Smash_Phone_Desk"},
			{"spk": "Хром", "txt": "Поднимайте три джипа! К вечеру перекрываем весь Поток! Живыми не брать!"},
		],
		"Idle", "", "heavy_lifting", MusicManager.VAR_DUCKED_DIALOGUE, true
	)
	if _token != tok:
		return
	_complete_current_mission(10000)


# ==============================================================================
# МИССИЯ 8: «ПРОЩАЙ, ПОТОК» (Финал Главы I) [Олег → Аля Авто-свич Drive-By] — Скрипт: 3★
# ==============================================================================
func _start_m8() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	var wm := _mm.get_node_or_null("/root/WeatherManager")
	if wm != null and wm.has_method("set_time_of_day"):
		wm.call("set_time_of_day", 19.25)
	var sto := BarnaulMapLayout.POIS["sto_1"]
	_place_player_on_foot(sto + Vector3(0.0, 0.3, 5.0))
	await CutsceneManager.play_story_beat(
		"cs_ch1_m8_entry",
		sto + Vector3(0.0, 0.0, 5.0),
		[
			{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "offset": Vector3(-2.0, 0.0, -1.6), "anim": "Run_Out_Of_Breath"},
			{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "offset": Vector3(2.2, 0.0, -1.5), "anim": "Toss_Shotgun"},
			{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(0.5, 0.0, -2.4), "anim": "Idle_Alya"},
		],
		[
			{"spk": "Дядя Коля", "txt": "Олег! Аля! Хром перекрыл выезд с Потока тремя машинами! Они уже едут сюда!"},
			{"spk": "Валерчик", "txt": "Лови укороченный дробовик, Аля! Пробивайте кордон и валите в Индустриальный — я гараж прикрою!"},
			{"spk": "Олег", "txt": "В машину, живо! Прорываемся!"},
		],
		"Idle_CombatReady", "", "death_ambush", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	GameManager.grant_weapon("shotgun", 24)
	_mission_car = _spawn_car("res://scenes/entities/car_sedan.tscn", sto + Vector3(7.0, 0.65, 8.0), 180.0, Color(0.88, 0.16, 0.48))
	# Первая волна боевиков Хрома у СТО
	for off in [Vector3(-12.0, 0.0, 14.0), Vector3(14.0, 0.0, 14.0), Vector3(0.0, 0.0, 22.0)]:
		_spawn_enemy(sto + off, "bandit", "aksu", 115.0)
	_busy = false
	_step = 1
	_set_obj("1.8 Прощай, Поток", "Отбейте нападающих Хрома и садитесь в машину для прорыва!", _mission_car.global_position if _mission_car else sto)


func _tick_m8(_delta: float) -> void:
	var blockade := BarnaulMapLayout.POIS["park_potok"]
	var indus := BarnaulMapLayout.POIS["park_indus"]
	if _step == 1:
		if is_instance_valid(_mission_car) and GameManager.current_car == _mission_car:
			# Ставим баррикаду из 2 джипов Хрома на выезде с Потока
			for off in [Vector3(-3.5, 0.7, 0.0), Vector3(3.5, 0.7, 0.0)]:
				var blk := _spawn_car("res://scenes/entities/car_suv.tscn", blockade + off, 90.0, Color(0.08, 0.08, 0.10))
				if blk != null:
					_entities.append(blk)
			_step = 2
			_set_obj("1.8 Прощай, Поток", "Протараньте кордон Хрома на выезде с Потока!", blockade)
	elif _step == 2:
		if _player_pos().distance_to(blockade) <= 32.0 and not _drive_by_started:
			_drive_by_started = true
			_m8_trigger_finale_drive_by()
	elif _step == 3:
		if _player_pos().distance_to(indus) <= 26.0:
			_m8_outro()


func _m8_trigger_finale_drive_by() -> void:
	var tok := _token
	_busy = true
	var indus := BarnaulMapLayout.POIS["park_indus"]
	GameManager.select_weapon("shotgun")
	MusicManager.set_mission_music("flower_in_hurricane", MusicManager.VAR_FULL_DROP, 0.45)
	GameManager.set_mission_wanted(3, "Прорыв кордона на Потоке!", _player_pos())
	for i in range(2):
		var cp := _player_pos() - _mission_car.global_transform.basis.z * (28.0 + float(i) * 14.0) if is_instance_valid(_mission_car) else (_player_pos() + Vector3(float(i) * 14.0 - 7.0, 0.0, -26.0))
		var ch := _spawn_car_on_road("res://scenes/entities/car_suv.tscn", cp, _player_pos(), Color(0.08, 0.08, 0.10))
		if ch != null:
			ch.ai_controlled = true
			ch.ai_mode = "PURSUIT"
			ch.ai_ram_mode = false
			ch.ai_target = _player_pos()
			_set_car_route(ch, _player_pos())
			_chaser_cars.append(ch)
	await CharacterSwitchManager.force_switch_to("alya", "drive_by", {
		"car": _mission_car,
		"destination": indus,
		"speed_kmh": 68.0,
		"continuous": false,
	})
	if _token != tok:
		return
	_step_timer = 0.0
	_busy = false
	_step = 3
	_set_obj("1.8 Прощай, Поток", "DRIVE-BY с дробовиком за Алю: отбейте джипы Хрома и ДПС на прорыве в Индустриальный!", indus)


func _m8_outro() -> void:
	var tok := _token
	_busy = true
	var indus := BarnaulMapLayout.POIS["park_indus"]
	GameManager.clear_wanted()
	if GameManager.is_drive_by_active:
		await CharacterSwitchManager.force_switch_to("oleg", "return_driver")
	_place_player_on_foot(indus)
	await CutsceneManager.play_story_beat(
		"cs_ch1_m8_outro",
		indus,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.6, 0.0, -1.0), "anim": "Car_Exhausted_Rest"}],
		[
			{"spk": "Аля", "txt": "Ушли... Поток за спиной, Олег. Силикон теперь знает наши имена."},
			{"spk": "Олег", "txt": "Значит, играем по-крупному. Увидимся у «Галактики»."},
		],
		"Car_Exhausted_Rest", "", "flower_in_hurricane", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	GameManager.mission_banner_requested.emit("ГЛАВА I ПРОЙДЕНА", "«ПОСЛЕДНЯЯ СМЕНА» завершена • +15 000 ₽", false)
	_complete_current_mission(15000)


# ==============================================================================
# ОБЩИЕ ХЕЛПЕРЫ ГЛАВЫ I
# ==============================================================================
func _complete_current_mission(reward: int = 2000) -> void:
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
		p.global_position = pos + Vector3(0.0, 0.2, 0.0)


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
	GameManager.set_interaction_prompt("ch1_mission", "", false, 9)


func _spawn_car(scene_path: String, pos: Vector3, yaw_deg: float, paint: Color, track_for_cleanup: bool = true) -> CarBase:
	var world := GameManager.world_node
	if not is_instance_valid(world) or not ResourceLoader.exists(scene_path):
		return null
	var pk := load(scene_path) as PackedScene
	if pk == null:
		return null
	var car := pk.instantiate() as CarBase
	if car == null:
		return null
	car.default_paint_color = paint
	if track_for_cleanup:
		car.is_player_home_car = false
	world.add_child(car)
	car.teleport_to(pos, yaw_deg)
	if track_for_cleanup:
		_entities.append(car)
	return car


func _set_car_route(car: CarBase, dst: Vector3) -> void:
	if not is_instance_valid(car) or not is_instance_valid(GameManager.world_node) or not GameManager.world_node.has_method("get_road_graph"):
		return
	var rg := GameManager.world_node.call("get_road_graph") as RoadGraph
	if rg != null:
		var r := rg.find_smoothed_path(rg.get_nearest_road_point(car.global_position), rg.get_nearest_road_point(dst), 3.2)
		if r.size() >= 2:
			car.set_ai_route(r)


func _spawn_car_on_road(scene_path: String, near_pos: Vector3, face_toward: Vector3, paint: Color, track_for_cleanup: bool = true) -> CarBase:
	var spawn_pos := near_pos + Vector3(0.0, 0.58, 0.0)
	var yaw_deg := 0.0
	if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
		var rg := GameManager.world_node.call("get_road_graph") as RoadGraph
		if rg != null:
			var rp := rg.get_nearest_road_point(near_pos)
			spawn_pos = Vector3(rp.x, rp.y + 0.58, rp.z)
			var dir := face_toward - rp
			if dir.length_squared() > 0.1:
				yaw_deg = rad_to_deg(atan2(dir.x, dir.z))
	return _spawn_car(scene_path, spawn_pos, yaw_deg, paint, track_for_cleanup)


func _spawn_enemy(pos: Vector3, enemy_type: String, weapon: String, hp_val: float) -> Node3D:
	var world := GameManager.world_node
	var pk := load("res://scenes/entities/npc_enemy.tscn") as PackedScene
	if not is_instance_valid(world) or pk == null:
		return null
	var en := pk.instantiate() as Node3D
	en.set("enemy_type", enemy_type)
	en.set("equipped_weapon", weapon)
	en.set("max_hp", hp_val)
	en.set("aggro_range", 42.0)
	pos = _safe_pos(pos, 2.2)
	world.add_child(en)
	en.global_position = pos + Vector3(0.0, 0.35, 0.0)
	_entities.append(en)
	_enemies.append(en)
	return en


func _spawn_quest_actor(npc_id: String, disp_name: String, pos: Vector3, anim: String) -> Node3D:
	var world := GameManager.world_node
	var pk := load("res://scenes/entities/npc_quest.tscn") as PackedScene
	if not is_instance_valid(world) or pk == null:
		return null
	var q := pk.instantiate() as Node3D
	q.set("npc_id", npc_id)
	q.set("display_name", disp_name)
	q.set("default_anim", anim)
	pos = _safe_pos(pos, 2.2)
	world.add_child(q)
	q.global_position = pos + Vector3(0.0, 0.25, 0.0)
	_entities.append(q)
	return q


func _spawn_shooting_target(pos: Vector3) -> StaticBody3D:
	## Интерактивная 3D-мишень/бутылка для тира за СТО в Миссии 2 (реагирует на take_damage от выстрела ПМ!).
	var world := GameManager.world_node
	if not is_instance_valid(world):
		return null
	var script_src := """extends StaticBody3D
signal shattered
var _dead := false
func take_damage(_amt: float, _from: Vector3 = Vector3.ZERO, _dir: Vector3 = Vector3.ZERO) -> bool:
	if _dead:
		return false
	_dead = true
	shattered.emit()
	queue_free()
	return true
"""
	var sc := GDScript.new()
	sc.source_code = script_src
	sc.reload()

	var body := StaticBody3D.new()
	body.set_script(sc)
	body.collision_layer = 8
	body.collision_mask = 0
	body.position = pos

	var col := CollisionShape3D.new()
	var cyl_s := CylinderShape3D.new()
	cyl_s.radius = 0.26
	cyl_s.height = 0.85
	col.shape = cyl_s
	body.add_child(col)

	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.16
	cm.bottom_radius = 0.20
	cm.height = 0.72
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.22, 0.28)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.30, 0.35)
	mat.emission_energy_multiplier = 0.7
	mi.material_override = mat
	body.add_child(mi)

	body.connect("shattered", func() -> void:
		_targets_left = maxi(0, _targets_left - 1)
		GameManager.notify("Попадание! Осталось мишеней: %d" % _targets_left)
	)
	world.add_child(body)
	return body


func _alive_enemies() -> int:
	var alive := 0
	for e in _enemies:
		if is_instance_valid(e) and not bool(e.get("is_dead")):
			alive += 1
	return alive


func _update_chaser_targets() -> void:
	var ppos := _player_pos()
	for c in _chaser_cars:
		if is_instance_valid(c) and not c.is_destroyed:
			c.ai_target = ppos
