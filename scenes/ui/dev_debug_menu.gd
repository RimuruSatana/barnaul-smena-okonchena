extends CanvasLayer
## Меню тестирования GTA 6 (DevDebugMenu) — открывается по F9 в любой момент игры
## или из кнопки «ТЕСТ-РЕЖИМ (F9)» в главном меню.
## Позволяет в 1 клик запускать любую из 40 миссий, вступления глав I–V с неоновыми титрами,
## тестировать переключение Олег ↔ Аля, Drive-By (окно и кузов Газели), спавнить транспорт,
## телепортироваться на любой POI, проигрывать любую из 158 анимаций и любой из 51 трека GTA 6.

const CharacterAssetLoaderScript := preload("res://scripts/character_asset_loader.gd")

const VEHICLE_SPAWNS := [
	{"id": "car_2109", "label": "ВАЗ-2109", "path": "res://scenes/entities/car_2109.tscn"},
	{"id": "car_sedan", "label": "Седан (Иномарка)", "path": "res://scenes/entities/car_sedan.tscn"},
	{"id": "car_suv", "label": "Внедорожник (Джип)", "path": "res://scenes/entities/car_suv.tscn"},
	{"id": "car_gazelle", "label": "Газель (Фургон)", "path": "res://scenes/entities/car_gazelle.tscn"},
	{"id": "car_dps", "label": "Патруль ДПС", "path": "res://scenes/entities/car_dps.tscn"},
	{"id": "car_omon", "label": "Броневик ОМОН", "path": "res://scenes/entities/car_omon.tscn"},
	{"id": "police_heli", "label": "Вертолёт полиции", "path": "res://scenes/entities/police_helicopter.tscn"},
]

const POI_LABELS := {
	"oleg_spawn": "Завод «Барнаулмаш» (Старт)",
	"garage": "Гараж Дяди Коли",
	"sto_1": "СТО на Потоке",
	"maria_1": "Магазин «Мария-Ра» (Поток)",
	"yarche_mal": "Магазин «Ярче» (Малахова)",
	"seven": "Магазин «Семёрочка»",
	"lenta": "Гипермаркет «Лента-Верёвка»",
	"villa": "Вилла Силикона (Нагорная)",
	"cargo_terminal": "Грузовой автотерминал",
	"promzona_warehouse": "Склад в Промзоне",
	"lenin_square": "Площадь Советов / Ленина",
	"oktyabrya": "Площадь Октября",
	"new_bridge": "Новый мост через Обь",
	"nagorny": "Нагорный парк",
	"river_port": "Речной вокзал / Порт",
	"police_station": "Центральный ОВД",
	"hospital": "Горбольница",
	"miziulinskaya": "Убежище (Мизюлинская)",
	"park_potok": "Сквер на Потоке",
	"park_izumrud": "Парк «Изумрудный»",
	"park_indus": "Парк Индустриальный",
	"stroiteley_mall": "ТРЦ на Строителей",
}

const WEATHER_PRESETS := [
	{"id": "CLEAR_SUNNY", "label": "Ясно"},
	{"id": "GOLDEN_HOUR", "label": "Золотой час"},
	{"id": "OVERCAST_AUTUMN", "label": "Пасмурно"},
	{"id": "LIGHT_RAIN", "label": "Мелкий дождь"},
	{"id": "HEAVY_STORM", "label": "Ливень / Гроза"},
	{"id": "MORNING_FOG", "label": "Утренний туман"},
	{"id": "SUNSET_SMOG", "label": "Закатный смог"},
]

var is_open: bool = false
var open_on_world_start: bool = false

var _root_panel: PanelContainer = null
var _status_label: Label = null
var _god_btn: Button = null
var _wanted_lock_btn: Button = null
var _anim_filter_edit: LineEdit = null
var _anim_list: ItemList = null
var _music_filter_edit: LineEdit = null
var _music_list: ItemList = null
var _all_anims: Array[String] = []
var _all_tracks: Array[String] = []
var _prev_ui_modal: bool = false


func _ready() -> void:
	layer = 55
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	set_open(false, true)


func _process(_delta: float) -> void:
	if open_on_world_start and GameManager.game_started and not GameManager.in_cutscene and is_instance_valid(GameManager.player_node):
		open_on_world_start = false
		GameManager.give_all_weapons_and_armor()
		set_open(true)
	if is_open:
		_refresh_status_bar()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.keycode == KEY_F9:
		if not GameManager.game_started and not is_open:
			return
		set_open(not is_open)
		get_viewport().set_input_as_handled()
	elif ke.keycode == KEY_ESCAPE and is_open:
		set_open(false)
		get_viewport().set_input_as_handled()


func set_open(open_now: bool, silent: bool = false) -> void:
	is_open = open_now
	if is_instance_valid(_root_panel):
		_root_panel.visible = open_now
	if open_now:
		_prev_ui_modal = GameManager.ui_modal_open
		GameManager.ui_modal_open = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_populate_anim_list("")
		_populate_music_list("")
		_refresh_toggle_buttons()
		_refresh_status_bar()
	else:
		if not silent:
			GameManager.ui_modal_open = _prev_ui_modal
			if GameManager.game_started and not GameManager.in_cutscene and not GameManager.ui_modal_open:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_ui() -> void:
	_root_panel = PanelContainer.new()
	_root_panel.name = "DevDebugMenuRoot"
	_root_panel.set_anchors_preset(Control.PRESET_CENTER)
	_root_panel.offset_left = -520.0
	_root_panel.offset_right = 520.0
	_root_panel.offset_top = -335.0
	_root_panel.offset_bottom = 335.0
	_root_panel.visible = false

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.058, 0.085, 0.94)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 3
	sb.border_width_bottom = 2
	sb.border_color = Color(1.0, 0.24, 0.62, 0.90)
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	_root_panel.add_theme_stylebox_override("panel", sb)
	add_child(_root_panel)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 8)
	_root_panel.add_child(main_v)

	# Шапка меню
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	main_v.add_child(header)

	var title := Label.new()
	title.text = "БАРНАУЛ: СМЕНА ОКОНЧЕНА  •  DEV DEBUG MENU [F9]"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(1.0, 0.36, 0.72, 1.0))
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "Закрыть [F9]"
	close_btn.pressed.connect(func() -> void: set_open(false))
	header.add_child(close_btn)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0, 0.92))
	main_v.add_child(_status_label)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_v.add_child(tabs)

	_build_tab_missions(tabs)
	_build_tab_heroes(tabs)
	_build_tab_vehicles_teleport(tabs)
	_build_tab_world_anims_music(tabs)


func _build_tab_missions(tabs: TabContainer) -> void:
	var tab := VBoxContainer.new()
	tab.name = "Миссии и Главы"
	tab.add_theme_constant_override("separation", 8)
	tabs.add_child(tab)

	var ch_lbl := Label.new()
	ch_lbl.text = "Вступительные кат-сцены глав GTA 6 (с розовым неоновым титром и slow-mo 0.35x):"
	ch_lbl.add_theme_font_size_override("font_size", 13)
	tab.add_child(ch_lbl)

	var ch_row := HBoxContainer.new()
	ch_row.add_theme_constant_override("separation", 6)
	tab.add_child(ch_row)
	var ch_names := ["I: Последняя смена", "II: Горячий асфальт", "III: Чёрный трафик", "IV: Осада Центра", "V: Смена окончена"]
	for i in range(5):
		var ch_idx := i + 1
		var btn := Button.new()
		btn.text = "Глава " + ch_names[i]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			set_open(false)
			CutsceneManager.play_chapter_intro_cutscene(ch_idx)
		)
		ch_row.add_child(btn)

	var stage_row := HBoxContainer.new()
	stage_row.add_theme_constant_override("separation", 6)
	tab.add_child(stage_row)
	var st_lbl := Label.new()
	st_lbl.text = "Этап миссии:"
	stage_row.add_child(st_lbl)
	for s_idx in range(4):
		var s_names := ["Entry", "Mid", "Бой", "Финал"]
		var sbtn := Button.new()
		sbtn.text = s_names[s_idx]
		var idx_cap := s_idx
		sbtn.pressed.connect(func() -> void:
			MissionManager.jump_to_mission_stage(idx_cap)
			set_open(false)
		)
		stage_row.add_child(sbtn)

	var fr_btn := Button.new()
	fr_btn.text = "Свободный режим (Снять миссию)"
	fr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fr_btn.pressed.connect(func() -> void:
		MissionManager.start_free_roam()
		set_open(false)
	)
	stage_row.add_child(fr_btn)

	var m_lbl := Label.new()
	m_lbl.text = "Запуск любой из 40 сюжетных миссий:"
	m_lbl.add_theme_font_size_override("font_size", 13)
	tab.add_child(m_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 5)
	scroll.add_child(grid)

	var catalog := MissionManager.get_40_mission_catalog()
	for entry in catalog:
		var mid := int(entry["id"])
		var btn := Button.new()
		btn.text = str(entry["title"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func() -> void:
			set_open(false)
			MissionManager.start_story_mission_40(mid)
		)
		grid.add_child(btn)


func _build_tab_heroes(tabs: TabContainer) -> void:
	var tab := VBoxContainer.new()
	tab.name = "Герои и Drive-By"
	tab.add_theme_constant_override("separation", 10)
	tabs.add_child(tab)

	var h_lbl := Label.new()
	h_lbl.text = "Переключение играбельных героев (Олег Соколов ↔ Алина «Аля» Громова) [X]:"
	tab.add_child(h_lbl)

	var hero_row := HBoxContainer.new()
	hero_row.add_theme_constant_override("separation", 8)
	tab.add_child(hero_row)
	for spec in [
		{"text": "Олег (GTA 6 перелёт)", "hero": "oleg", "mode": "free"},
		{"text": "Аля (GTA 6 перелёт)", "hero": "alya", "mode": "free"},
		{"text": "Олег (Мгновенно)", "hero": "oleg", "mode": "instant"},
		{"text": "Аля (Мгновенно)", "hero": "alya", "mode": "instant"},
	]:
		var btn := Button.new()
		btn.text = str(spec["text"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h_id := str(spec["hero"])
		var m_id := str(spec["mode"])
		btn.pressed.connect(func() -> void:
			set_open(false)
			CharacterSwitchManager.force_switch_to(h_id, m_id)
		)
		hero_row.add_child(btn)

	var db_lbl := Label.new()
	db_lbl.text = "Тестовый полигон Drive-By (автопилот напарника по road_graph + стрельба из окна/кузова + погоня):"
	tab.add_child(db_lbl)

	var db_row := HBoxContainer.new()
	db_row.add_theme_constant_override("separation", 8)
	tab.add_child(db_row)

	var db_sedan := Button.new()
	db_sedan.text = "▶ ТЕСТ DRIVE-BY (Седан — стрельба из окна)"
	db_sedan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	db_sedan.pressed.connect(func() -> void:
		set_open(false)
		CharacterSwitchManager.start_drive_by_demo(false)
	)
	db_row.add_child(db_sedan)

	var db_truck := Button.new()
	db_truck.text = "▶ ТЕСТ DRIVE-BY (Газель — задний борт)"
	db_truck.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	db_truck.pressed.connect(func() -> void:
		set_open(false)
		CharacterSwitchManager.start_drive_by_demo(true)
	)
	db_row.add_child(db_truck)

	var ret_btn := Button.new()
	ret_btn.text = "Вернуться за руль"
	ret_btn.pressed.connect(func() -> void:
		set_open(false)
		var drv := "oleg" if GameManager.active_hero_id == "alya" else "alya"
		CharacterSwitchManager.force_switch_to(drv, "return_driver")
	)
	db_row.add_child(ret_btn)

	var util_lbl := Label.new()
	util_lbl.text = "Арсенал, живучесть и блокировка розыска:"
	tab.add_child(util_lbl)

	var util_grid := GridContainer.new()
	util_grid.columns = 2
	util_grid.add_theme_constant_override("h_separation", 8)
	util_grid.add_theme_constant_override("v_separation", 8)
	tab.add_child(util_grid)

	_god_btn = Button.new()
	_god_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_god_btn.pressed.connect(func() -> void:
		GameManager.god_mode = not GameManager.god_mode
		_refresh_toggle_buttons()
		GameManager.notify("God Mode: %s" % ("ВКЛ" if GameManager.god_mode else "ВЫКЛ"))
	)
	util_grid.add_child(_god_btn)

	_wanted_lock_btn = Button.new()
	_wanted_lock_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wanted_lock_btn.pressed.connect(func() -> void:
		GameManager.set_mission_wanted_lock(not GameManager.wanted_locked_by_mission, false)
		_refresh_toggle_buttons()
		GameManager.notify("Mission Wanted Lock: %s" % ("ВКЛ" if GameManager.wanted_locked_by_mission else "ВЫКЛ"))
	)
	util_grid.add_child(_wanted_lock_btn)

	var gear_btn := Button.new()
	gear_btn.text = "Выдать всё оружие + броню + 50 000 ₽"
	gear_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gear_btn.pressed.connect(func() -> void:
		GameManager.give_all_weapons_and_armor()
		GameManager.notify("Выдан полный арсенал, HP/стамина и +50 000 ₽!")
	)
	util_grid.add_child(gear_btn)

	var heal_btn := Button.new()
	heal_btn.text = "Восстановить HP, Стамину и починить авто"
	heal_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heal_btn.pressed.connect(func() -> void:
		GameManager.set_hp(GameManager.max_hp)
		GameManager.set_stamina(GameManager.max_stamina)
		if is_instance_valid(GameManager.current_car) and GameManager.current_car.has_method("repair_full"):
			GameManager.current_car.call("repair_full")
		GameManager.notify("Здоровье и транспорт восстановлены")
	)
	util_grid.add_child(heal_btn)


func _build_tab_vehicles_teleport(tabs: TabContainer) -> void:
	var tab := VBoxContainer.new()
	tab.name = "Транспорт и Телепорт"
	tab.add_theme_constant_override("separation", 8)
	tabs.add_child(tab)

	var v_lbl := Label.new()
	v_lbl.text = "Спавн любого транспорта прямо перед игроком:"
	tab.add_child(v_lbl)

	var v_grid := GridContainer.new()
	v_grid.columns = 4
	v_grid.add_theme_constant_override("h_separation", 6)
	v_grid.add_theme_constant_override("v_separation", 6)
	tab.add_child(v_grid)

	for spec in VEHICLE_SPAWNS:
		var btn := Button.new()
		btn.text = str(spec["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var spath := str(spec["path"])
		var sid := str(spec["id"])
		btn.pressed.connect(func() -> void:
			_spawn_vehicle_in_front(spath, sid)
			set_open(false)
		)
		v_grid.add_child(btn)

	var t_lbl := Label.new()
	t_lbl.text = "Мгновенный телепорт на все ключевые локации (POI) Барнаула и в Убежище:"
	tab.add_child(t_lbl)

	var sh_btn := Button.new()
	sh_btn.text = "🏠 Войти прямо внутрь Квартиры Олега (Убежище + напарник)"
	sh_btn.pressed.connect(func() -> void:
		set_open(false)
		var sh := GameManager.safehouse_node
		if is_instance_valid(sh) and sh.has_method("enter_safehouse"):
			sh.call("enter_safehouse", GameManager.player_node, true)
	)
	tab.add_child(sh_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(scroll)

	var t_grid := GridContainer.new()
	t_grid.columns = 3
	t_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_grid.add_theme_constant_override("h_separation", 6)
	t_grid.add_theme_constant_override("v_separation", 5)
	scroll.add_child(t_grid)

	for poi_key in BarnaulMapLayout.POIS.keys():
		var k_str := str(poi_key)
		var pos: Vector3 = BarnaulMapLayout.POIS[poi_key]
		var btn := Button.new()
		btn.text = str(POI_LABELS.get(k_str, k_str))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func() -> void:
			_teleport_player_to(pos, k_str)
			set_open(false)
		)
		t_grid.add_child(btn)


func _build_tab_world_anims_music(tabs: TabContainer) -> void:
	var tab := VBoxContainer.new()
	tab.name = "Мир, Анимации, Музыка"
	tab.add_theme_constant_override("separation", 6)
	tabs.add_child(tab)

	# Строка розыска и времени суток
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	tab.add_child(top_row)

	var w_lbl := Label.new()
	w_lbl.text = "Розыск:"
	top_row.add_child(w_lbl)
	for stars in range(5):
		var s_cap := stars
		var btn := Button.new()
		btn.text = "0★" if stars == 0 else ("%d★" % stars)
		btn.pressed.connect(func() -> void:
			if s_cap == 0:
				GameManager.clear_wanted()
			else:
				var ppos := GameManager.player_node.global_position if is_instance_valid(GameManager.player_node) else Vector3.ZERO
				GameManager.set_mission_wanted(s_cap, "Тест розыска %d★" % s_cap, ppos)
		)
		top_row.add_child(btn)

	var tod_lbl := Label.new()
	tod_lbl.text = "  Время:"
	top_row.add_child(tod_lbl)
	for tod in [
		{"label": "Утро", "h": 7.5},
		{"label": "День", "h": 13.0},
		{"label": "Закат", "h": 19.2},
		{"label": "Ночь", "h": 23.5},
	]:
		var h_val := float(tod["h"])
		var tbtn := Button.new()
		tbtn.text = str(tod["label"])
		tbtn.pressed.connect(func() -> void:
			var wm := get_node_or_null("/root/WeatherManager")
			if wm != null and wm.has_method("set_time_of_day"):
				wm.call("set_time_of_day", h_val)
			elif wm != null:
				wm.set("time_of_day_hours", h_val)
		)
		top_row.add_child(tbtn)

	# Строка погоды (7 пресетов)
	var wx_row := HBoxContainer.new()
	wx_row.add_theme_constant_override("separation", 5)
	tab.add_child(wx_row)
	var wx_lbl := Label.new()
	wx_lbl.text = "Погода:"
	wx_row.add_child(wx_lbl)
	for wp in WEATHER_PRESETS:
		var wid := str(wp["id"])
		var btn := Button.new()
		btn.text = str(wp["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			var wm := get_node_or_null("/root/WeatherManager")
			if wm != null and wm.has_method("set_weather_by_name"):
				wm.call("set_weather_by_name", wid, 1.2)
		)
		wx_row.add_child(btn)

	# Нижняя двойная панель: слева 158 анимаций, справа 51 трек GTA 6
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 10)
	tab.add_child(split)

	# Левая колонка: 158 анимаций
	var anim_col := VBoxContainer.new()
	anim_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	anim_col.add_theme_constant_override("separation", 4)
	split.add_child(anim_col)

	var a_hdr := Label.new()
	a_hdr.text = "Тест анимаций персонажа (158 клипов):"
	anim_col.add_child(a_hdr)

	_anim_filter_edit = LineEdit.new()
	_anim_filter_edit.placeholder_text = "Фильтр анимаций (например: Dance, Drive, Smoke)..."
	_anim_filter_edit.text_changed.connect(_populate_anim_list)
	anim_col.add_child(_anim_filter_edit)

	_anim_list = ItemList.new()
	_anim_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_anim_list.item_activated.connect(func(idx: int) -> void:
		_play_selected_anim(idx, true)
	)
	anim_col.add_child(_anim_list)

	var a_btns := HBoxContainer.new()
	anim_col.add_child(a_btns)
	var a_play := Button.new()
	a_play.text = "Проиграть (Loop)"
	a_play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a_play.pressed.connect(func() -> void:
		var sel := _anim_list.get_selected_items()
		if not sel.is_empty():
			_play_selected_anim(sel[0], true)
	)
	a_btns.add_child(a_play)
	var a_reset := Button.new()
	a_reset.text = "Сброс в Idle"
	a_reset.pressed.connect(func() -> void:
		if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("reset_action_anim"):
			GameManager.player_node.call("reset_action_anim")
	)
	a_btns.add_child(a_reset)

	# Правая колонка: 51 трек GTA 6 + 4 вариации
	var mus_col := VBoxContainer.new()
	mus_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mus_col.add_theme_constant_override("separation", 4)
	split.add_child(mus_col)

	var m_hdr := Label.new()
	m_hdr.text = "Саундтрек GTA 6 (51 трек + 4 вариации):"
	mus_col.add_child(m_hdr)

	_music_filter_edit = LineEdit.new()
	_music_filter_edit.placeholder_text = "Фильтр треков (eyes, precinct, vice, party)..."
	_music_filter_edit.text_changed.connect(_populate_music_list)
	mus_col.add_child(_music_filter_edit)

	_music_list = ItemList.new()
	_music_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_music_list.item_activated.connect(func(idx: int) -> void:
		_play_selected_track(idx, MusicManager.VAR_FULL_DROP)
	)
	mus_col.add_child(_music_list)

	var m_btns := HBoxContainer.new()
	mus_col.add_child(m_btns)
	for vspec in [
		{"lbl": "LPF", "var": MusicManager.VAR_FILTERED_CUTSCENE},
		{"lbl": "Tension", "var": MusicManager.VAR_DRIVING_TENSION},
		{"lbl": "DROP", "var": MusicManager.VAR_FULL_DROP},
		{"lbl": "Duck", "var": MusicManager.VAR_DUCKED_DIALOGUE},
	]:
		var v_cap := str(vspec["var"])
		var btn := Button.new()
		btn.text = str(vspec["lbl"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			var sel := _music_list.get_selected_items()
			if not sel.is_empty():
				_play_selected_track(sel[0], v_cap)
		)
		m_btns.add_child(btn)

	var m_stop := Button.new()
	m_stop.text = "Стоп"
	m_stop.pressed.connect(func() -> void:
		MusicManager.clear_mission_music()
		MusicManager.stop_music(0.4)
	)
	m_btns.add_child(m_stop)


func _populate_anim_list(filter_text: String) -> void:
	if not is_instance_valid(_anim_list):
		return
	if _all_anims.is_empty():
		_all_anims = CharacterAssetLoaderScript.get_all_animation_names()
	_anim_list.clear()
	var q := filter_text.strip_edges().to_lower()
	for aname in _all_anims:
		if q == "" or q in aname.to_lower():
			_anim_list.add_item(aname)


func _populate_music_list(filter_text: String) -> void:
	if not is_instance_valid(_music_list):
		return
	if _all_tracks.is_empty():
		_all_tracks = MusicManager.get_all_gta6_track_keys()
	_music_list.clear()
	var q := filter_text.strip_edges().to_lower()
	for tkey in _all_tracks:
		var disp := "%s  —  %s" % [tkey, MusicManager.get_track_display_name(tkey)]
		if q == "" or q in disp.to_lower():
			var idx := _music_list.add_item(disp)
			_music_list.set_item_metadata(idx, tkey)


func _play_selected_anim(idx: int, loop: bool) -> void:
	if idx < 0 or idx >= _anim_list.item_count:
		return
	var aname := _anim_list.get_item_text(idx)
	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("play_custom_anim"):
		var ok := bool(GameManager.player_node.call("play_custom_anim", aname, loop))
		if ok:
			GameManager.notify("Анимация: " + aname)


func _play_selected_track(idx: int, variation: String) -> void:
	if idx < 0 or idx >= _music_list.item_count:
		return
	var tkey := str(_music_list.get_item_metadata(idx))
	MusicManager.set_mission_music(tkey, variation, 0.5)
	GameManager.notify("Трек GTA 6: " + MusicManager.get_track_display_name(tkey))


func _spawn_vehicle_in_front(scene_path: String, veh_id: String) -> void:
	var world := GameManager.world_node
	var player := GameManager.player_node
	if not is_instance_valid(world) or not is_instance_valid(player):
		return
	if not ResourceLoader.exists(scene_path):
		GameManager.notify("Сцена транспорта не найдена: " + scene_path)
		return
	var pk := load(scene_path) as PackedScene
	if pk == null:
		return
	var inst := pk.instantiate() as Node3D
	if inst == null:
		return
	var yaw := float(player.get("_yaw")) if player.get("_yaw") != null else 0.0
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()
	var base_pos := player.global_position + fwd * 6.5
	var y_off := 22.0 if veh_id == "police_heli" else 0.75
	world.add_child(inst)
	if inst.has_method("teleport_to"):
		inst.call("teleport_to", base_pos + Vector3(0.0, y_off, 0.0), rad_to_deg(yaw) + 180.0)
	else:
		inst.global_position = base_pos + Vector3(0.0, y_off, 0.0)
		inst.rotation.y = yaw + PI
	GameManager.notify("Заспавнен транспорт: " + veh_id)


func _teleport_player_to(target_pos: Vector3, poi_name: String) -> void:
	var player := GameManager.player_node
	if not is_instance_valid(player):
		return
	if is_instance_valid(GameManager.current_car) and GameManager.current_car.has_method("teleport_to") and not GameManager.is_drive_by_active:
		GameManager.current_car.call("teleport_to", target_pos + Vector3(0.0, 0.85, 0.0), 0.0)
	else:
		if player.has_method("force_exit_car") and bool(player.get("is_in_car")):
			player.call("force_exit_car")
		player.global_position = target_pos + Vector3(0.0, 0.65, 0.0)
	GameManager.notify("Телепорт: " + str(POI_LABELS.get(poi_name, poi_name)))


func _refresh_toggle_buttons() -> void:
	if is_instance_valid(_god_btn):
		_god_btn.text = "Бессмертие (God Mode): %s" % ("ВКЛ" if GameManager.god_mode else "ВЫКЛ")
	if is_instance_valid(_wanted_lock_btn):
		_wanted_lock_btn.text = "Mission Wanted Lock: %s" % ("ВКЛ" if GameManager.wanted_locked_by_mission else "ВЫКЛ")


func _refresh_status_bar() -> void:
	if not is_instance_valid(_status_label):
		return
	var hero := "Олег" if GameManager.active_hero_id == "oleg" else "Аля"
	var ppos := GameManager.player_node.global_position if is_instance_valid(GameManager.player_node) else Vector3.ZERO
	_status_label.text = "Герой: %s | Миссия: #%d (шаг %d) | Розыск: %d★ (Lock: %s) | Поз: (%.0f, %.1f, %.0f) | FPS: %d" % [
		hero,
		MissionManager.current_mission_id,
		MissionManager.current_step,
		GameManager.wanted_level,
		"ON" if GameManager.wanted_locked_by_mission else "OFF",
		ppos.x, ppos.y, ppos.z,
		int(Engine.get_frames_per_second())
	]
