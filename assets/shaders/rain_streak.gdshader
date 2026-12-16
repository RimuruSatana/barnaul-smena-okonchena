shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 streak_color : source_color = vec3(0.74, 0.82, 0.94);
uniform float streak_opacity : hint_range(0.0, 1.0) = 0.42;

void fragment() {
	// Horizontal soft taper across the quad width
	float x_dist = abs(UV.x - 0.5) * 2.0;
	float width_mask = smoothstep(1.0, 0.0, x_dist);
	width_mask *= width_mask;

	// Vertical rain streak gradient: bright center, smooth fade at top & bottom tips
	float top_fade = smoothstep(0.0, 0.35, UV.y);
	float bottom_fade = smoothstep(1.0, 0.62, UV.y);
	float length_mask = top_fade * bottom_fade;

	// Bright inner core
	float core = smoothstep(0.65, 0.0, x_dist) * smoothstep(0.0, 0.45, UV.y) * smoothstep(1.0, 0.45, UV.y);

	vec3 col = streak_color * COLOR.rgb * (0.85 + 0.65 * core);
	float alpha = width_mask * length_mask * streak_opacity * COLOR.a;

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
