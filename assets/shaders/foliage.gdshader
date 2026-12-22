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
uniform float saturation : hint_range(0.5, 2.0) = 1.35;
uniform float warmth : hint_range(0.0, 1.0) = 0.30;
uniform float color_variation : hint_range(0.0, 1.0) = 0.12;
uniform float season : hint_range(0.0, 3.0) = 1.0;
uniform float snowfall : hint_range(0.0, 1.0) = 0.0;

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
	vec3 col = tex.rgb * tint;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, saturation);
	col = mix(col, col * vec3(1.12, 1.0, 0.80), warmth);
	// Сезоны: осенняя листва, свежая весна, заснеженная зима.
	float autumn = clamp(1.0 - abs(season - 2.0), 0.0, 1.0);
	float winter = clamp(1.0 - abs(season - 3.0), 0.0, 1.0);
	float spring = clamp(1.0 - abs(season - 0.0), 0.0, 1.0);
	col = mix(col, col * vec3(1.38, 0.72, 0.30) + vec3(0.05, 0.02, 0.0), autumn * 0.55);
	col = mix(col, col * vec3(0.95, 1.09, 0.84), spring * 0.25);
	col = mix(col, vec3(0.88, 0.92, 0.96), winter * (0.22 + snowfall * 0.35));
	float variation = 1.0 - color_variation * 0.5
		+ color_variation * fract(sin(dot(UV, vec2(12.9898, 78.233))) * 43758.5453);
	ALBEDO = col * variation;
	ALPHA = mix(1.0, tex.a, use_alpha);
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 0.88;
	SPECULAR = 0.18;
	BACKLIGHT = vec3(backlight);
}
