shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always, specular_schlick_ggx;

// Стилизованная вода: лёгкие волны в вершинах, два слоя прокрутки, френель,
// пена на гребнях и мягкие блики.

uniform sampler2D water_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.10, 0.42, 0.58, 0.86);
uniform vec4 foam_color : source_color = vec4(0.86, 0.95, 1.0, 1.0);
uniform vec2 flow = vec2(0.018, 0.010);
uniform float mix_amount : hint_range(0.0, 1.0) = 0.45;
uniform float wave_height = 0.10;
uniform float wave_scale = 0.12;
uniform float foam_amount : hint_range(0.0, 1.0) = 0.35;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(world_pos.x * wave_scale + TIME * 1.1)
		* cos(world_pos.z * wave_scale * 1.3 + TIME * 0.8);
	VERTEX.y += wave * wave_height;
}

void fragment() {
	vec2 uv1 = UV + flow * TIME;
	vec2 uv2 = UV * 1.73 - flow * TIME * 1.4 + vec2(0.31, 0.17);
	vec4 t1 = texture(water_tex, uv1);
	vec4 t2 = texture(water_tex, uv2);
	vec3 col = mix(t1.rgb, t2.rgb, 0.45) * tint.rgb * 1.55;
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	col = mix(col, vec3(1.0, 0.86, 0.62), fresnel * 0.40);
	float wave = sin(world_pos.x * 0.9 + TIME * 1.3) * sin(world_pos.z * 0.8 - TIME * 1.0);
	float foam = smoothstep(0.76, 0.96, wave * 0.5 + 0.5 + (t1.r - t2.r) * 1.2) * foam_amount;
	ALBEDO = mix(col, foam_color.rgb, foam);
	ALPHA = mix(tint.a, 1.0, foam * 0.8);
	ROUGHNESS = 0.12;
	SPECULAR = 0.55;
	METALLIC = 0.05;
	EMISSION = vec3(0.02, 0.05, 0.06) * fresnel;
}
