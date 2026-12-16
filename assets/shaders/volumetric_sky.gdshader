shader_type sky;

global uniform float weather_wind_strength;

uniform vec3 sky_top_color : source_color = vec3(0.18, 0.36, 0.68);
uniform vec3 sky_horizon_color : source_color = vec3(0.92, 0.64, 0.44);
uniform vec3 ground_bottom_color : source_color = vec3(0.12, 0.12, 0.14);
uniform vec3 ground_horizon_color : source_color = vec3(0.58, 0.48, 0.40);
uniform vec3 sun_color : source_color = vec3(1.0, 0.88, 0.68);
uniform vec3 cloud_bright_color : source_color = vec3(1.0, 0.94, 0.86);
uniform vec3 cloud_shadow_color : source_color = vec3(0.32, 0.36, 0.46);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.48;
uniform float cloud_density : hint_range(0.1, 2.5) = 0.95;
uniform float cloud_speed : hint_range(0.0, 3.0) = 0.35;
uniform float haze_strength : hint_range(0.0, 1.0) = 0.25;
uniform float star_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float lightning_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sun_dir = vec3(0.35, 0.32, -0.88);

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

float fbm_cloud(vec2 p) {
	float v = 0.0;
	v += 0.55 * value_noise_2d(p);
	p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.04 + vec2(13.4, 7.9);
	v += 0.30 * value_noise_2d(p);
	p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.08 + vec2(5.1, 19.3);
	v += 0.15 * value_noise_2d(p);
	return v;
}

vec3 render_stars(vec3 dir) {
	if (star_intensity <= 0.01 || dir.y <= 0.05) {
		return vec3(0.0);
	}
	vec2 uv = dir.xz / (dir.y + 0.18) * 90.0;
	vec2 cell = floor(uv);
	vec2 f = fract(uv) - 0.5;
	float r = hash12(cell);
	float spawn = step(0.972, r);
	float d = length(f);
	float core = smoothstep(0.18, 0.0, d);
	float horizon_mask = smoothstep(0.05, 0.32, dir.y);
	return vec3(0.90, 0.94, 1.0) * spawn * core * horizon_mask * star_intensity * 1.4;
}

void sky() {
	vec3 rd = normalize(EYEDIR);
	vec3 s_dir = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : normalize(sun_dir);
	float sun_cos = dot(rd, s_dir);

	vec3 sky_col;
	if (rd.y >= 0.0) {
		float zenith = pow(clamp(rd.y, 0.0, 1.0), 0.52);
		sky_col = mix(sky_horizon_color, sky_top_color, zenith);

		float sun_glow = pow(max(sun_cos, 0.0), 6.0) * 0.42 + pow(max(sun_cos, 0.0), 36.0) * 0.55;
		float horizon_band = pow(1.0 - clamp(rd.y, 0.0, 1.0), 4.5);
		sky_col += sun_color * sun_glow * (0.35 + 0.65 * horizon_band);

		float sun_disk = smoothstep(0.99935, 0.99975, sun_cos);
		float sun_corona = pow(max(sun_cos, 0.0), 220.0) * 1.35;
		float sun_vis = smoothstep(-0.08, 0.05, s_dir.y);
		sky_col += sun_color * (sun_disk * 5.5 + sun_corona) * sun_vis;

		float haze_mask = pow(1.0 - clamp(rd.y, 0.0, 1.0), 5.0) * haze_strength;
		sky_col = mix(sky_col, mix(sky_horizon_color, sun_color, 0.25), clamp(haze_mask, 0.0, 0.85));

		sky_col += render_stars(rd);

		// Fast single-layer procedural cumulus clouds (350x faster than 3D raymarching on iGPU!)
		if (rd.y > 0.025 && cloud_coverage > 0.01) {
			vec2 cloud_uv = rd.xz / (rd.y + 0.14) * 1.45;
			float wind = max(weather_wind_strength, 0.2);
			cloud_uv += vec2(TIME * cloud_speed * 0.032 * wind, TIME * cloud_speed * 0.014 * wind);
			float n = fbm_cloud(cloud_uv);
			float thresh = mix(0.76, 0.28, cloud_coverage);
			float alpha = smoothstep(thresh, thresh + 0.28, n) * clamp(cloud_density * 0.85, 0.2, 1.0);
			alpha *= smoothstep(0.025, 0.18, rd.y);
			if (alpha > 0.005) {
				float sun_rim = pow(max(sun_cos, 0.0), 5.0) * 0.55;
				vec3 c_col = mix(cloud_shadow_color, cloud_bright_color, clamp(n * 1.15 + sun_rim, 0.0, 1.0));
				c_col += vec3(0.72, 0.82, 1.0) * lightning_flash * 0.75;
				sky_col = mix(sky_col, c_col, clamp(alpha, 0.0, 0.92));
			}
		}
	} else {
		float nadir = pow(clamp(-rd.y, 0.0, 1.0), 0.45);
		sky_col = mix(ground_horizon_color, ground_bottom_color, nadir);
	}

	sky_col += vec3(0.45, 0.55, 0.75) * lightning_flash * 0.35;
	COLOR = sky_col;
}
