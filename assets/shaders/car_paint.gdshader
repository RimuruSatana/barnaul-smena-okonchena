shader_type spatial;

global uniform float weather_wetness;
global uniform int graphics_quality_tier;

uniform vec3 paint_color : source_color = vec3(0.86, 0.86, 0.84);

varying vec3 v_local_pos;
varying vec3 v_world_normal;

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	v_local_pos = VERTEX;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float wetness = clamp(weather_wetness, 0.0, 1.0);
	if (graphics_quality_tier <= 0) {
		// LOW: clean fast metallic paint without expensive flake hash or clearcoat pass
		ALBEDO = paint_color * mix(1.0, 0.92, wetness * 0.45);
		METALLIC = 0.35;
		ROUGHNESS = mix(0.34, 0.22, wetness);
		SPECULAR = 0.55;
	} else {
		vec3 vn = normalize(NORMAL);
		vec3 vv = normalize(VIEW);
		float ndotv = clamp(dot(vn, vv), 0.0, 1.0);

		// Subtle metallic micro-flake sparkle in local object space
		float sparkle = 0.0;
		if (graphics_quality_tier >= 2) {
			vec3 flake_cell = floor(v_local_pos * 180.0);
			float flake = hash13(flake_cell);
			sparkle = smoothstep(0.86, 0.99, flake) * (0.45 + 0.55 * ndotv);
		}

		// Crisp Fresnel sky rim reflection
		float fresnel = pow(1.0 - ndotv, 3.5);
		vec3 rim_tint = mix(paint_color * 1.15, vec3(0.76, 0.86, 0.98), 0.55);

		vec3 base_albedo = paint_color * mix(1.0, 0.92, wetness * 0.5);
		base_albedo += vec3(0.10, 0.11, 0.12) * sparkle;
		base_albedo = mix(base_albedo, rim_tint, fresnel * (graphics_quality_tier >= 3 ? 0.34 : 0.26));

		ALBEDO = base_albedo;
		METALLIC = graphics_quality_tier >= 3 ? 0.48 : 0.42;
		ROUGHNESS = clamp((graphics_quality_tier >= 3 ? 0.22 : 0.28) - sparkle * 0.08 - wetness * 0.08, 0.06, 0.40);
		SPECULAR = graphics_quality_tier >= 3 ? 0.82 : 0.72;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = mix(graphics_quality_tier >= 3 ? 0.10 : 0.18, 0.03, wetness);
	}
}
