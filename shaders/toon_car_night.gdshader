shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

uniform vec4 albedo_color : source_color = vec4(0.95, 0.96, 0.98, 1.0);
uniform vec4 rim_color : source_color = vec4(0.42, 0.65, 1.0, 1.0);
uniform float rim_power : hint_range(1.0, 8.0) = 3.2;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.55;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.28;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.22;
uniform float emissive_strength : hint_range(0.0, 4.0) = 0.0;

void fragment() {
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;

	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - ndv, rim_power) * rim_strength;
	EMISSION = rim_color.rgb * rim + albedo_color.rgb * emissive_strength;
}
