extends RefCounted
## Общие константы палитры и хелперы главного меню GTA 6.

const COL_BG_BAR := Color(0.055, 0.06, 0.08, 0.82)
const COL_SCRIM_PANEL := Color(0.06, 0.065, 0.085, 0.72)
const COL_WHITE := Color(0.96, 0.97, 0.99, 1.0)
const COL_MUTED := Color(0.70, 0.74, 0.82, 0.92)
const COL_DARK := Color(0.07, 0.08, 0.11, 1.0)
const COL_ACCENT := Color(0.95, 0.34, 0.50, 1.0)
const COL_CARD := Color(0.08, 0.088, 0.115, 0.78)
const COL_BORDER := Color(1.0, 1.0, 1.0, 0.14)


static func make_key_chip(key_txt: String) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 1.0, 1.0, 0.12)
	sb.set_border_width_all(1)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.32)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	pc.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = key_txt
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", COL_WHITE)
	pc.add_child(lbl)
	return pc


static func play_ui_sfx(owner: Node, sfx_name: String, vol_db: float = -5.0) -> void:
	if owner == null:
		return
	var vm := owner.get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", sfx_name, vol_db)
