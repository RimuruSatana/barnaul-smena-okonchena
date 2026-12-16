class_name Chapter2Missions
extends RefCounted
## Глава II: «ГОРЯЧИЙ АСФАЛЬТ» (Миссии 9–16) — полная реализация по docs/story_plan_40_missions.md.
##  9. «Короли Балтийской» [Аля] — ночная гонка с соперниками через 6 неоновых чекпоинтов (Розыск ВЫКЛ)
## 10. «Чёрный вход в „Галактику“» [Аля → Олег → Аля] — стелс-взлом щитка и сервера → оборона за Олега → побег за Алю (Розыск ВЫКЛ)
## 11. «Перехват у КПП» [Олег] — бинокль → погоня/таран VIP-курьера до шлагбаума (slow-mo прорыв) → кейс (Розыск ВЫКЛ)
## 12. «Подарок от Валерчика» [Олег ↔ Аля Свободный свич] — бой в промзоне → ящик с дробовиками (Розыск ВЫКЛ)
## 13. «Инкассаторская „Газель“» [Аля → Олег → Аля Двойной Авто-свич] — слежка → засада ЦУМ → Drive-By из задних дверей Газели + 3★
## 14. «Засада в Изумрудном» [Олег ↔ Аля] — пищащий маячок → оборона аллеи Изумрудного парка (3 волны) (Розыск ВЫКЛ)
## 15. «Самолёт без билета» [Аля → Олег Авто-свич Drive-By] — спринт в Аэропорт (Blender-джет veh_charter_plane.glb) → остановка VIP-седана у трапа (Розыск ВЫКЛ)
## 16. «Первый миллион» (Финал Главы II) [Олег] — поездка к шашлыку во двор → клиффхэнгер звонок о похищении Коли и пожар гаража (Розыск ВЫКЛ)

const CHARTER_PLANE_GLB := "res://assets/blender/veh_charter_plane.glb"

var _mm: Node = null
var _mission_id: int = 0
var _step: int = 0
var _busy: bool = false
var _token: int = 0

var _entities: Array[Node] = []
var _enemies: Array[Node3D] = []
var _chaser_cars: Array[CarBase] = []
var _mission_car: CarBase = null
var _target_car: CarBase = null

var _interact_pos: Vector3 = Vector3.ZERO
var _interact_active: bool = false
var _interact_prompt: String = ""
var _interact_triggered: bool = false

var _race_checkpoints: Array[Vector3] = []
var _race_idx: int = 0
var _checkpoint_ring: MeshInstance3D = null
var _holdout_timer: float = 0.0
var _wave_idx: int = 0
var _drive_by_started: bool = false
var _slowmo_done: bool = false


func setup(mission_manager: Node) -> void:
	_mm = mission_manager


func is_handling(mission_id: int) -> bool:
	return mission_id >= 9 and mission_id <= 16


func cleanup() -> void:
	_token += 1
	_busy = false
	_interact_active = false
	_interact_triggered = false
	_drive_by_started = false
	_slowmo_done = false
	Engine.time_scale = 1.0
	GameManager.set_interaction_prompt("ch2_mission", "", false, 9)
	for e in _entities:
		if is_instance_valid(e):
			e.queue_free()
	_entities.clear()
	_enemies.clear()
	_chaser_cars.clear()
	_race_checkpoints.clear()
	_mission_car = null
	_target_car = null
	_checkpoint_ring = null


func start_mission(mission_id: int, run_token: int) -> void:
	cleanup()
	_mission_id = mission_id
	_token = run_token
	_step = 0
	_busy = false

	GameManager.set_mission_wanted_lock(true, true)
	GameManager.hero_switch_locked = not (mission_id in [12, 14])
	if is_instance_valid(GameManager.safehouse_node) and bool(GameManager.safehouse_node.get("is_player_inside")):
		GameManager.safehouse_node.call("exit_safehouse", GameManager.player_node, true)

	match mission_id:
		9: _start_m9()
		10: _start_m10()
		11: _start_m11()
		12: _start_m12()
		13: _start_m13()
		14: _start_m14()
		15: _start_m15()
		16: _start_m16()


func jump_stage(stage_idx: int) -> void:
	if _mission_id < 9 or _mission_id > 16:
		return
	_step = clampi(stage_idx + 1, 1, 3)
	_busy = false
	if GameManager.has_mission_target and is_instance_valid(GameManager.player_node):
		var p := GameManager.player_node
		if is_instance_valid(GameManager.current_car) and GameManager.current_car.has_method("teleport_to"):
			GameManager.current_car.call("teleport_to", GameManager.mission_target_pos + Vector3(4.0, 0.8, 4.0), 0.0)
		else:
			p.global_position = GameManager.mission_target_pos + Vector3(3.0, 0.4, 3.0)
	if stage_idx >= 3:
		_complete_current_mission(8000)


func handle_unhandled_input(event: InputEvent) -> bool:
	if not _interact_active or _busy or GameManager.in_cutscene or GameManager.ui_modal_open:
		return false
	if event.is_action_pressed("interact", false, true):
		if _player_pos().distance_to(_interact_pos) <= 3.8:
			_interact_triggered = true
			return true
	return false


func process(delta: float) -> void:
	if _busy or GameManager.in_cutscene or _mission_id < 9 or _mission_id > 16:
		GameManager.set_interaction_prompt("ch2_mission", "", false, 9)
		return

	if _interact_active and _player_pos().distance_to(_interact_pos) <= 3.8:
		GameManager.set_interaction_prompt("ch2_mission", _interact_prompt, true, 9)
	else:
		GameManager.set_interaction_prompt("ch2_mission", "", false, 9)

	_update_chaser_targets()

	match _mission_id:
		9: _tick_m9(delta)
		10: _tick_m10(delta)
		11: _tick_m11(delta)
		12: _tick_m12(delta)
		13: _tick_m13(delta)
		14: _tick_m14(delta)
		15: _tick_m15(delta)
		16: _tick_m16(delta)


# ==============================================================================
# МИССИЯ 9: «КОРОЛИ БАЛТИЙСКОЙ» [Аля] — Ночная гонка с соперниками (Розыск ВЫКЛ)
# ==============================================================================
func _start_m9() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("alya")
	_set_time_weather(22.5, "CLEAR_SUNNY")
	var gal := BarnaulMapLayout.POIS["mall_galaxy"]
	_place_player_on_foot(gal)
	await CutsceneManager.play_chapter_intro_cutscene(2)
	if _token != tok:
		return

	_mission_car = _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", gal + Vector3(12.0, 0.0, 14.0), Vector3(-660.0, 0.0, 380.0), Color(0.92, 0.22, 0.56))
	if _mission_car != null:
		_mission_car.apply_tuning({"color_index": 2, "engine_level": 2, "armor_level": 1, "tire_mode": "city", "spoiler": true, "tint": false, "alloys": true})
		if is_instance_valid(GameManager.player_node):
			GameManager.player_node.call("enter_car_immediate", _mission_car)

	_race_checkpoints = [
		Vector3(-500.0, 0.2, 320.0),
		Vector3(-660.0, 0.2, 380.0),
		BarnaulMapLayout.POIS["yarche_mal"],
		Vector3(-920.0, 0.2, 20.0),
		BarnaulMapLayout.POIS["park_indus"],
	]
	_race_idx = 0
	_spawn_race_ring(_race_checkpoints[0])

	# 2 агрессивных соперника-стритрейсера на трассе по RoadGraph
	for i in range(2):
		var cp := _mission_car.global_position + _mission_car.global_transform.basis.x * (float(i) * 4.5 - 2.2) - _mission_car.global_transform.basis.z * 5.0 if is_instance_valid(_mission_car) else gal
		var rival := _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", cp, _race_checkpoints[0], Color(0.12, 0.58, 0.96) if i == 0 else Color(0.96, 0.55, 0.12))
		if rival != null:
			rival.ai_controlled = true
			rival.ai_mode = "DRIVE_BY_ESCORT"
			rival.ai_drive_by_speed_kmh = 74.0
			rival.ai_drive_by_continuous = false
			rival.ai_drive_by_dest = BarnaulMapLayout.POIS["park_indus"]
			_set_car_route(rival, BarnaulMapLayout.POIS["park_indus"])

	MusicManager.set_mission_music("getaway_driver", MusicManager.VAR_FULL_DROP, 0.6)
	_busy = false
	_step = 1
	_set_obj("2.1 Короли Балтийской", "Ночная гонка за Алю: пройдите чекпоинт 1/%d!" % _race_checkpoints.size(), _race_checkpoints[0])


func _tick_m9(_delta: float) -> void:
	if _step != 1 or _race_checkpoints.is_empty():
		return
	var target := _race_checkpoints[_race_idx]
	if _player_pos().distance_to(target) <= 22.0:
		var vm := _mm.get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("play_sfx"):
			vm.call("play_sfx", "pickup_cash", -3.0, 1.15)
		_race_idx += 1
		if _race_idx >= _race_checkpoints.size():
			_m9_outro()
		else:
			var next_cp := _race_checkpoints[_race_idx]
			_spawn_race_ring(next_cp)
			_set_obj("2.1 Короли Балтийской", "Ночная гонка за Алю: чекпоинт %d/%d!" % [_race_idx + 1, _race_checkpoints.size()], next_cp)


func _m9_outro() -> void:
	var tok := _token
	_busy = true
	var fin := BarnaulMapLayout.POIS["park_indus"]
	await CutsceneManager.play_story_beat(
		"cs_ch2_m9_outro",
		fin,
		[{"id": "rival", "npc_id": "bandit", "name": "Мажор-гонщик", "offset": Vector3(2.0, 0.0, -1.5), "anim": "Argument_Shove"}],
		[
			{"spk": "Мажор", "txt": "Да ты подрезала меня на развязке! Дешёвая железка!"},
			{"spk": "Аля", "txt": "Пропуск к перевозчикам Силикона гони, чемпион. Пока я ПМ не достала.", "player_anim": "Pistol_Rib_Check"},
		],
		"Idle_Alya", "", "speedboat_sunset", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(7500)


# ==============================================================================
# МИССИЯ 10: «ЧЁРНЫЙ ВХОД В „ГАЛАКТИКУ“» [Аля → Олег → Аля] — Розыск ВЫКЛ
# ==============================================================================
func _start_m10() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("alya")
	_set_time_weather(23.5, "OVERCAST_AUTUMN")
	var gal := BarnaulMapLayout.POIS["mall_galaxy"]
	var ramp_pos := gal + Vector3(-18.0, 0.0, -24.0)
	_place_player_on_foot(ramp_pos)
	await CutsceneManager.play_story_beat(
		"cs_ch2_m10_entry",
		ramp_pos,
		[{"id": "oleg", "npc_id": "oleg", "name": "Олег", "offset": Vector3(1.8, 0.0, -1.2), "anim": "Climb_Fence"}],
		[
			{"spk": "Аля", "txt": "Сейчас рубану щиток отвёрткой и кину флешку на сервер охраны. Ты держи рампу на стрёме, Олег!"},
			{"spk": "Олег", "txt": "Жду у выхода. Если завоет сирена — прикрою."},
		],
		"Hack_Panel_Kneel", "crowbar_small", "security_check", MusicManager.VAR_FILTERED_CUTSCENE
	)
	if _token != tok:
		return
	CharacterSwitchManager.place_partner_for_mission("oleg", ramp_pos + Vector3(3.0, 0.0, 3.0), "follow")
	var srv_pos := gal + Vector3(-4.0, 0.0, -14.0)
	_set_interact(srv_pos, "[E] Подключить флешку к серверу охраны (Laptop_Type_Fast)")
	_busy = false
	_step = 1
	_set_obj("2.2 Чёрный вход в «Галактику»", "За Алю: проберитесь к серверной на рампе и вставьте флешку [E]", srv_pos)


func _tick_m10(_delta: float) -> void:
	var gal := BarnaulMapLayout.POIS["mall_galaxy"]
	var ramp_pos := gal + Vector3(-18.0, 0.0, -24.0)
	if _step == 1:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			_m10_alarm_switch_oleg(ramp_pos)
	elif _step == 2:
		if _alive_enemies() == 0:
			_m10_switch_back_alya_escape(ramp_pos)
	elif _step == 3:
		if _player_pos().distance_to(BarnaulMapLayout.POIS["yarche_mal"]) <= 28.0:
			_m10_outro()


func _m10_alarm_switch_oleg(ramp_pos: Vector3) -> void:
	var tok := _token
	_busy = true
	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("play_action_anim"):
		GameManager.player_node.call("play_action_anim", "Laptop_Type_Fast", 1.5)
	MusicManager.set_mission_music("security_check", MusicManager.VAR_FULL_DROP, 0.45)
	for off in [Vector3(-6, 0, 8), Vector3(6, 0, 10), Vector3(-10, 0, 16), Vector3(8, 0, 18), Vector3(0, 0, 22)]:
		_spawn_enemy(ramp_pos + off, "guard", "pm", 110.0)
	GameManager.notify("ТРЕВОГА В «ГАЛАКТИКЕ»! Переключение на Олега — отбейте охрану рампы!")
	await CharacterSwitchManager.force_switch_to("oleg", "free", {"pos": ramp_pos + Vector3(2.0, 0.2, 4.0)})
	if _token != tok:
		return
	_busy = false
	_step = 2
	_set_obj("2.2 Чёрный вход в «Галактику»", "За Олега: уничтожьте охрану ТРЦ на рампе (%d врагов)" % _alive_enemies(), ramp_pos)


func _m10_switch_back_alya_escape(ramp_pos: Vector3) -> void:
	var tok := _token
	_busy = true
	_mission_car = _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", ramp_pos, BarnaulMapLayout.POIS["yarche_mal"], Color(0.92, 0.22, 0.56))
	GameManager.notify("Охрана нейтрализована! Свич на Алю — уходите к «Ярче» с флешкой!")
	await CharacterSwitchManager.force_switch_to("alya", "free", {"pos": _mission_car.global_position + Vector3(-2.5, 0.2, 0.0) if is_instance_valid(_mission_car) else ramp_pos})
	if _token != tok:
		return
	if is_instance_valid(_mission_car) and is_instance_valid(GameManager.player_node):
		GameManager.player_node.call("enter_car_immediate", _mission_car)
	_busy = false
	_step = 3
	_set_obj("2.2 Чёрный вход в «Галактику»", "За Алю: оторвитесь и привезите флешку к «Ярче» в Малаховском переулке", BarnaulMapLayout.POIS["yarche_mal"])


func _m10_outro() -> void:
	var tok := _token
	_busy = true
	var yarche := BarnaulMapLayout.POIS["yarche_mal"]
	_place_player_on_foot(yarche)
	await CutsceneManager.play_story_beat(
		"cs_ch2_m10_outro",
		yarche,
		[{"id": "oleg", "npc_id": "oleg", "name": "Олег", "offset": Vector3(1.8, 0.0, -1.2), "anim": "Talk_Calm"}],
		[
			{"spk": "Аля", "txt": "Вот она, флешка! Все маршруты инкассации и курьеров Силикона у нас в кармане!", "player_anim": "Show_USB_Victory"},
		],
		"Show_USB_Victory", "usb_drive", "security_check", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(9000)


# ==============================================================================
# МИССИЯ 11: «ПЕРЕХВАТ У КПП» [Олег] — Розыск ВЫКЛ
# ==============================================================================
func _start_m11() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	var term := BarnaulMapLayout.POIS["cargo_terminal"]
	_place_player_on_foot(term + Vector3(-18.0, 0.0, 12.0))
	await CutsceneManager.play_story_beat(
		"cs_ch2_m11_entry",
		term + Vector3(-18.0, 0.0, 12.0),
		[],
		[
			{"spk": "Олег", "txt": "Чёрный седан курьера пошёл с терминала к выездному КПП! Жми в перехват, пока шлагбаум не закрылся!"},
		],
		"Binoculars_Scan", "", "train_wreck", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	var kpp := BarnaulMapLayout.POIS["oktyabrya"]
	_mission_car = _spawn_car_on_road("res://scenes/entities/car_2109.tscn", term + Vector3(-10.0, 0.0, 18.0), kpp, Color(0.90, 0.90, 0.88))
	_target_car = _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", term + Vector3(32.0, 0.0, -8.0), kpp, Color(0.08, 0.08, 0.10))
	if _target_car != null:
		_target_car.max_hp = 190.0
		_target_car.hp = 190.0
		_target_car.ai_controlled = true
		_target_car.ai_mode = "DRIVE_BY_ESCORT"
		_target_car.ai_drive_by_speed_kmh = 56.0
		_target_car.ai_drive_by_continuous = false
		_target_car.ai_drive_by_dest = kpp
		_set_car_route(_target_car, kpp)
	if _mission_car != null and is_instance_valid(GameManager.player_node):
		GameManager.player_node.call("enter_car_immediate", _mission_car)
	MusicManager.set_mission_music("train_wreck", MusicManager.VAR_FULL_DROP, 0.6)
	_busy = false
	_step = 1
	_slowmo_done = false
	_set_obj("2.3 Перехват у КПП", "Протараньте и остановите чёрный седан курьера до выезда из района!", _target_car.global_position if is_instance_valid(_target_car) else kpp)


func _tick_m11(_delta: float) -> void:
	if _step == 1:
		if is_instance_valid(_target_car):
			_set_obj("2.3 Перехват у КПП", "Остановите чёрный седан курьера (HP авто: %d%%)" % int((_target_car.hp / maxf(1.0, _target_car.max_hp)) * 100.0), _target_car.global_position)
			if not _slowmo_done and _player_pos().distance_to(_target_car.global_position) <= 10.0:
				_slowmo_done = true
				_trigger_brief_slowmo(0.45, 0.55)
		var stopped := (not is_instance_valid(_target_car)) or _target_car.is_destroyed or (_target_car.hp < _target_car.max_hp * 0.35 and _target_car.linear_velocity.length() < 3.0)
		if stopped:
			var cp := _target_car.global_position if is_instance_valid(_target_car) else _player_pos()
			if is_instance_valid(_target_car):
				_target_car.ai_controlled = false
				_target_car.ai_mode = "IDLE"
			_set_interact(cp, "[E] Вытащить курьера и забрать кейс с накладными")
			_step = 2
			_set_obj("2.3 Перехват у КПП", "Заберите кейс у разбитого седана [E]", cp)
	elif _step == 2:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			_m11_outro()


func _m11_outro() -> void:
	var tok := _token
	_busy = true
	var cp := _player_pos()
	await CutsceneManager.play_story_beat(
		"cs_ch2_m11_outro",
		cp,
		[{"id": "courier", "npc_id": "civilian_m", "name": "Курьер Силикона", "offset": Vector3(1.8, 0.0, -1.2), "anim": "Hands_Up"}],
		[
			{"spk": "Олег", "txt": "Кейс с накладными наш. Поехали в СТО — Валерчик за такое щедро отсыпет."},
		],
		"Grab_Briefcase", "", "train_wreck", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(10000)


# ==============================================================================
# МИССИЯ 12: «ПОДАРОК ОТ ВАЛЕРЧИКА» [Олег ↔ Аля Свободный свич] — Розыск ВЫКЛ
# ==============================================================================
func _start_m12() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	GameManager.hero_switch_locked = false
	var sto := BarnaulMapLayout.POIS["sto_1"]
	var yard := sto + Vector3(26.0, 0.0, 14.0)
	_place_player_on_foot(sto)
	await CutsceneManager.play_story_beat(
		"cs_ch2_m12_entry",
		sto,
		[
			{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "offset": Vector3(2.1, 0.0, -1.5), "anim": "Gesture_Furious_Hands"},
			{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(-1.8, 0.0, -1.2), "anim": "Idle_Alya"},
		],
		[
			{"spk": "Валерчик", "txt": "Беспредел! Гопники Силикона увели целый ящик армейских дробовиков прямо из соседнего двора! Заберёте — стволы ваши!"},
		],
		"Idle", "", "heavy_lifting", MusicManager.VAR_FULL_DROP
	)
	if _token != tok:
		return
	CharacterSwitchManager.place_partner_for_mission("alya", sto + Vector3(2.0, 0.2, 2.0), "follow")
	for off in [Vector3(-5, 0, -4), Vector3(5, 0, -4), Vector3(0, 0, -8), Vector3(-7, 0, 3), Vector3(7, 0, 3), Vector3(-3, 0, 7), Vector3(4, 0, 8)]:
		_spawn_enemy(yard + off, "bandit", "pm" if off.x < 0 else "shotgun", 115.0)
	_busy = false
	_step = 1
	_set_obj("2.4 Подарок от Валерчика", "Зачистите двор у СТО (свободный свич [X] Олег ↔ Аля)", yard)


func _tick_m12(_delta: float) -> void:
	var crate_pos := BarnaulMapLayout.POIS["sto_1"] + Vector3(26.0, 0.0, 14.0)
	if _step == 1:
		if _alive_enemies() == 0:
			_set_interact(crate_pos, "[E] Вскрыть деревянный ящик с дробовиками (Pry_Crate_Crowbar)")
			_step = 2
			_set_obj("2.4 Подарок от Валерчика", "Откройте ящик с оружием [E]", crate_pos)
	elif _step == 2:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			_m12_outro(crate_pos)


func _m12_outro(crate_pos: Vector3) -> void:
	var tok := _token
	_busy = true
	GameManager.grant_weapon("shotgun", 36)
	await CutsceneManager.play_story_beat(
		"cs_ch2_m12_outro",
		crate_pos,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.6, 0.0, -1.0), "anim": "Shotgun_Rack_Sync"}],
		[
			{"spk": "Аля", "txt": "Новенькие помпы! С такой дурой ни один броневик ДПС не страшен!"},
		],
		"Pry_Crate_Crowbar", "crowbar_small", "payday_4", MusicManager.VAR_FULL_DROP
	)
	if _token != tok:
		return
	_complete_current_mission(11000)


# ==============================================================================
# МИССИЯ 13: «ИНКАССАТОРСКАЯ „ГАЗЕЛЬ“» [Аля → Олег → Аля (Кузов Drive-By)] — Скрипт: 3★
# ==============================================================================
func _start_m13() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("alya")
	var okt := BarnaulMapLayout.POIS["oktyabrya"]
	var tsum := BarnaulMapLayout.POIS["tsum"]
	_place_player_on_foot(okt)
	await CutsceneManager.play_story_beat(
		"cs_ch2_m13_entry",
		okt,
		[],
		[
			{"spk": "Аля", "txt": "Олег, бронированная «Газель» с чёрной кассой пошла вниз по Ленина к ЦУМу! Перекрывай дорогу, я навожу!"},
		],
		"Phone_Pretend_Spotter", "phone", "cartel_heist_1", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	# Свич #1 -> Олег устраивает засаду у ЦУМа!
	_mission_car = _spawn_car_on_road("res://scenes/entities/car_gazelle.tscn", tsum + Vector3(0.0, 0.0, -10.0), BarnaulMapLayout.POIS["grilnitsa"], Color(0.82, 0.84, 0.86))
	for off in [Vector3(-4, 0, -6), Vector3(4, 0, -6), Vector3(-5, 0, -13), Vector3(5, 0, -13), Vector3(0, 0, -16)]:
		_spawn_enemy(tsum + off, "guard", "aksu" if off.z < -12 else "pm", 125.0)
	await CharacterSwitchManager.force_switch_to("oleg", "free", {"pos": tsum + Vector3(-12.0, 0.3, 6.0)})
	if _token != tok:
		return
	_busy = false
	_step = 1
	_set_obj("2.5 Инкассаторская «Газель»", "За Олега: уничтожьте охрану инкассаторской «Газели» у ЦУМа!", tsum)


func _tick_m13(_delta: float) -> void:
	var sto := BarnaulMapLayout.POIS["sto_1"]
	if _step == 1:
		if _alive_enemies() == 0:
			_m13_trigger_truck_drive_by()
	elif _step == 2:
		if _player_pos().distance_to(sto) <= 28.0:
			_m13_outro()


func _m13_trigger_truck_drive_by() -> void:
	var tok := _token
	_busy = true
	var sto := BarnaulMapLayout.POIS["sto_1"]
	if not is_instance_valid(_mission_car):
		var tsum := BarnaulMapLayout.POIS["tsum"]
		_mission_car = _spawn_car_on_road("res://scenes/entities/car_gazelle.tscn", tsum + Vector3(0.0, 0.0, -10.0), BarnaulMapLayout.POIS["grilnitsa"], Color(0.82, 0.84, 0.86))
	MusicManager.set_mission_music("cartel_heist_2", MusicManager.VAR_FULL_DROP, 0.45)
	GameManager.set_mission_wanted(3, "Угон инкассаторской «Газели» у ЦУМа!", _player_pos())
	GameManager.notify("СВИЧ #2 → Аля в задних дверях «Газели»! Отбивайтесь от ДПС, Олег уводит в СТО!")
	await CharacterSwitchManager.force_switch_to("alya", "drive_by_truck", {
		"car": _mission_car,
		"destination": sto,
		"speed_kmh": 54.0,
		"continuous": false,
	})
	if _token != tok:
		return
	_busy = false
	_step = 2
	_set_obj("2.5 Инкассаторская «Газель»", "DRIVE-BY из кузова «Газели» за Алю: отстреливайте ДПС (3★) по пути в СТО!", sto)


func _m13_outro() -> void:
	var tok := _token
	_busy = true
	var sto := BarnaulMapLayout.POIS["sto_1"]
	GameManager.clear_wanted()
	if GameManager.is_drive_by_active:
		await CharacterSwitchManager.force_switch_to("oleg", "return_driver")
	_place_player_on_foot(sto)
	await CutsceneManager.play_story_beat(
		"cs_ch2_m13_outro",
		sto,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.8, 0.0, -1.2), "anim": "Drop_Cash_Sacks"}],
		[
			{"spk": "Аля", "txt": "Почти лям налом прямо из грузового отсека! Валерчик чуть челюсть не уронил!"},
		],
		"Idle", "", "cartel_heist_2", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(18000)


# ==============================================================================
# МИССИЯ 14: «ЗАСАДА В ИЗУМРУДНОМ» [Олег ↔ Аля Свободный свич] — Розыск ВЫКЛ
# ==============================================================================
func _start_m14() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("alya")
	GameManager.hero_switch_locked = false
	var izum := BarnaulMapLayout.POIS["park_izumrud"]
	_place_player_on_foot(izum)
	await CutsceneManager.play_story_beat(
		"cs_ch2_m14_entry",
		izum,
		[{"id": "oleg", "npc_id": "oleg", "name": "Олег", "offset": Vector3(2.0, 0.0, -1.5), "anim": "Idle_CombatReady"}],
		[
			{"spk": "Аля", "txt": "Чёрт, в сумке из «Газели» пищащий маячок Хрома! Он уже на подходе — держим аллею парка!", "player_anim": "Throw_Tracker_Down"},
		],
		"Beep_Tracker_Check", "tracker", "escort", MusicManager.VAR_FILTERED_CUTSCENE
	)
	if _token != tok:
		return
	CharacterSwitchManager.place_partner_for_mission("oleg", izum + Vector3(2.4, 0.2, 1.8), "follow")
	MusicManager.set_mission_music("megamundo", MusicManager.VAR_FULL_DROP, 0.5)
	_holdout_timer = 55.0
	_wave_idx = 0
	_spawn_m14_wave(izum, 4)
	_busy = false
	_step = 1
	_set_obj("2.6 Засада в Изумрудном", "Отразите волны боевиков Хрома в Изумрудном парке (55 сек, свич [X])", izum)


func _tick_m14(delta: float) -> void:
	if _step != 1:
		return
	var izum := BarnaulMapLayout.POIS["park_izumrud"]
	_holdout_timer = maxf(0.0, _holdout_timer - delta)
	if _alive_enemies() == 0 and _holdout_timer > 8.0:
		_wave_idx += 1
		_spawn_m14_wave(izum, 4 + _wave_idx)
	_set_obj("2.6 Засада в Изумрудном", "Оборона аллеи: осталось %d сек (врагов: %d)" % [int(ceilf(_holdout_timer)), _alive_enemies()], izum)
	if _holdout_timer <= 0.0 and _alive_enemies() == 0:
		_m14_outro(izum)
	elif _holdout_timer <= 0.0 and _wave_idx >= 2:
		_m14_outro(izum)


func _spawn_m14_wave(center: Vector3, count: int) -> void:
	for i in range(count):
		var ang := float(i) * (TAU / maxf(1.0, float(count)))
		var off := Vector3(cos(ang) * 26.0, 0.0, sin(ang) * 26.0)
		_spawn_enemy(center + off, "bandit", "aksu" if i % 2 == 0 else "shotgun", 120.0)


func _m14_outro(izum: Vector3) -> void:
	var tok := _token
	_busy = true
	await CutsceneManager.play_story_beat(
		"cs_ch2_m14_outro",
		izum,
		[{"id": "oleg", "npc_id": "oleg", "name": "Олег", "offset": Vector3(1.8, 0.0, -1.2), "anim": "Lift_Wounded_Ally"}],
		[
			{"spk": "Аля", "txt": "Жучок в пепел, Хром без людей. Уходим, пока не подтянул тяжёлых!", "player_anim": "Walk_Bwd_Aim"},
		],
		"Idle_CombatReady", "", "megamundo", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(14000)


# ==============================================================================
# МИССИЯ 15: «САМОЛЁТ БЕЗ БИЛЕТА» [Аля → Олег Drive-By] — Розыск ВЫКЛ
# ==============================================================================
func _start_m15() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("alya")
	_set_time_weather(21.5, "CLEAR_SUNNY")
	var sto := BarnaulMapLayout.POIS["sto_1"]
	var airport := BarnaulMapLayout.POIS["airport"]
	_place_player_on_foot(sto)
	# Спавним полноценный Blender-джет veh_charter_plane.glb на перроне Аэропорта Барнаула!
	if ResourceLoader.exists(CHARTER_PLANE_GLB):
		var jp := load(CHARTER_PLANE_GLB) as PackedScene
		if jp != null and is_instance_valid(GameManager.world_node):
			var jet := jp.instantiate() as Node3D
			jet.name = "M15_CharterPlane"
			GameManager.world_node.add_child(jet)
			jet.global_position = airport + Vector3(-22.0, 0.05, -18.0)
			jet.rotation_degrees.y = 42.0
			_entities.append(jet)

	await CutsceneManager.play_story_beat(
		"cs_ch2_m15_entry",
		sto,
		[{"id": "oleg", "npc_id": "oleg", "name": "Олег", "offset": Vector3(1.8, 0.0, -1.2), "anim": "Talk_Emphatic"}],
		[
			{"spk": "Аля", "txt": "Бухгалтер Силикона уже едет к частному чартеру в Аэропорт! Прыгай в тачку, догоняем по Павловскому тракту!"},
		],
		"Snatch_Keys", "keys", "emergency_landing", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	_mission_car = _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", sto + Vector3(0.0, 0.0, 14.0), airport, Color(0.92, 0.22, 0.56))
	if _mission_car != null and is_instance_valid(GameManager.player_node):
		GameManager.player_node.call("enter_car_immediate", _mission_car)
	_busy = false
	_step = 1
	_set_obj("2.7 Самолёт без билета", "За Алю: мчите по Павловскому тракту к Аэропорту Барнаул!", airport)


func _tick_m15(_delta: float) -> void:
	var airport := BarnaulMapLayout.POIS["airport"]
	if _step == 1:
		if _player_pos().distance_to(airport) <= 135.0:
			_m15_trigger_runway_drive_by(airport)
	elif _step == 2:
		var done := (not is_instance_valid(_target_car)) or _target_car.is_destroyed or (_target_car.hp < _target_car.max_hp * 0.40)
		if done:
			_m15_outro(airport)


func _m15_trigger_runway_drive_by(airport: Vector3) -> void:
	var tok := _token
	_busy = true
	MusicManager.set_mission_music("emergency_landing", MusicManager.VAR_FULL_DROP, 0.45)
	_target_car = _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", airport + Vector3(36.0, 0.0, 12.0), airport + Vector3(-22.0, 0.0, -18.0), Color(0.06, 0.06, 0.08))
	if _target_car != null:
		_target_car.max_hp = 160.0
		_target_car.hp = 160.0
		_target_car.ai_controlled = true
		_target_car.ai_mode = "DRIVE_BY_ESCORT"
		_target_car.ai_drive_by_speed_kmh = 46.0
		_target_car.ai_drive_by_continuous = false
		_target_car.ai_drive_by_dest = airport + Vector3(-22.0, 0.0, -18.0)
		_set_car_route(_target_car, airport + Vector3(-22.0, 0.0, -18.0))
	GameManager.notify("Выезд на перрон Аэропорта! Авто-свич на Олега — прострелите машину бухгалтера до трапа самолёта!")
	await CharacterSwitchManager.force_switch_to("oleg", "drive_by", {
		"car": _mission_car,
		"destination": airport + Vector3(-18.0, 0.0, -12.0),
		"speed_kmh": 58.0,
		"continuous": false,
	})
	if _token != tok:
		return
	_busy = false
	_step = 2
	_set_obj("2.7 Самолёт без билета", "DRIVE-BY за Олега: остановите VIP-седан бухгалтера у трапа чартера!", airport)


func _m15_outro(airport: Vector3) -> void:
	var tok := _token
	_busy = true
	if is_instance_valid(_target_car):
		_target_car.ai_controlled = false
		_target_car.ai_mode = "IDLE"
	if GameManager.is_drive_by_active:
		await CharacterSwitchManager.force_switch_to("alya", "return_driver")
	var plane_spot := airport + Vector3(-16.0, 0.0, -14.0)
	_place_player_on_foot(plane_spot)
	await CutsceneManager.play_story_beat(
		"cs_ch2_m15_outro",
		plane_spot,
		[{"id": "acct", "npc_id": "civilian_m", "name": "Бухгалтер Силикона", "offset": Vector3(2.0, 0.0, -1.4), "anim": "Kneel_Hands_Up_Cry"}],
		[
			{"spk": "Аля", "txt": "Пароли к чёрным счетам Силикона отсканированы! Рейс отменяется, дорогой!", "player_anim": "Grab_Phone_Scan"},
		],
		"Grab_Phone_Scan", "phone", "emergency_landing", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(16000)


# ==============================================================================
# МИССИЯ 16: «ПЕРВЫЙ МИЛЛИОН» *(Финал Главы II)* [Олег] — Розыск ВЫКЛ
# ==============================================================================
func _start_m16() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	_set_time_weather(19.2, "GOLDEN_HOUR")
	var sto := BarnaulMapLayout.POIS["sto_1"]
	var yard := BarnaulMapLayout.POIS["oleg_yard"]
	_place_player_on_foot(sto)
	_mission_car = _spawn_car_on_road("res://scenes/entities/car_2109.tscn", sto + Vector3(0.0, 0.0, 10.0), yard, Color(0.90, 0.90, 0.88))
	if _mission_car != null and is_instance_valid(GameManager.player_node):
		GameManager.player_node.call("enter_car_immediate", _mission_car)
	MusicManager.set_mission_music("party_down", MusicManager.VAR_DRIVING_TENSION, 0.8)
	_busy = false
	_step = 1
	_set_obj("2.8 Первый миллион", "Отвезите Алю и деньги домой во двор на Потоке — пора отметить!", yard)


func _tick_m16(_delta: float) -> void:
	if _step == 1 and _player_pos().distance_to(BarnaulMapLayout.POIS["oleg_yard"]) <= 20.0:
		_m16_cliffhanger_outro()


func _m16_cliffhanger_outro() -> void:
	var tok := _token
	_busy = true
	var yard := BarnaulMapLayout.POIS["oleg_yard"]
	_place_player_on_foot(yard)
	await CutsceneManager.play_story_beat(
		"cs_ch2_m16_celebration",
		yard,
		[
			{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "offset": Vector3(2.2, 0.0, -1.8), "anim": "Clink_Mugs", "prop": "coffee_cup"},
			{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "offset": Vector3(-2.0, 0.0, -1.6), "anim": "Talk_Animated_Prop", "prop": "thermos"},
			{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(0.4, 0.0, -2.5), "anim": "Smile_Warm_Look"},
		],
		[
			{"spk": "Дядя Коля", "txt": "Ну, за первый миллион, ребята! Заживём по-людски!", "dur": 2.6},
			{"spk": "Валерчик", "txt": "Стоп... Почему у всех тишина, а у Олега мобила орёт?", "dur": 2.2},
			{"spk": "Хром (по телефону)", "txt": "Поздравляю с кассой, заводчанин. Посмотри на фото Дяди Коли и обернись на свой гараж...", "player_anim": "Phone_Answer", "dur": 3.4},
			{"spk": "Олег", "txt": "Коля!! НЕТ!!", "player_anim": "Face_Drop_Shock", "dur": 2.2},
		],
		"Idle", "phone", "kidnap", MusicManager.VAR_FULL_DROP
	)
	if _token != tok:
		return
	var vfx := VfxManager.get_or_create(_mm.get_tree())
	if vfx != null:
		vfx.spawn_explosion(yard + Vector3(8.0, 1.2, -10.0), [GameManager.player_node])
	GameManager.mission_banner_requested.emit("ГЛАВА II ПРОЙДЕНА", "«ГОРЯЧИЙ АСФАЛЬТ» • Дядя Коля похищен Хромом!", false)
	_complete_current_mission(25000)


# ==============================================================================
# ХЕЛПЕРЫ ГЛАВЫ II
# ==============================================================================
func _complete_current_mission(reward: int = 8000) -> void:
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
	GameManager.set_interaction_prompt("ch2_mission", "", false, 9)


func _set_time_weather(hour_val: float, weather_id: String) -> void:
	var wm := _mm.get_node_or_null("/root/WeatherManager")
	if wm != null:
		if wm.has_method("set_time_of_day"):
			wm.call("set_time_of_day", hour_val)
		if wm.has_method("set_weather_by_name"):
			wm.call("set_weather_by_name", weather_id, 0.8)


func _trigger_brief_slowmo(scale_val: float, real_dur: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Engine.time_scale = scale_val
	await _mm.get_tree().create_timer(real_dur, true, false, true).timeout
	Engine.time_scale = 1.0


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
	car.is_player_home_car = false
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
	en.global_position = pos + Vector3(0.0, 0.25, 0.0)
	_entities.append(en)
	_enemies.append(en)
	return en


func _spawn_race_ring(pos: Vector3) -> void:
	pos = _safe_pos(pos, 2.5)
	if is_instance_valid(_checkpoint_ring):
		_checkpoint_ring.queue_free()
	var world := GameManager.world_node
	if not is_instance_valid(world):
		return
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 4.2
	torus.outer_radius = 5.0
	mi.mesh = torus
	mi.position = pos + Vector3(0.0, 0.35, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.22, 0.65, 0.90)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	world.add_child(mi)
	_checkpoint_ring = mi
	_entities.append(mi)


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
