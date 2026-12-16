shader_type spatial;

global uniform float weather_wetness;
global uniform float weather_rain;
global uniform int graphics_quality_tier;

uniform vec3 base_color : source_color = vec3(0.14, 0.15, 0.17);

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
	vec2 wp = v_world_pos.xz;
	vec3 wn = normalize(v_world_normal);
	float up_mask = smoothstep(0.55, 0.92, wn.y);
	float wetness = clamp(weather_wetness, 0.0, 1.0);

	// LOW (tier 0): ultra-fast single-tap asphalt shader for weak PCs/iGPUs
	if (graphics_quality_tier <= 0) {
		float coarse = value_noise_2d(wp * 0.35);
		vec3 albedo_low = base_color * mix(0.90, 1.08, coarse) * mix(1.0, 0.68, wetness * up_mask);
		ALBEDO = albedo_low;
		ROUGHNESS = mix(0.86, 0.34, wetness * up_mask);
		SPECULAR = mix(0.30, 0.55, wetness * up_mask);
		METALLIC = 0.0;
	} else {
		// Fast 2-tap asphalt aggregate + weathering
		float fine_grain = value_noise_2d(wp * 16.0);
		float med_patch = value_noise_2d(wp * 0.22) * 0.65 + value_noise_2d(wp * 0.65) * 0.35;

		float track_x = pow(abs(sin(wp.x * 0.72 + med_patch * 0.35)), 4.0);
		float track_z = pow(abs(sin(wp.y * 0.72 + med_patch * 0.35)), 4.0);
		float tire_wear = max(track_x, track_z) * 0.14;

		vec3 albedo = base_color;
		albedo *= mix(0.88, 1.10, fine_grain);
		albedo *= mix(0.92, 1.07, med_patch);
		albedo *= (1.0 - tire_wear);

		float puddle_mask = 0.0;
		if (wetness > 0.12) {
			float puddle_noise = value_noise_2d(wp * 0.09 + vec2(4.2, -3.1)) * 0.7 + med_patch * 0.3;
			float puddle_thresh = mix(0.92, 0.36, wetness);
			puddle_mask = smoothstep(puddle_thresh, puddle_thresh + 0.14, puddle_noise) * smoothstep(0.12, 0.45, wetness) * up_mask;
		}

		// ULTRA (tier >= 3): micro aggregate sparkle & crisp SSR-ready puddles with rain ripples
		float puddle_rough = 0.08;
		if (graphics_quality_tier >= 3) {
			float micro_spec = smoothstep(0.78, 0.98, value_noise_2d(wp * 42.0)) * (1.0 - puddle_mask);
			albedo += vec3(0.035) * micro_spec;
			puddle_rough = 0.035;
			if (puddle_mask > 0.08 && weather_rain > 0.08) {
				float rip = sin(length(fract(wp * 1.45) - 0.5) * 28.0 - TIME * 7.5) * 0.035 * puddle_mask * weather_rain;
				vec3 r_world_n = normalize(vec3(rip, 1.0, rip * 0.8));
				NORMAL = normalize((VIEW_MATRIX * vec4(r_world_n, 0.0)).xyz);
			}
		}

		float damp_dark = mix(1.0, 0.62, wetness * up_mask);
		albedo *= mix(damp_dark, 0.42, puddle_mask);

		float dry_rough = clamp(0.86 + (fine_grain - 0.5) * 0.14 - tire_wear * 0.22, 0.56, 0.96);
		float damp_rough = mix(dry_rough, 0.32, wetness * up_mask);
		float final_rough = mix(damp_rough, puddle_rough, puddle_mask);
		float final_spec = mix(mix(0.35, 0.60, wetness * up_mask), 0.92, puddle_mask);

		ALBEDO = albedo;
		ROUGHNESS = final_rough;
		SPECULAR = final_spec;
		METALLIC = 0.0;
	}
}
