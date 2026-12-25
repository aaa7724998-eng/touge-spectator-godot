shader_type canvas_item;

// Turns a rendered car into a drawing: few tones, dots in the shadows, a thick outline as if cut out of paper.
uniform vec4 outline : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float outline_px = 7.0;
uniform float dots = 1.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float around = 0.0;
	for (int i = 0; i < 12; i++) {
		float t = float(i) * 0.5236;
		around = max(around, texture(TEXTURE, UV + vec2(cos(t), sin(t)) * outline_px * TEXTURE_PIXEL_SIZE).a);
	}
	vec3 rgb = c.a > 0.001 ? c.rgb / max(c.a, 0.001) : vec3(0.0);
	float light = max(max(rgb.r, rgb.g), rgb.b);
	float tones = floor(light * 6.0 + 0.5) / 6.0;
	rgb *= mix(1.0, tones / max(light, 0.02), 0.55);
	vec2 p = mat2(vec2(0.707, 0.707), vec2(-0.707, 0.707)) * (UV / TEXTURE_PIXEL_SIZE) / 7.0;
	float dot_size = length(fract(p) - 0.5);
	float shade = smoothstep(0.42, 0.08, light);
	rgb = mix(rgb, vec3(0.02, 0.02, 0.04), step(dot_size, shade * 0.42) * dots * 0.7);
	COLOR = mix(vec4(outline.rgb, around * outline.a), vec4(rgb, 1.0), smoothstep(0.35, 0.65, c.a));
}
