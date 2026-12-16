class_name Chapter3Missions
extends RefCounted
## Глава III «ЧЁРНЫЙ ТРАФИК» (Миссии 17–24) для «Барнаул: Смена окончена» (стиль GTA 6).
## Полная реализация: АКС-74У, свич-штурм Промбазы, пульс Дяди Коли, встреча с майором Щукиным,
## 4★ с полицейским вертолётом в Drive-By и финальная битва с боссом Хромом.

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
var _boss_enemy: Node3D = null
var _heli_node: Node3D = null

var _interact_pos: Vector3 = Vector3.ZERO
var _interact_active: bool = false
var _interact_prompt: String = ""
var _interact_triggered: bool = false

var _wave_idx: int = 0
var _kolya_pulse: float = 100.0
var _prev_car_hp: float = -1.0
var _holdout_timer: float = 0.0
var _crates_burned: int = 0


func setup(mission_manager: Node) -> void:
	_mm = mission_manager


func is_handling(mission_id: int) -> bool:
	return mission_id >= 17 and mission_id <= 24


func cleanup() -> void:
	_token += 1
	_busy = false
	_interact_active = false
	_interact_triggered = false
	Engine.time_scale = 1.0
	GameManager.set_interaction_prompt("ch3_mission", "", false, 9)
	for e in _entities:
		if is_instance_valid(e):
			e.queue_free()
	_entities.clear()
	_enemies.clear()
	_chaser_cars.clear()
	_mission_car = null
	_target_car = null
	_boss_enemy = null
	_heli_node = null
	_kolya_pulse = 100.0
	_prev_car_hp = -1.0
	_holdout_timer = 0.0
	_crates_burned = 0


func start_mission(mission_id: int, run_token: int) -> void:
	cleanup()
	_mission_id = mission_id
	_token = run_token
	_step = 0
	_busy = false

	GameManager.set_mission_wanted_lock(true, true)
	GameManager.hero_switch_locked = (mission_id != 19)
	if is_instance_valid(GameManager.safehouse_node) and bool(GameManager.safehouse_node.get("is_player_inside")):
		GameManager.safehouse_node.call("exit_safehouse", GameManager.player_node, true)

	match mission_id:
		17: _start_m17()
		18: _start_m18()
		19: _start_m19()
		20: _start_m20()
		21: _start_m21()
		22: _start_m22()
		23: _start_m23()
		24: _start_m24()


func jump_stage(stage_idx: int) -> void:
	match _mission_id:
		17:
			if stage_idx >= 3:
				_m17_outro(BarnaulMapLayout.POIS["oktyabrya"])
			elif stage_idx >= 1 and _step == 1:
				_interact_triggered = true
		18:
			if stage_idx >= 3:
				_m18_outro(BarnaulMapLayout.POIS["dom_shpil"])
			elif stage_idx >= 1:
				_enemies.clear()
		19:
			if stage_idx >= 3:
				_m19_outro(BarnaulMapLayout.POIS["silikon_base"])
			elif stage_idx >= 1:
				_wave_idx = 2
				_enemies.clear()
		20:
			if stage_idx >= 3:
				_m20_outro(BarnaulMapLayout.POIS["hospital"])
			elif stage_idx >= 1 and is_instance_valid(_mission_car):
				_mission_car.teleport_to(BarnaulMapLayout.POIS["hospital"] + Vector3(12.0, 0.0, 8.0), 0.0)
		21:
			if stage_idx >= 3:
				_m21_outro(BarnaulMapLayout.POIS["cargo_terminal"])
			elif stage_idx >= 1:
				_enemies.clear()
		22:
			if stage_idx >= 3:
				_m22_outro(BarnaulMapLayout.POIS["sto_2"])
			elif stage_idx >= 1:
				_m22_trigger_heli_drive_by()
		23:
			if stage_idx >= 3:
				_m23_outro(BarnaulMapLayout.POIS["park_potok"])
			elif stage_idx >= 1:
				_wave_idx = 2
				_enemies.clear()
		24:
			if stage_idx >= 3:
				_m24_outro(BarnaulMapLayout.POIS["sto_1"])
			elif stage_idx >= 1:
				_m24_phase2_duel(BarnaulMapLayout.POIS["sto_1"])


func handle_unhandled_input(event: InputEvent) -> bool:
	if _busy or not _interact_active:
		return false
	if event.is_action_pressed("interact", false, true):
		if _player_pos().distance_to(_interact_pos) <= 4.8:
			_interact_triggered = true
			return true
	return false


func process(delta: float) -> void:
	if _busy:
		return
	if _interact_active and _player_pos().distance_to(_interact_pos) <= 4.8:
		GameManager.set_interaction_prompt("ch3_mission", _interact_prompt, true, 9)
	else:
		GameManager.set_interaction_prompt("ch3_mission", "", false, 9)

	_update_chaser_targets()

	match _mission_id:
		17: _tick_m17(delta)
		18: _tick_m18(delta)
		19: _tick_m19(delta)
		20: _tick_m20(delta)
		21: _tick_m21(delta)
		22: _tick_m22(delta)
		23: _tick_m23(delta)
		24: _tick_m24(delta)


# ==============================================================================
# МИССИЯ 17: «ПЕПЕЛИЩЕ» [Олег] — Розыск ВЫКЛ
# ==============================================================================
func _start_m17() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	_set_time_weather(22.5, "CLEAR_SUNNY")
	var yard := BarnaulMapLayout.POIS["oleg_yard"]
	_place_player_on_foot(yard)
	await CutsceneManager.play_chapter_intro_cutscene(3)
	if _token != tok:
		return
	GameManager.grant_weapon("aksu", 90)
	GameManager.select_weapon("aksu")
	GameManager.notify("Получен укороченный автомат АКС-74У!")

	var hosp := BarnaulMapLayout.POIS["hospital"]
	_mission_car = _spawn_home_or_sedan(yard + Vector3(8.0, 0.0, 8.0), hosp)
	_spawn_quest_actor("civilian_m", "Информатор Хрома", hosp + Vector3(-2.0, 0.0, 4.0), "Phone_Nervous_Look")
	_set_interact(hosp + Vector3(-2.0, 0.0, 4.0), "[E] Прижать информатора к стене (Pin_Against_Wall)")
	_busy = false
	_step = 1
	_set_obj("3.1 Пепелище", "Гоните к Больнице №1 и прижмите связного Хрома [E]", hosp + Vector3(-2.0, 0.0, 4.0))


func _tick_m17(_delta: float) -> void:
	var hosp := BarnaulMapLayout.POIS["hospital"]
	var okt := BarnaulMapLayout.POIS["oktyabrya"]
	if _step == 1:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			_m17_interrogate_and_chase(hosp, okt)
	elif _step == 2:
		if is_instance_valid(_target_car):
			var d_okt := _target_car.global_position.distance_to(okt)
			if d_okt <= 22.0 or _target_car.is_destroyed or _target_car.hp < _target_car.max_hp * 0.42:
				_m17_outro(okt)


func _m17_interrogate_and_chase(hosp: Vector3, okt: Vector3) -> void:
	var tok := _token
	_busy = true
	await CutsceneManager.play_story_beat(
		"cs_ch3_m17_hosp",
		hosp,
		[
			{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.8, 0.0, -1.2), "anim": "Calm_Interrogation_ShowPhone"},
			{"id": "inf", "npc_id": "civilian_m", "name": "Информатор", "offset": Vector3(-0.4, 0.0, -2.0), "anim": "Fear_Hands_Up"},
		],
		[
			{"spk": "Олег", "txt": "Где Дядя Коля?! Говори, пока АКС холодный!", "player_anim": "Pin_Against_Wall"},
			{"spk": "Аля", "txt": "Олег, хватит. Вот адрес его машины — один из курьеров только что рванул к Площади Октября! Догоняем!"},
		],
		"Pin_Against_Wall", "", "pusher", MusicManager.VAR_FULL_DROP
	)
	if _token != tok:
		return
	_target_car = _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", hosp + Vector3(18.0, 0.0, -16.0), okt, Color(0.06, 0.06, 0.08))
	if _target_car != null:
		_target_car.max_hp = 200.0
		_target_car.hp = 200.0
		_target_car.ai_controlled = true
		_target_car.ai_mode = "DRIVE_BY_ESCORT"
		_target_car.ai_drive_by_speed_kmh = 56.0
		_target_car.ai_drive_by_dest = okt
		_set_car_route(_target_car, okt)
	_busy = false
	_step = 2
	_set_obj("3.1 Пепелище", "Остановите чёрный седан связного на пути к Площади Октября!", okt)


func _m17_outro(okt: Vector3) -> void:
	var tok := _token
	_busy = true
	await CutsceneManager.play_story_beat(
		"cs_ch3_m17_outro",
		okt,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.9, 0.0, -1.3), "anim": "Look_Map_Focus"}],
		[
			{"spk": "Олег", "txt": "В бардачке накладные: «Промбаза Силикона». Хром везёт Колю туда на проспекте!", "player_anim": "Search_Glovebox"},
			{"spk": "Аля", "txt": "Кортеж пойдёт через Дом под шпилем. Блокируем перекрёсток!"},
		],
		"Search_Glovebox", "", "pusher", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(8500)


# ==============================================================================
# МИССИЯ 18: «КОРТЕЖ ПОД ШПИЛЕМ» [Аля → Олег Свич] — Розыск ВЫКЛ
# ==============================================================================
func _start_m18() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("alya")
	_set_time_weather(13.5, "OVERCAST")
	var shpil := BarnaulMapLayout.POIS["dom_shpil"]
	_place_player_on_foot(shpil + Vector3(-12.0, 0.0, 10.0))
	await CutsceneManager.play_story_beat(
		"cs_ch3_m18_entry",
		shpil + Vector3(-8.0, 0.0, 8.0),
		[],
		[
			{"spk": "Аля", "txt": "Перекрываем проспект грузовой «Газелью» у Дома под шпилем! Как кортеж встанет в пробку — вступаешь, Олег!", "player_anim": "Block_Road_Barrier"},
		],
		"Block_Road_Barrier", "", "bird_in_hand_2", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	var blk := _spawn_car_on_road("res://scenes/entities/car_gazelle.tscn", shpil, shpil + Vector3(12.0, 0.0, 0.0), Color(0.82, 0.82, 0.80))
	if blk != null:
		blk.ai_mode = "ROADBLOCK"
	_set_interact(shpil + Vector3(-4.0, 0.0, 6.0), "[E] Подать сигнал и переключиться на Олега (засада)")
	_busy = false
	_step = 1
	_set_obj("3.2 Кортеж под шпилем", "За Алю: перекройте проезд у Дома под шпилем и дайте сигнал Олегу [E]", shpil + Vector3(-4.0, 0.0, 6.0))


func _tick_m18(_delta: float) -> void:
	var shpil := BarnaulMapLayout.POIS["dom_shpil"]
	if _step == 1:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			_m18_switch_to_oleg(shpil)
	elif _step == 2:
		if _alive_enemies() == 0:
			_m18_outro(shpil)


func _m18_switch_to_oleg(shpil: Vector3) -> void:
	var tok := _token
	_busy = true
	MusicManager.set_mission_music("bird_in_hand_2", MusicManager.VAR_FULL_DROP, 0.45)
	for c_off in [Vector3(0.0, 0.0, -14.0), Vector3(0.0, 0.0, -24.0)]:
		var suv := _spawn_car_on_road("res://scenes/entities/car_suv.tscn", shpil + c_off, shpil, Color(0.06, 0.06, 0.08))
		if suv != null:
			suv.ai_mode = "ROADBLOCK"
	for off in [Vector3(-4, 0, -10), Vector3(4, 0, -10), Vector3(-5, 0, -18), Vector3(5, 0, -18), Vector3(-3, 0, -25), Vector3(3, 0, -25)]:
		_spawn_enemy(shpil + off, "bandit", "aksu" if off.z < -15 else "pm", 125.0)
	await CharacterSwitchManager.force_switch_to("oleg", "free", {"pos": shpil + Vector3(14.0, 0.0, 4.0)})
	if _token != tok:
		return
	CharacterSwitchManager.place_partner_for_mission("alya", shpil + Vector3(-12.0, 0.0, 4.0), "follow")
	_busy = false
	_step = 2
	_set_obj("3.2 Кортеж под шпилем", "За Олега: уничтожьте охрану заблокированного кортежа Хрома (%d осталось)" % _alive_enemies(), shpil)


func _m18_outro(shpil: Vector3) -> void:
	var tok := _token
	_busy = true
	await CutsceneManager.play_story_beat(
		"cs_ch3_m18_outro",
		shpil,
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.8, 0.0, -1.2), "anim": "Slam_Roof_Frustrated"}],
		[
			{"spk": "Олег", "txt": "Чёрт... В багажнике пусто — только кепка Дяди Коли!", "player_anim": "Crowbar_Pry_Trunk"},
			{"spk": "Аля", "txt": "Он пересел на запасной джип и ушёл на Промбазу Силикона! Готовим штурм!"},
		],
		"Crowbar_Pry_Trunk", "hat_cap_kolya", "bird_in_hand_2", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(10500)


# ==============================================================================
# МИССИЯ 19: «ШТУРМ ПРОМБАЗЫ» [Олег ↔ Аля Командный свич] — Розыск ВЫКЛ
# ==============================================================================
func _start_m19() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	GameManager.hero_switch_locked = false
	var base := BarnaulMapLayout.POIS["silikon_base"]
	_place_player_on_foot(base + Vector3(-14.0, 0.0, 18.0))
	await CutsceneManager.play_story_beat(
		"cs_ch3_m19_entry",
		base + Vector3(-10.0, 0.0, 14.0),
		[{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.6, 0.0, -1.0), "anim": "Fasten_Seatbelt_Look"}],
		[
			{"spk": "Олег", "txt": "Сносим ворота Промбазы! Я иду низом в ангар, ты прикрываешь с фланга!", "player_anim": "Stomp_Gas"},
			{"spk": "Аля", "txt": "Бочки с бензином у контейнеров — отличный фейерверк. Меняемся по [X] в любой момент!"},
		],
		"Fasten_Seatbelt_Look", "", "cartel_heist_2", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	MusicManager.set_mission_music("savage_glory", MusicManager.VAR_FULL_DROP, 0.5)
	CharacterSwitchManager.place_partner_for_mission("alya", base + Vector3(8.0, 0.0, 10.0), "follow")
	_mission_car = _spawn_car_on_road("res://scenes/entities/car_suv.tscn", base + Vector3(-10.0, 0.0, 20.0), base, Color(0.18, 0.20, 0.24))
	_wave_idx = 1
	_spawn_m19_wave(base, 5)
	_spawn_explosive_barrel(base + Vector3(2.0, 0.0, 0.0))
	_spawn_explosive_barrel(base + Vector3(-6.0, 0.0, -6.0))
	_busy = false
	_step = 1
	_set_obj("3.3 Штурм Промбазы", "Зачистите двор Промбазы Силикона (свич [X] Олег ↔ Аля)", base)


func _tick_m19(_delta: float) -> void:
	var base := BarnaulMapLayout.POIS["silikon_base"]
	if _step == 1:
		if _alive_enemies() == 0:
			if _wave_idx == 1:
				_wave_idx = 2
				GameManager.notify("Вторая волна охраны из главного ангара!")
				_spawn_m19_wave(base + Vector3(0.0, 0.0, -8.0), 5)
			else:
				_spawn_quest_actor("kolya", "Дядя Коля (связанный)", base + Vector3(0.0, 0.0, -14.0), "Fear_Hands_Up")
				_set_interact(base + Vector3(0.0, 0.0, -14.0), "[E] Перерезать стяжки и вытащить Дядю Колю")
				_step = 2
				_set_obj("3.3 Штурм Промбазы", "Освободите раненого Дядю Колю в ангаре [E]", base + Vector3(0.0, 0.0, -14.0))
	elif _step == 2:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			_m19_outro(base)


func _spawn_m19_wave(center: Vector3, count: int) -> void:
	for i in range(count):
		var ang := float(i) * (TAU / maxf(1.0, float(count)))
		_spawn_enemy(center + Vector3(cos(ang) * 14.0, 0.0, sin(ang) * 12.0), "guard", "aksu" if i % 2 == 0 else "shotgun", 130.0)


func _spawn_explosive_barrel(pos: Vector3) -> void:
	var world := GameManager.world_node
	if not is_instance_valid(world):
		return
	var src := """extends StaticBody3D
var _boom := false
func take_damage(_amt: float, _from: Vector3 = Vector3.ZERO, _dir: Vector3 = Vector3.ZERO) -> bool:
	if _boom:
		return false
	_boom = true
	var vfx := VfxManager.get_or_create(get_tree())
	if vfx != null:
		vfx.spawn_explosion(global_position + Vector3(0, 0.7, 0), [])
	queue_free()
	return true
"""
	var sc := GDScript.new()
	sc.source_code = src
	sc.reload()
	var b := StaticBody3D.new()
	b.set_script(sc)
	b.collision_layer = 8
	b.collision_mask = 0
	b.position = pos + Vector3(0.0, 0.55, 0.0)
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.42
	cs.height = 1.1
	col.shape = cs
	b.add_child(col)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.40
	cm.bottom_radius = 0.40
	cm.height = 1.08
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.14, 0.10)
	mat.metallic = 0.35
	mi.material_override = mat
	b.add_child(mi)
	world.add_child(b)
	_entities.append(b)


func _m19_outro(base: Vector3) -> void:
	var tok := _token
	_busy = true
	await CutsceneManager.play_story_beat(
		"cs_ch3_m19_outro",
		base + Vector3(0.0, 0.0, -10.0),
		[
			{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "offset": Vector3(0.9, 0.0, -1.3), "anim": "Wounded_Limping"},
			{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(2.2, 0.0, -1.6), "anim": "Support_Carry_Walk"},
		],
		[
			{"spk": "Олег", "txt": "Держись, Коль! Я срезаю стяжки, сейчас выведем к машине!", "player_anim": "Cut_ZipTies_Knife"},
			{"spk": "Аля", "txt": "Он сильно теряет кровь! Срочно в Больницу №1!"},
		],
		"Cut_ZipTies_Knife", "", "savage_glory", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(12500)


# ==============================================================================
# МИССИЯ 20: «СКОРАЯ БЕЗ МИГАЛОК» [Олег] — Механика пульса Коли + погоня Хрома
# ==============================================================================
func _start_m20() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	_set_time_weather(20.0, "RAIN_HEAVY")
	var base := BarnaulMapLayout.POIS["silikon_base"]
	var hosp := BarnaulMapLayout.POIS["hospital"]
	_place_player_on_foot(base)
	_mission_car = _spawn_car_on_road("res://scenes/entities/car_suv.tscn", base + Vector3(0.0, 0.0, 18.0), hosp, Color(0.18, 0.22, 0.28))
	await CutsceneManager.play_story_beat(
		"cs_ch3_m20_entry",
		base,
		[
			{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.6, 0.0, -1.2), "anim": "Press_Wound_Backseat"},
			{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "offset": Vector3(-1.4, 0.0, -1.8), "anim": "Wounded_Limping"},
		],
		[
			{"spk": "Аля", "txt": "Гони быстрее, Олег! Я держу повязку — пульс падает! Не бей машину в лоб!"},
		],
		"Drive_Intense_Grit", "", "ambulance_ride", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	if _mission_car != null and is_instance_valid(GameManager.player_node):
		GameManager.player_node.call("enter_car_immediate", _mission_car)
		_prev_car_hp = _mission_car.hp
	for i in range(2):
		var cp := (_mission_car.global_position - _mission_car.global_transform.basis.z * (28.0 + float(i) * 14.0)) if is_instance_valid(_mission_car) else (base + Vector3(float(i) * 12.0, 0.0, 32.0))
		var ch := _spawn_car_on_road("res://scenes/entities/car_suv.tscn", cp, _player_pos(), Color(0.06, 0.06, 0.08))
		if ch != null:
			ch.ai_controlled = true
			ch.ai_mode = "PURSUIT"
			ch.ai_ram_mode = true
			ch.ai_target = _player_pos()
			_set_car_route(ch, _player_pos())
			_chaser_cars.append(ch)
	_kolya_pulse = 100.0
	MusicManager.set_mission_music("trauma_room", MusicManager.VAR_FULL_DROP, 0.8)
	_busy = false
	_step = 1
	_set_obj("3.4 Скорая без мигалок", "Пульс Коли: 100%% — везите аккуратно в Больницу №1 без лобовых ударов!", hosp)


func _tick_m20(delta: float) -> void:
	if _step != 1:
		return
	var hosp := BarnaulMapLayout.POIS["hospital"]
	_kolya_pulse = maxf(0.0, _kolya_pulse - delta * 0.85)
	if is_instance_valid(_mission_car):
		if _prev_car_hp > 0.0 and _mission_car.hp < _prev_car_hp - 8.0:
			_kolya_pulse = maxf(0.0, _kolya_pulse - 10.0)
			GameManager.notify("Жёсткий удар! Пульс Дяди Коли падает (%d%%)!" % int(_kolya_pulse))
		_prev_car_hp = _mission_car.hp
	if _kolya_pulse <= 0.0:
		GameManager.notify("Пульс Дяди Коли упал до нуля! Перезапуск доставки...")
		start_mission(20, _token + 1)
		return
	_set_obj("3.4 Скорая без мигалок", "Пульс Коли: %d%% — доставьте раненого в Больницу №1!" % int(_kolya_pulse), hosp)
	if _player_pos().distance_to(hosp) <= 22.0:
		_m20_outro(hosp)


func _m20_outro(hosp: Vector3) -> void:
	var tok := _token
	_busy = true
	await CutsceneManager.play_story_beat(
		"cs_ch3_m20_outro",
		hosp,
		[
			{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.5, 0.0, -1.2), "anim": "Lean_Hood_Shaking"},
			{"id": "medic", "npc_id": "civilian_m", "name": "Врач", "offset": Vector3(-2.0, 0.0, -2.0), "anim": "Push_Gurney"},
		],
		[
			{"spk": "Врач", "txt": "Успели вовремя! Забираем в операционную, он выкарабкается."},
			{"spk": "Аля", "txt": "Дышит... Слава богу, он живой.", "player_anim": "Comfort_Head_Hold"},
		],
		"Comfort_Head_Hold", "", "trauma_room", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(13000)


# ==============================================================================
# МИССИЯ 21: «ВСТРЕЧА С „ЩУКОЙ“» [Олег] — Розыск ВЫКЛ
# ==============================================================================
func _start_m21() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	_set_time_weather(16.5, "OVERCAST")
	var okt := BarnaulMapLayout.POIS["oktyabrya"]
	var term := BarnaulMapLayout.POIS["cargo_terminal"]
	_place_player_on_foot(okt)
	await CutsceneManager.play_story_beat(
		"cs_ch3_m21_entry",
		okt,
		[{"id": "shchukin", "npc_id": "shchukin_uniform", "name": "Майор Щукин", "offset": Vector3(2.0, 0.0, -2.0), "anim": "Walk_Calm_Authority"}],
		[
			{"spk": "Майор Щукин", "txt": "Заводчанин Соколов. Мы оба хотим убрать Силикон с улиц Барнаула. Сожги их партию нелегальных стволов на грузовом терминале — и полиция ничего не заметит.", "actor_id": "shchukin", "actor_anim": "Offer_Envelope"},
			{"spk": "Олег", "txt": "Не верю ни одному менту, но сейчас нам по пути."},
		],
		"Idle", "", "good_cop_bad_cop", MusicManager.VAR_FILTERED_CUTSCENE
	)
	if _token != tok:
		return
	MusicManager.set_mission_music("bird_in_hand_3", MusicManager.VAR_FULL_DROP, 0.6)
	_mission_car = _spawn_home_or_sedan(okt + Vector3(8.0, 0.0, 8.0), term)
	for off in [Vector3(-12, 0, -6), Vector3(12, 0, -6), Vector3(-16, 0, 8), Vector3(16, 0, 8), Vector3(0, 0, -14), Vector3(6, 0, 12)]:
		_spawn_enemy(term + off, "bandit", "aksu" if off.z < 0 else "shotgun", 130.0)
	_crates_burned = 0
	_busy = false
	_step = 1
	_set_obj("3.5 Встреча с «Щукой»", "Доберитесь до грузового терминала и зачистите контрабандистов Силикона", term)


func _tick_m21(_delta: float) -> void:
	var term := BarnaulMapLayout.POIS["cargo_terminal"]
	if _step == 1:
		if _alive_enemies() == 0:
			_set_interact(term, "[E] Подорвать партию нелегальных ящиков Силикона")
			_step = 2
			_set_obj("3.5 Встреча с «Щукой»", "Уничтожьте ящики со стволами на рампе терминала [E]", term)
	elif _step == 2:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			var vfx := VfxManager.get_or_create(_mm.get_tree())
			if vfx != null:
				vfx.spawn_explosion(term + Vector3(0.0, 0.8, 0.0), [GameManager.player_node])
			_m21_outro(term)


func _m21_outro(term: Vector3) -> void:
	var tok := _token
	_busy = true
	await CutsceneManager.play_story_beat(
		"cs_ch3_m21_outro",
		term,
		[],
		[
			{"spk": "Майор Щукин (SMS)", "txt": "«Хорошая работа, Соколов. Начало положено. Жду новых заказов»."},
		],
		"Phone_Snap_Doc", "phone", "good_cop_bad_cop", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(14000)


# ==============================================================================
# МИССИЯ 22: «ВЕРТОЛЁТНАЯ ПОЛОСА» [Аля → Олег Drive-By] — Скрипт: 4★ + ВЕРТОЛЁТ!
# ==============================================================================
func _start_m22() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("alya")
	_set_time_weather(23.0, "CLEAR_SUNNY")
	var trakt := BarnaulMapLayout.POIS["trakt_start"]
	_place_player_on_foot(trakt)
	await CutsceneManager.play_story_beat(
		"cs_ch3_m22_entry",
		trakt,
		[],
		[
			{"spk": "Аля", "txt": "Конвой Силикона выходит на Змеиногорский тракт. Бьём головную машину!", "player_anim": "Pretend_Tire_Fix"},
		],
		"Pretend_Tire_Fix", "", "vcia_takedown", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	_mission_car = _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", trakt + Vector3(8.0, 0.0, 10.0), trakt, Color(0.92, 0.22, 0.56))
	for off in [Vector3(-6, 0, -10), Vector3(6, 0, -10), Vector3(-4, 0, -18), Vector3(4, 0, -18)]:
		_spawn_enemy(trakt + off, "bandit", "aksu", 125.0)
	_busy = false
	_step = 1
	_set_obj("3.6 Вертолётная полоса", "За Алю: разгромите охрану конвоя на Змеиногорском тракте", trakt)


func _tick_m22(_delta: float) -> void:
	var sto2 := BarnaulMapLayout.POIS["sto_2"]
	if _step == 1:
		if _alive_enemies() == 0:
			_set_interact(_player_pos(), "[E] Забрать ящики с грузом и рвануть к СТО №2!")
			_step = 2
			_set_obj("3.6 Вертолётная полоса", "Заберите груз [E] — полиция уже подняла вертолёт!", _player_pos())
	elif _step == 2:
		if _interact_triggered:
			_interact_triggered = false
			_clear_interact()
			_m22_trigger_heli_drive_by()
	elif _step == 3:
		if _player_pos().distance_to(sto2) <= 26.0:
			_m22_outro(sto2)


func _m22_trigger_heli_drive_by() -> void:
	var tok := _token
	_busy = true
	var sto2 := BarnaulMapLayout.POIS["sto_2"]
	var trakt := BarnaulMapLayout.POIS["trakt_start"]
	if not is_instance_valid(_mission_car):
		_mission_car = _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", trakt + Vector3(8.0, 0.0, 10.0), sto2, Color(0.92, 0.22, 0.56))
	MusicManager.set_mission_music("vcia_takedown", MusicManager.VAR_FULL_DROP, 0.45)
	GameManager.set_mission_wanted(4, "Захват спецконвоя на Змеиногорском тракте!", _player_pos())

	# Спавним настоящий полицейский вертолёт МВД/ДПС с прожектором!
	var world := GameManager.world_node
	if is_instance_valid(world) and ResourceLoader.exists("res://scenes/entities/police_helicopter.tscn"):
		var hp := load("res://scenes/entities/police_helicopter.tscn") as PackedScene
		if hp != null:
			var heli := hp.instantiate() as Node3D
			heli.name = "M22_PoliceHeli"
			heli.set("home_helipad_pos", BarnaulMapLayout.POIS["police_station"])
			heli.set("state", 1) # HeliState.PURSUIT
			world.add_child(heli)
			heli.global_position = _player_pos() + Vector3(12.0, 28.0, -24.0)
			_heli_node = heli
			_entities.append(heli)

	for i in range(2):
		var cp := _mission_car.global_position - _mission_car.global_transform.basis.z * (28.0 + float(i) * 14.0)
		var ch := _spawn_car_on_road("res://scenes/entities/car_dps.tscn", cp, _mission_car.global_position, Color(0.95, 0.95, 0.95))
		if ch != null:
			ch.has_siren = true
			ch.set_siren(true)
			ch.ai_controlled = true
			ch.ai_mode = "PURSUIT"
			ch.ai_target = _player_pos()
			_set_car_route(ch, _player_pos())
			_chaser_cars.append(ch)

	GameManager.notify("4★ ВЕРТОЛЁТ В НЕБЕ! Свич на Олега — отстреливайтесь по вертолёту и ДПС по дороге в СТО №2!")
	await CharacterSwitchManager.force_switch_to("oleg", "drive_by", {
		"car": _mission_car,
		"destination": sto2,
		"speed_kmh": 62.0,
		"continuous": false,
	})
	if _token != tok:
		return
	_busy = false
	_step = 3
	_set_obj("3.6 Вертолётная полоса", "DRIVE-BY за Олега (4★): отбивайтесь от вертолёта и ДПС на пути в СТО №2!", sto2)


func _m22_outro(sto2: Vector3) -> void:
	var tok := _token
	_busy = true
	GameManager.clear_wanted()
	if is_instance_valid(_heli_node):
		_heli_node.call("command_rtb")
	if GameManager.is_drive_by_active:
		await CharacterSwitchManager.force_switch_to("alya", "return_driver")
	await CutsceneManager.play_story_beat(
		"cs_ch3_m22_outro",
		sto2,
		[{"id": "oleg", "npc_id": "oleg", "name": "Олег", "offset": Vector3(1.8, 0.0, -1.2), "anim": "Listen_Ceiling_Tension"}],
		[
			{"spk": "Аля", "txt": "Фух... Под крышей бокса прожектор нас потерял. Вертолёт уходит на базу."},
		],
		"Listen_Ceiling_Tension", "", "vcia_takedown", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(16500)


# ==============================================================================
# МИССИЯ 23: «БУМАГИ СЕМЁНЫЧА» [Олег] — Розыск ВЫКЛ
# ==============================================================================
func _start_m23() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	_set_time_weather(21.0, "FOGGY_MIST")
	var fac := BarnaulMapLayout.POIS["factory"]
	_place_player_on_foot(fac)
	await CutsceneManager.play_story_beat(
		"cs_ch3_m23_entry",
		fac,
		[{"id": "semyonych", "npc_id": "semyonych", "name": "Семёныч", "offset": Vector3(2.2, 0.0, -1.8), "anim": "Clutch_Metal_Box", "prop": "folder_docs"}],
		[
			{"spk": "Семёныч", "txt": "Олег! Заводские ведомости с настоящей подписью куратора из полиции! За мной прислали чистильщиков!"},
			{"spk": "Олег", "txt": "Прячься за станком, Семёныч. Сейчас вычистим цех и вывезу тебя в парк на Потоке.", "player_anim": "Takedown_Stealth_Rear"},
		],
		"Takedown_Stealth_Rear", "", "nights_coming", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	MusicManager.set_mission_music("nights_coming", MusicManager.VAR_FULL_DROP, 0.6)
	_mission_car = _spawn_home_or_sedan(fac + Vector3(10.0, 0.0, 14.0), BarnaulMapLayout.POIS["park_potok"])
	_wave_idx = 1
	_spawn_m19_wave(fac, 4)
	_busy = false
	_step = 1
	_set_obj("3.7 Бумаги Семёныча", "Отбейте первую волну чистильщиков у «Барнаулмаша»", fac)


func _tick_m23(_delta: float) -> void:
	var fac := BarnaulMapLayout.POIS["factory"]
	var park := BarnaulMapLayout.POIS["park_potok"]
	if _step == 1:
		if _alive_enemies() == 0:
			if _wave_idx == 1:
				_wave_idx = 2
				GameManager.notify("Заходит вторая группа зачистки!")
				_spawn_m19_wave(fac + Vector3(-6.0, 0.0, 10.0), 4)
			else:
				_step = 2
				_set_obj("3.7 Бумаги Семёныча", "Везите Семёныча и компромат в сквер на Потоке", park)
	elif _step == 2:
		if _player_pos().distance_to(park) <= 24.0:
			_m23_outro(park)


func _m23_outro(park: Vector3) -> void:
	var tok := _token
	_busy = true
	await CutsceneManager.play_story_beat(
		"cs_ch3_m23_outro",
		park,
		[{"id": "semyonych", "npc_id": "semyonych", "name": "Семёныч", "offset": Vector3(1.8, 0.0, -1.4), "anim": "Point_Signature_Tremble", "prop": "folder_docs"}],
		[
			{"spk": "Семёныч", "txt": "Вот смотри, Олег... Наверху подпись: «Майор Щукин В.И.». Он крышует Силикон с самого начала!"},
			{"spk": "Олег", "txt": "Вот значит как... Я сфоткал лист. Пора заканчивать с Хромом.", "player_anim": "Phone_Snap_Doc"},
		],
		"Phone_Snap_Doc", "phone", "nights_coming", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	_complete_current_mission(15000)


# ==============================================================================
# МИССИЯ 24: «МЕСТЬ ХРОМА» (Финал Главы III) [Олег → Аля Свич] — Розыск ВЫКЛ
# ==============================================================================
func _start_m24() -> void:
	var tok := _token
	_busy = true
	await _ensure_hero("oleg")
	_set_time_weather(22.0, "OVERCAST")
	var sto := BarnaulMapLayout.POIS["sto_1"]
	_place_player_on_foot(sto)
	await CutsceneManager.play_story_beat(
		"cs_ch3_m24_entry",
		sto,
		[
			{"id": "khrom", "npc_id": "khrom", "name": "Хром", "offset": Vector3(0.0, 0.0, -3.2), "anim": "Hold_Hostage_Knife"},
			{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "offset": Vector3(1.1, 0.0, -3.2), "anim": "Fear_Hands_Up"},
		],
		[
			{"spk": "Хром", "txt": "Вышел один, заводчанин?! Сейчас брошу твоего механика под колёса, и кончим всё на пустыре!"},
			{"spk": "Олег", "txt": "Аля... стреляй по фаре, когда я подниму руки!", "player_anim": "Walk_Hands_HalfUp"},
		],
		"Walk_Hands_HalfUp", "", "pusher", MusicManager.VAR_DRIVING_TENSION
	)
	if _token != tok:
		return
	MusicManager.set_mission_music("savage_glory", MusicManager.VAR_FULL_DROP, 0.45)
	_mission_car = _spawn_car_on_road("res://scenes/entities/car_2109.tscn", sto + Vector3(-10.0, 0.0, 10.0), sto, Color(0.90, 0.90, 0.88))
	_target_car = _spawn_car_on_road("res://scenes/entities/car_suv.tscn", sto + Vector3(20.0, 0.0, -20.0), sto, Color(0.05, 0.05, 0.07))
	if _target_car != null:
		_target_car.max_hp = 380.0
		_target_car.hp = 380.0
		_target_car.ai_controlled = true
		_target_car.ai_mode = "PURSUIT"
		_target_car.ai_ram_mode = true
		_target_car.ai_target = _player_pos()
	await CharacterSwitchManager.force_switch_to("alya", "free", {"pos": sto + Vector3(10.0, 0.0, 8.0)})
	if _token != tok:
		return
	CharacterSwitchManager.place_partner_for_mission("oleg", sto + Vector3(-8.0, 0.0, 6.0), "follow")
	_busy = false
	_step = 1
	_set_obj("3.8 Месть Хрома", "Фаза 1 (Аля): разбейте чёрный бронеджип Хрома в пустыре у СТО!", sto)


func _tick_m24(_delta: float) -> void:
	var sto := BarnaulMapLayout.POIS["sto_1"]
	if _step == 1:
		var suv_down := (not is_instance_valid(_target_car)) or _target_car.is_destroyed or (_target_car.hp < _target_car.max_hp * 0.28)
		if suv_down:
			_m24_phase2_duel(sto)
	elif _step == 2:
		var boss_dead := (not is_instance_valid(_boss_enemy)) or bool(_boss_enemy.get("is_dead"))
		if boss_dead and _alive_enemies() == 0:
			_m24_outro(sto)


func _m24_phase2_duel(sto: Vector3) -> void:
	var tok := _token
	_busy = true
	var boss_pos := _target_car.global_position if is_instance_valid(_target_car) else (sto + Vector3(12.0, 0.0, -10.0))
	if is_instance_valid(_target_car) and not _target_car.is_destroyed:
		_target_car.ai_controlled = false
		_target_car.ai_mode = "IDLE"
	_boss_enemy = _spawn_enemy(boss_pos + Vector3(2.5, 0.0, 2.0), "boss_khrom", "aksu", 260.0)
	for off in [Vector3(-6, 0, -4), Vector3(6, 0, -4), Vector3(0, 0, 8)]:
		_spawn_enemy(boss_pos + off, "bandit", "shotgun", 130.0)
	GameManager.notify("Бронеджип Хрома встал! Свич на Олега — добейте Хрома и его людей!")
	await CharacterSwitchManager.force_switch_to("oleg", "free", {"pos": sto + Vector3(-8.0, 0.0, 6.0)})
	if _token != tok:
		return
	CharacterSwitchManager.place_partner_for_mission("alya", sto + Vector3(8.0, 0.0, 6.0), "follow")
	_busy = false
	_step = 2
	_set_obj("3.8 Месть Хрома", "Фаза 2 (Олег): победите Хрома и его боевиков в перестрелке у СТО!", boss_pos)


func _m24_outro(sto: Vector3) -> void:
	var tok := _token
	_busy = true
	await CutsceneManager.play_story_beat(
		"cs_ch3_m24_outro",
		sto,
		[
			{"id": "khrom", "npc_id": "khrom", "name": "Хром", "offset": Vector3(0.0, 0.0, -2.2), "anim": "Injured_Ground_Spit"},
			{"id": "alya", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.6, 0.0, -1.6), "anim": "Aim_PointBlank_Shaking"},
		],
		[
			{"spk": "Аля", "txt": "Это за Колю, тварь... Дай нажму!", "actor_id": "alya", "actor_anim": "Aim_PointBlank_Shaking"},
			{"spk": "Олег", "txt": "Оставь его ментам, Аля. Пусть заговорит. Нам нужен сам Силикон.", "player_anim": "Lower_Partner_Gun"},
		],
		"Lower_Partner_Gun", "", "starting_from_zero", MusicManager.VAR_DUCKED_DIALOGUE
	)
	if _token != tok:
		return
	GameManager.mission_banner_requested.emit("ГЛАВА III ПРОЙДЕНА", "«ЧЁРНЫЙ ТРАФИК» • Хром повержен! Впереди Центр и Щукин", false)
	_complete_current_mission(28000)


# ==============================================================================
# ХЕЛПЕРЫ ГЛАВЫ III
# ==============================================================================
func _complete_current_mission(reward: int = 12000) -> void:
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
	GameManager.set_interaction_prompt("ch3_mission", "", false, 9)


func _set_time_weather(hour_val: float, weather_id: String) -> void:
	var wm := _mm.get_node_or_null("/root/WeatherManager")
	if wm != null:
		if wm.has_method("set_time_of_day"):
			wm.call("set_time_of_day", hour_val)
		if wm.has_method("set_weather_by_name"):
			wm.call("set_weather_by_name", weather_id, 0.8)


func _spawn_home_or_sedan(near_pos: Vector3, face_toward: Vector3) -> CarBase:
	if is_instance_valid(GameManager.player_home_car) and not GameManager.player_home_car.is_queued_for_deletion():
		var hc := GameManager.player_home_car as CarBase
		if hc != null and not hc.is_destroyed:
			if hc.global_position.distance_to(near_pos) > 35.0:
				var dir := face_toward - near_pos
				var yaw := rad_to_deg(atan2(dir.x, dir.z)) if dir.length_squared() > 0.1 else 0.0
				hc.teleport_to(near_pos + Vector3(0.0, 0.4, 0.0), yaw)
			return hc
	return _spawn_car_on_road("res://scenes/entities/car_sedan.tscn", near_pos, face_toward, Color(0.84, 0.20, 0.44))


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
	en.set("aggro_range", 46.0)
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
