shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Стилизованные персонажи: текстура CHARACTERS, тёплый контровой свет (rim)
// и контролируемая матовость.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 rim_color : source_color = vec3(1.0, 0.92, 0.76);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.30;
uniform float roughness : hint_range(0.0, 1.0) = 0.72;
uniform float use_texture : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	ALBEDO = mix(vec3(1.0), tex, use_texture) * tint;
	ROUGHNESS = roughness;
	SPECULAR = 0.30;
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = rim_color * rim_strength * fresnel;
}
