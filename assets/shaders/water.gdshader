shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always, specular_schlick_ggx;

// Вода EVOLAND: волны в вершинах, два слоя прокрутки, глубина по буферу
// глубины (цвет/прозрачность/пена у берега), fresnel и тёплые блики.

uniform sampler2D water_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(0.10, 0.42, 0.58, 0.86);
uniform vec4 deep_tint : source_color = vec4(0.03, 0.16, 0.30, 0.96);
uniform vec4 foam_color : source_color = vec4(0.90, 0.96, 1.0, 1.0);
uniform vec2 flow = vec2(0.018, 0.010);
uniform float mix_amount : hint_range(0.0, 1.0) = 0.45;
uniform float wave_height = 0.10;
uniform float wave_scale = 0.12;
uniform float foam_amount : hint_range(0.0, 1.0) = 0.35;
uniform float depth_fade = 2.4;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(world_pos.x * wave_scale + TIME * 1.1)
		* cos(world_pos.z * wave_scale * 1.3 + TIME * 0.8);
	float swell = sin(world_pos.x * wave_scale * 0.31 + TIME * 0.55) * 0.5;
	VERTEX.y += wave * wave_height + swell * wave_height * 0.5;
}

float linear_depth_at(vec2 uv, mat4 inv_proj) {
	float raw = texture(depth_texture, uv).r;
	vec4 view = inv_proj * vec4(uv * 2.0 - 1.0, raw, 1.0);
	view.xyz /= view.w;
	return -view.z;
}

void fragment() {
	vec2 uv1 = UV + flow * TIME;
	vec2 uv2 = UV * 1.73 - flow * TIME * 1.4 + vec2(0.31, 0.17);
	vec4 t1 = texture(water_tex, uv1);
	vec4 t2 = texture(water_tex, uv2);
	vec3 col = mix(t1.rgb, t2.rgb, mix_amount) * tint.rgb * 1.55;
	// Глубина: тонкая вода прозрачнее и светлее, глубокая — тёмная.
	float water_z = -VERTEX.z;
	float scene_z = linear_depth_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float thickness = clamp(scene_z - water_z, 0.0, depth_fade);
	float depth_factor = clamp(thickness / depth_fade, 0.0, 1.0);
	col = mix(col, deep_tint.rgb * (0.85 + 0.3 * t1.g), smoothstep(0.15, 1.0, depth_factor));
	float ripple = sin(world_pos.x * 0.9 + TIME * 1.3) * sin(world_pos.z * 0.8 - TIME * 1.0);
	float crest = smoothstep(0.76, 0.96, ripple * 0.5 + 0.5 + (t1.r - t2.r) * 1.2);
	float shore_foam = (1.0 - smoothstep(0.0, 0.9, thickness)) * 0.80;
	float foam = clamp(crest * foam_amount + shore_foam, 0.0, 1.0);
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	col = mix(col, vec3(1.0, 0.86, 0.62), fresnel * 0.40);
	ALBEDO = mix(col, foam_color.rgb, foam);
	ALPHA = mix(mix(0.55, tint.a, depth_factor), 1.0, foam * 0.85);
	ROUGHNESS = 0.12;
	SPECULAR = 0.55;
	METALLIC = 0.05;
	EMISSION = vec3(0.02, 0.05, 0.06) * fresnel;
}
