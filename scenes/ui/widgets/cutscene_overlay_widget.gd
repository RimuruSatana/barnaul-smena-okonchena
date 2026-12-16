extends Node
## Оверлей кат-сцен (letterbox, субтитры, индикатор пропуска) и экраны «Потрачено» / «Победа».

const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")

signal modal_backdrop_needed()
signal close_modals_needed()

var letterbox_top: ColorRect
var letterbox_bot: ColorRect
var subtitle_panel: PanelContainer
var skip_hint_panel: PanelContainer
var wasted_panel: ColorRect
var wasted_fade_rect: ColorRect
var victory_panel: PanelContainer

var _subtitle_speaker: Label
var _subtitle_text: Label
var _skip_progress_bar: ProgressBar
var _letterbox_tween: Tween = null
var _hud_restore_tween: Tween = null


func build(root: Control) -> void:
	_build_cutscene_overlay(root)
	_build_wasted_and_victory(root)


func _build_cutscene_overlay(root: Control) -> void:
	letterbox_top = ColorRect.new()
	letterbox_top.color = Color.BLACK
	letterbox_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	letterbox_top.offset_bottom = 0.0
	letterbox_top.visible = false
	letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(letterbox_top)

	letterbox_bot = ColorRect.new()
	letterbox_bot.color = Color.BLACK
	letterbox_bot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	letterbox_bot.offset_top = 0.0
	letterbox_bot.visible = false
	letterbox_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(letterbox_bot)

	subtitle_panel = PanelContainer.new()
	subtitle_panel.visible = false
	subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle_panel.offset_left = -410.0
	subtitle_panel.offset_top = -150.0
	subtitle_panel.offset_right = 410.0
	subtitle_panel.offset_bottom = -86.0
	var sub_sb := HudStyle.make_glass_style(Color(0.055, 0.062, 0.070, 0.86), Color(0.902, 0.890, 0.863, 0.16), 4, 1, 16)
	sub_sb.border_width_bottom = 2
	sub_sb.border_color = Color(HudStyle.COL_AMBER.r, HudStyle.COL_AMBER.g, HudStyle.COL_AMBER.b, 0.42)
	subtitle_panel.add_theme_stylebox_override("panel", sub_sb)
	root.add_child(subtitle_panel)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 3)
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_panel.add_child(sv)
	_subtitle_speaker = Label.new()
	_subtitle_speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_speaker.add_theme_font_size_override("font_size", 12)
	_subtitle_speaker.add_theme_color_override("font_color", HudStyle.COL_AMBER)
	HudStyle.apply_neon_shadow(_subtitle_speaker, Color(0.0, 0.0, 0.0, 0.85), 1, 1)
	sv.add_child(_subtitle_speaker)

	_subtitle_text = Label.new()
	_subtitle_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_text.add_theme_font_size_override("font_size", 16)
	_subtitle_text.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	HudStyle.apply_neon_shadow(_subtitle_text, Color(0.0, 0.0, 0.0, 0.90), 1, 2)
	sv.add_child(_subtitle_text)

	skip_hint_panel = PanelContainer.new()
	skip_hint_panel.visible = false
	skip_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skip_hint_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	skip_hint_panel.offset_left = -286.0
	skip_hint_panel.offset_top = -56.0
	skip_hint_panel.offset_right = -24.0
	skip_hint_panel.offset_bottom = -18.0
	skip_hint_panel.add_theme_stylebox_override("panel", HudStyle.make_glass_style(Color(0.05, 0.055, 0.062, 0.72), Color(0.90, 0.89, 0.86, 0.14), 3, 1, 10))
	root.add_child(skip_hint_panel)

	var skip_v := VBoxContainer.new()
	skip_v.add_theme_constant_override("separation", 4)
	skip_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skip_hint_panel.add_child(skip_v)

	var skip_lbl := Label.new()
	skip_lbl.text = "Удерживайте [Пробел / Esc] — пропустить"
	skip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip_lbl.add_theme_font_size_override("font_size", 11)
	skip_lbl.add_theme_color_override("font_color", Color(HudStyle.COL_TEXT.r, HudStyle.COL_TEXT.g, HudStyle.COL_TEXT.b, 0.78))
	skip_v.add_child(skip_lbl)

	_skip_progress_bar = ProgressBar.new()
	_skip_progress_bar.custom_minimum_size = Vector2(240.0, 3.0)
	_skip_progress_bar.max_value = 1.0
	_skip_progress_bar.value = 0.0
	_skip_progress_bar.show_percentage = false
	var skip_bg := StyleBoxFlat.new()
	skip_bg.bg_color = Color(1.0, 1.0, 1.0, 0.12)
	skip_bg.set_corner_radius_all(1)
	var skip_fill := StyleBoxFlat.new()
	skip_fill.bg_color = HudStyle.COL_AMBER
	skip_fill.set_corner_radius_all(1)
	_skip_progress_bar.add_theme_stylebox_override("background", skip_bg)
	_skip_progress_bar.add_theme_stylebox_override("fill", skip_fill)
	skip_v.add_child(_skip_progress_bar)


func _build_wasted_and_victory(root: Control) -> void:
	wasted_panel = ColorRect.new()
	wasted_panel.visible = false
	wasted_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	wasted_panel.color = Color(0.24, 0.02, 0.04, 0.62)
	root.add_child(wasted_panel)

	var w_card := PanelContainer.new()
	w_card.set_anchors_preset(Control.PRESET_CENTER)
	w_card.offset_left = -240.0
	w_card.offset_top = -72.0
	w_card.offset_right = 240.0
	w_card.offset_bottom = 72.0
	w_card.add_theme_stylebox_override("panel", HudStyle.make_glass_style(Color(0.08, 0.02, 0.03, 0.88), Color(HudStyle.COL_CRIMSON.r, HudStyle.COL_CRIMSON.g, HudStyle.COL_CRIMSON.b, 0.72), 16, 1, 18))
	wasted_panel.add_child(w_card)

	var wv := VBoxContainer.new()
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	wv.add_theme_constant_override("separation", 6)
	w_card.add_child(wv)

	var wlbl := Label.new()
	wlbl.text = "ПОТРАЧЕНО"
	wlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wlbl.add_theme_font_size_override("font_size", 56)
	wlbl.add_theme_color_override("font_color", HudStyle.COL_CRIMSON)
	wv.add_child(wlbl)

	var wsub := Label.new()
	wsub.text = "Доставка в Городскую больницу №1..."
	wsub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wsub.add_theme_font_size_override("font_size", 15)
	wsub.add_theme_color_override("font_color", HudStyle.COL_MUTED)
	wv.add_child(wsub)

	wasted_fade_rect = ColorRect.new()
	wasted_fade_rect.visible = false
	wasted_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wasted_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	wasted_fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	wasted_fade_rect.modulate.a = 0.0
	root.add_child(wasted_fade_rect)

	victory_panel = PanelContainer.new()
	victory_panel.visible = false
	victory_panel.set_anchors_preset(Control.PRESET_CENTER)
	victory_panel.offset_left = -290.0
	victory_panel.offset_top = -150.0
	victory_panel.offset_right = 290.0
	victory_panel.offset_bottom = 150.0
	victory_panel.add_theme_stylebox_override("panel", HudStyle.make_glass_style(HudStyle.GLASS_BG_MODAL, Color(HudStyle.COL_EMERALD.r, HudStyle.COL_EMERALD.g, HudStyle.COL_EMERALD.b, 0.78), 16, 1, 20))
	root.add_child(victory_panel)

	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 12)
	victory_panel.add_child(vv)

	var vt := Label.new()
	vt.text = "СМЕНА ОКОНЧЕНА! ПОБЕДА!"
	vt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vt.add_theme_font_size_override("font_size", 24)
	vt.add_theme_color_override("font_color", HudStyle.COL_EMERALD)
	vv.add_child(vt)

	var vd := Label.new()
	vd.text = "Вы одолели Силикона, сорвали главный куш и прорвались через Новый мост.\nТеперь весь Барнаул открыт для свободной игры!"
	vd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vd.add_theme_font_size_override("font_size", 14)
	vd.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	vv.add_child(vd)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	vv.add_child(btn_row)

	var vbtn := Button.new()
	vbtn.text = "Продолжить в Свободном городе"
	vbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HudStyle.style_glass_button(self, vbtn, HudStyle.COL_EMERALD, 9)
	vbtn.pressed.connect(func() -> void:
		victory_panel.visible = false
		modal_backdrop_needed.emit()
		GameManager.set_ui_modal(false)
	)
	btn_row.add_child(vbtn)

	var vmenu_btn := Button.new()
	vmenu_btn.text = "В главное меню"
	HudStyle.style_glass_button(self, vmenu_btn, HudStyle.COL_MUTED, 9)
	vmenu_btn.pressed.connect(return_to_main_menu)
	btn_row.add_child(vmenu_btn)


func tick_skip_indicator() -> void:
	if not is_instance_valid(skip_hint_panel) or not skip_hint_panel.visible:
		return
	var prog := 0.0
	var cm := get_node_or_null("/root/CutsceneManager")
	if cm != null and cm.has_method("get_skip_progress"):
		prog = clampf(float(cm.call("get_skip_progress")), 0.0, 1.0)
	if is_instance_valid(_skip_progress_bar):
		_skip_progress_bar.value = prog
	skip_hint_panel.modulate.a = lerpf(0.62, 1.0, clampf(prog * 2.5, 0.0, 1.0))


func on_subtitle_changed(speaker: String, text: String, vis: bool) -> void:
	var should_show := vis and text != "" and not GameManager.ui_modal_open
	var was_vis := subtitle_panel.visible
	var changed := _subtitle_text.text != text or _subtitle_speaker.text != speaker
	subtitle_panel.visible = should_show
	_subtitle_speaker.text = speaker
	_subtitle_speaker.visible = speaker.strip_edges() != ""
	_subtitle_text.text = text
	if should_show and (not was_vis or changed):
		subtitle_panel.modulate.a = 0.0
		var stw := create_tween()
		stw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		stw.tween_property(subtitle_panel, "modulate:a", 1.0, 0.18)


func set_letterbox(active: bool, dur: float = 0.45) -> void:
	if is_instance_valid(_letterbox_tween):
		_letterbox_tween.kill()
		_letterbox_tween = null
	if not is_instance_valid(letterbox_top) or not is_instance_valid(letterbox_bot):
		return
	_letterbox_tween = create_tween().set_parallel(true)
	_letterbox_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if active:
		letterbox_top.visible = true
		letterbox_bot.visible = true
		_letterbox_tween.tween_property(letterbox_top, "offset_bottom", 78.0, dur)
		_letterbox_tween.tween_property(letterbox_bot, "offset_top", -78.0, dur)
	else:
		_letterbox_tween.tween_property(letterbox_top, "offset_bottom", 0.0, dur)
		_letterbox_tween.tween_property(letterbox_bot, "offset_top", 0.0, dur)
		_letterbox_tween.chain().tween_callback(func() -> void:
			if not GameManager.in_cutscene:
				if is_instance_valid(letterbox_top):
					letterbox_top.offset_bottom = 0.0
					letterbox_top.visible = false
				if is_instance_valid(letterbox_bot):
					letterbox_bot.offset_top = 0.0
					letterbox_bot.visible = false
		)


func play_hud_restore_tween(boxes: Array) -> void:
	if is_instance_valid(_hud_restore_tween):
		_hud_restore_tween.kill()
	_hud_restore_tween = create_tween().set_parallel(true)
	_hud_restore_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for ctrl in boxes:
		if is_instance_valid(ctrl):
			(ctrl as Control).modulate.a = 0.0
			_hud_restore_tween.tween_property(ctrl, "modulate:a", 1.0, 0.42)


func kill_restore_tween() -> void:
	if is_instance_valid(_hud_restore_tween):
		_hud_restore_tween.kill()
		_hud_restore_tween = null


func on_player_died() -> void:
	close_modals_needed.emit()
	Engine.time_scale = 0.28
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "wasted_boom", 2.0, 0.96)
	wasted_panel.visible = true
	wasted_panel.color = Color(0.55, 0.03, 0.05, 0.78)
	wasted_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(wasted_panel, "modulate:a", 1.0, 0.22)
	tw.tween_property(wasted_panel, "color", Color(0.06, 0.04, 0.06, 0.72), 0.95)
	await get_tree().create_timer(2.3, true, false, true).timeout
	if not is_inside_tree():
		Engine.time_scale = 1.0
		return

	if is_instance_valid(wasted_fade_rect):
		wasted_fade_rect.visible = true
		wasted_fade_rect.modulate.a = 0.0
		var fade_in := create_tween()
		fade_in.set_ignore_time_scale(true)
		fade_in.tween_property(wasted_fade_rect, "modulate:a", 1.0, 0.65)
		await fade_in.finished

	Engine.time_scale = 1.0
	if not is_inside_tree():
		return
	wasted_panel.visible = false
	if GameManager.free_roam_mode:
		var fee := mini(1000, int(roundf(float(GameManager.money) * 0.10)))
		if fee > 0:
			GameManager.spend_money(fee)
		GameManager.clear_wanted()
		if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("respawn_player_at_hospital"):
			GameManager.world_node.call("respawn_player_at_hospital")
		GameManager.notify("Городская больница №1 — выписка (-%d ₽)" % fee if fee > 0 else "Городская больница №1 — выписка")
	else:
		GameManager.clear_wanted()
		if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("respawn_player_at_hospital"):
			GameManager.world_node.call("respawn_player_at_hospital")
		var mm := get_node_or_null("/root/MissionManager")
		if mm != null:
			mm.call("restart_current_mission")
		GameManager.notify("Выписка из больницы — возврат на контрольную точку")

	if is_instance_valid(wasted_fade_rect):
		await get_tree().create_timer(0.35, true, false, true).timeout
		if is_inside_tree() and is_instance_valid(wasted_fade_rect):
			var fade_out := create_tween()
			fade_out.tween_property(wasted_fade_rect, "modulate:a", 0.0, 0.95)
			await fade_out.finished
			if is_instance_valid(wasted_fade_rect):
				wasted_fade_rect.visible = false


func on_campaign_completed() -> void:
	close_modals_needed.emit()
	victory_panel.visible = true
	modal_backdrop_needed.emit()
	HudStyle.tween_modal_open(self, victory_panel)
	HudStyle.play_ui_sfx(self, "ui_open", -3.0, 1.05)
	GameManager.set_ui_modal(true)


func return_to_main_menu() -> void:
	if is_instance_valid(victory_panel):
		victory_panel.visible = false
	close_modals_needed.emit()
	get_tree().paused = false
	Engine.time_scale = 1.0
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("stop_all_gameplay_audio"):
		vm.call("stop_all_gameplay_audio")
	var rm := get_node_or_null("/root/RadioManager")
	if rm != null and rm.has_method("stop_and_reset"):
		rm.call("stop_and_reset")
	if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("exit_to_main_menu_smooth"):
		GameManager.world_node.call("exit_to_main_menu_smooth")
		return
	GameManager.set_ui_modal(false)
	GameManager.game_started = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
