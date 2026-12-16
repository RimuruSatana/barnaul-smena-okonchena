extends Node
## Верхне-левый блок (FPS и цель миссии) и верхне-центральные баннеры, подсказки [E], шкалы взлома и ареста.

const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")

var top_left_box: VBoxContainer
var top_c: VBoxContainer
var prompt_panel: PanelContainer
var banner_panel: PanelContainer
var robbery_panel: PanelContainer
var arrest_panel: PanelContainer
var notify_panel: PanelContainer

var _fps_label: Label
var _obj_box: VBoxContainer
var _obj_title: Label
var _obj_dist_label: Label
var _obj_desc: Label
var _prompt_key_lbl: Label
var _prompt_label: Label
var _banner_title: Label
var _banner_sub: Label
var _robbery_label: Label
var _robbery_bar: ProgressBar
var _arrest_label: Label
var _arrest_bar: ProgressBar
var _notify_label: Label

var _banner_timer: float = 0.0
var _notify_timer: float = 0.0
var _mt_suffix: String = ""


func _init() -> void:
	var threads := maxi(1, OS.get_processor_count())
	_mt_suffix = ("RUST %dT" if ClassDB.class_exists("BarnaulNativeEngine") else "MT %dT") % threads


func build_top_left(root: Control) -> void:
	top_left_box = VBoxContainer.new()
	top_left_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top_left_box.offset_left = 24.0
	top_left_box.offset_top = 18.0
	top_left_box.offset_right = 400.0
	top_left_box.offset_bottom = 148.0
	top_left_box.add_theme_constant_override("separation", 4)
	top_left_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_left_box)

	_fps_label = Label.new()
	_fps_label.text = "60 FPS"
	_fps_label.visible = false
	_fps_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_fps_label.add_theme_font_size_override("font_size", 11)
	_fps_label.add_theme_color_override("font_color", HudStyle.COL_MUTED)
	HudStyle.apply_neon_shadow(_fps_label, Color(0.0, 0.0, 0.0, 0.78), 1, 2)
	top_left_box.add_child(_fps_label)

	_obj_box = VBoxContainer.new()
	_obj_box.visible = false
	_obj_box.add_theme_constant_override("separation", 2)
	_obj_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left_box.add_child(_obj_box)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	_obj_box.add_child(title_row)

	_obj_title = Label.new()
	_obj_title.text = ""
	_obj_title.add_theme_font_size_override("font_size", 13)
	_obj_title.add_theme_color_override("font_color", HudStyle.COL_AMBER)
	HudStyle.apply_neon_shadow(_obj_title, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	title_row.add_child(_obj_title)

	_obj_dist_label = Label.new()
	_obj_dist_label.text = ""
	_obj_dist_label.visible = false
	_obj_dist_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_obj_dist_label.add_theme_font_size_override("font_size", 12)
	_obj_dist_label.add_theme_color_override("font_color", HudStyle.COL_MUTED)
	HudStyle.apply_neon_shadow(_obj_dist_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	title_row.add_child(_obj_dist_label)

	_obj_desc = Label.new()
	_obj_desc.text = ""
	_obj_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_obj_desc.add_theme_font_size_override("font_size", 14)
	_obj_desc.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	HudStyle.apply_neon_shadow(_obj_desc, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	_obj_box.add_child(_obj_desc)


func build_center_banners(root: Control) -> void:
	prompt_panel = PanelContainer.new()
	prompt_panel.visible = false
	prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_panel.offset_left = -220.0
	prompt_panel.offset_top = -212.0
	prompt_panel.offset_right = 220.0
	prompt_panel.offset_bottom = -172.0
	prompt_panel.add_theme_stylebox_override("panel", HudStyle.make_glass_style(HudStyle.GLASS_BG, HudStyle.GLASS_BORDER, 2, 1, 8))
	root.add_child(prompt_panel)

	var p_row := HBoxContainer.new()
	p_row.alignment = BoxContainer.ALIGNMENT_CENTER
	p_row.add_theme_constant_override("separation", 8)
	prompt_panel.add_child(p_row)

	var key_badge := PanelContainer.new()
	key_badge.add_theme_stylebox_override("panel", HudStyle.make_glass_style(Color(HudStyle.COL_AMBER.r, HudStyle.COL_AMBER.g, HudStyle.COL_AMBER.b, 0.16), Color(HudStyle.COL_AMBER.r, HudStyle.COL_AMBER.g, HudStyle.COL_AMBER.b, 0.65), 1, 1, 4))
	p_row.add_child(key_badge)

	_prompt_key_lbl = Label.new()
	_prompt_key_lbl.text = "E"
	_prompt_key_lbl.add_theme_font_override("font", UiGlass.get_mono_font())
	_prompt_key_lbl.add_theme_font_size_override("font_size", 12)
	_prompt_key_lbl.add_theme_color_override("font_color", HudStyle.COL_AMBER)
	key_badge.add_child(_prompt_key_lbl)

	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 14)
	_prompt_label.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	HudStyle.apply_neon_shadow(_prompt_label, Color(0.0, 0.0, 0.0, 0.8), 1, 2)
	p_row.add_child(_prompt_label)

	top_c = VBoxContainer.new()
	top_c.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_c.offset_left = -250.0
	top_c.offset_top = 20.0
	top_c.offset_right = 250.0
	top_c.offset_bottom = 260.0
	top_c.add_theme_constant_override("separation", 8)
	top_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_c)


func build_banner_stack() -> void:
	banner_panel = PanelContainer.new()
	banner_panel.visible = false
	var ban_sb := HudStyle.make_glass_style(HudStyle.GLASS_BG_MODAL, HudStyle.GLASS_BORDER, 2, 1, 12)
	ban_sb.border_width_top = 2
	ban_sb.border_color = HudStyle.COL_AMBER
	banner_panel.add_theme_stylebox_override("panel", ban_sb)
	top_c.add_child(banner_panel)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 3)
	banner_panel.add_child(bv)
	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 19)
	_banner_title.add_theme_color_override("font_color", HudStyle.COL_AMBER)
	HudStyle.apply_neon_shadow(_banner_title, Color(0.0, 0.0, 0.0, 0.85), 1, 2)
	bv.add_child(_banner_title)
	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 13)
	_banner_sub.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	bv.add_child(_banner_sub)

	robbery_panel = PanelContainer.new()
	robbery_panel.visible = false
	robbery_panel.add_theme_stylebox_override("panel", HudStyle.make_glass_style(HudStyle.GLASS_BG, HudStyle.GLASS_BORDER, 2, 1, 10))
	top_c.add_child(robbery_panel)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	robbery_panel.add_child(rv)
	_robbery_label = Label.new()
	_robbery_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_robbery_label.add_theme_font_size_override("font_size", 12)
	_robbery_label.add_theme_color_override("font_color", HudStyle.COL_AMBER)
	rv.add_child(_robbery_label)
	_robbery_bar = _make_progress_bar(Vector2(300.0, 6.0), HudStyle.COL_AMBER)
	rv.add_child(_robbery_bar)

	arrest_panel = PanelContainer.new()
	arrest_panel.visible = false
	arrest_panel.add_theme_stylebox_override("panel", HudStyle.make_glass_style(Color(0.11, 0.05, 0.05, 0.90), HudStyle.COL_CRIMSON, 2, 1, 10))
	top_c.add_child(arrest_panel)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 5)
	arrest_panel.add_child(av)
	_arrest_label = Label.new()
	_arrest_label.text = "ЗАДЕРЖАНИЕ..."
	_arrest_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrest_label.add_theme_font_size_override("font_size", 13)
	_arrest_label.add_theme_color_override("font_color", HudStyle.COL_CRIMSON)
	av.add_child(_arrest_label)
	_arrest_bar = _make_progress_bar(Vector2(320.0, 7.0), HudStyle.COL_CRIMSON)
	av.add_child(_arrest_bar)

	notify_panel = PanelContainer.new()
	notify_panel.visible = false
	notify_panel.add_theme_stylebox_override("panel", HudStyle.make_glass_style(HudStyle.GLASS_BG, HudStyle.GLASS_BORDER, 2, 1, 8))
	top_c.add_child(notify_panel)
	_notify_label = Label.new()
	_notify_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notify_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notify_label.add_theme_font_size_override("font_size", 13)
	_notify_label.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	HudStyle.apply_neon_shadow(_notify_label, Color(0.0, 0.0, 0.0, 0.8), 1, 2)
	notify_panel.add_child(_notify_label)


func _make_progress_bar(min_sz: Vector2, fill_col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = min_sz
	bar.max_value = 1.0
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = HudStyle.GLASS_BG_SUBTLE
	bg.set_corner_radius_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(1)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func tick(delta: float, player_pos: Vector3) -> void:
	if is_instance_valid(_obj_dist_label):
		if GameManager.has_mission_target:
			_obj_dist_label.text = "[%d м]" % int(roundf(player_pos.distance_to(GameManager.mission_objective_pos)))
			_obj_dist_label.visible = true
		else:
			_obj_dist_label.text = ""
			_obj_dist_label.visible = false
	if is_instance_valid(_fps_label):
		var want_fps := bool(GameManager.get("show_fps"))
		_fps_label.visible = want_fps and not GameManager.in_cutscene
		if _fps_label.visible:
			_fps_label.text = "%d FPS  •  %s" % [int(Engine.get_frames_per_second()), _mt_suffix]
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			HudStyle.fade_out_panel(self, banner_panel)
	if _notify_timer > 0.0:
		_notify_timer -= delta
		if _notify_timer <= 0.0:
			HudStyle.fade_out_panel(self, notify_panel)


func sync_fps_visibility() -> void:
	if is_instance_valid(_fps_label):
		_fps_label.visible = bool(GameManager.get("show_fps")) and not GameManager.in_cutscene


func refresh_objective_visibility() -> void:
	if not is_instance_valid(_obj_box):
		return
	var t := _obj_title.text.strip_edges()
	var d := _obj_desc.text.strip_edges()
	var is_free_roam_text := GameManager.free_roam_mode or t == "Свободный город" or d.begins_with("Исследуйте Барнаул")
	_obj_box.visible = (not is_free_roam_text) and (t != "" or d != "") and not GameManager.in_cutscene


func on_prompt_changed(text: String, vis: bool) -> void:
	prompt_panel.visible = vis and text != "" and not GameManager.in_cutscene and not GameManager.ui_modal_open
	var cleaned := text.strip_edges()
	_prompt_key_lbl.text = "E"
	if cleaned.begins_with("[E]"):
		cleaned = cleaned.substr(3).strip_edges()
	_prompt_label.text = cleaned


func on_objective_changed(title: String, desc: String, _target_pos: Vector3, _has_target: bool) -> void:
	_obj_title.text = title
	_obj_desc.text = desc
	refresh_objective_visibility()


func on_mission_banner(title: String, subtitle: String, is_complete: bool) -> void:
	if GameManager.in_cutscene:
		return
	if GameManager.free_roam_mode and (title.to_upper().find("СВОБОДН") != -1 or subtitle.find("Барнаул") != -1):
		return
	_show_banner(title.to_upper(), subtitle, HudStyle.COL_TEXT if is_complete else HudStyle.COL_AMBER, HudStyle.GLASS_BG_MODAL, 1, 2, 3.4, 0.24)


func on_omon_banner() -> void:
	_show_banner("УРОВЕНЬ 4 • ВВЕДЁН ОМОН", "Штурмовая группа выдвинулась в район • Усиленная броня", HudStyle.COL_CRIMSON, HudStyle.GLASS_BG_MODAL, 2, 3, 4.6, 0.16)


func on_player_arrested(fine: int) -> void:
	if is_instance_valid(arrest_panel):
		arrest_panel.visible = false
	var sub := "Штраф: %d ₽" % fine if fine > 0 else "Предупреждение и освобождение"
	_show_banner("ЗАДЕРЖАН ПОЛИЦИЕЙ", sub, HudStyle.COL_CRIMSON, Color(0.11, 0.05, 0.05, 0.92), 1, 2, 3.6, 0.22)


func _show_banner(title: String, sub: String, accent: Color, bg: Color, bw: int, top_bw: int, dur: float, fade_in: float) -> void:
	_banner_title.text = title
	_banner_sub.text = sub
	_banner_title.add_theme_color_override("font_color", accent)
	var sb := HudStyle.make_glass_style(bg, accent if bw > 1 else HudStyle.GLASS_BORDER, 2, bw, 14 if bw > 1 else 12)
	sb.border_width_top = top_bw
	sb.border_color = accent
	banner_panel.add_theme_stylebox_override("panel", sb)
	HudStyle.fade_in_panel(self, banner_panel, fade_in)
	_banner_timer = dur


func on_robbery_progress(active: bool, progress: float, label: String) -> void:
	robbery_panel.visible = active and not GameManager.in_cutscene
	_robbery_bar.value = progress
	_robbery_label.text = label


func on_arrest_progress(active: bool, progress: float, reason: String) -> void:
	if not is_instance_valid(arrest_panel):
		return
	arrest_panel.visible = active and not GameManager.in_cutscene and not GameManager.ui_modal_open
	_arrest_bar.value = clampf(progress, 0.0, 1.0)
	_arrest_label.text = reason if reason != "" else "ЗАДЕРЖАНИЕ..."


func on_game_notification(text: String) -> void:
	if GameManager.in_cutscene:
		return
	_notify_label.text = text
	HudStyle.fade_in_panel(self, notify_panel, 0.20)
	_notify_timer = 3.2
