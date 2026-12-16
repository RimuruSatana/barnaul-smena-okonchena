extends RefCounted
## Общие константы палитры и хелперы оформления для модулей HUD.

const GLASS_BG := Color(0.059, 0.067, 0.075, 0.84)
const GLASS_BG_MODAL := Color(0.059, 0.067, 0.075, 0.94)
const GLASS_BG_SUBTLE := Color(0.090, 0.102, 0.114, 0.78)
const GLASS_BORDER := Color(0.902, 0.890, 0.863, 0.14)

const COL_TEXT := Color("#E6E3DC")
const COL_MUTED := Color("#8A8E91")
const COL_CORAL := Color("#B53D32")
const COL_CYAN := Color("#D48A2C")
const COL_EMERALD := Color("#E6E3DC")
const COL_AMBER := Color("#D48A2C")
const COL_GOLD := Color("#D48A2C")
const COL_WP_CYAN := Color("#E6E3DC")
const COL_MINT := Color("#E6E3DC")
const COL_CRIMSON := Color("#B53D32")
const COL_POLICE_BLUE := Color("#3E638C")


static func make_glass_style(
	bg: Color = GLASS_BG,
	border: Color = GLASS_BORDER,
	radius: int = 2,
	border_w: int = 1,
	margin: int = 10
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(clampi(radius, 0, 2))
	sb.set_content_margin_all(margin)
	return sb


static func style_glass_button(owner: Node, btn: Button, accent: Color = COL_AMBER, margin: int = 8) -> void:
	UiGlass.style_glass_button(btn, accent, false)
	for st_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := btn.get_theme_stylebox(st_name)
		if sb is StyleBoxFlat:
			var flat := sb as StyleBoxFlat
			flat.content_margin_top = float(margin)
			flat.content_margin_bottom = float(margin)
	wire_button_sfx(owner, btn)


static func style_gta6_modal_row(btn: Button, accent: Color = Color(0.95, 0.34, 0.50, 1.0)) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0.0, 40.0)
	var sb_norm := StyleBoxFlat.new()
	sb_norm.bg_color = Color(1.0, 1.0, 1.0, 0.05)
	sb_norm.border_width_bottom = 1
	sb_norm.border_color = Color(1.0, 1.0, 1.0, 0.10)
	sb_norm.set_corner_radius_all(2)
	sb_norm.content_margin_left = 14.0
	sb_norm.content_margin_right = 14.0
	sb_norm.content_margin_top = 8.0
	sb_norm.content_margin_bottom = 8.0

	var sb_hov := StyleBoxFlat.new()
	sb_hov.bg_color = Color(0.96, 0.97, 0.99, 0.98)
	sb_hov.border_width_left = 3
	sb_hov.border_color = accent
	sb_hov.set_corner_radius_all(2)
	sb_hov.content_margin_left = 14.0
	sb_hov.content_margin_right = 14.0
	sb_hov.content_margin_top = 8.0
	sb_hov.content_margin_bottom = 8.0

	var sb_dis := StyleBoxFlat.new()
	sb_dis.bg_color = Color(1.0, 1.0, 1.0, 0.02)
	sb_dis.border_width_bottom = 1
	sb_dis.border_color = Color(1.0, 1.0, 1.0, 0.05)
	sb_dis.content_margin_left = 14.0
	sb_dis.content_margin_right = 14.0
	sb_dis.content_margin_top = 8.0
	sb_dis.content_margin_bottom = 8.0

	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hov)
	btn.add_theme_stylebox_override("pressed", sb_hov)
	btn.add_theme_stylebox_override("disabled", sb_dis)
	btn.add_theme_color_override("font_color", Color(0.95, 0.96, 0.99, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(0.07, 0.08, 0.11, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.07, 0.08, 0.11, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.55, 0.58, 0.65, 0.55))
	btn.add_theme_font_size_override("font_size", 14)


static func wire_button_sfx(owner: Node, btn: Button) -> void:
	var hov_cb := func() -> void: play_ui_sfx(owner, "ui_hover", -8.0, 1.06)
	var clk_cb := func() -> void: play_ui_sfx(owner, "ui_click", -5.0, 1.02)
	btn.mouse_entered.connect(hov_cb)
	btn.pressed.connect(clk_cb)


static func play_ui_sfx(owner: Node, sfx_name: String, vol: float = -4.0, pitch: float = 1.0) -> void:
	if owner == null:
		return
	var vm := owner.get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", sfx_name, vol, pitch)


static func tween_modal_open(owner: Node, panel: Control) -> void:
	if owner == null or not is_instance_valid(panel):
		return
	panel.modulate.a = 0.0
	var base_top := panel.offset_top
	panel.offset_top = base_top + 10.0
	var tw := owner.create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.24)
	tw.tween_property(panel, "offset_top", base_top, 0.24)


static func fade_in_panel(owner: Node, panel: Control, duration: float = 0.22) -> void:
	if owner == null or not is_instance_valid(panel):
		return
	panel.visible = true
	panel.modulate.a = 0.0
	var tw := owner.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, duration)


static func fade_out_panel(owner: Node, panel: Control, duration: float = 0.22) -> void:
	if owner == null or not is_instance_valid(panel) or not panel.visible:
		return
	var tw := owner.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 0.0, duration)
	tw.tween_callback(func() -> void:
		if is_instance_valid(panel):
			panel.visible = false
	)


static func apply_neon_shadow(lbl: Label, shadow_col: Color = Color(0.0, 0.0, 0.0, 0.78), offset_y: int = 1, outline_sz: int = 2) -> void:
	lbl.add_theme_color_override("font_shadow_color", shadow_col)
	lbl.add_theme_constant_override("shadow_offset_x", 0)
	lbl.add_theme_constant_override("shadow_offset_y", offset_y)
	lbl.add_theme_constant_override("shadow_outline_size", mini(outline_sz, 2))
