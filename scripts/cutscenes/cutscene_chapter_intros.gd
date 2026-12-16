extends Node
## Вступительные кат-сцены глав I-V GTA 6 (данные сцен и постановка интро с титрами).

const CHAPTER_INTROS := {
	1: {
		"id": "cs_ch1_intro", "roman": "ГЛАВА I", "subtitle": "ПОСЛЕДНЯЯ СМЕНА",
		"loc": "ЗАВОД «БАРНАУЛМАШ» • ПРОМЗОНА • ЗАКАТ", "poi": "oleg_spawn",
		"track": "prologue", "drop_track": "starting_from_zero", "hero": "oleg",
		"player_anim": "Idle_Tired", "player_prop": "folder_docs", "gazelle_wipe": true,
		"actors": [{"id": "semyonych", "npc_id": "semyonych", "name": "Семёныч", "offset": Vector3(2.4, 0.0, -2.0), "anim": "Hold_Paper_Fidget"}],
		"lines": [
			{"spk": "Семёныч", "txt": "Всё, Олег... Свет в третьем цехе отрубили. Московские закрыли завод. Сказали — логистика тут будет."},
			{"spk": "Олег", "txt": "Три месяца в долг, Семёныч. Мне за съём на Потоке завтра нечем платить. Где деньги?"},
			{"spk": "Семёныч", "txt": "Какие деньги... Артур Белов — Силикон — уже свою охрану у ворот поставил. Не лезь туда, Олежа. Смена окончена."},
			{"spk": "Олег", "txt": "Они так думают."},
		],
	},
	2: {
		"id": "cs_ch2_intro", "roman": "ГЛАВА II", "subtitle": "ГОРЯЧИЙ АСФАЛЬТ",
		"loc": "ПАРКОВКА ТРЦ «ГАЛАКТИКА» • НОЧНОЙ БАРНАУЛ", "poi": "mall_galaxy",
		"track": "party_down", "drop_track": "party_hard", "hero": "alya",
		"player_anim": "Sit_Hood_Relaxed", "player_prop": "keys",
		"actors": [{"id": "oleg_partner", "npc_id": "oleg", "name": "Олег", "offset": Vector3(-2.1, 0.0, -1.6), "anim": "Lean_Car_Door"}],
		"lines": [
			{"spk": "Аля", "txt": "Гляди, Олежа. Сверху — семьям скидки на кроссовки. А в подвале Силикон каждую неделю три ляма наличкой прокручивает. Без охраны. Почти."},
			{"spk": "Олег", "txt": "«Почти» — это сколько стволов на квадратный метр?"},
			{"spk": "Аля", "txt": "Нам хватит моей правой ноги на педали и твоей дурной башки. Садись, заводчанин, пока не протухли!"},
		],
	},
	3: {
		"id": "cs_ch3_intro", "roman": "ГЛАВА III", "subtitle": "ЧЁРНЫЙ ТРАФИК",
		"loc": "ДВОР НА ПОТОКЕ • УТРО ПОСЛЕ ПОЖАРА", "poi": "oleg_yard",
		"track": "nights_coming", "drop_track": "pusher", "hero": "oleg",
		"player_anim": "Kneel_Inspect_Debris", "player_prop": "hat_cap_kolya",
		"actors": [
			{"id": "alya_partner", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.9, 0.0, -1.4), "anim": "Idle_Alya"},
			{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "offset": Vector3(-2.3, 0.0, -1.8), "anim": "Wipe_Hands_Rag"},
		],
		"lines": [
			{"spk": "Валерчик", "txt": "Хром в три ночи залетел с канистрами. Колю скрутили, кинули в багажник и на промбазу увезли. Сказали — не вернёшься с деньгами до вечера, по кускам соберёшь."},
			{"spk": "Олег", "txt": "Валер. Ключи от джипа. И всё, что есть тяжёлого."},
			{"spk": "Аля", "txt": "Без «по-тихому» на этот раз, да?"},
			{"spk": "Олег", "txt": "Без. Выжигаем всю их базу."},
		],
	},
	4: {
		"id": "cs_ch4_intro", "roman": "ГЛАВА IV", "subtitle": "ОСАДА ЦЕНТРА",
		"loc": "ВЕРАНДА «ГРИЛЬНИЦЫ» • ЦЕНТР БАРНАУЛА", "poi": "grilnitsa",
		"track": "checked_in", "drop_track": "my_only_vice", "hero": "oleg",
		"player_anim": "Talk_CrossedArms", "player_prop": "folder_docs",
		"actors": [
			{"id": "shchukin", "npc_id": "shchukin_suit", "name": "Майор Щукин", "offset": Vector3(2.8, 0.0, -2.5), "anim": "Sit_Stir_Coffee"},
			{"id": "alya_ch4", "npc_id": "alya", "name": "Аля", "offset": Vector3(-1.8, 0.0, -1.4), "anim": "Talk_CrossedArms"},
		],
		"lines": [
			{"spk": "Щукин", "txt": "Силикон начал палить из автоматов посреди дня. В Москве это называют «неуправляемой ситуацией». Закроете его конторы в Центре — ваши дела с базы МВД исчезнут к утру."},
			{"spk": "Аля", "txt": "И сколько стоит такая доброта, товарищ майор?"},
			{"spk": "Щукин", "txt": "Просто оставьте его сейфы мне. А за себя — берите наличку. Неделя у вас, пока он не вывез золото на виллу. Приятного аппетита."},
		],
	},
	5: {
		"id": "cs_ch5_intro", "roman": "ГЛАВА V", "subtitle": "СМЕНА ОКОНЧЕНА",
		"loc": "НАГОРНЫЙ ПАРК • НАД ОБЬЮ • ЗАКАТ", "poi": "nagorny",
		"track": "la_mano_de_la_suerte", "drop_track": "flower_in_hurricane", "hero": "oleg",
		"player_anim": "Stand_Side_By_Side_Lookout", "player_prop": "keys",
		"actors": [{"id": "alya_final", "npc_id": "alya", "name": "Аля", "offset": Vector3(1.5, 0.0, -0.7), "anim": "Stand_Side_By_Side_Lookout"}],
		"lines": [
			{"spk": "Олег", "txt": "Завтра в шесть утра Щукин садится на чартер в Аэропорту. С деньгами всего города и ордерами на наши головы."},
			{"spk": "Аля", "txt": "У нас две обоймы, пробитый бампер и весь ОМОН города на ушах. Звучит как отличный план на утро, Соколов."},
			{"spk": "Олег", "txt": "Пристегнись, Громова. Домой выезжаем по Новому мосту. На ту сторону."},
		],
	},
}

var _cm: Node
var _cam_ctrl: Node
var _director: Node
var _zones: Node


func setup(cm: Node, cam_ctrl: Node, director: Node, zones: Node) -> void:
	_cm = cm
	_cam_ctrl = cam_ctrl
	_director = director
	_zones = zones


func play_chapter_intro_cutscene(chapter_num: int) -> void:
	var ch := clampi(chapter_num, 1, 5)
	var cfg: Dictionary = CHAPTER_INTROS.get(ch, CHAPTER_INTROS[1])
	var cs_id := str(cfg["id"])
	var token: int = int(_cm._begin_cutscene_session(cs_id))

	GameManager.in_cutscene = true
	GameManager.clear_interaction_prompts()
	GameManager.cutscene_started.emit(cs_id)

	var player := GameManager.player_node
	if is_instance_valid(player) and player.has_method("force_exit_car") and bool(player.get("is_in_car")):
		player.call("force_exit_car")

	var anchor: Vector3 = BarnaulMapLayout.POIS.get(str(cfg["poi"]), BarnaulMapLayout.POIS["oleg_spawn"])
	var world_n: Node3D = _cm._get_world()
	if is_instance_valid(world_n) and world_n.has_method("get_clear_surface_pos") and anchor.y > -20.0:
		anchor = world_n.call("get_clear_surface_pos", anchor, 3.0) as Vector3
	anchor = _director.snap_pos_to_ground(anchor)
	if is_instance_valid(player):
		anchor = _director.resolve_safe_beat_anchor(anchor, player)
		if is_instance_valid(world_n) and world_n.has_method("get_clear_surface_pos") and anchor.y > -20.0:
			anchor = _director.snap_pos_to_ground(world_n.call("get_clear_surface_pos", anchor, 2.8) as Vector3)
	_zones.isolate_cutscene_zone(anchor, 45.0, false, _cm._finale.finale_entities, _director.get_actors())

	var mmus := _cm.get_node_or_null("/root/MusicManager")
	if mmus != null and mmus.has_method("set_mission_music"):
		mmus.call("set_mission_music", str(cfg["track"]), "FILTERED_CUTSCENE", 0.8)

	if is_instance_valid(player):
		_director.ground_and_reset_player(player, anchor)
		if player.has_method("set_cutscene_driven"): player.call("set_cutscene_driven", true, true)
		if player.has_method("cutscene_play_anim"): player.call("cutscene_play_anim", str(cfg["player_anim"]), 0.14, 1.0)
		_zones.attach_player_prop(player, str(cfg.get("player_prop", "")))

	var actor_defs: Array = []
	for ad_var in (cfg.get("actors", []) as Array):
		var ad: Dictionary = ad_var
		actor_defs.append({
			"id": str(ad["id"]), "kind": "quest", "npc_id": str(ad["npc_id"]), "name": str(ad["name"]),
			"pos": _director.snap_pos_to_ground(anchor + (ad["offset"] as Vector3)),
			"look_at": anchor, "init_anim": str(ad.get("anim", "Idle")),
		})
	_director.spawn_cutscene_actors(actor_defs)
	if is_instance_valid(player) and not _director.get_actors().is_empty() and player.has_method("cutscene_face_point"):
		player.call("cutscene_face_point", _director.get_actors()[0].global_position, 1.0)
	_director.attach_all_gesture_modifiers()

	_cam_ctrl.activate_camera(false, 56.0)
	var vm := _cm.get_node_or_null("/root/VoiceManager")
	if DisplayServer.get_name() != "headless":
		await _cam_ctrl.tween_camera_shot(anchor + Vector3(18.0, 14.0, 22.0), anchor + Vector3(4.5, 2.2, 5.2), anchor + Vector3(0.0, 2.0, -4.0), anchor + Vector3(0.4, 1.45, 0.0), 2.6, token, 58.0, 46.0)
		var lines: Array = cfg.get("lines", [])
		for idx in range(lines.size()):
			if bool(_cm._skip_requested) or int(_cm._play_token) != token: break
			var ln: Dictionary = lines[idx]
			if vm != null: vm.emit_signal("subtitle_changed", str(ln["spk"]), str(ln["txt"]), true)
			var c_a := anchor + (Vector3(-2.4, 1.65, 2.8) if idx % 2 == 0 else Vector3(2.6, 1.60, 2.4))
			var c_b := anchor + (Vector3(-1.8, 1.58, 2.2) if idx % 2 == 0 else Vector3(1.9, 1.56, 1.9))
			await _cam_ctrl.tween_camera_shot(c_a, c_b, anchor + Vector3(0.0, 1.48, 0.0), anchor + Vector3(0.2, 1.48, -0.3), 3.1, token, 44.0, 40.0)
		if vm != null: vm.emit_signal("subtitle_changed", "", "", false)
		if not bool(_cm._skip_requested) and int(_cm._play_token) == token:
			if mmus != null and mmus.has_method("set_mission_music"): mmus.call("set_mission_music", str(cfg["drop_track"]), "FULL_DROP", 0.45)
			await _cm.show_chapter_title(str(cfg["roman"]), str(cfg["subtitle"]), str(cfg["loc"]), 3.4, true)
		if not bool(_cm._skip_requested) and int(_cm._play_token) == token:
			await _cam_ctrl.run_seamless_exit_swoop(0.75, token)
	else:
		await _cm.get_tree().process_frame
		await _cm.show_chapter_title(str(cfg["roman"]), str(cfg["subtitle"]), str(cfg["loc"]), 0.2, false)
		await _cm.get_tree().process_frame
	if int(_cm._play_token) == token and bool(_cm._is_playing):
		_cm._finish_cutscene()
