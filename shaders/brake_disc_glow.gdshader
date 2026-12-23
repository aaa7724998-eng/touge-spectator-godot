shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

uniform float heat : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 cold = vec3(0.24, 0.26, 0.30);
	vec3 warm = vec3(0.95, 0.16, 0.06);
	vec3 hot = vec3(1.0, 0.62, 0.14);
	vec3 col = mix(cold, warm, smoothstep(0.18, 0.65, heat));
	col = mix(col, hot, smoothstep(0.65, 1.0, heat));
	float intensity = 0.3 + heat * 3.2;
	ALBEDO = col * intensity;
	EMISSION = col * (heat * 2.8);
}
