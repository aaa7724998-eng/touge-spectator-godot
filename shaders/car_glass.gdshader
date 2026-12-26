shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "chase_light.gdshaderinc"

// Dark windows that mirror the sky; opaque, because phones hate layers of transparency.
void fragment() {
	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	vec3 mirrored = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
	float horizon = exp(-abs(mirrored.y - 0.08) * 8.0);
	vec3 seen = mix(vec3(0.012, 0.016, 0.030), vec3(0.20, 0.28, 0.50), smoothstep(-0.05, 0.9, mirrored.y));
	seen += vec3(0.55, 0.46, 0.42) * horizon * step(0.0, mirrored.y + 0.05);
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lamps = smoothstep(0.90, 1.0, sin((world.x + world.z) * 0.15 + mirrored.z * 2.2 + mirrored.x * 1.4)) * smoothstep(0.35, 0.8, mirrored.y);
	seen += vec3(1.0, 0.72, 0.36) * lamps;
	ALBEDO = vec3(0.012, 0.016, 0.024);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	vec2 chased = chase_light(world, (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	EMISSION = seen * (0.10 + 0.70 * pow(1.0 - facing, 3.0)) + BEAM_COLOUR * (chased.x * 0.10 + chased.y * 1.6);
}
