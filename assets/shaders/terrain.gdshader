shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Стилизованный ландшафт: биомная текстура, макро-вариации клеток (COLOR),
// скалы на склонах, движущиеся облачные тени.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 rock_color : source_color = vec3(0.42, 0.40, 0.37);
uniform float slope_rock : hint_range(0.0, 1.0) = 0.55;
uniform float cloud_shadow_strength : hint_range(0.0, 1.0) = 0.20;
uniform float macro_variation : hint_range(0.0, 1.0) = 0.24;

varying vec3 world_pos;
varying vec3 world_normal;
varying float cell_noise;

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
	for (int i = 0; i < 3; i++) {
		total += noise2(p) * amp;
		p *= 2.03;
		amp *= 0.5;
	}
	return total;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	cell_noise = hash21(floor(world_pos.xz / 8.0));
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	vec3 base = tex * tint * COLOR.rgb;
	// Клеточная вариация оттенка и яркости.
	float shade = 1.0 - macro_variation * 0.5 + macro_variation * cell_noise;
	base *= shade;
	// Скалы на крутых склонах.
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float rock_mix = smoothstep(slope_rock, slope_rock + 0.28, slope);
	vec3 rock = rock_color * (0.78 + 0.32 * noise2(world_pos.xz * 0.35));
	base = mix(base, rock, rock_mix * 0.85);
	// Медленно плывущие облачные тени.
	float shadow_n = fbm(world_pos.xz * 0.011 + vec2(TIME * 0.025, TIME * 0.014));
	float shadow = smoothstep(0.50, 0.72, shadow_n) * cloud_shadow_strength;
	ALBEDO = base * (1.0 - shadow);
	ROUGHNESS = mix(0.94, 0.82, rock_mix);
	SPECULAR = 0.22;
}
