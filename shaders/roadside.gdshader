shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

#include "street_lamps.gdshaderinc"

// Retaining wall (kind 0), guard rail (kind 1) and hillside (kind 2). UV: metres from the top, metres above the
// road. COLOR.r: which side (0 left, 1 right), COLOR.b: width / 20.
uniform int kind = 0;
uniform vec4 ground : source_color = vec4(0.050, 0.075, 0.050, 1.0);
uniform vec4 ground_two : source_color = vec4(0.100, 0.085, 0.050, 1.0);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float half_width = COLOR.b * 10.0;
	float side = COLOR.r > 0.5 ? 1.0 : -1.0;
	vec3 col;
	float lamp = lamp_light(UV.x, side * half_width, UV.y, half_width);
	if (kind == 0) {
		// Blocks laid on edge, as on every mountain road in Japan, with water stains
		vec2 p = vec2(UV.x * 1.6, UV.y * 1.6);
		vec2 d = vec2(p.x + p.y, p.x - p.y);
		vec2 joint = abs(fract(d) - 0.5);
		float seam = smoothstep(0.44, 0.49, max(joint.x, joint.y));
		float block = hash21(floor(d));
		col = vec3(0.30, 0.31, 0.31) * (0.72 + 0.35 * block);
		col *= 1.0 - seam * 0.55;
		float stain = soft_noise(vec2(UV.x * 0.9, UV.y * 0.25)) * smoothstep(0.0, 1.6, UV.y);
		col = mix(col, vec3(0.075, 0.090, 0.065), clamp(stain * 1.1 - 0.15, 0.0, 0.8));
		float cap = smoothstep(1.46, 1.50, UV.y);
		col = mix(col, vec3(0.36, 0.36, 0.35), cap);
		ROUGHNESS = 0.92;
	} else if (kind == 1) {
		col = vec3(0.62, 0.64, 0.66) * (0.80 + 0.20 * soft_noise(vec2(UV.x * 3.0, UV.y * 12.0)));
		float rust = smoothstep(0.62, 0.80, soft_noise(vec2(UV.x * 1.3, UV.y * 6.0)));
		col = mix(col, vec3(0.26, 0.13, 0.07), rust * 0.6);
		col *= 1.0 - 0.5 * step(fract(UV.x / 4.0), 0.012);
		ROUGHNESS = 0.45;
	} else {
		float big = soft_noise(world.xz * 0.16);
		float fine = soft_noise(world.xz * 1.7);
		col = mix(ground.rgb, ground_two.rgb, smoothstep(0.35, 0.75, big)) * (0.9 + 1.3 * fine);
		ROUGHNESS = 1.0;
	}
	ALBEDO = col;
	SPECULAR = kind == 1 ? 0.5 : 0.15;
	EMISSION = col * LAMP_COLOUR * lamp * (kind == 2 ? 0.8 * exp(-max(UV.y, 0.0) * 0.05) : 1.0);
}
