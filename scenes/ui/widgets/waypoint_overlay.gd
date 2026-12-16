extends Control
## 3D-проекция маркеров цели миссии и пользовательской метки на экран.

const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")

var cam: Camera3D = null
var player_pos: Vector3 = Vector3.ZERO
var has_mission_target: bool = false
var mission_pos: Vector3 = Vector3.ZERO
var has_custom_waypoint: bool = false
var custom_pos: Vector3 = Vector3.ZERO


func _draw() -> void:
	if not is_instance_valid(cam):
		return
	if has_custom_waypoint:
		_draw_marker(custom_pos, HudStyle.COL_WP_CYAN, "МЕТКА")
	if has_mission_target:
		_draw_marker(mission_pos, HudStyle.COL_GOLD, "ЦЕЛЬ")


func _draw_marker(world_pos: Vector3, accent: Color, short_label: String) -> void:
	var vp_size := size
	if vp_size.x < 100.0 or vp_size.y < 100.0:
		return
	var proj_pos := world_pos + Vector3(0.0, 2.2, 0.0)
	var dist_m := int(roundf(player_pos.distance_to(world_pos)))
	var margin := 52.0
	var center := vp_size * 0.5

	var local_pt := cam.global_transform.affine_inverse() * proj_pos
	var is_behind := cam.is_position_behind(proj_pos) or local_pt.z >= -0.05
	var screen_pt := cam.unproject_position(proj_pos)
	var on_screen := (
		not is_behind
		and screen_pt.x >= margin and screen_pt.x <= vp_size.x - margin
		and screen_pt.y >= margin and screen_pt.y <= vp_size.y - margin
	)

	var font := ThemeDB.fallback_font
	var pill_text := "%s  %d м" % [short_label, dist_m]
	var font_sz := 12
	var text_size := font.get_string_size(pill_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz)
	var pill_w := text_size.x + 16.0
	var pill_h := 22.0
	var dark_bg := Color(0.04, 0.06, 0.10, 0.80)
	var outline_col := Color(0.02, 0.03, 0.06, 0.95)

	if on_screen:
		var alpha_mult := clampf((float(dist_m) - 2.0) / 6.0, 0.48, 1.0)
		var col_a := Color(accent.r, accent.g, accent.b, alpha_mult)
		var r_out := 13.0
		var r_in := 8.0
		draw_colored_polygon(PackedVector2Array([
			screen_pt + Vector2(0.0, -r_out), screen_pt + Vector2(r_out, 0.0),
			screen_pt + Vector2(0.0, r_out), screen_pt + Vector2(-r_out, 0.0),
		]), Color(accent.r, accent.g, accent.b, 0.26 * alpha_mult))
		var diam_pts := PackedVector2Array([
			screen_pt + Vector2(0.0, -r_in), screen_pt + Vector2(r_in, 0.0),
			screen_pt + Vector2(0.0, r_in), screen_pt + Vector2(-r_in, 0.0),
		])
		draw_colored_polygon(diam_pts, col_a)
		draw_polyline(
			PackedVector2Array([diam_pts[0], diam_pts[1], diam_pts[2], diam_pts[3], diam_pts[0]]),
			Color(outline_col.r, outline_col.g, outline_col.b, alpha_mult), 1.8, true
		)
		draw_circle(screen_pt, 2.3, Color(1.0, 1.0, 1.0, 0.92 * alpha_mult))
		var pill_pos := Vector2(
			clampf(screen_pt.x - pill_w * 0.5, 14.0, vp_size.x - pill_w - 14.0),
			clampf(screen_pt.y + r_in + 7.0, 14.0, vp_size.y - pill_h - 14.0)
		)
		var pill_rect := Rect2(pill_pos, Vector2(pill_w, pill_h))
		draw_rect(pill_rect, Color(dark_bg.r, dark_bg.g, dark_bg.b, dark_bg.a * alpha_mult), true)
		draw_rect(pill_rect, Color(accent.r, accent.g, accent.b, 0.72 * alpha_mult), false, 1.2)
		draw_string(font, Vector2(pill_pos.x + 8.0, pill_pos.y + pill_h - 6.0), pill_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, Color(0.97, 0.98, 1.0, alpha_mult))
	else:
		var dir := Vector2(local_pt.x, -local_pt.y) if is_behind else (screen_pt - center)
		if dir.length_squared() < 0.0001:
			dir = Vector2(0.0, 1.0 if is_behind else -1.0)
		var dir_norm := dir.normalized()
		var half_x := maxf(16.0, center.x - margin)
		var half_y := maxf(16.0, center.y - margin)
		var tx := half_x / maxf(absf(dir_norm.x), 0.0001)
		var ty := half_y / maxf(absf(dir_norm.y), 0.0001)
		var edge_pt := center + dir_norm * minf(tx, ty)

		var perp := Vector2(-dir_norm.y, dir_norm.x)
		var tip := edge_pt + dir_norm * 12.0
		var base_l := edge_pt - dir_norm * 7.0 + perp * 8.5
		var base_r := edge_pt - dir_norm * 7.0 - perp * 8.5
		var notch := edge_pt - dir_norm * 3.5

		draw_circle(edge_pt, 13.0, Color(accent.r, accent.g, accent.b, 0.22))
		var chev := PackedVector2Array([tip, base_l, notch, base_r])
		draw_colored_polygon(chev, accent)
		draw_polyline(PackedVector2Array([tip, base_l, notch, base_r, tip]), outline_col, 1.8, true)

		var inward := edge_pt - dir_norm * 26.0
		var pill_pos := Vector2(
			clampf(inward.x - pill_w * 0.5, 16.0, vp_size.x - pill_w - 16.0),
			clampf(inward.y - pill_h * 0.5, 16.0, vp_size.y - pill_h - 16.0)
		)
		var pill_rect := Rect2(pill_pos, Vector2(pill_w, pill_h))
		draw_rect(pill_rect, dark_bg, true)
		draw_rect(pill_rect, Color(accent.r, accent.g, accent.b, 0.78), false, 1.2)
		draw_string(font, Vector2(pill_pos.x + 8.0, pill_pos.y + pill_h - 6.0), pill_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, Color(0.97, 0.98, 1.0, 0.96))
