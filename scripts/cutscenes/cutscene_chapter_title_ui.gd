extends Node
## Неоновый оверлей титров глав GTA 6 с замедлением времени 0.35x.

var _cm: Node
var _title_layer: CanvasLayer = null
var _title_root: Control = null
var _title_vignette: ColorRect = null
var _title_line: ColorRect = null
var _title_roman_lbl: Label = null
var _title_sub_lbl: Label = null
var _title_loc_lbl: Label = null
var chapter_title_active: bool = false


func setup(cm: Node) -> void:
	_cm = cm


func build_overlay() -> void:
	_title_layer = CanvasLayer.new()
	_title_layer.name = "GTA6ChapterTitleLayer"
	_title_layer.layer = 45
	_cm.add_child(_title_layer)

	_title_root = Control.new()
	_title_root.name = "ChapterTitleRoot"
	_title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_root.visible = false
	_title_root.modulate.a = 0.0
	_title_layer.add_child(_title_root)

	_title_vignette = ColorRect.new()
	_title_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_vignette.color = Color(0.18, 0.02, 0.12, 0.42)
	_title_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_root.add_child(_title_vignette)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.offset_left = -520.0; vbox.offset_right = 520.0
	vbox.offset_top = -120.0; vbox.offset_bottom = 120.0
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_root.add_child(vbox)

	_title_loc_lbl = Label.new()
	_title_loc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_loc_lbl.add_theme_font_size_override("font_size", 18)
	_title_loc_lbl.add_theme_color_override("font_color", Color(0.42, 0.92, 1.0, 0.92))
	_title_loc_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08, 0.85))
	_title_loc_lbl.add_theme_constant_override("outline_size", 3)
	_title_loc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title_loc_lbl)

	_title_roman_lbl = Label.new()
	_title_roman_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_roman_lbl.add_theme_font_size_override("font_size", 72)
	_title_roman_lbl.add_theme_color_override("font_color", Color(1.0, 0.24, 0.64, 1.0))
	_title_roman_lbl.add_theme_color_override("font_outline_color", Color(0.32, 0.02, 0.18, 0.95))
	_title_roman_lbl.add_theme_constant_override("outline_size", 8)
	_title_roman_lbl.add_theme_color_override("font_shadow_color", Color(1.0, 0.10, 0.55, 0.65))
	_title_roman_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_title_roman_lbl.add_theme_constant_override("shadow_offset_y", 5)
	_title_roman_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title_roman_lbl)

	_title_line = ColorRect.new()
	_title_line.custom_minimum_size = Vector2(440.0, 4.0)
	_title_line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title_line.color = Color(1.0, 0.34, 0.72, 0.95)
	_title_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title_line)

	_title_sub_lbl = Label.new()
	_title_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_sub_lbl.add_theme_font_size_override("font_size", 32)
	_title_sub_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.97, 0.98))
	_title_sub_lbl.add_theme_color_override("font_outline_color", Color(0.18, 0.02, 0.12, 0.90))
	_title_sub_lbl.add_theme_constant_override("outline_size", 5)
	_title_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title_sub_lbl)


func hide_immediate() -> void:
	if is_instance_valid(_title_root):
		_title_root.visible = false
	chapter_title_active = false
	Engine.time_scale = 1.0


func show_chapter_title(roman: String, subtitle: String, location_tag: String = "БАРНАУЛ • ОКТЯБРЬ 2006", duration: float = 3.6, use_slowmo: bool = true) -> void:
	if not is_instance_valid(_title_root):
		return
	chapter_title_active = true
	_title_loc_lbl.text = location_tag
	_title_roman_lbl.text = roman
	_title_sub_lbl.text = subtitle
	_title_root.visible = true
	_title_root.modulate.a = 0.0
	GameManager.chapter_title_requested.emit(roman, subtitle)

	var vm := _cm.get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "wanted_star_bass", -4.5, 0.85)

	if DisplayServer.get_name() == "headless":
		_title_root.modulate.a = 1.0
		_title_root.visible = false
		chapter_title_active = false
		return

	if use_slowmo:
		Engine.time_scale = 0.35

	var tw_in := _cm.create_tween()
	tw_in.set_ignore_time_scale(true)
	tw_in.tween_property(_title_root, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	var hold_t := maxf(1.2, duration - 1.15)
	var elapsed_real := 0.0
	while elapsed_real < hold_t and not bool(_cm._skip_requested):
		var dt_real := get_process_delta_time() / maxf(0.05, Engine.time_scale)
		await _cm.get_tree().process_frame
		elapsed_real += clampf(dt_real, 0.004, 0.05)

	var tw_out := _cm.create_tween()
	tw_out.set_ignore_time_scale(true)
	tw_out.tween_property(_title_root, "modulate:a", 0.0, 0.60).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw_out.finished

	_title_root.visible = false
	chapter_title_active = false
	Engine.time_scale = 1.0
