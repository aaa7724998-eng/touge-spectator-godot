shader_type spatial;
render_mode unshaded, cull_disabled;

// Bend marker: arrows that point where the road goes. The board is mirrored for left-hand bends.
void fragment() {
	vec2 p = vec2(fract(UV.x * 2.0), UV.y);
	float tip = p.x - 0.62 + abs(p.y - 0.5) * 0.9;
	float arrow = step(-0.32, tip) * step(tip, 0.0);
	vec3 col = mix(vec3(1.05, 0.98, 0.90), vec3(0.95, 0.10, 0.06), arrow);
	vec2 rim = step(vec2(0.03, 0.05), UV) * step(UV, vec2(0.97, 0.95));
	ALBEDO = col * mix(0.25, 0.95, rim.x * rim.y);
}
