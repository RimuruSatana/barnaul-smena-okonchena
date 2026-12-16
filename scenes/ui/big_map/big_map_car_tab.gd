extends Node
## Вкладка «МАШИНА» в BigMap: управление авто, эвакуатор, радио, тюнинг и карточка характеристик.

const BigMapStyle := preload("res://scenes/ui/big_map/big_map_style.gd")

signal switch_to_map_requested()

var car_view: Control
var selected_paint_idx: int = 0
var _car_list_box: VBoxContainer
var _car_stats_box: VBoxContainer
var _owner_menu: Node = null


func build(root: Control, owner_menu: Node) -> void:
	_owner_menu = owner_menu
	car_view = Control.new()
	car_view.anchor_left = 0.0
	car_view.anchor_right = 1.0
	car_view.anchor_top = 0.0
	car_view.anchor_bottom = 1.0
	car_view.offset_top = 74.0
	car_view.offset_bottom = -52.0
	car_view.offset_left = 56.0
	car_view.offset_right = -56.0
	car_view.visible = false
	root.add_child(car_view)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 48)
	car_view.add_child(hbox)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.25
	hbox.add_child(scroll)

	_car_list_box = VBoxContainer.new()
	_car_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_car_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_car_list_box)

	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 0.9
	right_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color(0.08, 0.085, 0.105, 0.72)
	rsb.border_width_top = 2
	rsb.border_color = BigMapStyle.COL_TEXT
	rsb.content_margin_left = 24
	rsb.content_margin_right = 24
	rsb.content_margin_top = 20
	rsb.content_margin_bottom = 22
	right_panel.add_theme_stylebox_override("panel", rsb)
	hbox.add_child(right_panel)

	_car_stats_box = VBoxContainer.new()
	_car_stats_box.add_theme_constant_override("separation", 12)
	right_panel.add_child(_car_stats_box)


func _get_managed_car() -> CarBase:
	if is_instance_valid(GameManager.current_car) and GameManager.current_car is CarBase:
		return GameManager.current_car as CarBase
	if is_instance_valid(GameManager.player_home_car) and GameManager.player_home_car is CarBase:
		return GameManager.player_home_car as CarBase
	return null


func rebuild(player_pos: Vector3) -> void:
	for c in _car_list_box.get_children():
		c.queue_free()
	for c in _car_stats_box.get_children():
		c.queue_free()

	var car := _get_managed_car()
	var t := GameManager.car_tuning

	BigMapStyle.add_section_header(_car_list_box, "УПРАВЛЕНИЕ И СЕРВИС")
	BigMapStyle.add_flat_action_row(_car_list_box, "Поставить GPS к своей машине", "Бесплатно", func() -> void:
		if is_instance_valid(car):
			GameManager.set_custom_waypoint(car.global_position)
			VoiceManager.play_ui_sfx("ui_waypoint", -3.0)
			GameManager.notify("GPS-маршрут проложен к %s" % car.display_name)
			switch_to_map_requested.emit()
		else:
			GameManager.notify("Личная машина не найдена")
	)
	BigMapStyle.add_flat_action_row(_car_list_box, "Эвакуатор к ближайшему СТО", "300 ₽", func() -> void:
		if not is_instance_valid(car):
			GameManager.notify("Машина не найдена")
			return
		if not GameManager.spend_money(300):
			VoiceManager.play_ui_sfx("ui_error", -4.0)
			GameManager.notify("Нужно 300 ₽ для вызова эвакуатора")
			return
		var sto1 := Vector3(160.0, 0.7, -482.0)
		var sto2 := Vector3(-360.0, 0.7, 412.0)
		var dst := sto1 if player_pos.distance_squared_to(sto1) <= player_pos.distance_squared_to(sto2) else sto2
		car.teleport_to(dst, 0.0)
		GameManager.set_custom_waypoint(dst)
		VoiceManager.play_ui_sfx("repair_wrench", -2.0)
		GameManager.notify("Машина доставлена на СТО, GPS проложен!")
		rebuild(_get_cur_ppos())
	)

	var radio_name := "Выкл"
	var rm := get_node_or_null("/root/RadioManager")
	if rm != null and rm.has_method("get_current_station_name"):
		radio_name = str(rm.call("get_current_station_name"))
	BigMapStyle.add_flat_action_row(_car_list_box, "Переключить радиостанцию", "< %s >" % radio_name, func() -> void:
		if rm != null and rm.has_method("next_station"):
			rm.call("next_station")
		VoiceManager.play_ui_sfx("ui_click", -5.0)
		rebuild(_get_cur_ppos())
	)

	_rebuild_tuning_section(car, t)
	_rebuild_stats_card(car, t, player_pos)


func _rebuild_tuning_section(car: CarBase, t: Dictionary) -> void:
	BigMapStyle.add_section_header(_car_list_box, "ТЮНИНГ АВТО (ПРАЙС СТО «НА КОЛЕНКЕ»)")
	var col_idx := clampi(selected_paint_idx, 0, GameManager.CAR_COLORS.size() - 1)
	var col_name := str(GameManager.CAR_COLORS[col_idx]["name"])
	BigMapStyle.add_flat_action_row(_car_list_box, "Выбор цвета кузова", "< %s  %d / %d >" % [col_name, col_idx + 1, GameManager.CAR_COLORS.size()], func() -> void:
		selected_paint_idx = (selected_paint_idx + 1) % GameManager.CAR_COLORS.size()
		VoiceManager.play_ui_sfx("ui_click", -5.0)
		rebuild(_get_cur_ppos())
	)
	BigMapStyle.add_flat_action_row(_car_list_box, "Покраска + ремонт 100% + снятие приметы авто", "500 ₽", func() -> void:
		if not _try_spend_or_notify(500): return
		GameManager.car_tuning["color_index"] = selected_paint_idx
		GameManager.clear_vehicle_trait()
		if not GameManager.police_seeing_player:
			GameManager.clear_wanted()
		_apply_car_tuning_live(car, true)
		VoiceManager.play_ui_sfx("repair_wrench", -2.0)
		GameManager.notify("Авто перекрашено (%s) и отремонтировано!" % col_name)
		rebuild(_get_cur_ppos())
	)

	var eng_lvl := int(t.get("engine_level", 0))
	var eng_prices := [1200, 2500, 4500]
	if eng_lvl < 3:
		var ep: int = eng_prices[eng_lvl]
		BigMapStyle.add_flat_action_row(_car_list_box, "Улучшить двигатель -> Ур. %d" % (eng_lvl + 1), "%d ₽" % ep, func() -> void:
			if not _try_spend_or_notify(ep): return
			GameManager.car_tuning["engine_level"] = eng_lvl + 1
			_apply_car_tuning_live(car, false)
			VoiceManager.play_ui_sfx("repair_wrench", -2.0)
			GameManager.notify("Двигатель улучшен до Ур. %d!" % (eng_lvl + 1))
			rebuild(_get_cur_ppos())
		)
	else:
		BigMapStyle.add_flat_action_row(_car_list_box, "Двигатель", "Максимум (Ур. 3)", Callable(), true)

	var arm_lvl := int(t.get("armor_level", 0))
	var arm_prices := [1000, 2200, 4000]
	if arm_lvl < 3:
		var ap: int = arm_prices[arm_lvl]
		BigMapStyle.add_flat_action_row(_car_list_box, "Усилить броню кузова -> Ур. %d" % (arm_lvl + 1), "%d ₽" % ap, func() -> void:
			if not _try_spend_or_notify(ap): return
			GameManager.car_tuning["armor_level"] = arm_lvl + 1
			_apply_car_tuning_live(car, true)
			VoiceManager.play_ui_sfx("repair_wrench", -2.0)
			GameManager.notify("Броня усилена до Ур. %d!" % (arm_lvl + 1))
			rebuild(_get_cur_ppos())
		)
	else:
		BigMapStyle.add_flat_action_row(_car_list_box, "Броня кузова", "Максимум (Ур. 3)", Callable(), true)

	var is_offroad := str(t.get("tire_mode", "city")) == "offroad"
	BigMapStyle.add_flat_action_row(_car_list_box, "Переобуть резину (%s)" % ("Городская" if is_offroad else "Внедорожная"), "1500 ₽", func() -> void:
		if not _try_spend_or_notify(1500): return
		GameManager.car_tuning["tire_mode"] = "city" if is_offroad else "offroad"
		_apply_car_tuning_live(car, false)
		VoiceManager.play_ui_sfx("repair_wrench", -2.0)
		GameManager.notify("Резина обновлена!")
		rebuild(_get_cur_ppos())
	)

	for style_item: Dictionary in [
		{"key": "spoiler", "name": "Спойлер (прижим на скорости)", "cost": 900},
		{"key": "tint", "name": "Тонировка стёкол", "cost": 600},
		{"key": "alloys", "name": "Литые диски", "cost": 800},
	]:
		var skey := str(style_item["key"])
		var scost := int(style_item["cost"])
		var owned := bool(t.get(skey, false))
		BigMapStyle.add_flat_action_row(_car_list_box, str(style_item["name"]), "Установлено ✓" if owned else ("%d ₽" % scost), func() -> void:
			if not _try_spend_or_notify(scost): return
			GameManager.car_tuning[skey] = true
			_apply_car_tuning_live(car, false)
			VoiceManager.play_ui_sfx("repair_wrench", -2.0)
			GameManager.notify("Установлено: %s" % str(style_item["name"]))
			rebuild(_get_cur_ppos())
		, owned)


func _rebuild_stats_card(car: CarBase, t: Dictionary, player_pos: Vector3) -> void:
	var title_lbl := Label.new()
	title_lbl.text = (car.display_name if is_instance_valid(car) else "ВАЗ-2109").to_upper()
	title_lbl.add_theme_font_size_override("font_size", 22)
	title_lbl.add_theme_color_override("font_color", BigMapStyle.COL_TEXT)
	_car_stats_box.add_child(title_lbl)

	var sub_lbl := Label.new()
	var drive_str := str(car._chassis_profile.get("drive", "FWD")) if (is_instance_valid(car) and not car._chassis_profile.is_empty()) else "FWD"
	var dist_str := "%d м от вас" % int(round(player_pos.distance_to(car.global_position))) if is_instance_valid(car) else "—"
	var wanted_tag := "В ОРИЕНТИРОВКЕ ПОЛИЦИИ" if bool(GameManager.wanted_traits.get("vehicle_matched", false)) else "Чистая (не в розыске)"
	sub_lbl.text = "Привод: %s   •   %s\nСтатус: %s" % [drive_str, dist_str, wanted_tag]
	sub_lbl.add_theme_font_size_override("font_size", 13)
	sub_lbl.add_theme_color_override("font_color", BigMapStyle.COL_RED if bool(GameManager.wanted_traits.get("vehicle_matched", false)) else BigMapStyle.COL_MUTED)
	_car_stats_box.add_child(sub_lbl)

	var eng_lvl := int(t.get("engine_level", 0))
	var arm_lvl := int(t.get("armor_level", 0))
	var top_spd := car.get_effective_top_speed_kmh() if is_instance_valid(car) else 154.0
	var hp_ratio := (car.hp / maxf(1.0, car.max_hp)) if is_instance_valid(car) else 1.0
	_add_stat_bar(_car_stats_box, "МАКС. СКОРОСТЬ (%d км/ч)" % int(round(top_spd)), clampf(top_spd / 230.0, 0.15, 1.0))
	_add_stat_bar(_car_stats_box, "ДВИГАТЕЛЬ (УР. %d / 3)" % eng_lvl, clampf(0.35 + float(eng_lvl) * 0.21, 0.0, 1.0))
	_add_stat_bar(_car_stats_box, "БРОНЯ (УР. %d / 3)" % arm_lvl, clampf(0.28 + float(arm_lvl) * 0.24, 0.0, 1.0))
	_add_stat_bar(_car_stats_box, "СОСТОЯНИЕ КУЗОВА (%d%%)" % int(round(hp_ratio * 100.0)), hp_ratio)


func _try_spend_or_notify(cost: int) -> bool:
	if GameManager.spend_money(cost):
		return true
	VoiceManager.play_ui_sfx("ui_error", -4.0)
	GameManager.notify("Не хватает денег! Нужно %d ₽" % cost)
	return false


func _get_cur_ppos() -> Vector3:
	return _owner_menu.call("_get_player_pos") if _owner_menu != null else Vector3.ZERO


func _apply_car_tuning_live(car: CarBase, full_repair: bool) -> void:
	if is_instance_valid(car):
		car.apply_tuning(GameManager.car_tuning)
		if full_repair:
			car.repair_and_restore()
	if is_instance_valid(GameManager.player_home_car) and GameManager.player_home_car != car:
		GameManager.player_home_car.call("apply_tuning", GameManager.car_tuning)
		if full_repair:
			GameManager.player_home_car.call("repair_and_restore")


func _add_stat_bar(parent: VBoxContainer, label_txt: String, ratio: float) -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = label_txt
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", BigMapStyle.COL_MUTED)
	vb.add_child(l)
	var bg := ColorRect.new()
	bg.custom_minimum_size = Vector2(0, 6)
	bg.color = Color(1.0, 1.0, 1.0, 0.10)
	vb.add_child(bg)
	var fill := ColorRect.new()
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_bottom = 1.0
	fill.anchor_right = clampf(ratio, 0.02, 1.0)
	fill.color = BigMapStyle.COL_TEXT
	bg.add_child(fill)
	parent.add_child(vb)
