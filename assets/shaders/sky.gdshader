shader_type sky;

// Процедурное небо: градиент, солнце, движущиеся fbm-облака и дымка.
// Цвета и облачность обновляются из WorldGameRoot по погоде.

uniform vec3 top_color : source_color = vec3(0.17, 0.42, 0.78);
uniform vec3 horizon_color : source_color = vec3(0.64, 0.80, 0.94);
uniform vec3 ground_color : source_color = vec3(0.16, 0.20, 0.24);
uniform vec3 cloud_color : source_color = vec3(1.0, 0.98, 0.94);
uniform vec3 cloud_shadow_color : source_color = vec3(0.48, 0.55, 0.65);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.35;
uniform float cloud_speed = 0.012;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		total += noise2(p) * amp;
		p *= 2.07;
		amp *= 0.5;
	}
	return total;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(horizon_color, top_color, pow(up, 0.55));
	if (dir.y < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-dir.y * 5.0, 0.0, 1.0));
	}
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sd = max(dot(dir, sun_dir), 0.0);
	col += LIGHT0_COLOR * pow(sd, 260.0) * 2.2;
	col += LIGHT0_COLOR * pow(sd, 10.0) * 0.22 * LIGHT0_ENERGY;
	if (dir.y > 0.015) {
		vec2 uv = dir.xz / (dir.y + 0.18) * 0.62;
		uv += vec2(TIME * cloud_speed, TIME * cloud_speed * 0.45);
		float n = fbm(uv + vec2(fbm(uv * 0.6) * 0.35));
		float threshold = mix(0.64, 0.22, clamp(cloud_cover, 0.0, 1.0));
		float clouds = smoothstep(threshold, threshold + 0.24, n);
		clouds *= smoothstep(0.015, 0.16, dir.y);
		float shade = smoothstep(threshold + 0.10, threshold + 0.44, n);
		vec3 ccol = mix(cloud_color, cloud_shadow_color, shade * 0.55);
		ccol += LIGHT0_COLOR * pow(sd, 5.0) * 0.25 * LIGHT0_ENERGY;
		col = mix(col, ccol, clouds * 0.92);
	}
	COLOR = col;
}
