shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

// One piece of rubber on the road. INSTANCE_CUSTOM: how black it is where it begins and where it ends.
varying vec2 black;

void vertex() {
	black = INSTANCE_CUSTOM.xy;
}

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float ribs = 0.80 + 0.20 * step(0.25, abs(fract(UV.x * 3.0) - 0.5));
	ALBEDO = vec3(0.006, 0.006, 0.008);
	ALPHA = mix(black.x, black.y, UV.y) * (1.0 - smoothstep(0.72, 1.0, across)) * ribs;
}
