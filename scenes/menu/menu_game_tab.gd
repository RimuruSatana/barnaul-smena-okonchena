extends Node
## Вкладка «ИГРА» главного меню: список режимов запуска и карточка контекста справа.

const MenuStyle := preload("res://scenes/menu/menu_style.gd")

signal start_mode_requested(mode: String)
signal open_settings_requested()

var view: Control
var _hovered_key: String = ""
var _rows: Array[Dictionary] = []
var _info_title: Label = null
var _info_desc: Label = null
var _info_meta: Label = null


func build(parent: Control, has_save: bool, save_data: Dictionary) -> void:
	view = Control.new()
	view.name = "TabView_game"
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.offset_top = 66.0
	view.offset_bottom = -46.0
	parent.add_child(view)

	var left_col := VBoxContainer.new()
	left_col.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left_col.offset_left = 56.0
	left_col.offset_right = 470.0
	left_col.offset_top = 56.0
	left_col.offset_bottom = -42.0
	left_col.add_theme_constant_override("separation", 6)
	view.add_child(left_col)

	var title := Label.new()
	title.text = "БАРНАУЛ"
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", MenuStyle.COL_WHITE)
	left_col.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "С М Е Н А   О К О Н Ч Е Н А"
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", MenuStyle.COL_ACCENT)
	left_col.add_child(subtitle)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0.0, 34.0)
	left_col.add_child(sp)

	var items: Array[Dictionary] = []
	if has_save:
		var ch := int(save_data.get("chapter", 1))
		var cash := int(save_data.get("money", 500))
		var is_fr := bool(save_data.get("free_roam_mode", false))
		var mode_str := "Свободный город" if is_fr else ("Сюжет — Глава %d" % ch)
		items.append({
			"key": "continue", "title": "ПРОДОЛЖИТЬ",
			"tag": "ГЛ. %d" % ch if not is_fr else "СВОБОД.",
			"desc": "Камера плавно перелетит к вашей последней точке сохранения и спустится прямо в персонажа.",
			"meta": "%s  •  Баланс: %d ₽" % [mode_str, cash],
			"action": func() -> void: start_mode_requested.emit("continue"),
		})
	items.append({
		"key": "new_game", "title": "НОВАЯ ИГРА", "tag": "СЮЖЕТ",
		"desc": "Начать историю Олега с первой главы: увольнение с завода «Барнаулмаш», разборки в городе и погони по проспектам.",
		"meta": "Старт: Двор на Потоке  •  Глава 1",
		"action": func() -> void: start_mode_requested.emit("new_game"),
	})
	items.append({
		"key": "free_roam", "title": "СВОБОДНЫЙ ГОРОД", "tag": "ПЕСОЧНИЦА",
		"desc": "Открытый Барнаул без сюжетных ограничений: СТО и тюнинг, гонки, трафик, полиция с кордонами и все районы города.",
		"meta": "Свободный режим  •  Все районы открыты",
		"action": func() -> void: start_mode_requested.emit("free_roam"),
	})
	items.append({
		"key": "test_mode", "title": "ТЕСТ-РЕЖИМ (F9)", "tag": "DEV MENU",
		"desc": "Мгновенный запуск с меню разработчика [F9]: любые из 40 миссий, неоновые титры глав, свич Олег ↔ Аля, Drive-By, 158 анимаций и 51 трек GTA 6.",
		"meta": "Полный арсенал + 50 000 ₽  •  F9 открывает меню в игре",
		"action": func() -> void: start_mode_requested.emit("test_mode"),
	})
	items.append({
		"key": "settings_shortcut", "title": "НАСТРОЙКИ", "tag": "Q / E",
		"desc": "Настройка графики (Низкое — Ультра), прицела, динамической камеры бега, погоды и громкости каналов.",
		"meta": "4 пресета оптимизации  •  Мгновенное применение",
		"action": func() -> void: open_settings_requested.emit(),
	})
	items.append({
		"key": "quit", "title": "ВЫХОД", "tag": "",
		"desc": "Завершить игру и вернуться на рабочий стол.",
		"meta": "Все настройки сохраняются автоматически",
		"action": func() -> void:
			MenuStyle.play_ui_sfx(self, "ui_click", -4.0)
			get_tree().quit(),
	})

	_rows.clear()
	for it in items:
		_add_row(left_col, it)

	_build_info_card(view)
	if not _rows.is_empty():
		_hovered_key = str(_rows[0]["key"])
		_sync_rows_visual()


func _build_info_card(parent_view: Control) -> void:
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	card.offset_left = -430.0
	card.offset_right = -48.0
	card.offset_top = -175.0
	card.offset_bottom = -32.0
	var csb := StyleBoxFlat.new()
	csb.bg_color = MenuStyle.COL_CARD
	csb.border_width_left = 2
	csb.border_color = MenuStyle.COL_WHITE
	csb.content_margin_left = 18.0
	csb.content_margin_right = 18.0
	csb.content_margin_top = 14.0
	csb.content_margin_bottom = 14.0
	card.add_theme_stylebox_override("panel", csb)
	parent_view.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	card.add_child(cv)

	_info_title = Label.new()
	_info_title.add_theme_font_size_override("font_size", 16)
	_info_title.add_theme_color_override("font_color", MenuStyle.COL_WHITE)
	cv.add_child(_info_title)

	_info_desc = Label.new()
	_info_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_desc.add_theme_font_size_override("font_size", 13)
	_info_desc.add_theme_color_override("font_color", MenuStyle.COL_MUTED)
	cv.add_child(_info_desc)

	_info_meta = Label.new()
	_info_meta.add_theme_font_size_override("font_size", 12)
	_info_meta.add_theme_color_override("font_color", MenuStyle.COL_ACCENT)
	cv.add_child(_info_meta)


func _add_row(parent: VBoxContainer, item: Dictionary) -> void:
	var key := str(item["key"])
	var row := Button.new()
	row.name = "GameRow_%s" % key
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(360.0, 46.0)
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 16.0
	hb.offset_right = -16.0
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hb)

	var lbl := Label.new()
	lbl.text = str(item["title"])
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 17)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lbl)

	var tag_lbl := Label.new()
	tag_lbl.text = str(item.get("tag", ""))
	tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag_lbl.add_theme_font_size_override("font_size", 12)
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tag_lbl)

	row.mouse_entered.connect(func() -> void:
		if _hovered_key != key:
			_hovered_key = key
			MenuStyle.play_ui_sfx(self, "ui_hover", -8.0)
			_sync_rows_visual()
	)
	row.pressed.connect(func() -> void:
		_hovered_key = key
		_sync_rows_visual()
		var cb: Callable = item["action"]
		if cb.is_valid(): cb.call()
	)

	parent.add_child(row)
	_rows.append({"key": key, "btn": row, "lbl": lbl, "tag": tag_lbl, "item": item})


func _sync_rows_visual() -> void:
	for r in _rows:
		var is_sel := (str(r["key"]) == _hovered_key)
		var btn: Button = r["btn"]
		var lbl: Label = r["lbl"]
		var tag_lbl: Label = r["tag"]
		var sb := StyleBoxFlat.new()
		sb.bg_color = MenuStyle.COL_WHITE if is_sel else Color(0.08, 0.09, 0.12, 0.42)
		sb.border_width_bottom = 1
		sb.border_color = MenuStyle.COL_WHITE if is_sel else Color(1.0, 1.0, 1.0, 0.10)
		sb.set_corner_radius_all(2)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		lbl.add_theme_color_override("font_color", MenuStyle.COL_DARK if is_sel else MenuStyle.COL_WHITE)
		tag_lbl.add_theme_color_override("font_color", Color(0.18, 0.20, 0.26, 0.85) if is_sel else MenuStyle.COL_MUTED)
		if is_sel:
			var it: Dictionary = r["item"]
			if is_instance_valid(_info_title): _info_title.text = str(it["title"])
			if is_instance_valid(_info_desc): _info_desc.text = str(it["desc"])
			if is_instance_valid(_info_meta): _info_meta.text = str(it["meta"])


func step_selection(dir: int) -> void:
	if _rows.is_empty():
		return
	var cur_idx := 0
	for i in range(_rows.size()):
		if str(_rows[i]["key"]) == _hovered_key:
			cur_idx = i
			break
	_hovered_key = str(_rows[posmod(cur_idx + dir, _rows.size())]["key"])
	MenuStyle.play_ui_sfx(self, "ui_hover", -8.0)
	_sync_rows_visual()


func activate_selected() -> void:
	for r in _rows:
		if str(r["key"]) == _hovered_key:
			var cb: Callable = r["item"]["action"]
			if cb.is_valid(): cb.call()
			return
