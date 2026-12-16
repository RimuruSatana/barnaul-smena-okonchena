extends Node
## Верхне-правый блок HUD: деньги, звезды розыска, фазы поиска/оцепления, приметы и баффы.

const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")

var top_right_box: VBoxContainer
var wanted_traits_icons: _WantedTraitsIcons

var _money_label: Label
var _stars_row: HBoxContainer
var _stars_labels: Array[Label] = []
var _wanted_status_label: Label
var _buff_label: Label

var _money_highlight_timer: float = 0.0
var _blink_timer: float = 0.0
var _police_flash_timer: float = 0.0
var _wanted_blinking: bool = false


func build(root: Control) -> void:
	var vbox := VBoxContainer.new()
	top_right_box = vbox
	vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	vbox.offset_left = -320.0
	vbox.offset_top = 18.0
	vbox.offset_right = -24.0
	vbox.offset_bottom = 170.0
	vbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	vbox.add_theme_constant_override("separation", 3)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vbox)

	_money_label = Label.new()
	_money_label.text = "500 ₽"
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_money_label.add_theme_font_size_override("font_size", 28)
	_money_label.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	HudStyle.apply_neon_shadow(_money_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	vbox.add_child(_money_label)

	_stars_row = HBoxContainer.new()
	_stars_row.visible = false
	_stars_row.alignment = BoxContainer.ALIGNMENT_END
	_stars_row.add_theme_constant_override("separation", 6)
	vbox.add_child(_stars_row)

	wanted_traits_icons = _WantedTraitsIcons.new()
	wanted_traits_icons.custom_minimum_size = Vector2(96.0, 24.0)
	wanted_traits_icons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wanted_traits_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars_row.add_child(wanted_traits_icons)

	for i in range(4):
		var st := Label.new()
		st.text = "★"
		st.visible = false
		st.add_theme_font_size_override("font_size", 20)
		st.add_theme_color_override("font_color", HudStyle.COL_CRIMSON)
		HudStyle.apply_neon_shadow(st, Color(0.0, 0.0, 0.0, 0.85), 1, 2)
		_stars_row.add_child(st)
		_stars_labels.append(st)

	_wanted_status_label = Label.new()
	_wanted_status_label.text = ""
	_wanted_status_label.visible = false
	_wanted_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wanted_status_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_wanted_status_label.add_theme_font_size_override("font_size", 11)
	_wanted_status_label.add_theme_color_override("font_color", HudStyle.COL_AMBER)
	HudStyle.apply_neon_shadow(_wanted_status_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	vbox.add_child(_wanted_status_label)

	_buff_label = Label.new()
	_buff_label.visible = false
	_buff_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_buff_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_buff_label.add_theme_font_size_override("font_size", 12)
	_buff_label.add_theme_color_override("font_color", HudStyle.COL_AMBER)
	HudStyle.apply_neon_shadow(_buff_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	vbox.add_child(_buff_label)


func tick(delta: float) -> void:
	if is_instance_valid(_buff_label):
		if GameManager.speed_buff_timer > 0.0:
			_buff_label.visible = true
			_buff_label.text = "УСКОРЕНИЕ  %dс" % int(ceilf(GameManager.speed_buff_timer))
		else:
			_buff_label.visible = false

	if _money_highlight_timer > 0.0:
		_money_highlight_timer = maxf(0.0, _money_highlight_timer - delta)

	if is_instance_valid(top_right_box) and not GameManager.in_cutscene:
		var active_state := GameManager.wanted_level > 0 or _money_highlight_timer > 0.0 or GameManager.speed_buff_timer > 0.0 or GameManager.current_car != null
		top_right_box.modulate.a = lerpf(top_right_box.modulate.a, 1.0 if active_state else 0.52, clampf(delta * 4.0, 0.0, 1.0))

	if GameManager.wanted_level > 0:
		_tick_wanted_stars(delta)
	else:
		if is_instance_valid(_stars_row) and _stars_row.visible:
			_stars_row.visible = false
		if is_instance_valid(_wanted_status_label) and _wanted_status_label.visible:
			_wanted_status_label.visible = false


func _tick_wanted_stars(delta: float) -> void:
	if is_instance_valid(_stars_row) and not _stars_row.visible:
		_stars_row.visible = true
	if is_instance_valid(wanted_traits_icons):
		wanted_traits_icons.traits = GameManager.wanted_traits
		wanted_traits_icons.queue_redraw()
	_police_flash_timer += delta * 4.4
	var phase := sin(_police_flash_timer * PI) > 0.0
	var flash_col := HudStyle.COL_CRIMSON if phase else HudStyle.COL_POLICE_BLUE
	var w_phase := int(GameManager.wanted_phase)
	var alpha_val := 1.0
	if w_phase == GameManager.WantedPhase.ACTIVE_SEARCH:
		_blink_timer += delta * 5.2
		alpha_val = 1.0 if sin(_blink_timer * PI) > 0.0 else 0.30
	elif w_phase == GameManager.WantedPhase.LOCKDOWN_PATROL:
		alpha_val = 0.56 + 0.14 * sin(_police_flash_timer * 0.9)
	elif _wanted_blinking:
		_blink_timer += delta * 5.5
		alpha_val = 1.0 if sin(_blink_timer * PI) > 0.0 else 0.25

	for i in range(_stars_labels.size()):
		var active := i < GameManager.wanted_level
		_stars_labels[i].visible = active
		if active:
			if w_phase == GameManager.WantedPhase.ACTIVE_PURSUIT or GameManager.police_seeing_player:
				_stars_labels[i].text = "★"
				_stars_labels[i].add_theme_color_override("font_color", Color(0.97, 0.97, 0.99) if phase else flash_col)
			elif w_phase == GameManager.WantedPhase.ACTIVE_SEARCH:
				_stars_labels[i].text = "★"
				_stars_labels[i].add_theme_color_override("font_color", HudStyle.COL_AMBER if phase else Color(0.95, 0.95, 0.97))
			else:
				_stars_labels[i].text = "☆"
				_stars_labels[i].add_theme_color_override("font_color", Color(0.92, 0.36, 0.34))
			_stars_labels[i].modulate.a = alpha_val

	if is_instance_valid(_wanted_status_label):
		_wanted_status_label.visible = true
		if w_phase == GameManager.WantedPhase.ACTIVE_PURSUIT or GameManager.police_seeing_player:
			_wanted_status_label.text = "ОМОН • ШТУРМ" if GameManager.wanted_level >= 4 else ("ПОГОНЯ" if GameManager.wanted_level < 3 else "ПЕРЕХВАТ")
			_wanted_status_label.add_theme_color_override("font_color", flash_col)
			_wanted_status_label.modulate.a = 1.0
		elif w_phase == GameManager.WantedPhase.ACTIVE_SEARCH:
			_wanted_status_label.text = "АКТИВНЫЙ ПОИСК  %dс" % maxi(1, int(ceilf(GameManager.wanted_phase_timer)))
			_wanted_status_label.add_theme_color_override("font_color", HudStyle.COL_AMBER)
			_wanted_status_label.modulate.a = 1.0 if sin(_police_flash_timer * PI) > -0.2 else 0.50
		else:
			var rem_total := maxi(1, int(ceilf(GameManager.wanted_phase_timer)))
			_wanted_status_label.text = "ОЦЕПЛЕНИЕ  %d:%02d" % [int(rem_total / 60), rem_total % 60]
			_wanted_status_label.add_theme_color_override("font_color", Color(0.92, 0.34, 0.32))
			_wanted_status_label.modulate.a = 0.85


func on_money_changed(new_money: int, delta_val: int) -> void:
	_money_label.text = "%d ₽" % new_money
	if delta_val != 0:
		_money_highlight_timer = 3.5


func on_wanted_changed(level: int) -> void:
	if is_instance_valid(_stars_row):
		_stars_row.visible = level > 0
	for i in range(_stars_labels.size()):
		var active := i < level
		_stars_labels[i].visible = active
		if active:
			_stars_labels[i].add_theme_color_override("font_color", HudStyle.COL_CRIMSON)
			_stars_labels[i].modulate.a = 1.0
	if is_instance_valid(_wanted_status_label):
		_wanted_status_label.visible = level > 0


func on_wanted_blinking(is_blinking: bool) -> void:
	_wanted_blinking = is_blinking
	if not is_blinking:
		for st in _stars_labels:
			st.modulate.a = 1.0


func on_wanted_traits_changed(traits: Dictionary) -> void:
	if is_instance_valid(wanted_traits_icons):
		wanted_traits_icons.traits = traits
		wanted_traits_icons.queue_redraw()


class _WantedTraitsIcons extends Control:
	var traits: Dictionary = {}

	func _draw() -> void:
		if traits.is_empty():
			return
		var slots: Array[String] = []
		if bool(traits.get("vehicle_known", false)):
			slots.append("vehicle")
		if bool(traits.get("weapon_known", false)):
			slots.append("weapon")
		if bool(traits.get("lethal_crime", false)):
			slots.append("lethal")
		if slots.is_empty():
			return

		var badge_sz := 22.0
		var gap := 6.0
		var x := size.x - badge_sz
		var y := (size.y - badge_sz) * 0.5
		for i in range(slots.size() - 1, -1, -1):
			var kind := slots[i]
			var rect := Rect2(x, y, badge_sz, badge_sz)
			var ctr := rect.get_center()
			match kind:
				"vehicle":
					var matched := bool(traits.get("vehicle_matched", false))
					var ccol: Color = traits.get("vehicle_color", Color(0.90, 0.90, 0.92)) as Color
					var fg_a := 0.98 if matched else 0.36
					draw_rect(rect, Color(0.06, 0.07, 0.09, 0.82 if matched else 0.42), true)
					draw_rect(rect, Color(ccol.r, ccol.g, ccol.b, 0.85 if matched else 0.30), false, 1.2)
					var ic := Color(ccol.r, ccol.g, ccol.b, fg_a).lightened(0.28)
					draw_rect(Rect2(ctr.x - 7.0, ctr.y - 1.0, 14.0, 5.0), ic, true)
					draw_colored_polygon(PackedVector2Array([
						Vector2(ctr.x - 4.5, ctr.y - 1.0), Vector2(ctr.x - 3.0, ctr.y - 5.0),
						Vector2(ctr.x + 3.0, ctr.y - 5.0), Vector2(ctr.x + 4.5, ctr.y - 1.0),
					]), ic)
					draw_circle(Vector2(ctr.x - 4.2, ctr.y + 4.5), 2.0, Color(0.95, 0.95, 0.97, fg_a))
					draw_circle(Vector2(ctr.x + 4.2, ctr.y + 4.5), 2.0, Color(0.95, 0.95, 0.97, fg_a))
					if not matched:
						draw_line(rect.position + Vector2(3, 19), rect.position + Vector2(19, 3), Color(0.65, 0.68, 0.72, 0.65), 1.4, true)
				"weapon":
					var vis := bool(traits.get("weapon_visible_now", false))
					var fg_a := 0.96 if vis else 0.36
					draw_rect(rect, Color(0.06, 0.07, 0.09, 0.82 if vis else 0.42), true)
					draw_rect(rect, Color(0.95, 0.76, 0.28, 0.82 if vis else 0.28), false, 1.2)
					var ic := Color(0.96, 0.96, 0.98, fg_a)
					draw_rect(Rect2(ctr.x - 6.5, ctr.y - 3.5, 13.0, 3.2), ic, true)
					draw_rect(Rect2(ctr.x - 5.5, ctr.y - 0.5, 3.5, 6.0), ic, true)
					if not vis:
						draw_line(rect.position + Vector2(3, 19), rect.position + Vector2(19, 3), Color(0.65, 0.68, 0.72, 0.65), 1.4, true)
				"lethal":
					draw_rect(rect, Color(0.24, 0.04, 0.05, 0.90), true)
					draw_rect(rect, Color(0.96, 0.22, 0.20, 0.92), false, 1.3)
					var ic := Color(0.98, 0.92, 0.92, 0.96)
					draw_circle(Vector2(ctr.x, ctr.y - 1.5), 5.0, ic)
					draw_rect(Rect2(ctr.x - 3.0, ctr.y + 2.0, 6.0, 3.5), ic, true)
					draw_circle(Vector2(ctr.x - 2.0, ctr.y - 1.5), 1.3, Color(0.18, 0.02, 0.03, 1.0))
					draw_circle(Vector2(ctr.x + 2.0, ctr.y - 1.5), 1.3, Color(0.18, 0.02, 0.03, 1.0))
			x -= (badge_sz + gap)
