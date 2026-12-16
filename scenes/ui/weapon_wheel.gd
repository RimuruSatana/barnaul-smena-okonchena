class_name WeaponWheelOverlay
extends Control
## Радиальное полупрозрачное колесо выбора оружия в стиле GTA VI ([Tab] / [Q]).

signal wheel_closed(selected_slot: int)

const SLOTS_ORDER: Array[int] = [1, 2, 3, 4]
const SLOT_IDS := {
	1: "fists",
	2: "pm",
	3: "shotgun",
	4: "aksu",
}
const SLOT_SHORT_NAMES := {
	1: "КУЛАКИ",
	2: "ПИСТОЛЕТ ПМ",
	3: "ОБРЕЗ БМ-16",
	4: "АКС-74У",
}

const COL_GLASS := Color(0.06, 0.068, 0.09, 0.86)
const COL_GLASS_ACTIVE := Color(0.96, 0.97, 0.99, 0.98)    # Чёткая белая инверсная плашка GTA 6
const COL_GLASS_LOCKED := Color(0.045, 0.050, 0.065, 0.72)
const COL_EDGE := Color(1.0, 1.0, 1.0, 0.16)
const COL_CYAN := Color(0.95, 0.34, 0.50, 1.0)             # Коралловый акцент GTA 6 (#F25780)
const COL_AMBER := Color(0.70, 0.74, 0.82, 0.92)           # Спокойный приглушённый серый
const COL_EMERALD := Color(0.96, 0.97, 0.99, 0.95)         # Белый
const COL_DARK := Color(0.07, 0.08, 0.11, 1.0)
const COL_CRIMSON := Color(0.92, 0.24, 0.26, 1.0)

const OUTER_RADIUS := 190.0
const INNER_RADIUS := 68.0
const DEADZONE_RADIUS := 20.0

var is_open: bool = false
var _hovered_slot: int = 1
var _open_anim: float = 0.0
var _active_key: Key = KEY_NONE
var _blocking_check: Callable = Callable()


func _ready() -> void:
	name = "WeaponWheelOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	visible = false
	modulate.a = 0.0
	if not GameManager.player_arrested.is_connected(_on_force_close_arrest):
		GameManager.player_arrested.connect(_on_force_close_arrest)
	if not GameManager.player_died.is_connected(_on_force_close_died):
		GameManager.player_died.connect(_on_force_close_died)
	if not GameManager.cutscene_started.is_connected(_on_force_close_cutscene):
		GameManager.cutscene_started.connect(_on_force_close_cutscene)


func _on_force_close_arrest(_fine: int) -> void:
	_force_close_wheel()


func _on_force_close_died() -> void:
	_force_close_wheel()


func _on_force_close_cutscene(_id: String) -> void:
	_force_close_wheel()


func _force_close_wheel() -> void:
	if is_open:
		close_wheel(false)
	elif Engine.time_scale != 1.0:
		Engine.time_scale = 1.0


func _exit_tree() -> void:
	if Engine.time_scale != 1.0:
		Engine.time_scale = 1.0


func set_blocking_check(cb: Callable) -> void:
	_blocking_check = cb


func can_open() -> bool:
	if not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open:
		return false
	if GameManager.current_car != null or GameManager.hp <= 0.0:
		return false
	if _blocking_check.is_valid() and bool(_blocking_check.call()):
		return false
	return true


func open_wheel(trigger_key: Key = KEY_TAB) -> void:
	if is_open or not can_open():
		return
	is_open = true
	_active_key = trigger_key
	_hovered_slot = int(GameManager.WEAPON_DATA.get(GameManager.current_weapon_id, {}).get("slot", 1))
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	Engine.time_scale = 0.25
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var vp_size := get_viewport_rect().size
	if vp_size.x > 10.0 and vp_size.y > 10.0:
		size = vp_size
		Input.warp_mouse(vp_size * 0.5)
	_open_anim = 0.0
	_play_ui_sfx("ui_open", -6.0, 1.08)
	var tw := create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.14)
	tw.tween_property(self, "_open_anim", 1.0, 0.16)
	queue_redraw()


func close_wheel(apply_selection: bool = true) -> void:
	if not is_open:
		if Engine.time_scale != 1.0:
			Engine.time_scale = 1.0
		return
	is_open = false
	_active_key = KEY_NONE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Engine.time_scale = 1.0

	var chosen_slot := _hovered_slot
	if apply_selection:
		var wid: String = SLOT_IDS.get(chosen_slot, "fists")
		var owned := bool(GameManager.owned_weapons.get(wid, {}).get("owned", false))
		if owned:
			var prev_id := GameManager.current_weapon_id
			if GameManager.select_weapon_by_slot(chosen_slot):
				if wid != prev_id:
					_play_ui_sfx("weapon_switch", -3.0, 1.0)
				else:
					_play_ui_sfx("ui_click", -7.0, 1.05)
		else:
			_play_ui_sfx("ui_error", -4.0, 1.0)
	else:
		_play_ui_sfx("ui_close", -7.0, 1.0)

	if GameManager.game_started and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	visible = false
	modulate.a = 0.0
	wheel_closed.emit(chosen_slot if apply_selection else -1)


func _process(_delta: float) -> void:
	if not is_open:
		return
	if not can_open():
		close_wheel(false)
		return
	_update_hover_from_mouse()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if (ke.keycode == KEY_TAB or ke.keycode == KEY_Q) and not ke.echo:
			if ke.pressed:
				if not is_open and can_open():
					open_wheel(ke.keycode)
					get_viewport().set_input_as_handled()
			else:
				if is_open and (_active_key == KEY_NONE or ke.keycode == _active_key or ke.keycode == KEY_TAB or ke.keycode == KEY_Q):
					close_wheel(true)
					get_viewport().set_input_as_handled()
			return

		if is_open and ke.pressed and not ke.echo:
			match ke.keycode:
				KEY_1:
					_hovered_slot = 1
					close_wheel(true)
					get_viewport().set_input_as_handled()
				KEY_2:
					_hovered_slot = 2
					close_wheel(true)
					get_viewport().set_input_as_handled()
				KEY_3:
					_hovered_slot = 3
					close_wheel(true)
					get_viewport().set_input_as_handled()
				KEY_4:
					_hovered_slot = 4
					close_wheel(true)
					get_viewport().set_input_as_handled()
				KEY_ESCAPE:
					close_wheel(false)
					get_viewport().set_input_as_handled()

	elif is_open and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_update_hover_from_mouse()
			close_wheel(true)
			get_viewport().set_input_as_handled()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			close_wheel(false)
			get_viewport().set_input_as_handled()


func _update_hover_from_mouse() -> void:
	var vp_size := get_viewport_rect().size
	var center := vp_size * 0.5
	var delta := get_viewport().get_mouse_position() - center
	if delta.length() < DEADZONE_RADIUS:
		return
	var ang := atan2(delta.y, delta.x) # -PI..PI, 0=right, -PI/2=top, PI/2=bottom
	var new_slot := _hovered_slot
	if ang >= -3.0 * PI / 4.0 and ang < -PI / 4.0:
		new_slot = 1 # Top: Fists
	elif ang >= -PI / 4.0 and ang < PI / 4.0:
		new_slot = 2 # Right: PM
	elif ang >= PI / 4.0 and ang < 3.0 * PI / 4.0:
		new_slot = 3 # Bottom: Shotgun
	else:
		new_slot = 4 # Left: AKSU

	if new_slot != _hovered_slot:
		_hovered_slot = new_slot
		_play_ui_sfx("ui_hover", -8.0, 1.05)


func _draw() -> void:
	if not is_open:
		return
	var vp_size := get_viewport_rect().size
	var center := vp_size * 0.5
	var scale_f := lerpf(0.88, 1.0, _open_anim)
	var r_out := OUTER_RADIUS * scale_f
	var r_in := INNER_RADIUS * scale_f

	# Clean minimalist GTA 6 dark slate backdrop
	draw_rect(Rect2(Vector2.ZERO, vp_size), Color(0.05, 0.055, 0.075, 0.66))

	# Outer minimalist ring
	draw_circle(center, r_out + 8.0, Color(0.055, 0.062, 0.085, 0.78))
	draw_arc(center, r_out + 8.0, 0.0, TAU, 64, COL_EDGE, 1.2, true)

	# 4 Quadrant sectors (Top=1, Right=2, Bottom=3, Left=4)
	var center_angles := {
		1: -PI * 0.5,
		2: 0.0,
		3: PI * 0.5,
		4: PI,
	}
	var half_span := (PI * 0.25) - 0.036

	for slot in SLOTS_ORDER:
		var wid: String = SLOT_IDS[slot]
		var wstate: Dictionary = GameManager.owned_weapons.get(wid, {})
		var owned := bool(wstate.get("owned", false))
		var hovered := (_hovered_slot == slot)
		var equipped := (GameManager.current_weapon_id == wid)

		var mid_a: float = center_angles[slot]
		var a0 := mid_a - half_span
		var a1 := mid_a + half_span

		var bg_col := COL_GLASS_LOCKED
		if owned:
			bg_col = COL_GLASS_ACTIVE if hovered else COL_GLASS
		elif hovered:
			bg_col = Color(0.16, 0.07, 0.09, 0.78)

		_draw_ring_sector(center, r_in + 5.0, r_out, a0, a1, 22, bg_col)

		var edge_col := COL_EDGE
		var edge_w := 1.2
		if hovered:
			edge_col = COL_GLASS_ACTIVE if owned else Color(0.95, 0.32, 0.32, 0.85)
			edge_w = 2.2
		elif equipped:
			edge_col = COL_CYAN
			edge_w = 2.0
		_draw_ring_sector_outline(center, r_in + 5.0, r_out, a0, a1, 22, edge_col, edge_w)
		if hovered and owned:
			# Тонкая коралловая полоска-акцент по внешнему краю активного сектора
			draw_arc(center, r_out + 3.0, a0 + 0.04, a1 - 0.04, 18, COL_CYAN, 2.8, true)

		# Content anchor at mid radius
		var item_pos := center + Vector2(cos(mid_a), sin(mid_a)) * ((r_in + r_out) * 0.52)
		var inv := hovered and owned
		var icon_col := COL_DARK if inv else (COL_EMERALD if owned else Color(0.55, 0.58, 0.65, 0.40))

		_draw_weapon_icon(wid, item_pos + Vector2(0.0, -14.0), icon_col)

		var font := ThemeDB.fallback_font
		var slot_txt := "%d  %s" % [slot, SLOT_SHORT_NAMES.get(slot, wid)]
		var lbl_col := COL_DARK if inv else (COL_EMERALD if owned else Color(0.62, 0.65, 0.72, 0.45))
		draw_string(font, item_pos + Vector2(-58.0, 16.0), slot_txt, HORIZONTAL_ALIGNMENT_CENTER, 116.0, 12, lbl_col)

		var sub_txt := ""
		var sub_col := Color(0.22, 0.25, 0.32, 0.88) if inv else COL_AMBER
		if not owned:
			sub_txt = "НЕ КУПЛЕНО"
			sub_col = Color(0.82, 0.42, 0.45, 0.75)
		elif wid == "fists":
			sub_txt = "БЛИЖНИЙ БОЙ"
		else:
			sub_txt = "%d / %d" % [int(wstate.get("clip", 0)), int(wstate.get("reserve", 0))]
		draw_string(font, item_pos + Vector2(-50.0, 32.0), sub_txt, HORIZONTAL_ALIGNMENT_CENTER, 100.0, 11, sub_col)

	# Center Minimalist Hub
	draw_circle(center, r_in - 2.0, Color(0.055, 0.062, 0.085, 0.94))
	draw_arc(center, r_in - 2.0, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.24) if _is_slot_owned(_hovered_slot) else COL_EDGE, 1.5, true)

	var h_wid: String = SLOT_IDS.get(_hovered_slot, "fists")
	var h_data: Dictionary = GameManager.WEAPON_DATA.get(h_wid, {})
	var h_state: Dictionary = GameManager.owned_weapons.get(h_wid, {})
	var h_owned := bool(h_state.get("owned", false))
	var font_hub := ThemeDB.fallback_font

	var h_name := "Кулаки" if h_wid == "fists" else str(h_data.get("name", h_wid))
	draw_string(font_hub, center + Vector2(-64.0, -10.0), h_name, HORIZONTAL_ALIGNMENT_CENTER, 128.0, 12, COL_EMERALD if h_owned else Color(0.75, 0.55, 0.55))

	var hub_sub := "Ближний бой"
	if not h_owned:
		hub_sub = "Лавка Валерчика"
	elif h_wid != "fists":
		hub_sub = "%d / %d" % [int(h_state.get("clip", 0)), int(h_state.get("reserve", 0))]
	draw_string(font_hub, center + Vector2(-62.0, 9.0), hub_sub, HORIZONTAL_ALIGNMENT_CENTER, 124.0, 12, COL_CYAN if h_owned else Color(0.85, 0.45, 0.45))

	draw_string(font_hub, center + Vector2(-60.0, 27.0), "Урон: %d" % int(h_data.get("damage", 0)), HORIZONTAL_ALIGNMENT_CENTER, 120.0, 10, COL_AMBER)

	# Bottom wheel hint
	draw_string(
		font_hub,
		Vector2(center.x - 165.0, center.y + r_out + 30.0),
		"Отпустите [Q / Tab]  •  ЛКМ Выбрать  •  ПКМ Отмена",
		HORIZONTAL_ALIGNMENT_CENTER,
		330.0,
		12,
		Color(0.86, 0.90, 0.96, 0.85)
	)


func _is_slot_owned(slot: int) -> bool:
	var wid: String = SLOT_IDS.get(slot, "fists")
	return bool(GameManager.owned_weapons.get(wid, {}).get("owned", false))


func _draw_ring_sector(c: Vector2, r0: float, r1: float, a0: float, a1: float, steps: int, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(steps + 1):
		var a := lerpf(a0, a1, float(i) / float(steps))
		pts.append(c + Vector2(cos(a), sin(a)) * r1)
	for i in range(steps, -1, -1):
		var a := lerpf(a0, a1, float(i) / float(steps))
		pts.append(c + Vector2(cos(a), sin(a)) * r0)
	draw_colored_polygon(pts, col)


func _draw_ring_sector_outline(c: Vector2, r0: float, r1: float, a0: float, a1: float, steps: int, col: Color, width: float) -> void:
	draw_arc(c, r1, a0, a1, steps, col, width, true)
	draw_arc(c, r0, a0, a1, steps, col, width, true)
	draw_line(c + Vector2(cos(a0), sin(a0)) * r0, c + Vector2(cos(a0), sin(a0)) * r1, col, width, true)
	draw_line(c + Vector2(cos(a1), sin(a1)) * r0, c + Vector2(cos(a1), sin(a1)) * r1, col, width, true)


func _draw_weapon_icon(wid: String, p: Vector2, col: Color) -> void:
	match wid:
		"fists":
			# Clenched fist silhouette
			draw_rect(Rect2(p + Vector2(-12, -8), Vector2(24, 15)), col)
			draw_rect(Rect2(p + Vector2(-8, 7), Vector2(16, 6)), col)
			draw_line(p + Vector2(-6, -8), p + Vector2(-6, 1), Color(0.04, 0.06, 0.10, 0.9), 2.0)
			draw_line(p + Vector2(0, -8), p + Vector2(0, 1), Color(0.04, 0.06, 0.10, 0.9), 2.0)
			draw_line(p + Vector2(6, -8), p + Vector2(6, 1), Color(0.04, 0.06, 0.10, 0.9), 2.0)
			draw_rect(Rect2(p + Vector2(-15, -2), Vector2(5, 9)), col)
		"pm":
			# Makarov pistol silhouette
			draw_rect(Rect2(p + Vector2(-14, -7), Vector2(28, 7)), col)
			draw_rect(Rect2(p + Vector2(-12, 0), Vector2(8, 12)), col)
			draw_line(p + Vector2(-4, 2), p + Vector2(4, 2), col, 2.0)
			draw_line(p + Vector2(4, 0), p + Vector2(4, 5), col, 2.0)
		"shotgun":
			# Sawed-off BM-16 silhouette
			draw_rect(Rect2(p + Vector2(-20, -6), Vector2(38, 4)), col)
			draw_rect(Rect2(p + Vector2(-20, -1), Vector2(36, 3)), col)
			draw_line(p + Vector2(-16, 3), p + Vector2(-24, 10), col, 5.0, true)
		"aksu":
			# AKS-74U silhouette
			draw_rect(Rect2(p + Vector2(-18, -5), Vector2(34, 6)), col)
			draw_rect(Rect2(p + Vector2(16, -4), Vector2(8, 3)), col)
			draw_rect(Rect2(p + Vector2(-14, 1), Vector2(6, 9)), col)
			draw_line(p + Vector2(-2, 1), p + Vector2(4, 13), col, 4.5, true)
			draw_line(p + Vector2(-18, -2), p + Vector2(-26, 3), col, 3.0, true)


func _play_ui_sfx(sfx_name: String, vol: float = -4.0, pitch: float = 1.0) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", sfx_name, vol, pitch)
