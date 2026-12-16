extends Node
## Вкладка «УПРАВЛЕНИЕ» главного меню: две колонки клавиш с чипами.

const MenuStyle := preload("res://scenes/menu/menu_style.gd")

var view: Control = null


func build(parent: Control) -> void:
	view = Control.new()
	view.name = "TabView_controls"
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.offset_top = 66.0
	view.offset_bottom = -46.0
	view.visible = false
	parent.add_child(view)

	var outer := VBoxContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.offset_left = 56.0
	outer.offset_right = -56.0
	outer.offset_top = 24.0
	outer.offset_bottom = -20.0
	outer.add_theme_constant_override("separation", 18)
	view.add_child(outer)

	var h_lbl := Label.new()
	h_lbl.text = "УПРАВЛЕНИЕ"
	h_lbl.add_theme_font_size_override("font_size", 24)
	h_lbl.add_theme_color_override("font_color", MenuStyle.COL_WHITE)
	outer.add_child(h_lbl)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 42)
	outer.add_child(cols)

	_build_column(cols, "ПЕШКОМ И БОЙ", [
		["W A S D", "Движение"],
		["Shift", "Быстрый бег (спринт-камера GTA 6)"],
		["Alt", "Спокойная ходьба"],
		["Пробел", "Прыжок"],
		["C", "Присесть / Укрытие"],
		["ЛКМ / ПКМ", "Стрельба / Прицеливание"],
		["R", "Перезарядка"],
		["1 - 4", "Смена оружия"],
		["E", "Взаимодействие / Сесть в авто"],
	])

	_build_column(cols, "ТРАНСПОРТ И КАРТА", [
		["W / S", "Газ / Тормоз и задний ход"],
		["A / D", "Рулевое управление"],
		["Пробел", "Ручной тормоз / Дрифт"],
		["V", "Дистанция камеры"],
		["N", "Переключить радиостанцию"],
		["H / G", "Сигнал / Сирена ДПС"],
		["M", "3D-карта города, GPS и меню"],
		["F6 / F7", "Быстрая смена погоды / графики"],
	])


func _build_column(parent: HBoxContainer, heading: String, rows: Array) -> void:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	parent.add_child(col)

	var hdr := Label.new()
	hdr.text = heading
	hdr.add_theme_font_size_override("font_size", 13)
	hdr.add_theme_color_override("font_color", MenuStyle.COL_ACCENT)
	col.add_child(hdr)

	for pair in rows:
		var hb := HBoxContainer.new()
		hb.custom_minimum_size = Vector2(0.0, 34.0)
		col.add_child(hb)

		var chip := MenuStyle.make_key_chip(str(pair[0]))
		chip.custom_minimum_size = Vector2(106.0, 28.0)
		hb.add_child(chip)

		var sp := Control.new()
		sp.custom_minimum_size = Vector2(14.0, 0.0)
		hb.add_child(sp)

		var desc := Label.new()
		desc.text = str(pair[1])
		desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		desc.add_theme_font_size_override("font_size", 14)
		desc.add_theme_color_override("font_color", MenuStyle.COL_WHITE)
		hb.add_child(desc)
