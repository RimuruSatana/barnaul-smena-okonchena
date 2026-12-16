shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

global uniform float weather_wind_strength;

uniform vec3 sun_dir = vec3(0.4, 0.5, 0.7);
uniform vec3 bright_color : source_color = vec3(1.0, 0.95, 0.88);
uniform vec3 shadow_color : source_color = vec3(0.34, 0.38, 0.48);
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.82;
uniform float lightning_flash : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

const float PI_VAL = 3.14159265;

const mat3 OCTAVE_ROT = mat3(
	vec3(0.00, 0.80, 0.60),
	vec3(-0.80, 0.36, -0.48),
	vec3(-0.60, -0.48, 0.64)
);

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise_3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float n000 = hash13(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);

	float nxy0 = mix(nx00, nx10, u.y);
	float nxy1 = mix(nx01, nx11, u.y);

	return mix(nxy0, nxy1, u.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		v += amp * value_noise_3d(p);
		p = OCTAVE_ROT * p * 2.02 + vec3(9.2, 13.7, 5.4);
		amp *= 0.5;
	}
	return v;
}

float henyey_greenstein(float cos_theta, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (4.0 * PI_VAL * pow(max(1.0 + g2 - 2.0 * g * cos_theta, 0.001), 1.5));
}

void vertex() {
	vec3 w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wind = max(weather_wind_strength, 0.2);
	vec3 drift = vec3(TIME * 0.08 * wind, TIME * 0.03, TIME * 0.04 * wind);

	// Gentle organic cumulus billowing along normal
	float puff = fbm3(w_pos * 0.065 + drift) - 0.5;
	float detail = value_noise_3d(w_pos * 0.16 - drift * 1.4) - 0.5;
	float disp = (puff * 0.42 + detail * 0.16);

	// Flatten bottom slightly, billow top more
	vec3 w_norm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float top_bias = mix(0.45, 1.15, clamp(w_norm.y * 0.5 + 0.5, 0.0, 1.0));
	VERTEX += NORMAL * disp * top_bias;

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = w_norm;
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	vec3 vn = normalize(NORMAL);
	vec3 vv = normalize(VIEW);
	vec3 s_dir = normalize(sun_dir);

	// Soft view-angle Fresnel edge fade so spherical lobes blend seamlessly
	float fresnel_core = pow(clamp(dot(vn, vv), 0.0, 1.0), 1.6);

	// 3D world-space wispy noise edge erosion
	float wind = max(weather_wind_strength, 0.2);
	vec3 drift = vec3(TIME * 0.06 * wind, 0.0, TIME * 0.025 * wind);
	float wisp = fbm3(v_world_pos * 0.095 + drift);
	float edge_erode = smoothstep(0.18, 0.78, fresnel_core * 0.85 + wisp * 0.48 - 0.12);

	// Top-to-bottom self-shadowing + wrap sun lighting
	float top_shade = smoothstep(-0.65, 0.75, wn.y);
	float sun_wrap = clamp(dot(wn, s_dir) * 0.5 + 0.5, 0.0, 1.0);
	float internal_light = mix(top_shade, sun_wrap, 0.45);
	internal_light = clamp(internal_light + (wisp - 0.5) * 0.22, 0.0, 1.0);

	vec3 col = mix(shadow_color, bright_color, smoothstep(0.08, 0.92, internal_light));

	// Henyey-Greenstein sun rim silver-lining
	vec3 ray_dir = normalize(v_world_pos - CAMERA_POSITION_WORLD);
	float cos_theta = dot(ray_dir, s_dir);
	float hg = henyey_greenstein(cos_theta, 0.62);
	float rim = pow(1.0 - clamp(dot(vn, vv), 0.0, 1.0), 1.8);
	col += bright_color * clamp(hg * 1.9, 0.0, 1.6) * (0.28 + 0.72 * rim);

	// Storm lightning flash illuminating undersides
	float underside = pow(clamp(0.5 - wn.y * 0.5, 0.0, 1.0), 1.4);
	col += vec3(0.75, 0.86, 1.0) * lightning_flash * (0.35 + 1.25 * underside);

	// Soft distance fade for far-away clouds
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	float dist_fade = 1.0 - smoothstep(420.0, 820.0, cam_dist);

	ALBEDO = col;
	ALPHA = clamp(edge_erode * cloud_opacity * dist_fade, 0.0, 1.0);
}
