extends Node
## Виджет транспорта: спидометр с передачей и плашка радиостанции.

const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")

var speed_box: VBoxContainer
var radio_panel: PanelContainer

var _speed_label: Label
var _speed_unit_label: Label
var _radio_label: Label
var _radio_timer: float = 0.0


func build_speedometer(bottom_right_box: VBoxContainer) -> void:
	speed_box = VBoxContainer.new()
	speed_box.visible = false
	speed_box.alignment = BoxContainer.ALIGNMENT_END
	speed_box.add_theme_constant_override("separation", -4)
	bottom_right_box.add_child(speed_box)

	_speed_label = Label.new()
	_speed_label.text = "0"
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_speed_label.add_theme_font_size_override("font_size", 42)
	_speed_label.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	HudStyle.apply_neon_shadow(_speed_label, Color(0.0, 0.0, 0.0, 0.85), 1, 2)
	speed_box.add_child(_speed_label)

	_speed_unit_label = Label.new()
	_speed_unit_label.text = "КМ/Ч"
	_speed_unit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_unit_label.add_theme_font_size_override("font_size", 11)
	_speed_unit_label.add_theme_color_override("font_color", HudStyle.COL_MUTED)
	HudStyle.apply_neon_shadow(_speed_unit_label, Color(0.0, 0.0, 0.0, 0.80), 1, 2)
	speed_box.add_child(_speed_unit_label)


func build_radio_banner(top_c: VBoxContainer) -> void:
	radio_panel = PanelContainer.new()
	radio_panel.visible = false
	var rad_sb := HudStyle.make_glass_style(HudStyle.GLASS_BG, HudStyle.GLASS_BORDER, 2, 1, 8)
	rad_sb.border_width_left = 2
	rad_sb.border_color = HudStyle.COL_AMBER
	radio_panel.add_theme_stylebox_override("panel", rad_sb)
	top_c.add_child(radio_panel)

	_radio_label = Label.new()
	_radio_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radio_label.add_theme_font_size_override("font_size", 13)
	_radio_label.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	HudStyle.apply_neon_shadow(_radio_label, Color(0.0, 0.0, 0.0, 0.8), 1, 2)
	radio_panel.add_child(_radio_label)


func tick(delta: float) -> void:
	if _radio_timer > 0.0:
		_radio_timer -= delta
		if _radio_timer <= 0.0:
			HudStyle.fade_out_panel(self, radio_panel)


func on_speed_changed(kmh: float) -> void:
	_speed_label.text = "%d" % int(roundf(kmh))
	if is_instance_valid(_speed_unit_label):
		var gear_str := ""
		if is_instance_valid(GameManager.current_car) and GameManager.current_car.get("current_gear") != null:
			var g := int(GameManager.current_car.get("current_gear"))
			gear_str = "  •  R" if g < 0 else ("  •  %d" % clampi(g, 1, 5))
		_speed_unit_label.text = "КМ/Ч" + gear_str


func on_radio_station_changed(station_name: String, track_name: String) -> void:
	if GameManager.in_cutscene:
		return
	_radio_label.text = "РАДИО  •  %s — %s" % [station_name.to_upper(), track_name] if track_name != "" else "РАДИО  •  %s" % station_name.to_upper()
	HudStyle.fade_in_panel(self, radio_panel, 0.20)
	_radio_timer = 2.8


func on_entered_car() -> void:
	speed_box.visible = not GameManager.in_cutscene


func on_exited_car() -> void:
	speed_box.visible = false
