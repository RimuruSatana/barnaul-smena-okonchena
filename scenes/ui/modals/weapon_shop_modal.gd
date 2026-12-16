extends Node
## Модальное окно оружейной лавки Валерчика.

const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")

signal close_requested()

var weapon_panel: PanelContainer
var _weapon_status_label: Label
var _weapon_list_box: VBoxContainer


func build(root: Control) -> void:
	weapon_panel = PanelContainer.new()
	weapon_panel.visible = false
	weapon_panel.set_anchors_preset(Control.PRESET_CENTER)
	weapon_panel.offset_left = -290.0
	weapon_panel.offset_top = -205.0
	weapon_panel.offset_right = 290.0
	weapon_panel.offset_bottom = 205.0
	weapon_panel.add_theme_stylebox_override("panel", HudStyle.make_glass_style(HudStyle.GLASS_BG_MODAL, Color(HudStyle.COL_CYAN.r, HudStyle.COL_CYAN.g, HudStyle.COL_CYAN.b, 0.55), 16, 1, 18))
	root.add_child(weapon_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	weapon_panel.add_child(v)

	var title := Label.new()
	title.text = "ЛАВКА ВАЛЕРЧИКА — ОРУЖЕЙНАЯ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", HudStyle.COL_CYAN)
	v.add_child(title)

	_weapon_status_label = Label.new()
	_weapon_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon_status_label.add_theme_font_size_override("font_size", 14)
	_weapon_status_label.add_theme_color_override("font_color", HudStyle.COL_EMERALD)
	v.add_child(_weapon_status_label)

	_weapon_list_box = VBoxContainer.new()
	_weapon_list_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_weapon_list_box.add_theme_constant_override("separation", 8)
	v.add_child(_weapon_list_box)

	var close_btn := Button.new()
	close_btn.text = "Закрыть [Esc]"
	HudStyle.style_glass_button(self, close_btn, HudStyle.COL_CYAN, 9)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	v.add_child(close_btn)


func open() -> void:
	refresh()
	weapon_panel.visible = true
	HudStyle.tween_modal_open(self, weapon_panel)
	HudStyle.play_ui_sfx(self, "ui_open", -4.0, 1.0)


func refresh() -> void:
	for c in _weapon_list_box.get_children():
		c.queue_free()
	_weapon_status_label.text = "Баланс: %d ₽" % GameManager.money

	for wid in ["pm", "shotgun", "aksu"]:
		var data: Dictionary = GameManager.WEAPON_DATA[wid]
		var state: Dictionary = GameManager.owned_weapons[wid]
		var unlocked: bool = (wid in GameManager.unlocked_shop_weapons) or GameManager.free_roam_mode
		var owned: bool = bool(state["owned"])

		var row_card := PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", HudStyle.make_glass_style(Color(0.08, 0.11, 0.17, 0.72), HudStyle.GLASS_BORDER, 10, 1, 9))
		_weapon_list_box.add_child(row_card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row_card.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s  •  Запас: %d" % [str(data["name"]), int(state["reserve"])] if owned else str(data["name"])
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", HudStyle.COL_TEXT)
		row.add_child(lbl)

		if not unlocked:
			var lock_btn := Button.new()
			lock_btn.text = "Откроется по сюжету (Миссия 4)"
			lock_btn.disabled = true
			HudStyle.style_glass_button(self, lock_btn, HudStyle.COL_MUTED, 7)
			row.add_child(lock_btn)
		elif not owned:
			var buy_btn := Button.new()
			buy_btn.text = "Купить (%d ₽)" % int(data["price"])
			HudStyle.style_glass_button(self, buy_btn, HudStyle.COL_EMERALD, 7)
			buy_btn.pressed.connect(_on_buy_weapon.bind(wid))
			row.add_child(buy_btn)
		else:
			var ammo_btn := Button.new()
			ammo_btn.text = "+%d патр. (%d ₽)" % [int(data["ammo_pack"]), int(data["ammo_price"])]
			HudStyle.style_glass_button(self, ammo_btn, HudStyle.COL_CYAN, 7)
			ammo_btn.pressed.connect(_on_buy_ammo.bind(wid))
			row.add_child(ammo_btn)


func _on_buy_weapon(wid: String) -> void:
	var price: int = int(GameManager.WEAPON_DATA[wid]["price"])
	if not GameManager.spend_money(price):
		HudStyle.play_ui_sfx(self, "ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег!")
		return
	GameManager.grant_weapon(wid, int(GameManager.WEAPON_DATA[wid]["ammo_pack"]))
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "cash_register")
	refresh()


func _on_buy_ammo(wid: String) -> void:
	var price: int = int(GameManager.WEAPON_DATA[wid]["ammo_price"])
	var pack: int = int(GameManager.WEAPON_DATA[wid]["ammo_pack"])
	if not GameManager.spend_money(price):
		HudStyle.play_ui_sfx(self, "ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег на патроны!")
		return
	GameManager.owned_weapons[wid]["reserve"] += pack
	var w: Dictionary = GameManager.owned_weapons[wid]
	EventBus.ammo_changed.emit(wid, int(w["clip"]), int(w["reserve"]))
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "cash_register")
	refresh()
