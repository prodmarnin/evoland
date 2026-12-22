shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Листва, трава и цветы: ветер (вершинный шейдер), alpha-cutout и подсветка.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.45;
uniform float wind_strength : hint_range(0.0, 0.5) = 0.16;
uniform float wind_speed : hint_range(0.0, 6.0) = 1.5;
uniform float backlight : hint_range(0.0, 1.0) = 0.22;
uniform float use_alpha : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = TIME * wind_speed + wp.x * 0.35 + wp.z * 0.27;
	float sway = sin(phase) + 0.45 * sin(phase * 1.7 + 1.1);
	float bend = max(VERTEX.y, 0.0);
	VERTEX.x += sway * wind_strength * bend;
	VERTEX.z += cos(phase * 0.8 + wp.x * 0.12) * wind_strength * 0.6 * bend;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALBEDO = tex.rgb * tint;
	ALPHA = mix(1.0, tex.a, use_alpha);
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 0.88;
	SPECULAR = 0.18;
	BACKLIGHT = vec3(backlight);
}
