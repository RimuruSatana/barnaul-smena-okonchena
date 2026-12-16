extends Node
## Менеджер сюжетной кампании из 8 миссий, GPS-маяка и свободного режима.

signal mission_started(mission_id: int, title: String)
signal mission_completed(mission_id: int, title: String)
signal campaign_completed()

const MISSION_TITLES := {
	1: "Глава 1: Последняя смена",
	2: "Глава 2: Сосед по гаражу",
	3: "Глава 3: Первый грязный рубль",
	4: "Глава 4: Чужой ларёк",
	5: "Глава 5: Заводской металл",
	6: "Глава 6: Чёрная бухгалтерия",
	7: "Глава 7: Тачка босса",
	8: "Глава 8: Стрелка на Арбате",
	9: "Глава 9: Последний счёт",
	10: "Глава 10: Смена окончена",
}
const TOTAL_CHAPTERS := 10
const POS_OLD_TOWN_CLIENT := BarnaulMapLayout.POIS["old_town_client"]
const POS_LENTA_BACK_EXIT := BarnaulMapLayout.POIS["lenta_back_exit"]

const POS_FACTORY := BarnaulMapLayout.POIS["factory"]
const POS_OLEG_SPAWN := BarnaulMapLayout.POIS["oleg_spawn"]
const POS_HOME_CAR_SPAWN := BarnaulMapLayout.POIS["home_car_spawn"]
const POS_OLEG_YARD := BarnaulMapLayout.POIS["oleg_yard"]
const POS_MARIA_1 := BarnaulMapLayout.POIS["maria_1"]
const POS_STO_1 := BarnaulMapLayout.POIS["sto_1"]
const POS_VALERCHIK := BarnaulMapLayout.POIS["valerchik"]
const POS_YARCHE_MAL := BarnaulMapLayout.POIS["yarche_mal"]
const POS_OKTYABRYA := BarnaulMapLayout.POIS["oktyabrya"]
const POS_SEVEN := BarnaulMapLayout.POIS["seven"]
const POS_TRAKT_START := BarnaulMapLayout.POIS["trakt_start"]
const POS_VILLA := BarnaulMapLayout.POIS["villa"]
const POS_STO_2 := BarnaulMapLayout.POIS["sto_2"]
const POS_GRILNITSA := BarnaulMapLayout.POIS["grilnitsa"]
const POS_RIVERFRONT := BarnaulMapLayout.POIS["riverfront"]
const POS_LENTA := BarnaulMapLayout.POIS["lenta"]
const POS_NEW_BRIDGE_RAMP := BarnaulMapLayout.POIS["new_bridge_ramp"]
const POS_NEW_BRIDGE := BarnaulMapLayout.POIS["new_bridge"]

var current_mission_id: int = 0
var current_step: int = 0
var mission_active: bool = false
var campaign_finished: bool = false

var _step_busy: bool = false
var _mission_run_token: int = 0
var _watched_cs_1a: bool = false
var _arrested_during_step: bool = false
var _m2_kolya_debt_given: bool = false
var _m8_reached_bridge_ramp: bool = false
var _mission_entities: Array[Node] = []
var _tracked_enemies: Array[Node] = []
var _mission_car: Node3D = null
var _chase_car: Node3D = null
var _mission_pickup: Area3D = null
var _mission_kolya: Node3D = null
var _kolya_freed: bool = false
var _robbery_done_flag: bool = false
var _sto_used_flag: bool = false
var _pickup_collected_flag: bool = false

var _holdout_timer: float = 0.0
var _holdout_wave_idx: int = 0
var _gazelle_wp_idx: int = 0
var _gazelle_waypoints: Array[Vector3] = [
	BarnaulMapLayout.POIS["oktyabrya"] + Vector3(30.0, 0.8, 70.0),
	BarnaulMapLayout.POIS["tsum"] + Vector3(38.0, 0.8, 0.0),
	BarnaulMapLayout.POIS["grilnitsa"] + Vector3(120.0, 0.8, -80.0),
	BarnaulMapLayout.POIS["oktyabrya"] + Vector3(-20.0, 0.8, 40.0),
]

const Chapter1MissionsScript := preload("res://scripts/missions/chapter1_missions.gd")
const Chapter2MissionsScript := preload("res://scripts/missions/chapter2_missions.gd")
const Chapter3MissionsScript := preload("res://scripts/missions/chapter3_missions.gd")
const Chapter4MissionsScript := preload("res://scripts/missions/chapter4_missions.gd")

var _ch1: Chapter1MissionsScript = null
var _ch2: Chapter2MissionsScript = null
var _ch3: Chapter3MissionsScript = null
var _ch4: Chapter4MissionsScript = null
var _beacon_root: Node3D = null
var _beacon_pillar: MeshInstance3D = null
var _beacon_diamond: MeshInstance3D = null
var _beacon_time: float = 0.0
var _beacon_should_be_visible: bool = false
var next_story_mission_id: int = 0
var _story_beacon: Node3D = null
var _story_beacon_pos: Vector3 = Vector3.ZERO
var _story_prompt_shown: bool = false
var _story_beacon_need_exit: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_ch1 = Chapter1MissionsScript.new() as Chapter1MissionsScript
	_ch1.setup(self)
	_ch2 = Chapter2MissionsScript.new() as Chapter2MissionsScript
	_ch2.setup(self)
	_ch3 = Chapter3MissionsScript.new() as Chapter3MissionsScript
	_ch3.setup(self)
	_ch4 = Chapter4MissionsScript.new() as Chapter4MissionsScript
	_ch4.setup(self)
	GameManager.mission_objective_changed.connect(_on_objective_changed)
	GameManager.player_arrested.connect(_on_player_arrested)
	GameManager.cutscene_started.connect(_on_cutscene_started)
	GameManager.cutscene_ended.connect(_on_cutscene_ended)


func _unhandled_input(event: InputEvent) -> void:
	if mission_active:
		if _ch1 != null and _ch1.is_handling(current_mission_id) and _ch1.handle_unhandled_input(event):
			get_viewport().set_input_as_handled()
		elif _ch2 != null and _ch2.is_handling(current_mission_id) and _ch2.handle_unhandled_input(event):
			get_viewport().set_input_as_handled()
		elif _ch3 != null and _ch3.is_handling(current_mission_id) and _ch3.handle_unhandled_input(event):
			get_viewport().set_input_as_handled()
		elif _ch4 != null and _ch4.is_handling(current_mission_id) and _ch4.handle_unhandled_input(event):
			get_viewport().set_input_as_handled()


func _on_cutscene_started(_cutscene_id: String) -> void:
	if is_instance_valid(_beacon_root):
		_beacon_root.visible = false


func _on_cutscene_ended(_cutscene_id: String) -> void:
	if is_instance_valid(_beacon_root):
		_beacon_root.visible = _beacon_should_be_visible and GameManager.has_mission_target and not GameManager.in_cutscene


func _on_player_arrested(_fine: int) -> void:
	if mission_active:
		_arrested_during_step = true


func _process(delta: float) -> void:
	_update_beacon_visual(delta)

	if not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	if GameManager.hp <= 0.0:
		return

	if not mission_active:
		_tick_story_beacon(delta)
		return
	if _step_busy:
		return

	if _ch1 != null and _ch1.is_handling(current_mission_id):
		_ch1.process(delta)
		return
	if _ch2 != null and _ch2.is_handling(current_mission_id):
		_ch2.process(delta)
		return
	if _ch3 != null and _ch3.is_handling(current_mission_id):
		_ch3.process(delta)
		return
	if _ch4 != null and _ch4.is_handling(current_mission_id):
		_ch4.process(delta)
		return

	match current_mission_id:
		1: _process_mission_1(delta)
		2: _process_chapter_2(delta)
		3: _process_mission_2(delta)
		4: _process_mission_3(delta)
		5: _process_mission_4(delta)
		6: _process_mission_5(delta)
		7: _process_mission_6(delta)
		8: _process_mission_7(delta)
		9: _process_chapter_9(delta)
		10: _process_mission_8(delta)


func start_campaign() -> void:
	campaign_finished = false
	_watched_cs_1a = false
	GameManager.free_roam_mode = false
	start_mission(1)


func resume_from_checkpoint(mission_id: int) -> void:
	campaign_finished = false
	GameManager.free_roam_mode = false
	var target_id := clampi(mission_id, 1, TOTAL_CHAPTERS)
	# При загрузке сохранения никогда не переигрываем вступительную катсцену
	_watched_cs_1a = true
	start_mission(target_id, false)


func start_free_roam() -> void:
	_mission_run_token += 1
	_cleanup_mission_entities()
	_clear_story_beacon()
	next_story_mission_id = 0
	if _ch1 != null:
		_ch1.cleanup()
	if _ch2 != null:
		_ch2.cleanup()
	if _ch3 != null:
		_ch3.cleanup()
	if _ch4 != null:
		_ch4.cleanup()
	_step_busy = false
	_arrested_during_step = false
	mission_active = false
	current_mission_id = 0
	current_step = 0
	GameManager.free_roam_mode = true
	GameManager.hero_switch_locked = false
	GameManager.set_mission_wanted_lock(false)
	var mmus := get_node_or_null("/root/MusicManager")
	if mmus != null and mmus.has_method("clear_mission_music"):
		mmus.call("clear_mission_music")
	var csm := get_node_or_null("/root/CharacterSwitchManager")
	if csm != null and csm.has_method("ensure_partner_in_safehouse"):
		csm.call("ensure_partner_in_safehouse", true)
	GameManager.robbery_progress_changed.emit(false, 0.0, "")
	GameManager.set_mission_objective(
		"Свободный город",
		"Исследуйте Барнаул, грабьте магазины, тюнингуйте авто на СТО и катайтесь по Новому мосту.",
		Vector3.ZERO,
		false
	)
	GameManager.mission_banner_requested.emit("СВОБОДНЫЙ РЕЖИМ", "Весь Барнаул и арсенал открыты", false)


func restart_current_mission() -> void:
	if current_mission_id >= 1 and current_mission_id <= 40:
		start_mission(current_mission_id)
	else:
		start_free_roam()


func start_mission(mission_id: int, auto_save: bool = true) -> void:
	_mission_run_token += 1
	_cleanup_mission_entities()
	_clear_story_beacon()
	next_story_mission_id = 0
	if _ch1 != null:
		_ch1.cleanup()
	if _ch2 != null:
		_ch2.cleanup()
	if _ch3 != null:
		_ch3.cleanup()
	if _ch4 != null:
		_ch4.cleanup()
	_step_busy = false
	_arrested_during_step = false
	_m2_kolya_debt_given = false
	_m8_reached_bridge_ramp = false
	_robbery_done_flag = false
	_sto_used_flag = false
	_pickup_collected_flag = false
	_kolya_freed = false
	_holdout_timer = 0.0
	_holdout_wave_idx = 0
	_gazelle_wp_idx = 0

	current_mission_id = clampi(mission_id, 1, 40)
	current_step = 0
	mission_active = true
	GameManager.set_mission_wanted_lock(true)
	GameManager.robbery_progress_changed.emit(false, 0.0, "")
	if auto_save:
		GameManager.save_checkpoint("chapter_%d" % current_mission_id)

	var title: String = MISSION_TITLES.get(current_mission_id, "Миссия %d" % current_mission_id)
	if current_mission_id >= 1 and current_mission_id <= STORY_40_CATALOG.size():
		title = str(STORY_40_CATALOG[current_mission_id - 1]["title"])
	mission_started.emit(current_mission_id, title)
	if not (current_mission_id == 1 and not _watched_cs_1a):
		GameManager.mission_banner_requested.emit(title, "Миссия начата", false)
		var vm_s := get_node_or_null("/root/VoiceManager")
		if vm_s != null and vm_s.has_method("play_sfx"):
			vm_s.call("play_sfx", "mission_start", -3.5)

	if _ch1 != null and _ch1.is_handling(current_mission_id):
		_ch1.start_mission(current_mission_id, _mission_run_token)
		return
	if _ch2 != null and _ch2.is_handling(current_mission_id):
		_ch2.start_mission(current_mission_id, _mission_run_token)
		return
	if _ch3 != null and _ch3.is_handling(current_mission_id):
		_ch3.start_mission(current_mission_id, _mission_run_token)
		return
	if _ch4 != null and _ch4.is_handling(current_mission_id):
		_ch4.start_mission(current_mission_id, _mission_run_token)
		return

	match current_mission_id:
		1: _enter_m1_step0()
		2: _enter_ch2_step0()
		3: _enter_m2_step0()
		4: _enter_m3_step0()
		5: _enter_m4_step0()
		6: _enter_m5_step0()
		7: _enter_m6_step0()
		8: _enter_m7_step0()
		9: _enter_ch9_step0()
		10: _enter_m8_step0()


func notify_robbery_completed(shop_name: String, pos: Vector3) -> void:
	if not mission_active:
		return
	if current_mission_id == 3 and current_step == 2 and pos.distance_to(POS_MARIA_1) < 28.0:
		_robbery_done_flag = true
	elif "Мария" in shop_name and current_mission_id == 3 and current_step == 2:
		_robbery_done_flag = true


func notify_sto_used(_garage_name: String, _car: Node3D) -> void:
	if not mission_active:
		return
	if (current_mission_id == 3 and current_step == 3) or (current_mission_id == 7 and current_step == 4):
		_sto_used_flag = true


# ==============================================================================
# МИССИЯ 1: ПОСЛЕДНЯЯ СМЕНА (GTA 6 ИНТРО ГЛАВЫ I → ПРОХОДНАЯ БАРНАУЛМАША)
# ==============================================================================
func _enter_m1_step0() -> void:
	if not _watched_cs_1a:
		var token := _mission_run_token
		_step_busy = true
		await CutsceneManager.play_cutscene_by_id("cs_ch1_intro")
		if _mission_run_token != token:
			return
		await CutsceneManager.play_cutscene_by_id("cs_1a")
		if _mission_run_token != token:
			return
		_step_busy = false
		_watched_cs_1a = true
		if not mission_active or current_mission_id != 1:
			return
		GameManager.mission_banner_requested.emit(MISSION_TITLES[1], "Глава начата", false)
	else:
		if not GameManager.loaded_from_save:
			_reset_m1_factory_start()
		else:
			GameManager.loaded_from_save = false

	_ensure_home_car_available(POS_HOME_CAR_SPAWN)
	current_step = 1
	_arrested_during_step = false
	var car_pos := POS_HOME_CAR_SPAWN
	if is_instance_valid(GameManager.player_home_car):
		car_pos = GameManager.player_home_car.global_position
	GameManager.set_mission_objective(
		MISSION_TITLES[1],
		"Сядьте в ВАЗ-2109 [E] у проходной",
		car_pos,
		true
	)


func _reset_m1_factory_start() -> void:
	GameManager.clear_wanted()
	if is_instance_valid(GameManager.player_node):
		var p := GameManager.player_node
		if p.has_method("force_exit_car"):
			p.call("force_exit_car")
		if p.has_method("revive_at"):
			p.call("revive_at", POS_OLEG_SPAWN)
		else:
			p.global_position = POS_OLEG_SPAWN
		if p.has_method("reset_action_anim"):
			p.call("reset_action_anim")
	GameManager.set_hp(GameManager.max_hp)
	GameManager.set_stamina(GameManager.max_stamina)
	_ensure_home_car_available(POS_HOME_CAR_SPAWN, true)


func _ensure_home_car_available(fallback_pos: Vector3, force_teleport: bool = false) -> void:
	var car := GameManager.player_home_car
	var needs_spawn := not is_instance_valid(car) or car.is_queued_for_deletion()
	var is_dead_car := (not needs_spawn) and bool(car.get("is_destroyed"))
	if needs_spawn:
		var packed := load("res://scenes/entities/car_2109.tscn") as PackedScene
		var world := _get_world()
		if packed == null or world == null:
			return
		var spawned := packed.instantiate() as Node3D
		spawned.name = "OlegVaz2109"
		spawned.set("is_player_home_car", true)
		world.add_child(spawned)
		GameManager.player_home_car = spawned
		car = spawned
		force_teleport = true
	if is_dead_car:
		car.set("is_destroyed", false)
		car.set("hp", float(car.get("max_hp")))
		force_teleport = true
	if force_teleport and is_instance_valid(car):
		car.set("is_destroyed", false)
		car.set("hp", float(car.get("max_hp")))
		if car.has_method("teleport_to"):
			car.call("teleport_to", fallback_pos, 90.0)
		else:
			car.global_position = fallback_pos
			car.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		if car.has_method("apply_tuning"):
			car.call("apply_tuning", GameManager.car_tuning)


func _process_mission_1(_delta: float) -> void:
	match current_step:
		1:
			if not is_instance_valid(GameManager.player_home_car) or bool(GameManager.player_home_car.get("is_destroyed")):
				var respawn_car_pos := POS_HOME_CAR_SPAWN
				if is_instance_valid(GameManager.player_node) and GameManager.player_node.global_position.distance_to(POS_HOME_CAR_SPAWN) > 65.0:
					respawn_car_pos = GameManager.player_node.global_position + Vector3(6.0, 0.6, 0.0)
				_ensure_home_car_available(respawn_car_pos, true)
				GameManager.notify("ВАЗ-2109 отремонтирована и подана рядом!")
			if is_instance_valid(GameManager.player_home_car):
				_set_objective_cached(
					MISSION_TITLES[1],
					"Сядьте в ВАЗ-2109 [E] у проходной",
					GameManager.player_home_car.global_position,
					true
				)
			if is_instance_valid(GameManager.current_car):
				current_step = 2
				GameManager.set_mission_objective(
					MISSION_TITLES[1],
					"Езжайте к «Марии-Два» №1 (следуйте за жёлтым маркером)",
					POS_MARIA_1,
					true
				)
		2:
			if _player_dist_to(POS_MARIA_1) <= 22.0:
				current_step = 3
				GameManager.mission_combat_blocks_robbery = true
				_tracked_enemies = _spawn_enemies(
					[Vector3(-152.0, 0.2, -374.5), Vector3(-147.5, 0.2, -375.5)],
					"bandit",
					"none",
					false,
					75.0
				)
				GameManager.notify("Коллекторы у входа! Разберитесь с ними (ЛКМ — удар)!")
				GameManager.set_mission_objective(
					MISSION_TITLES[1],
					"Разберитесь с коллекторами у входа (ЛКМ — удар) (0/2)",
					_get_nearest_alive_tracked_pos(POS_MARIA_1),
					true
				)
		3:
			var alive := _count_alive_tracked()
			var killed := 2 - alive
			var nearest_pos := _get_nearest_alive_tracked_pos(POS_MARIA_1)
			_set_objective_cached(
				MISSION_TITLES[1],
				"Разберитесь с коллекторами у входа (ЛКМ — удар) (%d/2)" % killed,
				nearest_pos,
				true
			)
			if alive == 0:
				GameManager.mission_combat_blocks_robbery = false
				_arrested_during_step = false
				current_step = 4
				GameManager.set_mission_wanted(1, "Драка на Потоке", POS_MARIA_1)
				GameManager.set_mission_objective(
					MISSION_TITLES[1],
					"Скройтесь от ДПС (уйдите из поля зрения) и вернитесь во двор Олега",
					POS_OLEG_YARD,
					true
				)
		4:
			if _arrested_during_step:
				_arrested_during_step = false
				GameManager.notify("Штраф уплачен — доберитесь до двора Олега на Потоке!")
			if GameManager.wanted_level == 0:
				if _check_arrival(POS_OLEG_YARD, 24.0, true):
					var token := _mission_run_token
					current_step = 5
					_step_busy = true
					await CutsceneManager.play_cutscene_by_id("cs_1b")
					if _mission_run_token != token:
						return
					_step_busy = false
					if not mission_active or current_mission_id != 1 or current_step != 5:
						return
					_complete_mission(1, 800)
			else:
				GameManager.set_interaction_prompt("mission_exit_car", "", false, 50)


# ==============================================================================
# ГЛАВА 3 (бывш. Миссия 2): ПЕРВЫЙ ГРЯЗНЫЙ РУБЛЬ
# ==============================================================================
func _enter_m2_step0() -> void:
	current_step = 0
	GameManager.set_mission_objective(
		MISSION_TITLES[3],
		"Поезжайте в СТО «На Коленке» в гаражах Потока",
		POS_STO_1,
		true
	)


func _process_mission_2(_delta: float) -> void:
	match current_step:
		0:
			if _check_arrival(POS_STO_1, 18.0, true):
				var token := _mission_run_token
				current_step = 1
				_step_busy = true
				await CutsceneManager.play_cutscene_by_id("cs_2a")
				if _mission_run_token != token:
					return
				_step_busy = false
				if not mission_active or current_mission_id != 3:
					return
				_reset_nearby_robbery(POS_MARIA_1)
				_robbery_done_flag = false
				current_step = 2
				GameManager.set_mission_objective(
					MISSION_TITLES[3],
					"Зайдите в «Марию-Два» №1 и ограбьте кассу (удерживайте [E])",
					POS_MARIA_1,
					true
				)
		2:
			if _robbery_done_flag:
				current_step = 3
				_sto_used_flag = false
				_arrested_during_step = false
				_m2_kolya_debt_given = false
				GameManager.set_mission_wanted(2, "Ограбление кассы", POS_MARIA_1)
				GameManager.set_mission_objective(
					MISSION_TITLES[3],
					"Заезжайте в СТО «На Коленке» №1 и перекрасьте авто (500 ₽)",
					POS_STO_1,
					true
				)
		3:
			if _arrested_during_step:
				_arrested_during_step = false
				GameManager.notify("Задержание не снимает задачу — заезжайте в СТО №1 и перекрасьте авто!")
			if not _sto_used_flag and _player_dist_to(POS_STO_1) <= 20.0 and GameManager.money < 500:
				var deficit := 500 - GameManager.money
				GameManager.add_money(deficit)
				if not _m2_kolya_debt_given:
					_m2_kolya_debt_given = true
					GameManager.notify("Дядя Коля выручил в долг (+%d ₽) — загоняйте авто на перекраску!" % deficit)
			if _sto_used_flag:
				var token := _mission_run_token
				current_step = 4
				GameManager.clear_wanted()
				_step_busy = true
				await CutsceneManager.play_cutscene_by_id("cs_2b")
				if _mission_run_token != token:
					return
				_step_busy = false
				if not mission_active or current_mission_id != 3 or current_step != 4:
					return
				GameManager.notify("Открыт полный СТО-тюнинг и Лавка Валерчика!")
				_complete_mission(3, 1500)


# ==============================================================================
# ГЛАВА 4 (бывш. Миссия 3): ЧУЖОЙ ЛАРЁК (14-й ГАРАЖ ВАЛЕРЧИКА)
# ==============================================================================
func _enter_m3_step0() -> void:
	current_step = 0
	GameManager.set_mission_objective(
		MISSION_TITLES[4],
		"Поезжайте к Лавке Валерчика (14-й гараж на Потоке)",
		POS_VALERCHIK,
		true
	)


func _process_mission_3(_delta: float) -> void:
	match current_step:
		0:
			if _check_arrival(POS_VALERCHIK, 16.0, true):
				var token := _mission_run_token
				current_step = 1
				_step_busy = true
				await CutsceneManager.play_cutscene_by_id("cs_3a")
				if _mission_run_token != token:
					return
				_step_busy = false
				if not mission_active or current_mission_id != 4:
					return
				GameManager.grant_weapon("pm", 32)
				GameManager.notify("Получен Пистолет ПМ (+32 патрона)! Клавиша [2]")
				current_step = 2
				GameManager.set_mission_objective(
					MISSION_TITLES[4],
					"Езжайте к «Ярче-Темнее» на ул. Малахова",
					POS_YARCHE_MAL,
					true
				)
		2:
			if _player_dist_to(POS_YARCHE_MAL) <= 28.0:
				current_step = 3
				GameManager.set_mission_police_grace(75.0)
				_tracked_enemies = _spawn_enemies([
					Vector3(-508.0, 0.2, 102.0),
					Vector3(-514.0, 0.2, 104.0),
					Vector3(-506.0, 0.2, 118.0),
					Vector3(-515.0, 0.2, 116.0),
				], "bandit", "pm")
				GameManager.set_mission_objective(
					MISSION_TITLES[4],
					"Ликвидируйте бойцов Силикона (0/4)",
					_get_nearest_alive_tracked_pos(POS_YARCHE_MAL),
					true
				)
		3:
			var alive := _count_alive_tracked()
			_set_objective_cached(
				MISSION_TITLES[4],
				"Ликвидируйте бойцов Силикона (%d/4)" % (4 - alive),
				_get_nearest_alive_tracked_pos(POS_YARCHE_MAL),
				true
			)
			if alive == 0:
				GameManager.trigger_kill_slowmo(1.05, 0.35)
				current_step = 4
				_pickup_collected_flag = false
				_spawn_mission_pickup(Vector3(-510.0, 0.6, 114.0), "Кейс с общаком")
				GameManager.set_mission_objective(
					MISSION_TITLES[4],
					"Заберите кейс с деньгами у магазина",
					Vector3(-510.0, 0.6, 114.0),
					true
				)
		4:
			if _pickup_collected_flag:
				current_step = 5
				_arrested_during_step = false
				GameManager.set_mission_police_grace(0.0)
				GameManager.add_money(3000)
				GameManager.notify("Подобран кейс: +3000 ₽!")
				GameManager.set_mission_wanted(2, "Перестрелка на Малахова", POS_YARCHE_MAL)
				GameManager.set_mission_objective(
					MISSION_TITLES[4],
					"Скройтесь от 2 звёзд розыска и вернитесь к СТО №1",
					POS_STO_1,
					true
				)
		5:
			if _arrested_during_step:
				_arrested_during_step = false
				GameManager.set_mission_wanted(2, "Повторная попытка ухода от ДПС", _get_player_pos())
				GameManager.notify("Арест не считается за уход от погони! Скройтесь от 2 звёзд или перекрасьтесь в СТО!")
				return
			if GameManager.wanted_level == 0:
				_set_objective_cached(
					MISSION_TITLES[4],
					"Погоня снята! Подъедьте к СТО «На Коленке» №1 к Коле",
					POS_STO_1,
					true
				)
				if _check_arrival(POS_STO_1, 24.0, false):
					var token := _mission_run_token
					current_step = 6
					_step_busy = true
					await CutsceneManager.play_cutscene_by_id("cs_3b")
					if _mission_run_token != token:
						return
					_step_busy = false
					if not mission_active or current_mission_id != 4 or current_step != 6:
						return
					_complete_mission(4, 2500)


# ==============================================================================
# ГЛАВА 5 (бывш. Миссия 4): ЗАВОДСКОЙ МЕТАЛЛ
# ==============================================================================
func _enter_m4_step0() -> void:
	current_step = 0
	GameManager.set_mission_objective(
		MISSION_TITLES[5],
		"Отправляйтесь на Площадь Октября",
		POS_OKTYABRYA,
		true
	)


func _process_mission_4(_delta: float) -> void:
	match current_step:
		0:
			if _check_arrival(POS_OKTYABRYA, 50.0, true):
				var token := _mission_run_token
				current_step = 1
				_step_busy = true
				await CutsceneManager.play_cutscene_by_id("cs_4a")
				if _mission_run_token != token:
					return
				_step_busy = false
				if not mission_active or current_mission_id != 5:
					return
				_mission_car = _spawn_vehicle("res://scenes/entities/car_gazelle.tscn", Vector3(10.0, 0.8, -140.0), 0.0)
				if is_instance_valid(_mission_car):
					_mission_car.set("ai_controlled", true)
					_mission_car.set("ai_stop_distance", 4.0)
					_gazelle_wp_idx = 1
					_mission_car.set("ai_target", _gazelle_waypoints[_gazelle_wp_idx])
				current_step = 2
				GameManager.set_mission_objective(
					MISSION_TITLES[5],
					"Повредите ГАЗель до <35% (сейчас 100%)",
					Vector3(10.0, 0.8, -140.0),
					true
				)
		2:
			if not is_instance_valid(_mission_car) or bool(_mission_car.get("is_destroyed")):
				_fail_and_retry("«ГАЗель» с грузом уничтожена! Начинаем этап заново...")
				return
			var g_pos := _mission_car.global_position
			var wp := _gazelle_waypoints[_gazelle_wp_idx]
			if g_pos.distance_to(wp) < 18.0:
				_gazelle_wp_idx = (_gazelle_wp_idx + 1) % _gazelle_waypoints.size()
				_mission_car.set("ai_target", _gazelle_waypoints[_gazelle_wp_idx])

			var cur_hp := float(_mission_car.get("hp"))
			var max_hp := maxf(1.0, float(_mission_car.get("max_hp")))
			var pct := int(round((cur_hp / max_hp) * 100.0))
			_set_objective_cached(
				MISSION_TITLES[5],
				"Повредите ГАЗель до <35%% (сейчас %d%%)" % pct,
				g_pos,
				true
			)
			if cur_hp <= max_hp * 0.35:
				_mission_car.set("ai_controlled", false)
				_mission_car.set("hp", maxf(cur_hp, max_hp * 0.42))
				if _mission_car is RigidBody3D:
					(_mission_car as RigidBody3D).linear_velocity *= 0.2
				GameManager.notify("«ГАЗель» остановлена! Садитесь за руль и гоните на Поток!")
				current_step = 3
				GameManager.set_mission_objective(
					MISSION_TITLES[5],
					"Сядьте в «ГАЗель» и доставьте её к гаражам Потока",
					POS_VALERCHIK,
					true
				)
		3:
			if not is_instance_valid(_mission_car) or bool(_mission_car.get("is_destroyed")):
				_fail_and_retry("«ГАЗель» уничтожена! Перезапуск миссии...")
				return
			var target_dest := _mission_car.global_position if GameManager.current_car != _mission_car else POS_VALERCHIK
			var hint := "Сядьте в «ГАЗель» ([E])" if GameManager.current_car != _mission_car else "Доставьте «ГАЗель» к гаражам Потока"
			_set_objective_cached(MISSION_TITLES[5], hint, target_dest, true)
			if _mission_car.global_position.distance_to(POS_VALERCHIK) <= 20.0 and GameManager.current_car == _mission_car:
				var token := _mission_run_token
				current_step = 4
				_step_busy = true
				if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("force_exit_car"):
					GameManager.player_node.call("force_exit_car")
				await CutsceneManager.play_cutscene_by_id("cs_4b")
				if _mission_run_token != token:
					return
				_step_busy = false
				if not mission_active or current_mission_id != 5 or current_step != 4:
					return
				if GameManager.current_car == _mission_car and is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("force_exit_car"):
					GameManager.player_node.call("force_exit_car")
				var valerchik_car_pos := Vector3(190.0, 0.7, -476.0)
				var home_missing_or_destroyed := (
					not is_instance_valid(GameManager.player_home_car)
					or GameManager.player_home_car.is_queued_for_deletion()
					or bool(GameManager.player_home_car.get("is_destroyed"))
				)
				_ensure_home_car_available(valerchik_car_pos, false)
				if is_instance_valid(GameManager.player_home_car):
					var home_car := GameManager.player_home_car
					var dist_to_valerchik := home_car.global_position.distance_to(POS_VALERCHIK)
					if home_car.has_method("repair_and_restore"):
						home_car.call("repair_and_restore")
					if home_missing_or_destroyed or dist_to_valerchik > 40.0:
						if home_car.has_method("teleport_to"):
							home_car.call("teleport_to", valerchik_car_pos, 180.0)
						else:
							home_car.global_position = valerchik_car_pos
							home_car.rotation_degrees = Vector3(0.0, 180.0, 0.0)
				if "shotgun" not in GameManager.unlocked_shop_weapons:
					GameManager.unlocked_shop_weapons.append("shotgun")
				if "aksu" not in GameManager.unlocked_shop_weapons:
					GameManager.unlocked_shop_weapons.append("aksu")
				GameManager.grant_weapon("shotgun", 14)
				GameManager.notify("Открыты Обрез БМ-16 [3] и АКС-74У [4] в Лавке Валерчика!")
				_complete_mission(5, 4500)


# ==============================================================================
# ГЛАВА 6 (бывш. Миссия 5): ЧЁРНАЯ БУХГАЛТЕРИЯ
# ==============================================================================
func _enter_m5_step0() -> void:
	current_step = 0
	GameManager.set_mission_objective(
		MISSION_TITLES[6],
		"Поезжайте к супермаркету «Семёрочка» в Центре",
		POS_SEVEN,
		true
	)


func _process_mission_5(delta: float) -> void:
	match current_step:
		0:
			if _check_arrival(POS_SEVEN, 24.0, true):
				var token := _mission_run_token
				current_step = 1
				_step_busy = true
				await CutsceneManager.play_cutscene_by_id("cs_5a")
				if _mission_run_token != token:
					return
				_step_busy = false
				if not mission_active or current_mission_id != 6:
					return
				_tracked_enemies = _spawn_enemies([
					Vector3(52.0, 0.2, 93.0),
					Vector3(64.0, 0.2, 95.0),
					Vector3(55.0, 0.2, 106.0),
					Vector3(62.0, 0.2, 106.0),
				], "guard", "pm")
				GameManager.set_mission_police_grace(75.0)
				current_step = 2
				GameManager.set_mission_objective(
					MISSION_TITLES[6],
					"Зачистите охрану «Семёрочки» (0/4)",
					_get_nearest_alive_tracked_pos(POS_SEVEN),
					true
				)
		2:
			var alive := _count_alive_tracked()
			_set_objective_cached(
				MISSION_TITLES[6],
				"Зачистите охрану «Семёрочки» (%d/4)" % (4 - alive),
				_get_nearest_alive_tracked_pos(POS_SEVEN),
				true
			)
			if alive == 0:
				GameManager.trigger_kill_slowmo(1.05, 0.35)
				current_step = 3
				_arrested_during_step = false
				_holdout_timer = 30.0
				_holdout_wave_idx = 0
				GameManager.set_mission_wanted(3, "Ограбление «Семёрочки»", POS_SEVEN)
				GameManager.notify("Запущен взлом сейфа! Держите оборону 30 секунд!")
		3:
			if _arrested_during_step:
				_arrested_during_step = false
				GameManager.notify("Вас задержали — вернитесь к «Семёрочке» и завершите взлом сейфа!")
			if _player_dist_to(POS_SEVEN) <= 26.0:
				if GameManager.wanted_level < 3:
					GameManager.set_mission_wanted(3, "Ограбление «Семёрочки»", POS_SEVEN)
				_holdout_timer = maxf(0.0, _holdout_timer - delta)
				var prog := 1.0 - (_holdout_timer / 30.0)
				GameManager.robbery_progress_changed.emit(true, prog, "Взлом сейфа «Семёрочки»: %.0fс" % ceilf(_holdout_timer))
				_set_objective_cached(
					MISSION_TITLES[6],
					"Удерживайте позицию у сейфа (%.0f сек)" % ceilf(_holdout_timer),
					POS_SEVEN,
					true
				)
				if _holdout_wave_idx == 0 and _holdout_timer <= 20.0:
					_holdout_wave_idx = 1
					_spawn_enemies([Vector3(38.0, 0.2, 85.0), Vector3(72.0, 0.2, 86.0)], "guard", "shotgun")
				elif _holdout_wave_idx == 1 and _holdout_timer <= 10.0:
					_holdout_wave_idx = 2
					_spawn_enemies([Vector3(42.0, 0.2, 118.0), Vector3(68.0, 0.2, 118.0)], "guard", "aksu")

				if _holdout_timer <= 0.0:
					GameManager.robbery_progress_changed.emit(false, 1.0, "")
					GameManager.set_mission_police_grace(0.0)
					current_step = 4
					_arrested_during_step = false
					GameManager.set_mission_objective(
						MISSION_TITLES[6],
						"Скройтесь от 3 звёзд розыска и вернитесь на СТО №1",
						POS_STO_1,
						true
					)
			else:
				_set_objective_cached(
					MISSION_TITLES[6],
					"Вернитесь к «Семёрочке» для завершения взлома!",
					POS_SEVEN,
					true
				)
		4:
			if _arrested_during_step:
				_arrested_during_step = false
				GameManager.set_mission_wanted(3, "Повторная попытка ухода от ДПС", _get_player_pos())
				GameManager.notify("Арест не считается за уход от погони! Уйдите от 3 звёзд или перекрасьтесь в СТО!")
				return
			if GameManager.wanted_level == 0:
				_set_objective_cached(
					MISSION_TITLES[6],
					"Погоня снята! Подъедьте к СТО «На Коленке» №1",
					POS_STO_1,
					true
				)
				if _check_arrival(POS_STO_1, 24.0, false):
					var token := _mission_run_token
					current_step = 5
					_step_busy = true
					await CutsceneManager.play_cutscene_by_id("cs_5b")
					if _mission_run_token != token:
						return
					_step_busy = false
					if not mission_active or current_mission_id != 6 or current_step != 5:
						return
					_complete_mission(6, 7000)


# ==============================================================================
# ГЛАВА 7 (бывш. Миссия 6): ТАЧКА БОССА
# ==============================================================================
func _enter_m6_step0() -> void:
	current_step = 0
	GameManager.set_mission_objective(
		MISSION_TITLES[7],
		"Поезжайте к началу Змеиногорского тракта",
		POS_TRAKT_START,
		true
	)


func _process_mission_6(_delta: float) -> void:
	match current_step:
		0:
			if _check_arrival(POS_TRAKT_START, 28.0, true):
				var token := _mission_run_token
				current_step = 1
				_step_busy = true
				await CutsceneManager.play_cutscene_by_id("cs_6a")
				if _mission_run_token != token:
					return
				_step_busy = false
				if not mission_active or current_mission_id != 7:
					return
				_mission_car = _spawn_vehicle("res://scenes/entities/car_suv.tscn", Vector3(-592.0, 0.7, 572.0), -135.0)
				if is_instance_valid(_mission_car) and _mission_car.has_method("apply_tuning"):
					_mission_car.call("apply_tuning", {
						"color_index": 2,
						"engine_level": 1,
						"armor_level": 1,
						"tire_mode": "offroad",
						"spoiler": false,
						"tint": true,
						"alloys": true,
					})
				_tracked_enemies = _spawn_enemies([
					Vector3(-585.0, 0.2, 566.0),
					Vector3(-598.0, 0.2, 565.0),
					Vector3(-588.0, 0.2, 582.0),
					Vector3(-604.0, 0.2, 578.0),
				], "guard", "aksu")
				GameManager.set_mission_police_grace(75.0)
				current_step = 2
				GameManager.set_mission_objective(
					MISSION_TITLES[7],
					"Зачистите охрану виллы Силикона (0/4)",
					_get_nearest_alive_tracked_pos(POS_VILLA),
					true
				)
		2:
			if not is_instance_valid(_mission_car) or bool(_mission_car.get("is_destroyed")):
				_fail_and_retry("Внедорожник Силикона уничтожен! Перезапуск этапа...")
				return
			var alive := _count_alive_tracked()
			_set_objective_cached(
				MISSION_TITLES[7],
				"Зачистите охрану виллы Силикона (%d/4)" % (4 - alive),
				_get_nearest_alive_tracked_pos(POS_VILLA),
				true
			)
			if alive == 0:
				GameManager.trigger_kill_slowmo(1.05, 0.35)
				current_step = 3
				GameManager.set_mission_objective(
					MISSION_TITLES[7],
					"Угоните бронированный внедорожник Силикона ([E])",
					_mission_car.global_position,
					true
				)
		3:
			if not is_instance_valid(_mission_car) or bool(_mission_car.get("is_destroyed")):
				_fail_and_retry("Внедорожник Силикона уничтожен! Перезапуск этапа...")
				return
			_set_objective_cached(
				MISSION_TITLES[7],
				"Угоните бронированный внедорожник Силикона ([E])",
				_mission_car.global_position,
				true
			)
			if GameManager.current_car == _mission_car:
				current_step = 4
				_sto_used_flag = false
				GameManager.set_mission_wanted(3, "Угон элитного внедорожника", POS_VILLA)
				var dps1 := _spawn_vehicle("res://scenes/entities/car_dps.tscn", Vector3(-460.0, 0.7, 455.0), 45.0)
				if is_instance_valid(dps1):
					dps1.set("ai_controlled", true)
					dps1.set("ai_ram_mode", true)
					dps1.set("ai_target", _get_player_pos())
					if dps1.has_method("set_siren"):
						dps1.set("has_siren", true)
						dps1.call("set_siren", true)
					_chase_car = dps1
				GameManager.set_mission_objective(
					MISSION_TITLES[7],
					"Прорвитесь через тракт и ДПС в СТО «На Коленке» №2!",
					POS_STO_2,
					true
				)
		4:
			if not is_instance_valid(_mission_car) or bool(_mission_car.get("is_destroyed")):
				_fail_and_retry("Внедорожник Силикона уничтожен! Перезапуск этапа...")
				return
			if is_instance_valid(_chase_car) and not bool(_chase_car.get("is_destroyed")):
				_chase_car.set("ai_target", _get_player_pos())
			if GameManager.current_car != _mission_car:
				_set_objective_cached(
					MISSION_TITLES[7],
					"Вернитесь в угнанный внедорожник",
					_mission_car.global_position,
					true
				)
			else:
				_set_objective_cached(
					MISSION_TITLES[7],
					"Прорвитесь через тракт и ДПС в СТО «На Коленке» №2!",
					POS_STO_2,
					true
				)
				if _mission_car.global_position.distance_to(POS_STO_2) <= 18.0 or _sto_used_flag:
					var token := _mission_run_token
					current_step = 5
					GameManager.clear_wanted()
					_step_busy = true
					await CutsceneManager.play_cutscene_by_id("cs_6b")
					if _mission_run_token != token:
						return
					_step_busy = false
					if not mission_active or current_mission_id != 7 or current_step != 5:
						return
					_complete_mission(7, 9000)


# ==============================================================================
# ГЛАВА 8 (бывш. Миссия 7): СТРЕЛКА НА АРБАТЕ
# ==============================================================================
func _enter_m7_step0() -> void:
	current_step = 0
	GameManager.set_mission_objective(
		MISSION_TITLES[8],
		"Мчите в Старый город к «Грильнице №0» на Мало-Тобольской",
		POS_GRILNITSA,
		true
	)


func _process_mission_7(_delta: float) -> void:
	match current_step:
		0:
			if _check_arrival(POS_GRILNITSA, 26.0, true):
				var token := _mission_run_token
				current_step = 1
				_step_busy = true
				await CutsceneManager.play_cutscene_by_id("cs_7a")
				if _mission_run_token != token:
					return
				_step_busy = false
				if not mission_active or current_mission_id != 8:
					return
				_spawn_captive_kolya(Vector3(-80.0, 0.2, 362.0))
				_tracked_enemies = _spawn_enemies([
					Vector3(-75.0, 0.2, 351.0),
					Vector3(-85.0, 0.2, 352.0),
					Vector3(-74.0, 0.2, 360.0),
					Vector3(-86.0, 0.2, 360.0),
					Vector3(-78.0, 0.2, 345.0),
					Vector3(-82.5, 0.2, 360.5),
				], "bandit", "pm")
				GameManager.set_mission_police_grace(75.0)
				current_step = 2
				GameManager.set_mission_objective(
					MISSION_TITLES[8],
					"Перебейте бандитов у «Грильницы» (0/6)",
					_get_nearest_alive_tracked_pos(POS_GRILNITSA),
					true
				)
		2:
			var alive := _count_alive_tracked()
			_set_objective_cached(
				MISSION_TITLES[8],
				"Перебейте бандитов у «Грильницы» (%d/6)" % (6 - alive),
				_get_nearest_alive_tracked_pos(POS_GRILNITSA),
				true
			)
			if alive == 0:
				GameManager.trigger_kill_slowmo(1.05, 0.35)
				current_step = 3
				GameManager.set_mission_objective(
					MISSION_TITLES[8],
					"Подойдите к Дяде Коле и освободите его ([E])",
					Vector3(-80.0, 0.2, 362.0),
					true
				)
		3:
			if is_instance_valid(_mission_kolya) and not _kolya_freed:
				var d := _player_dist_to(_mission_kolya.global_position)
				if d <= 3.6 and GameManager.current_car == null:
					GameManager.set_interaction_prompt("mission_kolya", "[E] Освободить Дядю Колю", true, 15)
					if Input.is_action_just_pressed("interact"):
						_kolya_freed = true
				else:
					GameManager.set_interaction_prompt("mission_kolya", "", false, 15)
			if _kolya_freed:
				GameManager.set_interaction_prompt("mission_kolya", "", false, 15)
				if is_instance_valid(_mission_kolya):
					var freed_kolya := _mission_kolya
					_mission_kolya = null
					freed_kolya.call("set_hands_up", false)
					freed_kolya.call("play_quest_anim", "Run")
					freed_kolya.set_physics_process(false)
					freed_kolya.call("play_anim", "Run")
					var run_target := POS_RIVERFRONT
					if is_instance_valid(GameManager.player_home_car):
						run_target = GameManager.player_home_car.global_position
					elif is_instance_valid(GameManager.player_node):
						run_target = GameManager.player_node.global_position
					var dir := Vector3(
						run_target.x - freed_kolya.global_position.x,
						0.0,
						run_target.z - freed_kolya.global_position.z
					)
					var dist_to_target := dir.length()
					if dist_to_target < 0.01:
						dir = Vector3(0.0, 0.0, -1.0)
					else:
						dir = dir / dist_to_target
					freed_kolya.call("face_direction", dir, 1.0)
					var move_dest := freed_kolya.global_position + dir * minf(maxf(dist_to_target, 4.0), 10.0)
					var tw := freed_kolya.create_tween()
					tw.tween_property(freed_kolya, "global_position", move_dest, 2.5)
					tw.finished.connect(func() -> void:
						if is_instance_valid(freed_kolya):
							freed_kolya.queue_free()
					)
				var ambush_car := _spawn_vehicle("res://scenes/entities/car_sedan.tscn", Vector3(-42.0, 0.7, 320.0), -90.0)
				if is_instance_valid(ambush_car):
					ambush_car.set("ai_controlled", true)
					ambush_car.set("ai_ram_mode", true)
					ambush_car.set("ai_target", _get_player_pos())
					_chase_car = ambush_car
				_spawn_enemies([Vector3(-44.0, 0.2, 324.0), Vector3(-39.0, 0.2, 316.0)], "bandit", "aksu")
				GameManager.notify("Коля освобождён и бежит к машине — встречаемся на набережной у Речного вокзала! Засада на выезде!")
				current_step = 4
				GameManager.set_mission_objective(
					MISSION_TITLES[8],
					"Уходите от засады и езжайте на набережную Оби к Речному вокзалу",
					POS_RIVERFRONT,
					true
				)
		4:
			if is_instance_valid(_chase_car) and not bool(_chase_car.get("is_destroyed")):
				_chase_car.set("ai_target", _get_player_pos())
			if _check_arrival(POS_RIVERFRONT, 26.0, true):
				var token := _mission_run_token
				current_step = 5
				_step_busy = true
				await CutsceneManager.play_cutscene_by_id("cs_7b")
				if _mission_run_token != token:
					return
				_step_busy = false
				if not mission_active or current_mission_id != 8 or current_step != 5:
					return
				_complete_mission(8, 11000)


# ==============================================================================
# ГЛАВА 10 (ФИНАЛ): СМЕНА ОКОНЧЕНА — ОПЕРАЦИЯ «ЛЕНТА-ВЕРЁВКА»
# ==============================================================================
func _enter_m8_step0() -> void:
	current_step = 0
	GameManager.set_mission_objective(
		MISSION_TITLES[10],
		"Отправляйтесь к гипермаркету «Лента-Верёвка» на финальный штурм",
		POS_LENTA,
		true
	)


func _process_mission_8(delta: float) -> void:
	match current_step:
		0:
			if _check_arrival(POS_LENTA, 28.0, true):
				var token := _mission_run_token
				current_step = 1
				_step_busy = true
				await CutsceneManager.play_cutscene_by_id("cs_8a")
				if _mission_run_token != token:
					return
				_step_busy = false
				if not mission_active or current_mission_id != 10:
					return
				GameManager.mission_combat_blocks_robbery = true
				_tracked_enemies = _spawn_enemies([
					Vector3(150.0, 0.2, 434.0),
					Vector3(170.0, 0.2, 434.0),
					Vector3(152.0, 0.2, 448.0),
					Vector3(168.0, 0.2, 448.0),
					Vector3(162.0, 0.2, 448.0),
				], "guard", "aksu")
				var boss := _spawn_enemies([Vector3(160.0, 0.2, 444.0)], "boss_silikon", "aksu", true)
				_tracked_enemies.append_array(boss)
				GameManager.set_mission_police_grace(75.0)
				current_step = 2
				GameManager.set_mission_objective(
					MISSION_TITLES[10],
					"Победите охрану и самого Силикона (0/6)",
					_get_nearest_alive_tracked_pos(POS_LENTA),
					true
				)
		2:
			var alive := _count_alive_tracked()
			_set_objective_cached(
				MISSION_TITLES[10],
				"Победите охрану и Силикона (%d/6)" % (6 - alive),
				_get_nearest_alive_tracked_pos(POS_LENTA),
				true
			)
			if alive == 0:
				current_step = 3
				_holdout_timer = 45.0
				_holdout_wave_idx = 0
				GameManager.set_mission_police_grace(50.0)
				GameManager.set_mission_wanted(4, "Штурм гипермаркета «Лента-Верёвка»", POS_LENTA)
				GameManager.notify("Силикон повержен! К входу на полной скорости несётся броневик ОМОНа!")
				_run_lenta_omon_drift_arrival(_mission_run_token)
		3:
			if _player_dist_to(POS_LENTA) <= 30.0:
				_holdout_timer = maxf(0.0, _holdout_timer - delta)
				var prog := 1.0 - (_holdout_timer / 45.0)
				GameManager.robbery_progress_changed.emit(true, prog, "Взлом главного хранилища: %.0fс" % ceilf(_holdout_timer))
				_set_objective_cached(
					MISSION_TITLES[10],
					"Держите оборону против ОМОНа (%.0f сек)" % ceilf(_holdout_timer),
					POS_LENTA,
					true
				)
				if _holdout_wave_idx == 0 and _holdout_timer <= 28.0:
					_holdout_wave_idx = 1
					_spawn_police_wave([Vector3(152.0, 0.2, 415.0), Vector3(168.0, 0.2, 415.0)], "omon")
				elif _holdout_wave_idx == 1 and _holdout_timer <= 12.0:
					_holdout_wave_idx = 2
					_spawn_police_wave([Vector3(156.0, 0.2, 414.0), Vector3(164.0, 0.2, 414.0)], "omon")

				if _holdout_timer <= 0.0:
					GameManager.robbery_progress_changed.emit(false, 1.0, "")
					GameManager.mission_combat_blocks_robbery = false
					_mission_car = _spawn_vehicle("res://scenes/entities/car_sedan.tscn", Vector3(196.0, 0.7, 462.0), 90.0)
					if is_instance_valid(_mission_car):
						_mission_car.call("apply_tuning", {
							"color_index": 2, "engine_level": 3, "armor_level": 2,
							"tire_mode": "city", "spoiler": true, "tint": true, "alloys": true
						})
					current_step = 4
					GameManager.notify("Деньги у нас! Бегите к чёрному ходу (справа сзади) к машине отхода!")
					GameManager.set_mission_objective(
						MISSION_TITLES[10],
						"Прорвитесь к чёрному ходу и сядьте в машину отхода",
						Vector3(196.0, 0.7, 462.0),
						true
					)
			else:
				_set_objective_cached(
					MISSION_TITLES[10],
					"Вернитесь к главному хранилищу «Ленты-Верёвки»!",
					POS_LENTA,
					true
				)
		4:
			var getaway_alive := is_instance_valid(_mission_car) and not bool(_mission_car.get("is_destroyed"))
			if getaway_alive:
				_set_objective_cached(
					MISSION_TITLES[10],
					"Прорвитесь к чёрному ходу и сядьте в машину отхода",
					_mission_car.global_position,
					true
				)
				if GameManager.current_car == _mission_car:
					_m8_reached_bridge_ramp = false
					current_step = 5
					GameManager.set_mission_objective(
						MISSION_TITLES[10],
						"Гоните к заезду на Новый мост через Обь!",
						POS_NEW_BRIDGE_RAMP,
						true
					)
			else:
				_set_objective_cached(
					MISSION_TITLES[10],
					"Машина отхода потеряна — найдите любой транспорт и гоните к Новому мосту!",
					POS_NEW_BRIDGE_RAMP,
					true
				)
				if is_instance_valid(GameManager.current_car):
					_m8_reached_bridge_ramp = false
					current_step = 5
					GameManager.set_mission_objective(
						MISSION_TITLES[10],
						"Гоните к заезду на Новый мост через Обь!",
						POS_NEW_BRIDGE_RAMP,
						true
					)
		5:
			if not _m8_reached_bridge_ramp:
				if _player_dist_to(POS_NEW_BRIDGE_RAMP) <= 28.0 or _player_dist_to(POS_NEW_BRIDGE) <= 200.0:
					_m8_reached_bridge_ramp = true
					GameManager.set_mission_objective(
						MISSION_TITLES[10],
						"Прорвитесь по Новому мосту через Обь!",
						POS_NEW_BRIDGE,
						true
					)
			if _player_dist_to(POS_NEW_BRIDGE) <= 28.0:
				var token := _mission_run_token
				current_step = 6
				GameManager.clear_wanted()
				_step_busy = true
				await CutsceneManager.play_cutscene_by_id("cs_8b")
				if _mission_run_token != token:
					return
				_step_busy = false
				if not mission_active or current_mission_id != 10 or current_step != 6:
					return
				_complete_mission(10, 50000)


# ==============================================================================
# ОБЩИЕ ХЕЛПЕРЫ
# ==============================================================================
func _set_objective_cached(title: String, desc: String, target_pos: Vector3 = Vector3.ZERO, has_target: bool = false) -> void:
	if (
		GameManager.current_objective_title == title
		and GameManager.current_objective_desc == desc
		and GameManager.current_target_pos.is_equal_approx(target_pos)
		and GameManager.has_mission_target == has_target
	):
		return
	GameManager.set_mission_objective(title, desc, target_pos, has_target)


# ==============================================================================
# ГЛАВА 2 (СЮЖЕТ 2.0): СОСЕД ПО ГАРАЖУ (СПОКОЙНАЯ ХАЛТУРА С КОЛЕЙ И ВАЛЕРЧИКОМ)
# ==============================================================================
func _enter_ch2_step0() -> void:
	current_step = 1
	GameManager.set_mission_objective(
		MISSION_TITLES[2],
		"Поговорите с Дядей Колей во дворе на Потоке (выйдите из машины)",
		POS_OLEG_YARD,
		true
	)


func _process_chapter_2(_delta: float) -> void:
	if current_step == 1:
		if _player_dist_to(POS_OLEG_YARD) < 9.0:
			if is_instance_valid(GameManager.current_car):
				GameManager.set_interaction_prompt("mission_exit_car", "Выйдите из машины [E], чтобы поговорить с Колей", true, 50)
				return
			GameManager.set_interaction_prompt("mission_exit_car", "", false, 50)
			var token := _mission_run_token
			current_step = 15
			_step_busy = true
			await CutsceneManager.play_cutscene_by_id("cs_ch2_yard")
			if _mission_run_token != token:
				return
			_step_busy = false
			if not mission_active or current_mission_id != 2 or current_step != 15:
				return
			# Спавним клиентский седан в Старом городе
			var world := _get_world()
			var sedan_pk := load("res://scenes/entities/car_sedan.tscn") as PackedScene
			if world != null and sedan_pk != null:
				var car := sedan_pk.instantiate() as Node3D
				car.name = "ClientSedan_Ch2"
				world.add_child(car)
				car.global_position = POS_OLD_TOWN_CLIENT
				_mission_car = car
				_mission_entities.append(car)
			current_step = 2
			GameManager.set_mission_objective(
				MISSION_TITLES[2],
				"Заберите клиентский седан в Старом городе и отгоните на СТО «На Коленке» №1",
				POS_OLD_TOWN_CLIENT,
				true
			)
	elif current_step == 2:
		if not is_instance_valid(_mission_car) or bool(_mission_car.get("is_destroyed")):
			_fail_and_retry("Клиентская машина уничтожена!")
			return
		if GameManager.current_car == _mission_car:
			GameManager.set_mission_objective(
				MISSION_TITLES[2],
				"Доставьте клиентский седан на СТО «На Коленке» №1",
				POS_STO_1,
				true
			)
			if _mission_car.global_position.distance_to(POS_STO_1) < 15.0:
				current_step = 3
				GameManager.notify("Отлично! Теперь познакомьтесь с Валерчиком в 14-м гараже.")
				GameManager.set_mission_objective(
					MISSION_TITLES[2],
					"Зайдите в 14-й гараж к Валерчику (пешком)",
					POS_VALERCHIK,
					true
				)
	elif current_step == 3:
		if _check_arrival(POS_VALERCHIK, 14.0, true):
			var token := _mission_run_token
			current_step = 4
			_step_busy = true
			await CutsceneManager.play_cutscene_by_id("cs_ch2_garage")
			if _mission_run_token != token:
				return
			_step_busy = false
			if not mission_active or current_mission_id != 2 or current_step != 4:
				return
			_complete_mission(2, 900)


# ==============================================================================
# ГЛАВА 9 (СЮЖЕТ 2.0): ПОСЛЕДНИЙ СЧЁТ (ПОДГОТОВКА ОТХОДА У «ЛЕНТЫ-ВЕРЁВКИ»)
# ==============================================================================
func _enter_ch9_step0() -> void:
	current_step = 1
	GameManager.set_mission_objective(
		MISSION_TITLES[9],
		"Встретьтесь с Колей и Валерчиком у 14-го гаража (выйдите из машины)",
		POS_VALERCHIK,
		true
	)


func _process_chapter_9(_delta: float) -> void:
	if current_step == 1:
		if _player_dist_to(POS_VALERCHIK) < 10.0:
			if is_instance_valid(GameManager.current_car):
				GameManager.set_interaction_prompt("mission_exit_car", "Выйдите из машины [E] для обсуждения плана", true, 50)
				return
			GameManager.set_interaction_prompt("mission_exit_car", "", false, 50)
			var token := _mission_run_token
			current_step = 15
			_step_busy = true
			await CutsceneManager.play_cutscene_by_id("cs_ch9_plan")
			if _mission_run_token != token:
				return
			_step_busy = false
			if not mission_active or current_mission_id != 9 or current_step != 15:
				return
			current_step = 2
			GameManager.set_mission_objective(
				MISSION_TITLES[9],
				"Припаркуйте машину отхода у запасного выхода «Ленты-Верёвки»",
				POS_LENTA_BACK_EXIT,
				true
			)
	elif current_step == 2:
		if _player_dist_to(POS_LENTA_BACK_EXIT) < 14.0:
			if is_instance_valid(GameManager.current_car):
				GameManager.set_interaction_prompt("mission_exit_car", "Выйдите из машины [E] на позиции у запасного выхода", true, 50)
				return
			GameManager.set_interaction_prompt("mission_exit_car", "", false, 50)
			current_step = 3
			_complete_mission(9, 1200)


func _complete_mission(id: int, cash_reward: int) -> void:
	var real_id := current_mission_id if current_mission_id > 0 else id
	var token := _mission_run_token
	current_step = 99
	_step_busy = true
	GameManager.set_mission_police_grace(0.0)
	_cleanup_mission_entities()
	GameManager.add_money(cash_reward)
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "mission_complete", -2.0)
	var title: String = MISSION_TITLES.get(real_id, "Глава %d" % real_id)
	GameManager.mission_banner_requested.emit("ГЛАВА ПРОЙДЕНА!", "%s (+%d ₽)" % [title, cash_reward], true)
	mission_completed.emit(real_id, title)
	var next_ch := mini(real_id + 1, TOTAL_CHAPTERS)
	GameManager.save_checkpoint("chapter_%d_done" % real_id, next_ch)

	if real_id < TOTAL_CHAPTERS:
		await get_tree().create_timer(2.2).timeout
		if _mission_run_token == token and GameManager.game_started and not GameManager.free_roam_mode:
			start_mission(real_id + 1)
	else:
		campaign_finished = true
		mission_active = false
		GameManager.unlock_free_roam_loadout()
		campaign_completed.emit()
		await get_tree().create_timer(2.0).timeout
		if _mission_run_token == token and GameManager.game_started:
			start_free_roam()


func _fail_and_retry(reason: String) -> void:
	var token := _mission_run_token
	_step_busy = true
	GameManager.notify(reason)
	_cleanup_mission_entities()
	await get_tree().create_timer(2.0).timeout
	if _mission_run_token != token:
		return
	_step_busy = false
	if GameManager.game_started and not GameManager.free_roam_mode:
		start_mission(current_mission_id)


func _get_player_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node.global_position
	return Vector3.ZERO


func _player_dist_to(pos: Vector3) -> float:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car.global_position.distance_to(pos)
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node.global_position.distance_to(pos)
	return 99999.0


func _check_arrival(pos: Vector3, radius: float, require_on_foot: bool = false) -> bool:
	if _player_dist_to(pos) > radius:
		GameManager.set_interaction_prompt("mission_exit_car", "", false, 50)
		return false
	if require_on_foot and is_instance_valid(GameManager.current_car):
		GameManager.set_interaction_prompt("mission_exit_car", "Выйдите из машины ([E]), чтобы начать", true, 50)
		return false
	GameManager.set_interaction_prompt("mission_exit_car", "", false, 50)
	return true


func _count_alive_tracked() -> int:
	var alive := 0
	for n in _tracked_enemies:
		if is_instance_valid(n) and not bool(n.get("is_dead")):
			alive += 1
	return alive


func _get_nearest_alive_tracked_pos(fallback: Vector3) -> Vector3:
	var p_pos := _get_player_pos()
	var best_pos := fallback
	var best_d2 := INF
	for n in _tracked_enemies:
		if is_instance_valid(n) and n is Node3D and not bool(n.get("is_dead")):
			var npos := (n as Node3D).global_position
			var d2 := p_pos.distance_squared_to(npos)
			if d2 < best_d2:
				best_d2 = d2
				best_pos = npos
	return best_pos


func _spawn_enemies(positions: Array, enemy_type: String, weapon: String, boss: bool = false, custom_max_hp: float = -1.0) -> Array[Node]:
	var out: Array[Node] = []
	var scene := load("res://scenes/entities/npc_enemy.tscn") as PackedScene
	var world := _get_world()
	if scene == null or world == null:
		return out
	for p_var in positions:
		var pos: Vector3 = p_var
		var e := scene.instantiate() as Node3D
		e.set("enemy_type", enemy_type)
		e.set("equipped_weapon", weapon)
		e.set("boss_silikon", boss)
		if custom_max_hp > 0.0:
			e.set("max_hp", custom_max_hp)
			e.set("hp", custom_max_hp)
		world.add_child(e)
		if custom_max_hp > 0.0:
			e.set("max_hp", custom_max_hp)
			e.set("hp", custom_max_hp)
		e.global_position = pos
		_mission_entities.append(e)
		out.append(e)
	return out


func _run_lenta_omon_drift_arrival(token: int) -> void:
	## Кинематографичный приезд броневика ОМОНа с жёстким дрифтом, криком в мегафон с эхом и высадкой бойцов.
	var omon := _spawn_vehicle("res://scenes/entities/car_omon.tscn", Vector3(102.0, 0.85, 396.0), -90.0)
	if not is_instance_valid(omon):
		return
	omon.set("has_siren", true)
	if omon.has_method("set_siren"):
		omon.call("set_siren", true)
	if omon is RigidBody3D:
		(omon as RigidBody3D).freeze = true

	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx_3d"):
		vm.call("play_sfx_3d", "car_engine_lvl3", Vector3(130.0, 1.0, 402.0), -2.0, 1.15)

	# 1. Скоростной подлёт к парковке (1.25с)
	var tw1 := create_tween()
	tw1.tween_property(omon, "global_position", Vector3(145.0, 0.85, 405.0), 1.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw1.finished
	if _mission_run_token != token or not is_instance_valid(omon):
		return

	# 2. Жёсткий дрифт с заносом кормы на +72° прямо перед главным входом (0.95с)
	if vm != null and vm.has_method("play_sfx_3d"):
		vm.call("play_sfx_3d", "tire_screech_loop", Vector3(158.0, 0.8, 412.0), 0.0, 1.05)
	var vfx := VfxManager.get_or_create(get_tree())
	if vfx != null:
		vfx.spawn_impact(Vector3(152.0, 0.35, 409.0), Vector3.UP, "concrete")
		vfx.spawn_impact(Vector3(158.0, 0.35, 412.0), Vector3.UP, "concrete")

	var tw2 := create_tween()
	tw2.set_parallel(true)
	tw2.tween_property(omon, "global_position", Vector3(160.0, 0.85, 412.0), 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw2.tween_property(omon, "rotation_degrees:y", -18.0, 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw2.finished
	if _mission_run_token != token or not is_instance_valid(omon):
		return

	# Ставим броневик на жёсткий ручник
	if omon is RigidBody3D:
		var rb := omon as RigidBody3D
		rb.freeze = false
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
	if omon is VehicleBody3D:
		(omon as VehicleBody3D).brake = 85.0
		(omon as VehicleBody3D).engine_force = 0.0

	# 3. Громкий приказ ОМОНа в мегафон с эхом на всю парковку!
	if vm != null and vm.has_method("play_voice"):
		vm.call(
			"play_voice",
			"omon_megaphone_lenta",
			"ОМОН (МЕГАФОН)",
			"Внимание! Здание окружено! Работает ОМОН! Бросить оружие и выходить с поднятыми руками!"
		)
	GameManager.notify("ОМОН (мегафон): «Здание окружено! Выходить с поднятыми руками!»")

	# 4. Через 2.3 сек из дверей броневика выбегает группа спецназа!
	await get_tree().create_timer(2.3).timeout
	if _mission_run_token != token or not is_instance_valid(omon):
		return
	var cpos := omon.global_position
	var right_v := omon.global_transform.basis.x.normalized()
	var back_v := omon.global_transform.basis.z.normalized()
	_spawn_police_wave([
		cpos + right_v * 2.4 + back_v * 1.2,
		cpos - right_v * 2.4 + back_v * 1.2,
		cpos + back_v * 3.4,
	], "omon")


func _spawn_police_wave(positions: Array, unit_type: String) -> void:
	var scene := load("res://scenes/entities/npc_police.tscn") as PackedScene
	var world := _get_world()
	if scene == null or world == null:
		return
	for p_var in positions:
		var pos: Vector3 = p_var
		var cop := scene.instantiate() as Node3D
		cop.set("unit_type", unit_type)
		world.add_child(cop)
		cop.global_position = pos
		_mission_entities.append(cop)


func _spawn_vehicle(scene_path: String, pos: Vector3, yaw_deg: float) -> Node3D:
	var scene := load(scene_path) as PackedScene
	var world := _get_world()
	if scene == null or world == null:
		return null
	var car := scene.instantiate() as Node3D
	world.add_child(car)
	car.global_position = pos
	car.rotation_degrees.y = yaw_deg
	_mission_entities.append(car)
	return car


func _spawn_captive_kolya(pos: Vector3) -> void:
	var scene := load("res://scenes/entities/npc_quest.tscn") as PackedScene
	var world := _get_world()
	if scene == null or world == null:
		return
	var k := scene.instantiate() as Node3D
	k.set("npc_id", "kolya")
	k.set("display_name", "Дядя Коля")
	world.add_child(k)
	k.global_position = pos
	k.call("set_hands_up", true)
	_mission_kolya = k
	_mission_entities.append(k)


func _spawn_mission_pickup(pos: Vector3, label_text: String) -> void:
	var world := _get_world()
	if world == null:
		return
	var area := Area3D.new()
	area.name = "MissionPickup"
	area.collision_layer = 16
	area.collision_mask = 2 | 4
	area.monitoring = true
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.4
	col.shape = sph
	area.add_child(col)

	var briefcase_path := "res://assets/blender/prop_briefcase.glb"
	var placed_glb := false
	if ResourceLoader.exists(briefcase_path):
		var packed := load(briefcase_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				inst.name = "BriefcaseModel"
				inst.scale = Vector3(1.25, 1.25, 1.25)
				area.add_child(inst)
				placed_glb = true

	if not placed_glb:
		var box := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(0.65, 0.35, 0.45)
		box.mesh = bmesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.15, 0.16, 0.18)
		mat.emission_enabled = true
		mat.emission = Color(0.95, 0.80, 0.20)
		mat.emission_energy_multiplier = 1.6
		box.material_override = mat
		area.add_child(box)

	var glow := OmniLight3D.new()
	glow.name = "PickupGlow"
	glow.position = Vector3(0.0, 0.45, 0.0)
	glow.light_color = Color(1.0, 0.78, 0.28)
	glow.light_energy = 0.8
	glow.omni_range = 3.5
	area.add_child(glow)

	area.body_entered.connect(func(body: Node) -> void:
		if body.is_in_group("player") or body == GameManager.current_car:
			_pickup_collected_flag = true
			GameManager.notify("Подобрано: %s" % label_text)
			if is_instance_valid(area):
				area.queue_free()
	)
	world.add_child(area)
	area.global_position = pos
	_mission_pickup = area
	_mission_entities.append(area)


func _reset_nearby_robbery(pos: Vector3) -> void:
	for node in get_tree().get_nodes_in_group("robbery_zones"):
		if node is Node3D and (node as Node3D).global_position.distance_to(pos) < 28.0:
			if node.has_method("reset_cooldown"):
				node.call("reset_cooldown")


func _cleanup_mission_entities() -> void:
	GameManager.mission_combat_blocks_robbery = false
	GameManager.set_interaction_prompt("mission_kolya", "", false, 15)
	GameManager.set_interaction_prompt("mission_exit_car", "", false, 50)
	for n in _mission_entities:
		if is_instance_valid(n):
			if n == GameManager.player_home_car:
				continue
			if n == GameManager.current_car and is_instance_valid(GameManager.player_node):
				if GameManager.player_node.has_method("force_exit_car"):
					GameManager.player_node.call("force_exit_car")
			n.queue_free()
	_mission_entities.clear()
	_tracked_enemies.clear()
	_mission_car = null
	_chase_car = null
	_mission_pickup = null
	_mission_kolya = null


func _get_world() -> Node3D:
	if is_instance_valid(GameManager.world_node):
		return GameManager.world_node
	return get_tree().current_scene as Node3D


# ==============================================================================
# 3D GPS-МАЯК НА КАРТЕ
# ==============================================================================
func _on_objective_changed(_title: String, desc: String, target_pos: Vector3, has_target: bool) -> void:
	_beacon_should_be_visible = has_target
	_ensure_beacon()
	if not is_instance_valid(_beacon_root):
		return
	_beacon_root.visible = has_target and not GameManager.in_cutscene
	if has_target:
		_beacon_root.global_position = target_pos
	if mission_active and desc != "" and current_step > 0:
		var vm := get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("play_sfx"):
			vm.call("play_sfx", "mission_step", -6.0)


func _ensure_beacon() -> void:
	if is_instance_valid(_beacon_root):
		return
	var world := _get_world()
	if world == null:
		return
	_beacon_root = Node3D.new()
	_beacon_root.name = "MissionGPSBeacon"
	_beacon_root.visible = false

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.85, 0.15, 0.36)

	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.6
	cyl.bottom_radius = 1.6
	cyl.height = 48.0
	cyl.radial_segments = 24
	_beacon_pillar = MeshInstance3D.new()
	_beacon_pillar.mesh = cyl
	_beacon_pillar.position = Vector3(0.0, 24.0, 0.0)
	_beacon_pillar.material_override = mat
	_beacon_root.add_child(_beacon_pillar)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.8
	ring_mesh.outer_radius = 2.35
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.position = Vector3(0.0, 0.25, 0.0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(1.0, 0.90, 0.22, 0.9)
	ring.material_override = rmat
	_beacon_root.add_child(ring)

	var diam := PrismMesh.new()
	diam.size = Vector3(1.6, 2.2, 1.6)
	_beacon_diamond = MeshInstance3D.new()
	_beacon_diamond.mesh = diam
	_beacon_diamond.position = Vector3(0.0, 4.2, 0.0)
	_beacon_diamond.rotation_degrees.x = 180.0
	_beacon_diamond.material_override = rmat
	_beacon_root.add_child(_beacon_diamond)

	world.add_child(_beacon_root)


func _update_beacon_visual(delta: float) -> void:
	if not is_instance_valid(_beacon_root) or not _beacon_root.visible:
		return
	_beacon_time += delta
	if is_instance_valid(_beacon_diamond):
		_beacon_diamond.rotation.y += 2.2 * delta
		_beacon_diamond.position.y = 4.2 + sin(_beacon_time * 3.5) * 0.45


# ==============================================================================
# КАТАЛОГ 40 МИССИЙ GTA 6 И ПЕРЕХОД ПО ЭТАПАМ (ДЛЯ DEVDEBUGMENU F9 И ЭТАПОВ 2-6)
# ==============================================================================
const STORY_40_CATALOG: Array[Dictionary] = [
	# Глава I: ПОСЛЕДНЯЯ СМЕНА (1-8) — РЕАЛИЗОВАНО В Chapter1Missions
	{"id": 1, "ch": 1, "title": "1.1 Пропуск в мусорку", "poi": "oleg_spawn", "track": "starting_from_zero"},
	{"id": 2, "ch": 1, "title": "1.2 Сосед по гаражу", "poi": "oleg_yard", "track": "getaway_driver"},
	{"id": 3, "ch": 1, "title": "1.3 Первый грязный рубль", "poi": "maria_1", "track": "eyes_down_2"},
	{"id": 4, "ch": 1, "title": "1.4 Попутчица с «Галактики»", "poi": "mall_galaxy", "track": "checked_out"},
	{"id": 5, "ch": 1, "title": "1.5 Запах палёного", "poi": "miziulinskaya", "track": "bird_in_hand_1"},
	{"id": 6, "ch": 1, "title": "1.6 Чужая касса", "poi": "maria_2", "track": "eyes_down_3"},
	{"id": 7, "ch": 1, "title": "1.7 Заводской металл", "poi": "factory", "track": "heavy_lifting"},
	{"id": 8, "ch": 1, "title": "1.8 Прощай, Поток (Финал Гл. I)", "poi": "sto_1", "track": "flower_in_hurricane"},
	# Глава II: ГОРЯЧИЙ АСФАЛЬТ (9-16) — РЕАЛИЗОВАНО В Chapter2Missions
	{"id": 9, "ch": 2, "title": "2.1 Короли Балтийской", "poi": "mall_galaxy", "track": "party_hard"},
	{"id": 10, "ch": 2, "title": "2.2 Чёрный вход в «Галактику»", "poi": "mall_galaxy", "track": "security_check"},
	{"id": 11, "ch": 2, "title": "2.3 Перехват у КПП", "poi": "cargo_terminal", "track": "train_wreck"},
	{"id": 12, "ch": 2, "title": "2.4 Подарок от Валерчика", "poi": "sto_1", "track": "heavy_lifting"},
	{"id": 13, "ch": 2, "title": "2.5 Инкассаторская «Газель»", "poi": "oktyabrya", "track": "cartel_heist_2"},
	{"id": 14, "ch": 2, "title": "2.6 Засада в Изумрудном", "poi": "park_izumrud", "track": "megamundo"},
	{"id": 15, "ch": 2, "title": "2.7 Самолёт без билета", "poi": "airport", "track": "emergency_landing"},
	{"id": 16, "ch": 2, "title": "2.8 Первый миллион (Финал Гл. II)", "poi": "oleg_yard", "track": "kidnap"},
	# Глава III: ЧЁРНЫЙ ТРАФИК (17-24) — РЕАЛИЗОВАНО В Chapter3Missions
	{"id": 17, "ch": 3, "title": "3.1 Пепелище", "poi": "oleg_yard", "track": "pusher"},
	{"id": 18, "ch": 3, "title": "3.2 Кортеж под шпилем", "poi": "dom_shpil", "track": "bird_in_hand_2"},
	{"id": 19, "ch": 3, "title": "3.3 Штурм Промбазы", "poi": "silikon_base", "track": "savage_glory"},
	{"id": 20, "ch": 3, "title": "3.4 Скорая без мигалок", "poi": "silikon_base", "track": "ambulance_ride"},
	{"id": 21, "ch": 3, "title": "3.5 Встреча с «Щукой»", "poi": "oktyabrya", "track": "bird_in_hand_3"},
	{"id": 22, "ch": 3, "title": "3.6 Вертолётная полоса", "poi": "trakt_start", "track": "vcia_takedown"},
	{"id": 23, "ch": 3, "title": "3.7 Бумаги Семёныча", "poi": "factory", "track": "nights_coming"},
	{"id": 24, "ch": 3, "title": "3.8 Месть Хрома (Финал Гл. III)", "poi": "sto_1", "track": "savage_glory"},
	# Глава IV: ОСАДА ЦЕНТРА (25-32)
	{"id": 25, "ch": 4, "title": "4.1 Кофе с майором", "poi": "grilnitsa", "track": "my_only_vice"},
	{"id": 26, "ch": 4, "title": "4.2 Подвал под «Семёркой»", "poi": "seven", "track": "eyes_down_4"},
	{"id": 27, "ch": 4, "title": "4.3 Заказ у ЦУМа", "poi": "tsum", "track": "precinct_2"},
	{"id": 28, "ch": 4, "title": "4.4 Свой среди чужих", "poi": "police_station", "track": "security_check"},
	{"id": 29, "ch": 4, "title": "4.5 Грязные разговоры", "poi": "riverfront", "track": "escort"},
	{"id": 30, "ch": 4, "title": "4.6 Лента под прицелом", "poi": "lenta_back_exit", "track": "from_the_vault"},
	{"id": 31, "ch": 4, "title": "4.7 Ворота на тракте", "poi": "trakt_start", "track": "pilot_pete"},
	{"id": 32, "ch": 4, "title": "4.8 Штурм виллы (Финал Гл. IV)", "poi": "villa", "track": "penthouse_1"},
	# Глава V: СМЕНА ОКОНЧЕНА (33-40)
	{"id": 33, "ch": 5, "title": "5.1 Подготовка в убежище", "poi": "miziulinskaya", "track": "vice_sunset"},
	{"id": 34, "ch": 5, "title": "5.2 Катер на Оби", "poi": "river_port", "track": "bird_in_hand_2"},
	{"id": 35, "ch": 5, "title": "5.3 Штурм виллы Силикона", "poi": "villa", "track": "penthouse_2"},
	{"id": 36, "ch": 5, "title": "5.4 Зал виллы: финал Силикона", "poi": "villa", "track": "penthouse_4"},
	{"id": 37, "ch": 5, "title": "5.5 Ограбление «Ленты-Верёвки»", "poi": "lenta", "track": "cartel_heist_4"},
	{"id": 38, "ch": 5, "title": "5.6 Ловушка Щукина на пирсе", "poi": "river_port", "track": "precinct_4"},
	{"id": 39, "ch": 5, "title": "5.7 Прорыв по Новому мосту", "poi": "new_bridge", "track": "checked_out"},
	{"id": 40, "ch": 5, "title": "5.8 Смена окончена (Финал)", "poi": "new_bridge", "track": "vice_sunrise"},
]


func get_40_mission_catalog() -> Array[Dictionary]:
	return STORY_40_CATALOG


func start_story_mission_40(mission_num: int) -> void:
	## Запуск любой миссии 1..40 из меню F9 DevDebugMenu.
	var idx := clampi(mission_num, 1, STORY_40_CATALOG.size()) - 1
	var entry: Dictionary = STORY_40_CATALOG[idx]
	GameManager.free_roam_mode = false
	GameManager.set_mission_wanted_lock(true)

	if mission_num >= 1 and mission_num <= 32:
		_watched_cs_1a = (mission_num != 1)
		start_mission(mission_num, false)
	else:
		_mission_run_token += 1
		_cleanup_mission_entities()
		mission_active = true
		current_mission_id = mission_num
		current_step = 1
		var poi_key := str(entry.get("poi", "oleg_spawn"))
		var target_pos: Vector3 = BarnaulMapLayout.POIS.get(poi_key, BarnaulMapLayout.POIS["oleg_spawn"])
		if is_instance_valid(GameManager.player_node):
			if GameManager.player_node.has_method("force_exit_car") and bool(GameManager.player_node.get("is_in_car")):
				GameManager.player_node.call("force_exit_car")
			GameManager.player_node.global_position = target_pos + Vector3(0.0, 0.5, 0.0)
		GameManager.set_mission_objective(str(entry["title"]), "Локация миссии готова (Глава %d)" % int(entry["ch"]), target_pos, true)
		GameManager.mission_banner_requested.emit(str(entry["title"]), "Глава %d" % int(entry["ch"]), false)

	var mmus := get_node_or_null("/root/MusicManager")
	if mmus != null and mmus.has_method("set_mission_music"):
		mmus.call("set_mission_music", str(entry.get("track", "eyes_down_1")), "DRIVING_TENSION", 0.7)


func get_safe_world_pos(pos: Vector3, min_clearance: float = 2.8) -> Vector3:
	if pos.y < -20.0:
		return pos
	var world := _get_world()
	if is_instance_valid(world) and world.has_method("get_clear_surface_pos"):
		return world.call("get_clear_surface_pos", pos, min_clearance) as Vector3
	return pos


func _spawn_story_beacon(mission_id: int) -> void:
	_clear_story_beacon()
	if mission_id < 1 or mission_id > STORY_40_CATALOG.size():
		return
	var entry: Dictionary = STORY_40_CATALOG[mission_id - 1]
	var poi_key := str(entry.get("poi", "oleg_yard"))
	var pos: Vector3 = BarnaulMapLayout.POIS.get(poi_key, BarnaulMapLayout.POIS["oleg_yard"])
	pos = get_safe_world_pos(pos, 3.0)
	pos.y = 0.0 if absf(pos.y) < 3.0 else pos.y
	next_story_mission_id = mission_id
	_story_beacon_pos = pos
	_story_beacon_need_exit = (_get_player_pos().distance_to(pos) <= 10.0)

	var world := _get_world()
	if world != null:
		_story_beacon = Node3D.new()
		_story_beacon.name = "StoryMissionBeacon_%d" % mission_id
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(0.98, 0.24, 0.68, 0.42)

		var ring_m := TorusMesh.new()
		ring_m.inner_radius = 1.9
		ring_m.outer_radius = 2.5
		var ring := MeshInstance3D.new()
		ring.mesh = ring_m
		ring.position = Vector3(0.0, 0.25, 0.0)
		var solid_mat := StandardMaterial3D.new()
		solid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		solid_mat.albedo_color = Color(1.0, 0.30, 0.72, 0.95)
		ring.material_override = solid_mat
		_story_beacon.add_child(ring)

		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.4
		cyl.bottom_radius = 1.4
		cyl.height = 38.0
		var pillar := MeshInstance3D.new()
		pillar.mesh = cyl
		pillar.position = Vector3(0.0, 19.0, 0.0)
		pillar.material_override = mat
		_story_beacon.add_child(pillar)

		world.add_child(_story_beacon)
		_story_beacon.global_position = pos

	var title := str(entry.get("title", "Миссия %d" % mission_id))
	GameManager.set_mission_objective("Сюжет: %s" % title, "Доберитесь до розового маркера миссии на карте (или выберите в [F9])", pos, true)


func _clear_story_beacon() -> void:
	if _story_prompt_shown:
		_story_prompt_shown = false
		GameManager.set_interaction_prompt("story_beacon", "", false, 8)
	if is_instance_valid(_story_beacon):
		_story_beacon.queue_free()
	_story_beacon = null
	_story_beacon_pos = Vector3.ZERO


func _tick_story_beacon(delta: float) -> void:
	if next_story_mission_id <= 0 or _story_beacon_pos == Vector3.ZERO:
		return
	if is_instance_valid(_story_beacon):
		_story_beacon.rotation.y += 1.6 * delta
	var d := _get_player_pos().distance_to(_story_beacon_pos)
	var mid := next_story_mission_id
	var title := str(STORY_40_CATALOG[clampi(mid - 1, 0, STORY_40_CATALOG.size() - 1)]["title"])
	if d > 11.0:
		_story_beacon_need_exit = false
	var trigger_dist := d <= 7.5 and Input.is_action_just_pressed("interact")
	var walk_in_trigger := (not _story_beacon_need_exit) and d <= 4.0
	if trigger_dist or walk_in_trigger:
		_clear_story_beacon()
		next_story_mission_id = 0
		GameManager.free_roam_mode = false
		start_mission(mid, true)
		return
	if d <= 7.5:
		_story_prompt_shown = true
		GameManager.set_interaction_prompt("story_beacon", "[E] Начать миссию: %s" % title, true, 8)
	elif _story_prompt_shown:
		_story_prompt_shown = false
		GameManager.set_interaction_prompt("story_beacon", "", false, 8)


func on_modular_mission_completed(completed_id: int, reward: int) -> void:
	var title := str(STORY_40_CATALOG[clampi(completed_id - 1, 0, STORY_40_CATALOG.size() - 1)]["title"])
	mission_completed.emit(completed_id, title)
	GameManager.mission_banner_requested.emit("МИССИЯ ПРОЙДЕНА", "%s  •  +%d ₽" % [title, reward], false)

	_step_busy = false
	mission_active = false
	current_mission_id = 0
	current_step = 0
	GameManager.free_roam_mode = true
	GameManager.hero_switch_locked = false
	GameManager.set_mission_wanted_lock(false, true)
	var csm := get_node_or_null("/root/CharacterSwitchManager")
	if csm != null and csm.has_method("ensure_partner_in_safehouse"):
		csm.call("ensure_partner_in_safehouse", true)

	if completed_id < 32:
		_spawn_story_beacon(completed_id + 1)
		var next_title := str(STORY_40_CATALOG[completed_id]["title"])
		GameManager.notify("Сюжетная точка открыта: «%s» (розовый маяк на карте или [F9])" % next_title)
	else:
		next_story_mission_id = 0
		GameManager.set_mission_objective("Свободный город", "Глава IV завершена! Отдохните в Убежище или выберите миссию в [F9].", Vector3.ZERO, false)
		GameManager.notify("Глава IV завершена! Можно отдохнуть в Квартире Олега или запустить любую миссию через [F9].")


func jump_to_mission_stage(stage_idx: int) -> void:
	## Быстрый перескок этапа внутри текущей активной миссии из DevDebugMenu (0=Entry, 1=Mid, 2=Combat, 3=Finale).
	if not mission_active:
		GameManager.notify("Нет активной миссии для перескока этапа")
		return
	if _ch1 != null and _ch1.is_handling(current_mission_id):
		_ch1.jump_stage(stage_idx)
		return
	if _ch2 != null and _ch2.is_handling(current_mission_id):
		_ch2.jump_stage(stage_idx)
		return
	if _ch3 != null and _ch3.is_handling(current_mission_id):
		_ch3.jump_stage(stage_idx)
		return
	if _ch4 != null and _ch4.is_handling(current_mission_id):
		_ch4.jump_stage(stage_idx)
		return
	var target_step := clampi(stage_idx + 1, 1, 5)
	current_step = target_step
	if is_instance_valid(GameManager.player_node) and GameManager.has_mission_target:
		if GameManager.player_node.has_method("force_exit_car") and bool(GameManager.player_node.get("is_in_car")):
			GameManager.player_node.call("force_exit_car")
		GameManager.player_node.global_position = get_safe_world_pos(GameManager.mission_target_pos, 3.0) + Vector3(0.0, 0.35, 0.0)
	GameManager.notify("Перескок на этап %d миссии #%d" % [current_step, current_mission_id])
