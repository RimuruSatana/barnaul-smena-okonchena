shader_type spatial;
render_mode blend_mix, cull_back;

global uniform float weather_rain;
global uniform float weather_wind_strength;
global uniform float weather_night_factor;
global uniform int graphics_quality_tier;

uniform vec3 shallow_color : source_color = vec3(0.10, 0.28, 0.34);
uniform vec3 deep_color : source_color = vec3(0.04, 0.12, 0.20);
uniform vec3 sky_reflect_color : source_color = vec3(0.45, 0.62, 0.78);

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float value_noise_2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float wave_fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += amp * value_noise_2d(p);
		p = rot * p * 2.08 + vec2(5.7, 11.3);
		amp *= 0.5;
	}
	return v;
}

float sample_wave_height(vec2 wp, float t, float wind) {
	vec2 flow_a = vec2(t * 0.42 * wind, t * 0.11 * wind);
	vec2 flow_b = vec2(-t * 0.24 * wind, t * 0.28 * wind);
	float w1 = wave_fbm(wp * 0.18 + flow_a);
	float w2 = wave_fbm(wp * 0.34 + flow_b);
	return w1 * 0.6 + w2 * 0.4;
}

vec2 rain_ripples(vec2 uv, float t) {
	vec2 total_grad = vec2(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float scale = (layer == 0) ? 1.4 : 2.5;
		vec2 p = uv * scale + vec2(float(layer) * 14.7, float(layer) * 9.3);
		vec2 id = floor(p);
		vec2 gv = fract(p) - 0.5;

		vec2 rnd = hash22(id);
		float cycle = fract(t * (1.3 + rnd.x * 0.55) + rnd.y);
		vec2 drop_center = (rnd - 0.5) * 0.5;
		vec2 dvec = gv - drop_center;
		float dist = length(dvec);

		float radius = cycle * 0.45;
		float ring = exp(-pow((dist - radius) * 24.0, 2.0)) * sin((dist - radius) * 44.0);
		float fade = (1.0 - cycle) * smoothstep(0.0, 0.08, cycle);
		vec2 dir = dvec / max(dist, 0.001);
		total_grad += dir * ring * fade * 0.28;
	}
	return total_grad;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wind = clamp(weather_wind_strength, 0.2, 1.8);
	float swell = sin(wp.x * 0.14 + TIME * 1.1 * wind) * cos(wp.z * 0.11 + TIME * 0.75 * wind) * 0.08;
	VERTEX.y += swell;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float wind = clamp(weather_wind_strength, 0.2, 1.8);

	float h0 = 0.5;
	vec2 wave_grad = vec2(0.0);
	if (graphics_quality_tier <= 0) {
		// LOW: fast analytic 2-sine waves (10x faster than 4-octave FBM finite diff)
		float sx = cos(wp.x * 0.28 + TIME * 1.4 * wind) * 0.14;
		float sz = sin(wp.y * 0.24 - TIME * 1.1 * wind) * 0.14;
		wave_grad = vec2(sx, sz);
		h0 = 0.5 + (sx + sz) * 0.6;
	} else if (graphics_quality_tier == 1) {
		// MEDIUM: lightweight 2-tap value noise wave
		vec2 flow = vec2(TIME * 0.38 * wind, TIME * 0.14 * wind);
		h0 = value_noise_2d(wp * 0.22 + flow) * 0.65 + value_noise_2d(wp * 0.44 - flow * 0.6) * 0.35;
		float hx = value_noise_2d((wp + vec2(0.24, 0.0)) * 0.22 + flow);
		float hz = value_noise_2d((wp + vec2(0.0, 0.24)) * 0.22 + flow);
		wave_grad = vec2(hx - h0, hz - h0) * (1.2 + 0.3 * wind);
	} else {
		// HIGH / ULTRA: Dual-scrolling world-space wave FBM normal + rain ripples
		float eps = 0.18;
		h0 = sample_wave_height(wp, TIME, wind);
		float hx = sample_wave_height(wp + vec2(eps, 0.0), TIME, wind);
		float hz = sample_wave_height(wp + vec2(0.0, eps), TIME, wind);
		wave_grad = vec2(hx - h0, hz - h0) * (1.45 + 0.45 * wind);

		if (weather_rain > 0.05) {
			wave_grad += rain_ripples(wp, TIME) * clamp(weather_rain, 0.0, 1.0) * 0.95;
		}
	}

	vec3 world_n = normalize(vec3(-wave_grad.x, 1.0, -wave_grad.y));
	vec3 view_n = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	NORMAL = view_n;

	// Shoreline distance near Z = 650.0 and Z = 916.0
	float dist_north_shore = abs(v_world_pos.z - 650.0);
	float dist_south_shore = abs(v_world_pos.z - 916.0);
	float shore_dist = min(dist_north_shore, dist_south_shore);

	float depth_factor = smoothstep(0.0, 26.0, shore_dist);
	vec3 water_col = mix(shallow_color, deep_color, depth_factor);

	// Fresnel sky/horizon reflection tint
	float fresnel = pow(1.0 - clamp(dot(view_n, normalize(VIEW)), 0.0, 1.0), 4.0);
	vec3 reflect_tint = mix(sky_reflect_color, sky_reflect_color * 0.28, clamp(weather_night_factor, 0.0, 1.0));
	vec3 final_col = mix(water_col, reflect_tint, clamp(fresnel * 0.82 + 0.06, 0.0, 0.92));

	// Subtle sun specular glint on wave crests
	float glint = pow(clamp(h0 * 1.15, 0.0, 1.0), 6.0) * (1.0 - clamp(weather_night_factor, 0.0, 1.0) * 0.75);
	final_col += reflect_tint * glint * (graphics_quality_tier >= 3 ? 0.30 : 0.20);

	// Animated shoreline foam near Z = 650.0 and Z = 916.0
	float foam_band = 0.0;
	if (graphics_quality_tier >= 1 && shore_dist < 7.0) {
		float foam_noise = value_noise_2d(wp * 0.75 + vec2(TIME * 0.45, -TIME * 0.25));
		float foam_wave = sin(shore_dist * 1.8 - TIME * 2.2 + foam_noise * 4.0) * 0.5 + 0.5;
		foam_band = (1.0 - smoothstep(0.0, 5.5, shore_dist)) * smoothstep(0.32, 0.78, foam_noise * 0.65 + foam_wave * 0.45);
		vec3 foam_col = mix(vec3(0.84, 0.89, 0.92), vec3(0.28, 0.34, 0.42), clamp(weather_night_factor, 0.0, 1.0));
		final_col = mix(final_col, foam_col, clamp(foam_band * 0.85, 0.0, 0.9));
	}

	ALBEDO = final_col;
	ROUGHNESS = mix(graphics_quality_tier >= 3 ? 0.04 : 0.08, 0.32, clamp(foam_band, 0.0, 1.0));
	SPECULAR = graphics_quality_tier >= 3 ? 0.96 : 0.86;
	METALLIC = graphics_quality_tier >= 3 ? 0.14 : 0.08;
	ALPHA = mix(0.88, 0.97, depth_factor);
}
