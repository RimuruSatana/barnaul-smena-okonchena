shader_type spatial;

global uniform float weather_wetness;
global uniform int graphics_quality_tier;

uniform vec3 base_color : source_color = vec3(0.45, 0.47, 0.45);
uniform vec3 detail_color : source_color = vec3(0.32, 0.35, 0.32);
uniform float base_roughness : hint_range(0.0, 1.0) = 0.85;
uniform float detail_scale : hint_range(0.05, 10.0) = 1.0;
uniform float wet_shininess : hint_range(0.0, 1.0) = 0.65;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise_2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	float wetness = clamp(weather_wetness, 0.0, 1.0);
	float up_mask = smoothstep(0.2, 0.85, wn.y);
	float wet_effect = wetness * mix(0.35, 1.0, up_mask);

	if (graphics_quality_tier <= 0) {
		float slope_ao = mix(0.86, 1.0, clamp(wn.y * 0.5 + 0.5, 0.0, 1.0));
		vec3 col_low = mix(base_color, detail_color, 0.35) * slope_ao * mix(1.0, 0.66, wet_effect);
		ALBEDO = col_low;
		ROUGHNESS = clamp(mix(base_roughness, 0.36, wet_effect), 0.12, 0.98);
		SPECULAR = mix(0.28, 0.50, wet_effect);
		METALLIC = 0.0;
	} else {
		vec2 wp = (v_world_pos.xz + vec2(v_world_pos.y * 0.7)) * detail_scale;
		float macro_var = value_noise_2d(wp * 0.25);
		float micro_var = value_noise_2d(wp * 2.1);

		vec3 col = mix(base_color, detail_color, smoothstep(0.28, 0.72, macro_var * 0.65 + micro_var * 0.35));
		col *= mix(0.93, 1.06, micro_var);

		float slope_ao = mix(0.86, 1.0, clamp(wn.y * 0.5 + 0.5, 0.0, 1.0));
		col *= slope_ao;
		col *= mix(1.0, 0.64, wet_effect);

		float rough = mix(base_roughness, mix(0.42, graphics_quality_tier >= 3 ? 0.08 : 0.12, wet_shininess), wet_effect);
		float spec = mix(0.32, 0.50 + 0.34 * wet_shininess, wet_effect);

		ALBEDO = col;
		ROUGHNESS = clamp(rough, 0.06, 0.98);
		SPECULAR = spec;
		METALLIC = 0.0;
	}
}
