shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Стилизованный ландшафт: биомная текстура, макро-вариации клеток (COLOR),
// скалы на склонах, движущиеся облачные тени, второй детальный слой,
// насыщенность и псевдо-рельеф из яркости текстуры.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 rock_color : source_color = vec3(0.42, 0.40, 0.37);
uniform float slope_rock : hint_range(0.0, 1.0) = 0.55;
uniform float cloud_shadow_strength : hint_range(0.0, 1.0) = 0.20;
uniform float macro_variation : hint_range(0.0, 1.0) = 0.24;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.42;
uniform float saturation : hint_range(0.5, 2.0) = 1.45;
uniform float warmth : hint_range(0.0, 1.0) = 0.35;
uniform float rock_uv_scale = 0.22;
uniform float bump_strength : hint_range(0.0, 2.0) = 0.65;
uniform float snow_line = 22.0;
uniform float snow_softness = 6.0;
uniform vec3 snow_color : source_color = vec3(0.86, 0.91, 0.96);
uniform float shore_wetness : hint_range(0.0, 1.0) = 0.35;
uniform float color_variation : hint_range(0.0, 1.0) = 0.18;
uniform float season : hint_range(0.0, 3.0) = 1.0;
uniform float snowfall : hint_range(0.0, 1.0) = 0.0;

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
	vec3 detail = texture(albedo_tex, UV * 4.13 + vec2(0.37, 0.11)).rgb;
	tex = mix(tex, tex * (0.55 + detail * 1.05), detail_strength);
	float luma = dot(tex, vec3(0.299, 0.587, 0.114));
	tex = mix(vec3(luma), tex, saturation);
	// Тёплая гамма: мир уходит в золотисто-янтарные оттенки.
	tex = mix(tex, tex * vec3(1.14, 1.0, 0.78), warmth);
	vec3 base = tex * tint * COLOR.rgb;
	// Клеточная вариация оттенка и яркости.
	float shade = 1.0 - macro_variation * 0.5 + macro_variation * cell_noise;
	base *= shade;
	// Скалы на крутых склонах: текстура камня, а не плоский цвет.
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float rock_mix = smoothstep(slope_rock, slope_rock + 0.28, slope);
	vec2 rock_uv = mix(world_pos.xz, vec2(world_pos.x + world_pos.z, world_pos.y), slope);
	vec3 rock = texture(rock_tex, rock_uv * rock_uv_scale).rgb * rock_color * 1.25;
	rock *= 0.80 + 0.40 * noise2(world_pos.xz * 0.35);
	base = mix(base, rock, rock_mix * 0.90);
	// Макро-вариация оттенка: трава не повторяется одинаково.
	vec3 hue_var = vec3(
		noise2(world_pos.xz * 0.045),
		noise2(world_pos.xz * 0.045 + vec2(19.0, 7.0)),
		noise2(world_pos.xz * 0.045 + vec2(37.0, 23.0)));
	base *= mix(vec3(1.0), 0.88 + hue_var * 0.26, color_variation);
	// Сезоны: осень золотит траву, весна добавляет свежей зелени.
	float autumn = clamp(1.0 - abs(season - 2.0), 0.0, 1.0);
	float winter = clamp(1.0 - abs(season - 3.0), 0.0, 1.0);
	float spring = clamp(1.0 - abs(season - 0.0), 0.0, 1.0);
	float ground_mask = 1.0 - rock_mix;
	base = mix(base, base * vec3(1.22, 0.86, 0.48) + vec3(0.03, 0.012, 0.0),
		autumn * 0.55 * ground_mask);
	base = mix(base, base * vec3(1.05, 1.10, 0.92), spring * 0.25 * ground_mask);
	// Снег: высокие склоны плюс зимний покров/снегопад.
	float winter_snow = clamp(winter * 0.75 + snowfall * 0.85, 0.0, 1.0)
		* smoothstep(0.20, 0.55, world_normal.y) * ground_mask;
	float snow = max(smoothstep(snow_line, snow_line + snow_softness, world_pos.y), winter_snow);
	base = mix(base, snow_color, snow * 0.85);
	// Влажная кромка у воды.
	float shore = 1.0 - smoothstep(0.0, 2.0, abs(world_pos.y));
	base *= mix(1.0, 0.72, shore * shore_wetness);
	// Медленно плывущие облачные тени.
	float shadow_n = fbm(world_pos.xz * 0.011 + vec2(TIME * 0.025, TIME * 0.014));
	float shadow = smoothstep(0.50, 0.72, shadow_n) * cloud_shadow_strength;
	ALBEDO = base * (1.0 - shadow);
	// Псевдо-рельеф по яркости текстуры (карт нормалей нет).
	vec2 texel = 1.0 / vec2(textureSize(albedo_tex, 0));
	float hl = dot(texture(albedo_tex, UV - vec2(texel.x, 0.0)).rgb, vec3(0.333));
	float hr = dot(texture(albedo_tex, UV + vec2(texel.x, 0.0)).rgb, vec3(0.333));
	float hd = dot(texture(albedo_tex, UV - vec2(0.0, texel.y)).rgb, vec3(0.333));
	float hu = dot(texture(albedo_tex, UV + vec2(0.0, texel.y)).rgb, vec3(0.333));
	NORMAL = normalize(NORMAL + vec3(hl - hr, hd - hu, 0.0) * bump_strength);
	AO = clamp(0.80 + tex.g * 0.20, 0.0, 1.0);
	ROUGHNESS = clamp(mix(0.95, 0.68, tex.g) + snow * 0.10, 0.0, 1.0);
	SPECULAR = mix(0.18, 0.42, shore * shore_wetness);
}
