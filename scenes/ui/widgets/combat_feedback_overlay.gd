extends Control
## Боевая обратная связь на экране: вспышки попаданий, низкое ХП, ОМОН, дуга опознания и мигалки по краям.

var cam: Camera3D = null
var _damage_flash: float = 0.0
var _low_hp_on: bool = false
var _low_hp_intensity: float = 0.0
var _low_hp_alpha: float = 0.0
var _pulse_time: float = 0.0
var _omon_timer: float = 0.0
var _omon_duration: float = 3.8
var _sprint_intensity: float = 0.0
var _sprint_target: float = 0.0
var _sprint_phase: float = 0.0
var _hit_indicators: Array[Dictionary] = []
var _detect_active: bool = false
var _detect_progress: float = 0.0
var _detect_smooth: float = 0.0
var _detect_source_pos: Vector3 = Vector3.ZERO
var _nearby_police: Array = []
var _siren_edge_time: float = 0.0


func set_detection(active: bool, progress: float, source_pos: Vector3) -> void:
	_detect_active = active
	_detect_progress = clampf(progress, 0.0, 1.0)
	_detect_source_pos = source_pos


func set_nearby_police(entries: Array) -> void:
	_nearby_police = entries


func trigger_hit(strength: float, source_pos: Vector3, has_source: bool) -> void:
	_damage_flash = clampf(_damage_flash + strength * 0.85, 0.32, 1.0)
	if has_source:
		_hit_indicators.append({
			"source_pos": source_pos,
			"timer": 1.35,
			"max_time": 1.35,
			"strength": clampf(strength, 0.45, 1.0),
		})
		if _hit_indicators.size() > 6:
			_hit_indicators.pop_front()
	queue_redraw()


func set_low_hp(active: bool, intensity: float) -> void:
	_low_hp_on = active
	_low_hp_intensity = clampf(intensity, 0.0, 1.0)


func trigger_omon_arrival() -> void:
	_omon_timer = _omon_duration
	queue_redraw()


func set_sprint_intensity(val: float) -> void:
	_sprint_target = clampf(val, 0.0, 1.0)


func tick(delta: float) -> void:
	var dirty := false
	if _damage_flash > 0.001:
		_damage_flash = maxf(0.0, _damage_flash - delta * 1.45)
		dirty = true
	var target_low := _low_hp_intensity if _low_hp_on else 0.0
	if absf(_low_hp_alpha - target_low) > 0.005 or _low_hp_alpha > 0.005:
		_low_hp_alpha = lerpf(_low_hp_alpha, target_low, clampf(delta * 4.0, 0.0, 1.0))
		_pulse_time += delta * (3.8 + _low_hp_alpha * 2.4)
		dirty = true
	if _omon_timer > 0.0:
		_omon_timer = maxf(0.0, _omon_timer - delta)
		dirty = true
	if absf(_sprint_intensity - _sprint_target) > 0.004 or _sprint_intensity > 0.004:
		_sprint_intensity = lerpf(_sprint_intensity, _sprint_target, clampf(delta * 8.0, 0.0, 1.0))
		if _sprint_intensity < 0.003 and _sprint_target <= 0.001:
			_sprint_intensity = 0.0
		_sprint_phase += delta * 14.0
		dirty = true
	for i in range(_hit_indicators.size() - 1, -1, -1):
		_hit_indicators[i]["timer"] = float(_hit_indicators[i]["timer"]) - delta
		if float(_hit_indicators[i]["timer"]) <= 0.0:
			_hit_indicators.remove_at(i)
		dirty = true
	var det_target := _detect_progress if _detect_active else 0.0
	if absf(_detect_smooth - det_target) > 0.004 or _detect_smooth > 0.004:
		_detect_smooth = lerpf(_detect_smooth, det_target, clampf(delta * 14.0, 0.0, 1.0))
		if _detect_smooth < 0.004 and not _detect_active:
			_detect_smooth = 0.0
		dirty = true
	if not _nearby_police.is_empty():
		_siren_edge_time += delta * 6.8
		dirty = true
	if dirty:
		queue_redraw()


func _draw_vignette(vp: Vector2, col: Color, strength: float, depth_frac: float = 0.20) -> void:
	if strength <= 0.004:
		return
	var layers := 5
	var max_w := vp.x * depth_frac
	var max_h := vp.y * depth_frac
	for i in range(layers):
		var t := float(i + 1) / float(layers)
		var w := max_w * t
		var h := max_h * t
		var a := strength * pow(1.0 - float(i) / float(layers), 1.65) * 0.28
		var c := Color(col.r, col.g, col.b, a)
		draw_rect(Rect2(0.0, 0.0, vp.x, h), c, true)
		draw_rect(Rect2(0.0, vp.y - h, vp.x, h), c, true)
		draw_rect(Rect2(0.0, h, w, maxf(0.0, vp.y - h * 2.0)), c, true)
		draw_rect(Rect2(vp.x - w, h, w, maxf(0.0, vp.y - h * 2.0)), c, true)


func _draw() -> void:
	var vp := size
	if vp.x <= 10.0 or vp.y <= 10.0:
		return

	if _sprint_intensity > 0.015:
		_draw_vignette(vp, Color(0.02, 0.03, 0.05, 1.0), _sprint_intensity * 0.48, 0.16)
		if _sprint_intensity > 0.35:
			var streak_a := clampf((_sprint_intensity - 0.35) / 0.65, 0.0, 1.0) * 0.085
			var ctr := vp * 0.5
			var max_r := ctr.length()
			for k in range(12):
				var ang := (TAU * float(k) / 12.0) + sin(_sprint_phase * 0.35 + float(k)) * 0.05
				var dir_v := Vector2(cos(ang), sin(ang))
				draw_line(ctr + dir_v * (max_r * lerpf(0.84, 0.74, _sprint_intensity)), ctr + dir_v * max_r, Color(0.92, 0.94, 0.98, streak_a), 1.3, true)

	var beat := 0.55 + 0.45 * pow(maxf(0.0, sin(_pulse_time)), 3.0)
	var red_alpha := clampf(_damage_flash * 0.85 + _low_hp_alpha * beat * 0.68, 0.0, 1.0)
	if red_alpha > 0.005:
		_draw_vignette(vp, Color(0.72, 0.05, 0.04, 1.0), red_alpha, 0.22)
		if _damage_flash > 0.15:
			draw_rect(Rect2(Vector2.ZERO, vp), Color(0.68, 0.04, 0.03, _damage_flash * 0.14), true)

	if _omon_timer > 0.0:
		var t_norm := clampf(_omon_timer / _omon_duration, 0.0, 1.0)
		var env := sin(minf(1.0, (1.0 - t_norm) * 5.0) * PI * 0.5) * smoothstep(0.0, 0.35, t_norm)
		var strobe := sin((_omon_duration - _omon_timer) * 19.0)
		var left_col := Color(0.78, 0.09, 0.08, 1.0) if strobe >= 0.0 else Color(0.12, 0.34, 0.78, 1.0)
		var right_col := Color(0.12, 0.34, 0.78, 1.0) if strobe >= 0.0 else Color(0.78, 0.09, 0.08, 1.0)
		var band_w := vp.x * 0.14
		for k in range(4):
			var frac := float(k + 1) / 4.0
			var a := env * (1.0 - float(k) / 4.0) * 0.20
			draw_rect(Rect2(0.0, 0.0, band_w * frac, vp.y), Color(left_col.r, left_col.g, left_col.b, a), true)
			draw_rect(Rect2(vp.x - band_w * frac, 0.0, band_w * frac, vp.y), Color(right_col.r, right_col.g, right_col.b, a), true)
		draw_rect(Rect2(8.0, 8.0, vp.x - 16.0, vp.y - 16.0), Color(0.82, 0.14, 0.12, env * 0.45), false, 2.0)

	if not _nearby_police.is_empty() and is_instance_valid(cam):
		_draw_police_edge_glows(vp)
	if _detect_smooth > 0.008 and is_instance_valid(cam):
		_draw_detection_arc(vp)
	if not _hit_indicators.is_empty() and is_instance_valid(cam):
		_draw_hit_indicators(vp)


func _cam_basis_xz() -> Array[Vector3]:
	var cam_fwd := -cam.global_transform.basis.z
	cam_fwd.y = 0.0
	cam_fwd = cam_fwd.normalized() if cam_fwd.length_squared() > 0.0001 else Vector3.FORWARD
	var cam_right := cam.global_transform.basis.x
	cam_right.y = 0.0
	cam_right = cam_right.normalized() if cam_right.length_squared() > 0.0001 else Vector3.RIGHT
	return [cam_fwd, cam_right]


func _draw_hit_indicators(vp: Vector2) -> void:
	var basis_xz := _cam_basis_xz()
	var cam_fwd := basis_xz[0]
	var cam_right := basis_xz[1]
	var center := vp * 0.5
	var radius := minf(vp.x, vp.y) * 0.165
	for ind in _hit_indicators:
		var rel := (ind["source_pos"] as Vector3) - cam.global_position
		rel.y = 0.0
		if rel.length_squared() < 0.01:
			continue
		rel = rel.normalized()
		var ang := atan2(rel.dot(cam_right), rel.dot(cam_fwd))
		var dir2 := Vector2(sin(ang), -cos(ang))
		var perp2 := Vector2(-dir2.y, dir2.x)
		var life := clampf(float(ind["timer"]) / maxf(0.01, float(ind["max_time"])), 0.0, 1.0)
		var alpha := clampf(life * 1.15 * float(ind["strength"]), 0.0, 0.96)
		var col_fill := Color(0.86, 0.12, 0.10, alpha)
		var col_edge := Color(1.0, 0.42, 0.36, alpha * 0.85)
		var arc_center := center + dir2 * radius
		var tip := center + dir2 * (radius + 20.0)
		var wing_l := arc_center - dir2 * 6.0 + perp2 * 22.0
		var wing_r := arc_center - dir2 * 6.0 - perp2 * 22.0
		var inner := arc_center - dir2 * 2.0
		draw_colored_polygon(PackedVector2Array([tip, wing_l, inner, wing_r]), col_fill)
		draw_polyline(PackedVector2Array([wing_l, tip, wing_r]), col_edge, 2.0, true)


func _draw_police_edge_glows(vp: Vector2) -> void:
	var basis_xz := _cam_basis_xz()
	var cam_fwd := basis_xz[0]
	var cam_right := basis_xz[1]
	var center := vp * 0.5
	var half_x := maxf(24.0, center.x)
	var half_y := maxf(24.0, center.y)
	var max_cops := mini(4, _nearby_police.size())
	for i in range(max_cops):
		var entry: Dictionary = _nearby_police[i]
		var cpos: Vector3 = entry.get("pos", Vector3.ZERO)
		var dist := float(entry.get("dist", 90.0))
		var prox := clampf(1.0 - dist / 125.0, 0.14, 1.0)
		var rel := cpos - cam.global_position
		rel.y = 0.0
		if rel.length_squared() < 0.04:
			continue
		rel = rel.normalized()
		var ang := atan2(rel.dot(cam_right), rel.dot(cam_fwd))
		var dir2 := Vector2(sin(ang), -cos(ang))
		var tx := half_x / maxf(absf(dir2.x), 0.0001)
		var ty := half_y / maxf(absf(dir2.y), 0.0001)
		var edge_pt := center + dir2 * minf(tx, ty)

		var strobe := sin(_siren_edge_time + float(i) * 1.9)
		var glow_col := Color(0.95, 0.15, 0.16, 1.0).lerp(Color(0.14, 0.48, 1.0, 1.0), clampf(0.5 + 0.5 * strobe, 0.0, 1.0))
		var pulse_amp := 0.72 + 0.28 * absf(strobe)
		var base_r := lerpf(58.0, 155.0, prox)
		var base_a := lerpf(0.14, 0.34, prox) * pulse_amp
		for layer_idx in range(4):
			var frac := float(layer_idx + 1) / 4.0
			var a := base_a * pow(1.0 - float(layer_idx) / 4.0, 1.75) * 0.58
			draw_circle(edge_pt, base_r * frac, Color(glow_col.r, glow_col.g, glow_col.b, a))
		var tangent := Vector2(-dir2.y, dir2.x)
		var span := lerpf(42.0, 118.0, prox)
		draw_line(edge_pt - tangent * span, edge_pt + tangent * span, Color(glow_col.r, glow_col.g, glow_col.b, base_a * 1.35), 4.5, true)


func _draw_detection_arc(vp: Vector2) -> void:
	var basis_xz := _cam_basis_xz()
	var cam_fwd := basis_xz[0]
	var cam_right := basis_xz[1]
	var rel := _detect_source_pos - cam.global_position
	rel.y = 0.0
	var ang := 0.0
	if rel.length_squared() > 0.01:
		rel = rel.normalized()
		ang = atan2(rel.dot(cam_right), rel.dot(cam_fwd))
	var canvas_ang := ang - PI * 0.5
	var center := vp * 0.5
	var radius := minf(vp.x, vp.y) * 0.195
	var max_half_span := deg_to_rad(28.0)

	var c_white := Color(0.96, 0.97, 0.99, 1.0)
	var c_amber := Color(0.98, 0.72, 0.22, 1.0)
	var c_red := Color(0.96, 0.18, 0.16, 1.0)
	var fill_col := c_white.lerp(c_amber, clampf(_detect_smooth * 1.7, 0.0, 1.0)) if _detect_smooth < 0.6 else c_amber.lerp(c_red, clampf((_detect_smooth - 0.6) / 0.4, 0.0, 1.0))
	var fade_a := clampf(_detect_smooth * 4.5, 0.25, 0.96)

	draw_arc(center, radius, canvas_ang - max_half_span, canvas_ang + max_half_span, 24, Color(0.04, 0.05, 0.07, 0.62 * fade_a), 7.5, true)
	var cur_half := max_half_span * clampf(_detect_smooth, 0.04, 1.0)
	draw_arc(center, radius, canvas_ang - cur_half, canvas_ang + cur_half, 24, Color(fill_col.r, fill_col.g, fill_col.b, 0.26 * fade_a), 12.0, true)
	draw_arc(center, radius, canvas_ang - cur_half, canvas_ang + cur_half, 24, Color(fill_col.r, fill_col.g, fill_col.b, fade_a), 4.2, true)

	var dir2 := Vector2(cos(canvas_ang), sin(canvas_ang))
	var perp2 := Vector2(-dir2.y, dir2.x)
	var tip := center + dir2 * (radius + 14.0)
	var bl := center + dir2 * (radius + 5.0) + perp2 * 6.5
	var br := center + dir2 * (radius + 5.0) - perp2 * 6.5
	draw_colored_polygon(PackedVector2Array([tip, bl, br]), Color(fill_col.r, fill_col.g, fill_col.b, fade_a))
