extends RefCounted
## Общие константы палитры и UI-хелперы для BigMap (карта, машина, настройки).

const COL_TEXT := Color(0.957, 0.957, 0.965, 1.0)
const COL_MUTED := Color(0.62, 0.65, 0.70, 1.0)
const COL_DARK_TEXT := Color(0.065, 0.070, 0.085, 1.0)
const COL_BACKDROP := Color(0.055, 0.060, 0.075, 0.86)
const COL_TOPBAR_BG := Color(0.04, 0.045, 0.058, 0.78)
const COL_DIVIDER := Color(1.0, 1.0, 1.0, 0.11)
const COL_ACCENT := Color(0.95, 0.34, 0.50, 1.0)
const COL_RED := Color(0.88, 0.18, 0.18, 1.0)
const COL_BLUE := Color(0.24, 0.56, 0.96, 1.0)
const COL_GOLD := Color(0.94, 0.74, 0.24, 1.0)


static func make_key_badge(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.custom_minimum_size = Vector2(24, 22)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", COL_DARK_TEXT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.88, 0.89, 0.92, 0.90)
	sb.set_corner_radius_all(3)
	l.add_theme_stylebox_override("normal", sb)
	return l


static func add_section_header(parent: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", COL_MUTED)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_bottom", 4)
	m.add_child(l)
	parent.add_child(m)


static func style_gta6_row_button(btn: Button, selected: bool) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color(0.95, 0.96, 0.98, 0.96) if selected else Color(1.0, 1.0, 1.0, 0.04)
	norm.border_width_bottom = 1
	norm.border_color = COL_DIVIDER
	norm.set_corner_radius_all(2)
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.96, 0.97, 0.99, 0.98)
	var dis := norm.duplicate() as StyleBoxFlat
	dis.bg_color = Color(1.0, 1.0, 1.0, 0.02)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_stylebox_override("disabled", dis)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


static func add_flat_action_row(parent: VBoxContainer, label_text: String, right_text: String, cb: Callable, disabled: bool = false) -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 40)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.disabled = disabled
	btn.focus_mode = Control.FOCUS_NONE
	style_gta6_row_button(btn, false)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hbox)

	var l_left := Label.new()
	l_left.text = "  " + label_text
	l_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_left.add_theme_font_size_override("font_size", 14)
	l_left.add_theme_color_override("font_color", COL_MUTED if disabled else COL_TEXT)
	hbox.add_child(l_left)

	var l_right := Label.new()
	l_right.text = right_text + "  "
	l_right.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_right.add_theme_font_size_override("font_size", 13)
	l_right.add_theme_color_override("font_color", COL_MUTED if disabled else COL_TEXT)
	hbox.add_child(l_right)

	btn.mouse_entered.connect(func() -> void:
		if not disabled:
			l_left.add_theme_color_override("font_color", COL_DARK_TEXT)
			l_right.add_theme_color_override("font_color", COL_DARK_TEXT)
			VoiceManager.play_ui_sfx("ui_hover", -10.0)
	)
	btn.mouse_exited.connect(func() -> void:
		l_left.add_theme_color_override("font_color", COL_MUTED if disabled else COL_TEXT)
		l_right.add_theme_color_override("font_color", COL_MUTED if disabled else COL_TEXT)
	)
	if cb.is_valid() and not disabled:
		btn.pressed.connect(cb)
	parent.add_child(btn)


static func format_rubles(val: int) -> String:
	var s := str(val)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		if c > 0 and c % 3 == 0:
			out = " " + out
		out = s[i] + out
		c += 1
	return out
