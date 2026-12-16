shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform float blur_amount : hint_range(0.0, 4.0) = 1.8;
uniform vec4 tint_color : source_color = vec4(0.05, 0.07, 0.11, 0.72);
uniform float noise_amount : hint_range(0.0, 0.04) = 0.012;
uniform float corner_radius : hint_range(0.0, 64.0) = 0.0;
uniform vec2 rect_size = vec2(0.0, 0.0);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float rounded_box_sdf(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * (blur_amount * 3.5);
	float lod = blur_amount * 0.9;

	vec4 sum = textureLod(SCREEN_TEXTURE, SCREEN_UV, lod) * 0.20;
	const float TAU_ANGLE = 6.2831853;
	for (int i = 0; i < 8; i++) {
		float ang = (float(i) / 8.0) * TAU_ANGLE;
		vec2 dir = vec2(cos(ang), sin(ang));
		vec2 uv1 = clamp(SCREEN_UV + dir * px, vec2(0.001), vec2(0.999));
		vec2 uv2 = clamp(SCREEN_UV + dir * (px * 2.0), vec2(0.001), vec2(0.999));
		sum += textureLod(SCREEN_TEXTURE, uv1, lod) * 0.06;
		sum += textureLod(SCREEN_TEXTURE, uv2, lod) * 0.04;
	}

	float grain = (hash12(FRAGCOORD.xy) - 0.5) * noise_amount;
	vec3 mixed = mix(sum.rgb, tint_color.rgb, tint_color.a) + vec3(grain);

	float mask = 1.0;
	if (corner_radius > 0.5 && rect_size.x > 2.0 && rect_size.y > 2.0) {
		vec2 half_sz = rect_size * 0.5;
		vec2 p = UV * rect_size - half_sz;
		float d = rounded_box_sdf(p, half_sz, min(corner_radius, min(half_sz.x, half_sz.y)));
		mask = 1.0 - smoothstep(-0.75, 0.75, d);
	}

	COLOR = vec4(clamp(mixed, 0.0, 1.0), COLOR.a * mask);
}
