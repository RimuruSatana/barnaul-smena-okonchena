class_name UiGlass
extends RefCounted
## Единая дизайн-система UI «Барнаул: Смена окончена» (Октябрь 2006 — стиль GTA IV / Max Payne 3 / Mafia II).
## Строгая геометрия (corner_radius 0–2px), матовый асфальт (#0F1113 / #171A1D), тёпло-белый (#E6E3DC),
## холодный серый (#8A8E91), натриевый янтарь (#D48A2C) и ржаво-красный (#B53D32). Без неона, блюра и эмодзи.

const COL_BG_DEEP := Color("#0F1113")
const COL_BG_SURFACE := Color("#171A1D")
const COL_TEXT_PRIMARY := Color("#E6E3DC")
const COL_TEXT_SECONDARY := Color("#8A8E91")
const COL_ACCENT_AMBER := Color("#D48A2C")
const COL_CRITICAL_RED := Color("#B53D32")
const COL_HAIRLINE := Color(0.90, 0.89, 0.86, 0.14)
const COL_HAIRLINE_STRONG := Color(0.90, 0.89, 0.86, 0.28)

const UI_THEME_PATH := "res://assets/ui_theme.tres"

static var _cached_sans_font: Font = null
static var _cached_mono_font: Font = null
static var _cached_theme: Theme = null


static func get_sans_font() -> Font:
	if _cached_sans_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Roboto", "DejaVu Sans", "Arial"])
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_cached_sans_font = sf
	return _cached_sans_font


static func get_mono_font() -> Font:
	if _cached_mono_font == null:
		var mf := SystemFont.new()
		mf.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "DejaVu Sans Mono", "Courier New"])
		mf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_cached_mono_font = mf
	return _cached_mono_font


static func get_shared_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	if ResourceLoader.exists(UI_THEME_PATH):
		var loaded := ResourceLoader.load(UI_THEME_PATH) as Theme
		if loaded != null:
			_cached_theme = loaded
			return _cached_theme
	_cached_theme = build_theme()
	return _cached_theme


static func build_theme() -> Theme:
	var t := Theme.new()
	var sans := get_sans_font()
	t.default_font = sans
	t.default_font_size = 14

	# Panel
	t.set_stylebox("panel", "PanelContainer", make_glass_panel_style(0.88, 2, 16, COL_HAIRLINE, 1))
	t.set_stylebox("panel", "Panel", make_glass_panel_style(0.88, 2, 0, COL_HAIRLINE, 1))

	# Label
	t.set_color("font_color", "Label", COL_TEXT_PRIMARY)

	# Button (strict flat matte graphite, 1px hairline, 2px max radius)
	var btn_norm := make_surface_style(Color(COL_BG_SURFACE.r, COL_BG_SURFACE.g, COL_BG_SURFACE.b, 0.82), COL_HAIRLINE, 1, 2, 14, 9)
	var btn_hov := make_surface_style(Color(0.14, 0.16, 0.18, 0.94), Color(COL_ACCENT_AMBER.r, COL_ACCENT_AMBER.g, COL_ACCENT_AMBER.b, 0.72), 1, 2, 14, 9)
	btn_hov.border_width_left = 2
	var btn_prs := make_surface_style(Color(COL_ACCENT_AMBER.r, COL_ACCENT_AMBER.g, COL_ACCENT_AMBER.b, 0.22), COL_ACCENT_AMBER, 1, 2, 14, 9)
	btn_prs.border_width_left = 2
	var btn_dis := make_surface_style(Color(COL_BG_DEEP.r, COL_BG_DEEP.g, COL_BG_DEEP.b, 0.55), Color(1, 1, 1, 0.06), 1, 2, 14, 9)
	t.set_stylebox("normal", "Button", btn_norm)
	t.set_stylebox("hover", "Button", btn_hov)
	t.set_stylebox("pressed", "Button", btn_prs)
	t.set_stylebox("disabled", "Button", btn_dis)
	t.set_stylebox("focus", "Button", btn_hov)
	t.set_color("font_color", "Button", COL_TEXT_PRIMARY)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", COL_ACCENT_AMBER)
	t.set_color("font_pressed_color", "Button", COL_ACCENT_AMBER)
	t.set_color("font_disabled_color", "Button", Color(COL_TEXT_SECONDARY.r, COL_TEXT_SECONDARY.g, COL_TEXT_SECONDARY.b, 0.55))

	# HSlider (strict 2px track + amber grabber fill)
	var slider_bg := StyleBoxFlat.new()
	slider_bg.bg_color = Color(1.0, 1.0, 1.0, 0.14)
	slider_bg.content_margin_top = 2
	slider_bg.content_margin_bottom = 2
	var slider_fill := StyleBoxFlat.new()
	slider_fill.bg_color = COL_ACCENT_AMBER
	slider_fill.content_margin_top = 2
	slider_fill.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", slider_bg)
	t.set_stylebox("grabber_area", "HSlider", slider_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)

	# HSeparator
	var sep := StyleBoxLine.new()
	sep.color = COL_HAIRLINE
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)

	return t


static func make_surface_style(
	bg: Color = Color(COL_BG_DEEP.r, COL_BG_DEEP.g, COL_BG_DEEP.b, 0.88),
	border: Color = COL_HAIRLINE,
	border_w: int = 1,
	radius: int = 2,
	pad_x: int = 14,
	pad_y: int = 10
) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(clampi(radius, 0, 2))
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


static func make_glass_panel_style(
	bg_alpha := 0.88,
	radius := 2,
	pad := 16,
	border_col := COL_HAIRLINE,
	border_w := 1
) -> StyleBoxFlat:
	# Совместимое имя, но строгий матовый стиль 2006 (без блюра, без жирных скруглений)
	var s := StyleBoxFlat.new()
	s.bg_color = Color(COL_BG_DEEP.r, COL_BG_DEEP.g, COL_BG_DEEP.b, clampf(bg_alpha, 0.5, 0.96))
	s.border_color = border_col
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(clampi(radius, 0, 2))
	s.set_content_margin_all(pad)
	return s


static func make_pill_style(
	bg := Color(COL_BG_SURFACE.r, COL_BG_SURFACE.g, COL_BG_SURFACE.b, 0.86),
	radius := 2,
	border := COL_HAIRLINE
) -> StyleBoxFlat:
	return make_surface_style(bg, border, 1, clampi(radius, 0, 2), 12, 6)


static func make_scrim_gradient(left_to_right: bool = true, max_alpha: float = 0.86) -> TextureRect:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(COL_BG_DEEP.r, COL_BG_DEEP.g, COL_BG_DEEP.b, max_alpha),
		Color(COL_BG_DEEP.r, COL_BG_DEEP.g, COL_BG_DEEP.b, max_alpha * 0.58),
		Color(COL_BG_DEEP.r, COL_BG_DEEP.g, COL_BG_DEEP.b, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 8
	if left_to_right:
		tex.fill_from = Vector2(0.0, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
	else:
		tex.fill_from = Vector2(0.5, 1.0)
		tex.fill_to = Vector2(0.5, 0.0)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func style_menu_item(btn: Button, accent: Color = COL_ACCENT_AMBER) -> void:
	## Строгий пункт меню (GTA IV / Max Payne 3): без рамки/коробки,
	## при наведении/фокусе плавно сдвигается вправо (+8px), проявляет 2px янтарную полоску слева и светлеет.
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 14
	empty.content_margin_right = 14
	empty.content_margin_top = 8
	empty.content_margin_bottom = 8

	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(COL_BG_SURFACE.r, COL_BG_SURFACE.g, COL_BG_SURFACE.b, 0.42)
	hov.border_color = accent
	hov.border_width_left = 2
	hov.border_width_top = 0
	hov.border_width_right = 0
	hov.border_width_bottom = 0
	hov.set_corner_radius_all(0)
	hov.content_margin_left = 16
	hov.content_margin_right = 14
	hov.content_margin_top = 8
	hov.content_margin_bottom = 8

	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_stylebox_override("disabled", empty)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_override("font", get_sans_font())
	btn.add_theme_color_override("font_color", COL_TEXT_SECONDARY)
	btn.add_theme_color_override("font_hover_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override("font_focus_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override("font_pressed_color", accent)
	btn.add_theme_color_override("font_disabled_color", Color(COL_TEXT_SECONDARY.r, COL_TEXT_SECONDARY.g, COL_TEXT_SECONDARY.b, 0.35))

	if not btn.has_meta("_ui_menu_anim_bound"):
		btn.set_meta("_ui_menu_anim_bound", true)
		var on_focus_in := func() -> void:
			if btn.disabled:
				return
			play_hover()
			var tw := btn.create_tween()
			tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(btn, "position:x", 8.0, 0.14)
		var on_focus_out := func() -> void:
			var tw := btn.create_tween()
			tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(btn, "position:x", 0.0, 0.14)
		btn.mouse_entered.connect(on_focus_in)
		btn.focus_entered.connect(on_focus_in)
		btn.mouse_exited.connect(on_focus_out)
		btn.focus_exited.connect(on_focus_out)
		btn.pressed.connect(func() -> void:
			play_click()
		)


static func style_glass_button(
	btn: Button,
	accent: Color = COL_ACCENT_AMBER,
	align_left: bool = true
) -> void:
	## Строгая кнопка для настроек, табов, карты и действий (0–2px радиус, 1px линия, янтарный фокус).
	var normal := make_surface_style(Color(COL_BG_SURFACE.r, COL_BG_SURFACE.g, COL_BG_SURFACE.b, 0.78), COL_HAIRLINE, 1, 2, 14, 9)
	var hover := make_surface_style(Color(0.14, 0.16, 0.19, 0.94), Color(accent.r, accent.g, accent.b, 0.78), 1, 2, 14, 9)
	if align_left:
		hover.border_width_left = 2
	var pressed := make_surface_style(Color(accent.r, accent.g, accent.b, 0.24), accent, 1, 2, 14, 9)
	if align_left:
		pressed.border_width_left = 2
	var disabled := make_surface_style(Color(COL_BG_DEEP.r, COL_BG_DEEP.g, COL_BG_DEEP.b, 0.45), Color(1, 1, 1, 0.06), 1, 2, 14, 9)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT if align_left else HORIZONTAL_ALIGNMENT_CENTER
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_override("font", get_sans_font())
	btn.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", accent)
	btn.add_theme_color_override("font_pressed_color", accent)
	btn.add_theme_color_override("font_disabled_color", Color(COL_TEXT_SECONDARY.r, COL_TEXT_SECONDARY.g, COL_TEXT_SECONDARY.b, 0.45))

	if not btn.has_meta("_ui_glass_sfx_bound"):
		btn.set_meta("_ui_glass_sfx_bound", true)
		btn.mouse_entered.connect(func() -> void:
			play_hover()
		)
		btn.focus_entered.connect(func() -> void:
			play_hover()
		)
		btn.pressed.connect(func() -> void:
			play_click()
		)


static func animate_screen_in(node: Control, offset_px: Vector2 = Vector2(-14.0, 0.0), duration: float = 0.24) -> Tween:
	node.visible = true
	var orig_pos := node.position
	node.modulate.a = 0.0
	node.position = orig_pos + offset_px
	var tw := node.create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "modulate:a", 1.0, duration)
	tw.tween_property(node, "position", orig_pos, duration)
	return tw


static func apply_blur_backdrop(
	_parent: Control,
	_tint := Color(0.06, 0.07, 0.08, 0.72),
	_blur := 0.0,
	_corner_radius := 0.0
) -> BackBufferCopy:
	# Блюр-глассморфизм полностью отключён по ТЗ (строгий матовый графит, 0 потерь FPS).
	return null


static func update_blur_backdrop(_bbc: BackBufferCopy, _enabled: bool) -> void:
	if is_instance_valid(_bbc):
		_bbc.visible = false


static func create_hairline(vertical: bool = false, col: Color = COL_HAIRLINE) -> ColorRect:
	var line := ColorRect.new()
	line.color = col
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vertical:
		line.custom_minimum_size = Vector2(1.0, 14.0)
	else:
		line.custom_minimum_size = Vector2(14.0, 1.0)
	return line


static func play_hover() -> void:
	_play_sfx("ui_hover", -9.0)


static func play_click() -> void:
	_play_sfx("ui_click", -5.0)


static func play_back() -> void:
	_play_sfx("ui_close", -5.0)


static func play_notify() -> void:
	_play_sfx("mission_step", -6.0)


static func _play_sfx(sfx_name: String, vol: float) -> void:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var vm := (ml as SceneTree).root.get_node_or_null("VoiceManager")
		if vm != null and vm.has_method("play_ui_sfx"):
			vm.call("play_ui_sfx", sfx_name, vol)
