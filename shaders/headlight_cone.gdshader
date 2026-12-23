shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 beam_color : source_color = vec4(0.92, 0.96, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.26;

void fragment() {
	// UV.y = 0 at lamp lens, 1 at far end of beam
	float fade_len = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.85);
	float ndv = abs(dot(NORMAL, VIEW));
	float edge_fade = smoothstep(0.0, 0.65, ndv);
	float alpha = fade_len * edge_fade * intensity;
	ALBEDO = beam_color.rgb * alpha;
	ALPHA = alpha;
}
