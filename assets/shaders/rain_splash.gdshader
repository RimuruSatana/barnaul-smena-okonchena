shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 splash_color : source_color = vec3(0.76, 0.86, 0.96);
uniform float splash_opacity : hint_range(0.0, 1.0) = 0.42;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// Soft circular droplet/ring with zero square corners
	float ring = smoothstep(0.95, 0.55, r) * smoothstep(0.18, 0.52, r);
	float core = smoothstep(0.45, 0.0, r) * 0.65;
	float alpha = clamp((ring + core) * splash_opacity * COLOR.a, 0.0, 1.0);
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = splash_color * COLOR.rgb;
	ALPHA = alpha;
}
