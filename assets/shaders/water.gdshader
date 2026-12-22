shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;

uniform sampler2D water_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.20, 0.56, 0.70, 0.80);
uniform vec2 flow = vec2(0.012, 0.007);
uniform float mix_amount : hint_range(0.0, 1.0) = 0.40;

void fragment() {
	vec2 uv = UV + flow * TIME;
	vec4 tex = texture(water_tex, uv);
	ALBEDO = mix(tint.rgb, tex.rgb * tint.rgb * 1.7, mix_amount);
	ALPHA = tint.a;
	ROUGHNESS = 0.16;
	SPECULAR = 0.45;
}
