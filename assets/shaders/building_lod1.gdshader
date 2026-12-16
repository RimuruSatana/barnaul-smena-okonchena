shader_type spatial;

global uniform float weather_wetness;
global uniform int graphics_quality_tier;

uniform vec3 wall_color : source_color = vec3(0.76, 0.72, 0.66);
uniform vec3 roof_color : source_color = vec3(0.24, 0.25, 0.28);

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	float wetness = clamp(weather_wetness, 0.0, 1.0);
	float is_roof = smoothstep(0.55, 0.85, wn.y);

	vec3 albedo = mix(wall_color, roof_color, is_roof);
	vec3 emissive = vec3(0.0);

	// На стенах дальнего LOD1 рисуем этажи и мягкий свет окон без лишних треугольников
	if (is_roof < 0.5 && v_world_pos.y > 1.2) {
		float fy = fract(v_world_pos.y / 2.95);
		float fx = fract((v_world_pos.x + v_world_pos.z) / 3.10);
		float in_win = step(0.24, fx) * step(fx, 0.76) * step(0.26, fy) * step(fy, 0.78);
		float floor_band = 1.0 - 0.10 * step(fy, 0.10);
		albedo *= floor_band;
		if (in_win > 0.5) {
			vec2 cell = floor(vec2((v_world_pos.x + v_world_pos.z) / 3.10, v_world_pos.y / 2.95));
			float lit = step(0.52, hash12(cell));
			vec3 win_dark = vec3(0.14, 0.20, 0.28);
			vec3 win_warm = vec3(0.92, 0.78, 0.48);
			albedo = mix(win_dark, win_warm * 0.45, lit);
			emissive = win_warm * (0.22 * lit);
		}
	}

	float up_wet = wetness * mix(0.20, 0.85, is_roof);
	ALBEDO = albedo * mix(1.0, 0.72, up_wet);
	EMISSION = emissive;
	ROUGHNESS = clamp(mix(0.86, 0.34, up_wet), 0.12, 0.96);
	METALLIC = 0.0;
}
